import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { Order } from '../../database/entities/order.entity';
import { RetailerCreditProfile } from '../../database/entities/retailer-credit-profile.entity';
import { SearchLog } from '../../database/entities/search-log.entity';
import { User } from '../../database/entities/user.entity';
import { PaymentsModule } from '../payments/payments.module';
import { RatingsModule } from '../ratings/ratings.module';
import { CreditController } from './credit.controller';
import { CreditService } from './credit.service';

@Module({
  imports: [
    TypeOrmModule.forFeature([Order, RetailerCreditProfile, SearchLog, User]),
    PaymentsModule,
    RatingsModule,
  ],
  controllers: [CreditController],
  providers: [CreditService],
  exports: [CreditService],
})
export class CreditModule {}
