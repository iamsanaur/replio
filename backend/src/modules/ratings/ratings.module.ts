import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { DistributorRating } from '../../database/entities/distributor-rating.entity';
import { Order } from '../../database/entities/order.entity';
import { RetailerRating } from '../../database/entities/retailer-rating.entity';
import { NotificationsModule } from '../notifications/notifications.module';
import { RatingsController } from './ratings.controller';
import { RatingsService } from './ratings.service';

@Module({
  imports: [TypeOrmModule.forFeature([DistributorRating, RetailerRating, Order]), NotificationsModule],
  controllers: [RatingsController],
  providers: [RatingsService],
  exports: [RatingsService],
})
export class RatingsModule {}
