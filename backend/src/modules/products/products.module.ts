import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { Product } from '../../database/entities/product.entity';
import { SearchLog } from '../../database/entities/search-log.entity';
import { OpenFoodFactsService } from './open-food-facts.service';
import { ProductsController } from './products.controller';
import { ProductsService } from './products.service';

@Module({
  imports: [TypeOrmModule.forFeature([Product, SearchLog])],
  controllers: [ProductsController],
  providers: [ProductsService, OpenFoodFactsService],
  exports: [ProductsService],
})
export class ProductsModule {}
