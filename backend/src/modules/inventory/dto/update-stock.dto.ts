import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEnum, IsInt, IsOptional, IsPositive, IsUUID, Min } from 'class-validator';
import { StockStatus } from '../../../common/enums/stock-status.enum';

export class UpdateStockDto {
  @ApiProperty()
  @IsUUID()
  productId!: string;

  @ApiProperty({ enum: StockStatus })
  @IsEnum(StockStatus)
  status!: StockStatus;

  @ApiPropertyOptional({ description: 'Optional hint when LIMITED' })
  @IsOptional()
  @IsInt()
  @Min(0)
  quantityHint?: number;
}
