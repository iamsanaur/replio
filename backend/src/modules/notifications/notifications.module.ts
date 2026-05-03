import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { TypeOrmModule } from '@nestjs/typeorm';
import { Order } from '../../database/entities/order.entity';
import { Payment } from '../../database/entities/payment.entity';
import { NotificationsService } from './notifications.service';
import { OrderReminderScheduler } from './order-reminder.scheduler';

@Module({
  imports: [ConfigModule, TypeOrmModule.forFeature([Order, Payment])],
  providers: [NotificationsService, OrderReminderScheduler],
  exports: [NotificationsService],
})
export class NotificationsModule {}
