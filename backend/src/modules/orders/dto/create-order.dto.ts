import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMinSize,
  IsArray,
  IsInt,
  IsOptional,
  IsPositive,
  IsString,
  IsUUID,
  MaxLength,
  ValidateNested,
} from 'class-validator';

export class OrderLineDto {
  @ApiProperty()
  @IsUUID()
  productId!: string;

  @ApiProperty()
  @IsInt()
  @IsPositive()
  quantity!: number;

  @ApiPropertyOptional({
    description: 'Unit the retailer is ordering in (e.g. pcs, pack, carton, kg)',
    default: 'pcs',
  })
  @IsOptional()
  @IsString()
  @MaxLength(32)
  orderUnit?: string;
}

export class CreateOrderDto {
  @ApiProperty()
  @IsUUID()
  distributorId!: string;

  @ApiProperty({ type: [OrderLineDto] })
  @IsArray()
  @ArrayMinSize(1)
  @ValidateNested({ each: true })
  @Type(() => OrderLineDto)
  items!: OrderLineDto[];

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;

  /** From GET /best-price — locks bargained unit price on the order line (one-time use). */
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  pricingDealSessionId?: string;
}
