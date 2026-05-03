import { Injectable, Logger } from '@nestjs/common';
import { Cron, CronExpression } from '@nestjs/schedule';
import { InjectRepository } from '@nestjs/typeorm';
import { In, IsNull, LessThan, Repository } from 'typeorm';
import { OrderStatus } from '../../common/enums/order-status.enum';
import { PaymentStatus } from '../../common/enums/payment-status.enum';
import { Order } from '../../database/entities/order.entity';
import { Payment } from '../../database/entities/payment.entity';
import { NotificationsService } from './notifications.service';

/**
 * Reminds distributors/retailers about stale orders and retailers about overdue invoices.
 * Runs every 6 hours; each branch sends at most once per order/payment (dedupe columns).
 */
@Injectable()
export class OrderReminderScheduler {
  private readonly logger = new Logger(OrderReminderScheduler.name);

  constructor(
    @InjectRepository(Order) private readonly orders: Repository<Order>,
    @InjectRepository(Payment) private readonly payments: Repository<Payment>,
    private readonly notify: NotificationsService,
  ) {}

  @Cron(CronExpression.EVERY_6_HOURS)
  async runReminders(): Promise<void> {
    try {
      const now = new Date();
      const h24 = new Date(now.getTime() - 24 * 60 * 60 * 1000);
      const h48 = new Date(now.getTime() - 48 * 60 * 60 * 1000);
      await this.remindPendingDistributor(h24);
      await this.remindPendingRetailer(h48);
      await this.remindAcceptedFulfil(h48);
      await this.remindOverduePayments(now);
    } catch (e) {
      this.logger.warn(`Order reminders failed: ${e}`);
    }
  }

  private async remindPendingDistributor(cutoff: Date): Promise<void> {
    const rows = await this.orders.find({
      where: {
        status: OrderStatus.PENDING,
        reminderPendingDistributorAt: IsNull(),
        createdAt: LessThan(cutoff),
      },
      take: 200,
      order: { createdAt: 'ASC' },
    });
    for (const o of rows) {
      await this.notify.notifyUser(
        o.distributorId,
        'Order awaiting your response',
        `${o.orderNumber} is still pending — accept or reject in Replio.`,
        { type: 'REMINDER_PENDING_DIST', orderId: o.id },
      );
      o.reminderPendingDistributorAt = new Date();
      await this.orders.save(o);
    }
  }

  private async remindPendingRetailer(cutoff: Date): Promise<void> {
    const rows = await this.orders.find({
      where: {
        status: OrderStatus.PENDING,
        reminderPendingRetailerAt: IsNull(),
        createdAt: LessThan(cutoff),
      },
      take: 200,
      order: { createdAt: 'ASC' },
    });
    for (const o of rows) {
      await this.notify.notifyUser(
        o.retailerId,
        'Order still pending',
        `${o.orderNumber} is waiting on the distributor.`,
        { type: 'REMINDER_PENDING_RET', orderId: o.id },
      );
      o.reminderPendingRetailerAt = new Date();
      await this.orders.save(o);
    }
  }

  private async remindAcceptedFulfil(cutoff: Date): Promise<void> {
    const rows = await this.orders.find({
      where: {
        status: OrderStatus.ACCEPTED,
        reminderFulfilDistributorAt: IsNull(),
        updatedAt: LessThan(cutoff),
      },
      take: 200,
      order: { updatedAt: 'ASC' },
    });
    for (const o of rows) {
      await this.notify.notifyUser(
        o.distributorId,
        'Mark order fulfilled',
        `${o.orderNumber} was accepted — mark fulfilled when delivered.`,
        { type: 'REMINDER_FULFIL', orderId: o.id },
      );
      o.reminderFulfilDistributorAt = new Date();
      await this.orders.save(o);
    }
  }

  private async remindOverduePayments(now: Date): Promise<void> {
    const rows = await this.payments.find({
      where: {
        status: In([PaymentStatus.PENDING, PaymentStatus.PARTIAL]),
        paymentReminderSentAt: IsNull(),
        dueAt: LessThan(now),
      },
      take: 200,
      order: { dueAt: 'ASC' },
    });

    for (const p of rows) {
      const amt = parseFloat(p.amountInr);
      if (!Number.isFinite(amt) || amt <= 0) continue;
      await this.notify.notifyUser(
        p.retailerId,
        'Invoice overdue',
        `Payment for an order is past due — coordinate with your distributor.`,
        { type: 'REMINDER_PAYMENT', orderId: p.orderId, paymentId: p.id },
      );
      p.paymentReminderSentAt = new Date();
      await this.payments.save(p);
    }
  }
}
