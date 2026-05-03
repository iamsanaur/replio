import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { PricingRule } from '../../database/entities/pricing-rule.entity';
import { Product } from '../../database/entities/product.entity';
import { DiscoveryModule } from '../discovery/discovery.module';
import { PricingAliasController } from './pricing-alias.controller';
import { PricingController } from './pricing.controller';
import { PricingEngineService } from './pricing-engine.service';

@Module({
  imports: [TypeOrmModule.forFeature([PricingRule, Product]), DiscoveryModule],
  controllers: [PricingController, PricingAliasController],
  providers: [PricingEngineService],
  exports: [PricingEngineService],
})
export class PricingModule {}
