import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { DistributorProfile } from '../../database/entities/distributor-profile.entity';
import { RetailerProfile } from '../../database/entities/retailer-profile.entity';
import { User } from '../../database/entities/user.entity';
import { RatingsModule } from '../ratings/ratings.module';
import { UsersController } from './users.controller';
import { UsersService } from './users.service';

@Module({
  imports: [
    TypeOrmModule.forFeature([User, RetailerProfile, DistributorProfile]),
    RatingsModule,
  ],
  controllers: [UsersController],
  providers: [UsersService],
  exports: [UsersService],
})
export class UsersModule {}
