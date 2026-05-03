import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { OrderStatus } from '../../common/enums/order-status.enum';
import { UserRole } from '../../common/enums/user-role.enum';
import { DistributorRating } from '../../database/entities/distributor-rating.entity';
import { Order } from '../../database/entities/order.entity';
import { RetailerRating } from '../../database/entities/retailer-rating.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { CreateRatingDto } from './dto/create-rating.dto';

export type RatingAggregate = {
  averageRating: number | null;
  ratingCount: number;
};

@Injectable()
export class RatingsService {
  constructor(
    @InjectRepository(DistributorRating) private readonly ratings: Repository<DistributorRating>,
    @InjectRepository(RetailerRating) private readonly retailerRatings: Repository<RetailerRating>,
    @InjectRepository(Order) private readonly orders: Repository<Order>,
    private readonly notify: NotificationsService,
  ) {}

  async createRating(retailerId: string, role: UserRole, dto: CreateRatingDto): Promise<DistributorRating> {
    if (role !== UserRole.RETAILER && role !== UserRole.ADMIN) {
      throw new ForbiddenException('Only retailers can rate distributors');
    }

    const order = await this.orders.findOne({ where: { id: dto.orderId } });
    if (!order) throw new NotFoundException('Order not found');
    if (order.retailerId !== retailerId && role !== UserRole.ADMIN) {
      throw new ForbiddenException();
    }
    if (order.status !== OrderStatus.FULFILLED) {
      throw new BadRequestException('Only fulfilled orders can be rated');
    }

    const existing = await this.ratings.findOne({ where: { orderId: order.id } });
    if (existing) throw new ConflictException('This order was already rated');

    const row = this.ratings.create({
      orderId: order.id,
      retailerId: order.retailerId,
      distributorId: order.distributorId,
      rating: dto.rating,
      comment: dto.comment ?? null,
    });
    const saved = await this.ratings.save(row);
    void this.notify
      .notifyUser(
        order.distributorId,
        'New rating',
        `You received ${dto.rating}★ for order ${order.orderNumber}.`,
        { type: 'RATING_FROM_RETAILER', orderId: order.id },
      )
      .catch(() => undefined);
    return saved;
  }

  async getSummary(distributorId: string): Promise<RatingAggregate> {
    const raw = await this.ratings
      .createQueryBuilder('r')
      .select('AVG(r.rating)', 'avg')
      .addSelect('COUNT(*)', 'cnt')
      .where('r.distributor_id = :id', { id: distributorId })
      .getRawOne<{ avg: string | null; cnt: string }>();

    const cnt = raw?.cnt ? parseInt(raw.cnt, 10) : 0;
    const avg = raw?.avg != null ? parseFloat(raw.avg) : null;
    return {
      averageRating: cnt > 0 ? Math.round(avg! * 100) / 100 : null,
      ratingCount: cnt,
    };
  }

  async getRatingForOrder(retailerId: string, orderId: string) {
    const order = await this.orders.findOne({ where: { id: orderId } });
    if (!order || order.retailerId !== retailerId) {
      throw new NotFoundException('Order not found');
    }
    const row = await this.ratings.findOne({ where: { orderId } });
    return {
      canRate: order.status === OrderStatus.FULFILLED,
      existing: row,
    };
  }

  async createRetailerRating(
    distributorId: string,
    role: UserRole,
    dto: CreateRatingDto,
  ): Promise<RetailerRating> {
    if (role !== UserRole.DISTRIBUTOR && role !== UserRole.ADMIN) {
      throw new ForbiddenException('Only distributors can rate retailers');
    }

    const order = await this.orders.findOne({ where: { id: dto.orderId } });
    if (!order) throw new NotFoundException('Order not found');
    if (order.distributorId !== distributorId && role !== UserRole.ADMIN) {
      throw new ForbiddenException();
    }
    if (order.status !== OrderStatus.FULFILLED) {
      throw new BadRequestException('Only fulfilled orders can be rated');
    }

    const existing = await this.retailerRatings.findOne({ where: { orderId: order.id } });
    if (existing) throw new ConflictException('This order was already rated');

    const row = this.retailerRatings.create({
      orderId: order.id,
      retailerId: order.retailerId,
      distributorId: order.distributorId,
      rating: dto.rating,
      comment: dto.comment ?? null,
    });
    const saved = await this.retailerRatings.save(row);
    void this.notify
      .notifyUser(
        order.retailerId,
        'New rating',
        `You received ${dto.rating}★ for order ${order.orderNumber}.`,
        { type: 'RATING_FROM_DISTRIBUTOR', orderId: order.id },
      )
      .catch(() => undefined);
    return saved;
  }

  async getRetailerSummary(retailerId: string): Promise<RatingAggregate> {
    const raw = await this.retailerRatings
      .createQueryBuilder('r')
      .select('AVG(r.rating)', 'avg')
      .addSelect('COUNT(*)', 'cnt')
      .where('r.retailer_id = :id', { id: retailerId })
      .getRawOne<{ avg: string | null; cnt: string }>();

    const cnt = raw?.cnt ? parseInt(raw.cnt, 10) : 0;
    const avg = raw?.avg != null ? parseFloat(raw.avg) : null;
    return {
      averageRating: cnt > 0 ? Math.round(avg! * 100) / 100 : null,
      ratingCount: cnt,
    };
  }

  async getRetailerRatingForOrder(distributorId: string, orderId: string) {
    const order = await this.orders.findOne({ where: { id: orderId } });
    if (!order || order.distributorId !== distributorId) {
      throw new NotFoundException('Order not found');
    }
    const row = await this.retailerRatings.findOne({ where: { orderId } });
    return {
      canRate: order.status === OrderStatus.FULFILLED,
      existing: row,
    };
  }

  async getAggregatesByRetailerIds(
    ids: string[],
  ): Promise<Map<string, { avg: number; count: number }>> {
    const map = new Map<string, { avg: number; count: number }>();
    if (!ids.length) return map;

    const rows = await this.retailerRatings
      .createQueryBuilder('r')
      .select('r.retailer_id', 'rid')
      .addSelect('AVG(r.rating)', 'avg')
      .addSelect('COUNT(*)', 'cnt')
      .where('r.retailer_id IN (:...ids)', { ids })
      .groupBy('r.retailer_id')
      .getRawMany<{ rid: string; avg: string; cnt: string }>();

    for (const row of rows) {
      map.set(row.rid, {
        avg: parseFloat(row.avg),
        count: parseInt(row.cnt, 10),
      });
    }
    return map;
  }

  async getAggregatesByDistributorIds(
    ids: string[],
  ): Promise<Map<string, { avg: number; count: number }>> {
    const map = new Map<string, { avg: number; count: number }>();
    if (!ids.length) return map;

    const rows = await this.ratings
      .createQueryBuilder('r')
      .select('r.distributor_id', 'did')
      .addSelect('AVG(r.rating)', 'avg')
      .addSelect('COUNT(*)', 'cnt')
      .where('r.distributor_id IN (:...ids)', { ids })
      .groupBy('r.distributor_id')
      .getRawMany<{ did: string; avg: string; cnt: string }>();

    for (const row of rows) {
      map.set(row.did, {
        avg: parseFloat(row.avg),
        count: parseInt(row.cnt, 10),
      });
    }
    return map;
  }
}
