import { ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository, MoreThanOrEqual } from 'typeorm';
import { CreditRiskBand } from '../../common/enums/credit-risk-band.enum';
import { OrderStatus } from '../../common/enums/order-status.enum';
import { UserRole } from '../../common/enums/user-role.enum';
import { Order } from '../../database/entities/order.entity';
import { RetailerCreditProfile } from '../../database/entities/retailer-credit-profile.entity';
import { SearchLog } from '../../database/entities/search-log.entity';
import { User } from '../../database/entities/user.entity';
import { PaymentsService } from '../payments/payments.service';
import { RatingsService } from '../ratings/ratings.service';

export type CreditComponents = {
  paymentTimeliness: number;
  orderConsistency: number;
  orderGrowth: number;
  distributorTrust: number;
  engagement: number;
};

export type CreditMeDto = {
  score: number;
  band: CreditRiskBand;
  creditLimitInr: number;
  utilizationInr: number;
  monthlyOrderValueInr: number | null;
  components: CreditComponents;
  suggestions: string[];
  modelVersion: string;
};

/**
 * v1: `paymentTimeliness` uses receivables (fulfilled orders with invoice rows) when billable
 * amounts exist; otherwise falls back to fulfilment quality. `utilizationInr` sums open balances.
 */
@Injectable()
export class CreditService {
  private readonly modelVersion = 'v1-payments';

  constructor(
    @InjectRepository(Order) private readonly orders: Repository<Order>,
    @InjectRepository(RetailerCreditProfile) private readonly profiles: Repository<RetailerCreditProfile>,
    @InjectRepository(SearchLog) private readonly searchLogs: Repository<SearchLog>,
    @InjectRepository(User) private readonly users: Repository<User>,
    private readonly ratings: RatingsService,
    private readonly payments: PaymentsService,
  ) {}

  async getMe(retailerId: string): Promise<CreditMeDto> {
    await this.ensureUserExists(retailerId);
    return this.computeAndPersist(retailerId);
  }

  async getForRetailerViewer(viewerId: string, role: UserRole, retailerId: string): Promise<CreditMeDto> {
    await this.ensureUserExists(retailerId);
    if (role === UserRole.ADMIN) {
      return this.computeAndPersist(retailerId);
    }
    if (role !== UserRole.DISTRIBUTOR) {
      throw new ForbiddenException();
    }
    const shared = await this.orders.count({ where: { retailerId, distributorId: viewerId } });
    if (shared === 0) {
      throw new ForbiddenException('No order history with this retailer');
    }
    return this.computeAndPersist(retailerId);
  }

  private async ensureUserExists(retailerId: string): Promise<void> {
    const u = await this.users.findOne({ where: { id: retailerId } });
    if (!u) throw new NotFoundException('User not found');
  }

  private async computeAndPersist(retailerId: string): Promise<CreditMeDto> {
    const since = new Date();
    since.setFullYear(since.getFullYear() - 1);

    const orders = await this.orders.find({
      where: { retailerId, createdAt: MoreThanOrEqual(since) },
      order: { createdAt: 'DESC' },
    });

    await this.payments.refreshOverdueForRetailer(retailerId);
    const paymentRows = await this.payments.findForCreditWindow(retailerId, since);

    const summary = await this.ratings.getRetailerSummary(retailerId);
    const trust =
      summary.ratingCount > 0 && summary.averageRating != null
        ? Math.min(1, Math.max(0, summary.averageRating / 5))
        : 0.5;

    const total = orders.length;
    const fulfilled = orders.filter((o) => o.status === OrderStatus.FULFILLED).length;
    const bad = orders.filter(
      (o) => o.status === OrderStatus.REJECTED || o.status === OrderStatus.CANCELLED,
    ).length;
    const fulfillmentRate = total === 0 ? 0.55 : fulfilled / Math.max(1, fulfilled + bad);

    const paymentTimeliness = this.payments.timelinessFromPayments(paymentRows, fulfillmentRate);
    const utilizationInr = Math.round(this.payments.outstandingInr(paymentRows));

    const monthly = this.monthlyBuckets(orders, 6);
    const consistency = this.consistencyScore(monthly);

    const growth = this.growthScore(orders);

    const thirtyAgo = new Date();
    thirtyAgo.setDate(thirtyAgo.getDate() - 30);
    const engagementRaw = await this.searchLogs
      .createQueryBuilder('s')
      .where('s.user_id = :uid', { uid: retailerId })
      .andWhere('s.created_at >= :d', { d: thirtyAgo })
      .getCount();
    const engagement = Math.min(1, Math.log1p(engagementRaw) / 4);

    const wPt = 0.3;
    const wCons = 0.25;
    const wGrowth = 0.2;
    const wTrust = 0.15;
    const wEng = 0.1;

    const composite =
      wPt * paymentTimeliness +
      wCons * consistency +
      wGrowth * growth +
      wTrust * trust +
      wEng * engagement;

    const score = Math.round(300 + 600 * Math.min(1, Math.max(0, composite)));
    const band = this.bandFromScore(score);

    const monthlyOrders = this.avgMonthlyOrderCount(orders, 90);
    const monthlyValueProxy = monthlyOrders * 5000;
    const mult = band === CreditRiskBand.GREEN ? 2 : band === CreditRiskBand.YELLOW ? 1 : 0.5;
    const creditLimitInr = Math.round(Math.max(25_000, monthlyValueProxy) * mult);

    const components: CreditComponents = {
      paymentTimeliness: Math.round(paymentTimeliness * 1000) / 1000,
      orderConsistency: Math.round(consistency * 1000) / 1000,
      orderGrowth: Math.round(growth * 1000) / 1000,
      distributorTrust: Math.round(trust * 1000) / 1000,
      engagement: Math.round(engagement * 1000) / 1000,
    };

    const suggestions = this.buildSuggestions(
      band,
      total,
      fulfillmentRate,
      engagementRaw,
      utilizationInr,
      paymentTimeliness,
    );

    const dto: CreditMeDto = {
      score,
      band,
      creditLimitInr,
      utilizationInr,
      monthlyOrderValueInr: monthlyValueProxy > 0 ? Math.round(monthlyValueProxy) : null,
      components,
      suggestions,
      modelVersion: this.modelVersion,
    };

    let row = await this.profiles.findOne({ where: { retailerId } });
    if (!row) {
      row = this.profiles.create({ retailerId });
    }
    row.score = score;
    row.band = band;
    row.creditLimitInr = String(creditLimitInr);
    row.utilizationInr = String(utilizationInr);
    row.monthlyOrderValueInr = monthlyValueProxy > 0 ? String(Math.round(monthlyValueProxy)) : null;
    row.featureSnapshot = {
      ...components,
      orderCount365d: total,
      utilizationInr,
      modelVersion: this.modelVersion,
    };
    row.version = 1;
    await this.profiles.save(row);

    return dto;
  }

  private bandFromScore(score: number): CreditRiskBand {
    if (score >= 720) return CreditRiskBand.GREEN;
    if (score >= 600) return CreditRiskBand.YELLOW;
    return CreditRiskBand.RED;
  }

  private monthlyBuckets(orders: Order[], months: number): number[] {
    const counts: number[] = [];
    const now = new Date();
    for (let m = 0; m < months; m++) {
      const anchor = new Date(now.getFullYear(), now.getMonth() - m, 1);
      const start = new Date(anchor.getFullYear(), anchor.getMonth(), 1);
      const end = new Date(anchor.getFullYear(), anchor.getMonth() + 1, 0, 23, 59, 59, 999);
      const c = orders.filter((o) => o.createdAt >= start && o.createdAt <= end).length;
      counts.push(c);
    }
    return counts.reverse();
  }

  private consistencyScore(monthly: number[]): number {
    if (monthly.every((x) => x === 0)) return 0.5;
    const mean = monthly.reduce((a, b) => a + b, 0) / monthly.length;
    if (mean < 0.01) return 0.55;
    const variance = monthly.reduce((s, x) => s + (x - mean) ** 2, 0) / monthly.length;
    const cv = Math.sqrt(variance) / mean;
    return Math.min(1, 1 / (1 + cv));
  }

  private growthScore(orders: Order[]): number {
    const now = new Date();
    const d90 = new Date(now);
    d90.setDate(d90.getDate() - 90);
    const d180 = new Date(now);
    d180.setDate(d180.getDate() - 180);
    const recent = orders.filter((o) => o.createdAt >= d90).length;
    const prior = orders.filter((o) => o.createdAt >= d180 && o.createdAt < d90).length;
    if (prior === 0 && recent === 0) return 0.5;
    if (prior === 0) return 0.75;
    const ratio = recent / Math.max(1, prior);
    return Math.min(1, Math.max(0, 0.5 + 0.25 * (ratio - 1)));
  }

  private avgMonthlyOrderCount(orders: Order[], days: number): number {
    const cutoff = new Date();
    cutoff.setDate(cutoff.getDate() - days);
    const n = orders.filter((o) => o.createdAt >= cutoff).length;
    return n / Math.max(1, days / 30);
  }

  private buildSuggestions(
    band: CreditRiskBand,
    orderCount: number,
    fulfillment: number,
    searches30d: number,
    utilizationInr: number,
    paymentTimeliness: number,
  ): string[] {
    const s: string[] = [];
    if (orderCount === 0) {
      s.push('Place your first orders on Replio to start building your score.');
    }
    if (fulfillment < 0.7 && orderCount > 2) {
      s.push('Fewer cancelled or rejected orders will improve your reliability signal.');
    }
    if (searches30d < 3) {
      s.push('Use search and reorder regularly — activity supports your profile.');
    }
    if (utilizationInr > 0 && paymentTimeliness < 0.75) {
      s.push('Pay outstanding invoices on or before the due date to strengthen your payment signal.');
    }
    if (band === CreditRiskBand.RED) {
      s.push('Improve on-time settlement and order reliability to unlock higher limits.');
    } else if (band === CreditRiskBand.YELLOW) {
      s.push('Stronger fulfilment and payment consistency can move you to Green and raise your limit.');
    }
    if (s.length === 0) {
      s.push('Keep ordering steadily — your Replio Score updates as you trade.');
    }
    return s.slice(0, 5);
  }
}
