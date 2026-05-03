import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { DailyProductDemand } from '../../database/entities/daily-product-demand.entity';
import { DemandLog } from '../../database/entities/demand-log.entity';
import { Product } from '../../database/entities/product.entity';
import { RetailerProductConsumption } from '../../database/entities/retailer-product-consumption.entity';
import { SearchLog } from '../../database/entities/search-log.entity';
import { DemandController } from './demand.controller';
import { DemandService } from './demand.service';

@Module({
  imports: [
    TypeOrmModule.forFeature([
      DemandLog,
      DailyProductDemand,
      SearchLog,
      RetailerProductConsumption,
      Product,
    ]),
  ],
  controllers: [DemandController],
  providers: [DemandService],
})
export class DemandModule {}
