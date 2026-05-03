import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { DailyProductDemand } from '../../database/entities/daily-product-demand.entity';
import { DemandLog } from '../../database/entities/demand-log.entity';
import { Product } from '../../database/entities/product.entity';
import { RetailerProductConsumption } from '../../database/entities/retailer-product-consumption.entity';
import { SearchLog } from '../../database/entities/search-log.entity';

@Injectable()
export class DemandService {
  constructor(
    @InjectRepository(DemandLog) private readonly demandLogs: Repository<DemandLog>,
    @InjectRepository(DailyProductDemand) private readonly daily: Repository<DailyProductDemand>,
    @InjectRepository(SearchLog) private readonly searchLogs: Repository<SearchLog>,
    @InjectRepository(RetailerProductConsumption) private readonly consumption: Repository<RetailerProductConsumption>,
    @InjectRepository(Product) private readonly products: Repository<Product>,
  ) {}

  async trendingProducts(days = 7, limit = 20) {
    const since = new Date();
    since.setDate(since.getDate() - days);

    const rows = await this.demandLogs
      .createQueryBuilder('d')
      .select('d.productId', 'productId')
      .addSelect('COUNT(*)', 'events')
      .where('d.createdAt >= :since', { since })
      .groupBy('d.productId')
      .orderBy('events', 'DESC')
      .limit(limit)
      .getRawMany<{ productId: string; events: string }>();

    const ids = rows.map((r) => r.productId);
    const products = ids.length ? await this.products.find({ where: { id: In(ids) } }) : [];
    const byId = new Map(products.map((p) => [p.id, p]));

    return {
      items: rows.map((r) => ({
        product: byId.get(r.productId) ?? { id: r.productId },
        events: parseInt(r.events, 10),
      })),
    };
  }

  async dailyDemandForDistributor(distributorId: string, days = 14) {
    const since = new Date();
    since.setDate(since.getDate() - days);
    const sinceStr = since.toISOString().slice(0, 10);

    const rows = await this.daily
      .createQueryBuilder('d')
      .leftJoinAndSelect('d.product', 'product')
      .where('d.distributorId = :did', { did: distributorId })
      .andWhere('d.demandDate >= :since', { since: sinceStr })
      .orderBy('d.demandDate', 'DESC')
      .getMany();

    return { items: rows };
  }

  async runOutSuggestions(retailerId: string) {
    const rows = await this.consumption.find({
      where: { retailerId },
      relations: { product: true },
    });

    const now = Date.now();
    const hints: { product: Product; reason: string; urgency: 'low' | 'medium' | 'high' }[] = [];

    for (const r of rows) {
      if (!r.lastOrderedAt || !r.avgDaysBetweenOrders) continue;
      const avgDays = parseFloat(r.avgDaysBetweenOrders);
      const daysSince = (now - r.lastOrderedAt.getTime()) / (1000 * 60 * 60 * 24);
      if (daysSince >= avgDays * 0.75) {
        const urgency =
          daysSince >= avgDays * 1.1 ? 'high' : daysSince >= avgDays * 0.9 ? 'medium' : 'low';
        hints.push({
          product: r.product,
          reason: `Typical reorder cycle ~${avgDays.toFixed(0)} days; last order ${daysSince.toFixed(0)} days ago`,
          urgency,
        });
      }
    }

    hints.sort((a, b) => {
      const order = { high: 0, medium: 1, low: 2 };
      return order[a.urgency] - order[b.urgency];
    });

    return { items: hints };
  }

  async searchVolume(days = 7, limit = 20) {
    const since = new Date();
    since.setDate(since.getDate() - days);

    const rows = await this.searchLogs
      .createQueryBuilder('s')
      .select('s.query', 'query')
      .addSelect('COUNT(*)', 'cnt')
      .where('s.createdAt >= :since', { since })
      .groupBy('s.query')
      .orderBy('cnt', 'DESC')
      .limit(limit)
      .getRawMany<{ query: string; cnt: string }>();

    return { items: rows.map((r) => ({ query: r.query, count: parseInt(r.cnt, 10) })) };
  }
}
