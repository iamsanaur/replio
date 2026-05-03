import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsInt, IsOptional, IsString, Length, Max, Min } from 'class-validator';

export class ImportOpenFoodFactsDto {
  @ApiProperty({ description: 'Barcode / product code from Open Food Facts' })
  @IsString()
  @Length(8, 20)
  code!: string;
}

export class BulkSyncOpenFoodFactsDto {
  @ApiPropertyOptional({ default: 5, description: 'Pages of India-tagged products to import (max 50).' })
  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(50)
  maxPages?: number;

  @ApiPropertyOptional({ default: 24 })
  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize?: number;
}
