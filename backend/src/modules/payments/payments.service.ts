import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { MoreThanOrEqual, Repository } from 'typeorm';
import { PaymentStatus } from '../../common/enums/payment-status.enum';
import { UserRole } from '../../common/enums/user-role.enum';
import { OrderStatus } from '../../common/enums/order-status.enum';
import { OrderItem } from '../../database/entities/order-item.entity';
import { Order } from '../../database/entities/order.entity';
import { Payment } from '../../database/entities/payment.entity';
import { NotificationsService } from '../notifications/notifications.service';

/** Default days after fulfilment until invoice is due (v1). */
export const DEFAULT_PAYMENT_TERMS_DAYS = 30;

function addDays(d: Date, days: number): Date {
  const x = new Date(d.getTime());
  x.setDate(x.getDate() + days);
  return x;
}

function parseAmount(s: string): number {
  const n = parseFloat(s);
  return Number.isFinite(n) ? n : 0;
}

@Injectable()
export class PaymentsService {
  constructor(
    @InjectRepository(Payment) private readonly payments: Repository<Payment>,
    @InjectRepository(Order) private readonly orders: Repository<Order>,
    @InjectRepository(OrderItem) private readonly items: Repository<OrderItem>,
    private readonly notify: NotificationsService,
  ) {}

  async findForCreditWindow(retailerId: string, since: Date): Promise<Payment[]> {
    return this.payments.find({
      where: { retailerId, createdAt: MoreThanOrEqual(since) },
    });
  }

  /** Mark past-due open receivables overdue for one retailer (call before credit read). */
  async refreshOverdueForRetailer(retailerId: string): Promise<void> {
    const now = new Date();
    await this.payments
      .createQueryBuilder()
      .update(Payment)
      .set({ status: PaymentStatus.OVERDUE })
      .where('retailer_id = :rid', { rid: retailerId })
      .andWhere('due_at < :now', { now })
      .andWhere('status IN (:...st)', { st: [PaymentStatus.PENDING, PaymentStatus.PARTIAL] })
      .execute();
  }

  /**
   * Create a receivable when an order is fulfilled (idempotent per order).
   * Amount = sum of line totals from unit_price_snapshot × quantity (0 if unknown).
   */
  async ensureReceivableForFulfilledOrder(orderId: string): Promise<void> {
    const existing = await this.payments.findOne({ where: { orderId } });
    if (existing) return;

    const order = await this.orders.findOne({
      where: { id: orderId },
      relations: { items: true },
    });
    if (!order || order.status !== OrderStatus.FULFILLED) return;

    const lines = order.items ?? (await this.items.find({ where: { orderId } }));
    let total = 0;
    for (const line of lines) {
      const unit = line.unitPriceSnapshot != null ? parseFloat(line.unitPriceSnapshot) : 0;
      total += unit * line.quantity;
    }
    const amount = Math.max(0, Math.round(total * 100) / 100);

    const row = this.payments.create({
      orderId: order.id,
      retailerId: order.retailerId,
      distributorId: order.distributorId,
      amountInr: String(amount),
      dueAt: addDays(order.updatedAt, DEFAULT_PAYMENT_TERMS_DAYS),
      paidAt: null,
      status: PaymentStatus.PENDING,
      externalRef: null,
      metadata: null,
    });
    await this.payments.save(row);
  }

  async recordPaidForOrder(orderId: string, actorId: string, role: UserRole): Promise<Payment> {
    const order = await this.orders.findOne({ where: { id: orderId } });
    if (!order) throw new NotFoundException('Order not found');

    if (role !== UserRole.ADMIN && order.distributorId !== actorId) {
      throw new ForbiddenException();
    }

    if (order.status !== OrderStatus.FULFILLED) {
      throw new BadRequestException('Only fulfilled orders can be marked paid');
    }
    await this.ensureReceivableForFulfilledOrder(orderId);

    const p = await this.payments.findOne({ where: { orderId } });
    if (!p) throw new NotFoundException('No payment record for this order');

    const now = new Date();
    p.paidAt = now;
    p.status = PaymentStatus.PAID;
    const saved = await this.payments.save(p);
    void this.notify
      .notifyUser(
        order.retailerId,
        'Payment recorded',
        `Your distributor marked order ${order.orderNumber} as paid.`,
        { type: 'PAYMENT_PAID', orderId: order.id, paymentId: saved.id },
      )
      .catch(() => undefined);
    return saved;
  }

  /**
   * Weighted timeliness 0–1 from receivables with amount > 0.
   * Falls back to `fulfillmentFallback` when there is no billable payment history.
   */
  timelinessFromPayments(payments: Payment[], fulfillmentFallback: number): number {
    const billable = payments.filter((p) => parseAmount(p.amountInr) > 0);
    if (billable.length === 0) return fulfillmentFallback;

    const now = new Date();
    let weighted = 0;
    let wsum = 0;
    for (const p of billable) {
      const w = parseAmount(p.amountInr);
      weighted += this.perPaymentTimeliness(p, now) * w;
      wsum += w;
    }
    if (wsum <= 0) return fulfillmentFallback;
    return Math.min(1, Math.max(0, weighted / wsum));
  }

  private perPaymentTimeliness(p: Payment, now: Date): number {
    if (p.status === PaymentStatus.WRITTEN_OFF) return 0;
    if (p.status === PaymentStatus.PAID && p.paidAt) {
      if (p.paidAt.getTime() <= p.dueAt.getTime()) return 1;
      const daysLate = (p.paidAt.getTime() - p.dueAt.getTime()) / (86_400_000);
      return Math.max(0, 1 - Math.min(1, daysLate / 90));
    }
    if (p.status === PaymentStatus.PARTIAL) return 0.55;
    if (p.status === PaymentStatus.OVERDUE) return 0.12;
    if (p.status === PaymentStatus.PENDING) {
      return now.getTime() <= p.dueAt.getTime() ? 0.9 : 0.12;
    }
    return 0.5;
  }

  /** Sum of unpaid / partially unpaid amounts (for utilization). */
  outstandingInr(payments: Payment[]): number {
    let s = 0;
    for (const p of payments) {
      const amt = parseAmount(p.amountInr);
      if (amt <= 0) continue;
      if (p.status === PaymentStatus.PAID) continue;
      if (p.status === PaymentStatus.WRITTEN_OFF) continue;
      if (p.status === PaymentStatus.PARTIAL) s += amt * 0.5;
      else s += amt;
    }
    return Math.round(s * 100) / 100;
  }
}
