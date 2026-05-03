import { BadRequestException, Controller, Get, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { DiscoveryService } from './discovery.service';

@ApiTags('discovery')
@Controller('discovery')
export class DiscoveryController {
  constructor(private readonly discovery: DiscoveryService) {}

  @Get('nearby')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'List nearby distributors (geo)' })
  async nearby(
    @Query('lat') lat: string,
    @Query('lng') lng: string,
    @Query('maxKm') maxKm?: string,
    @Query('limit') limit?: string,
  ) {
    const la = parseFloat(lat);
    const ln = parseFloat(lng);
    if (!Number.isFinite(la) || !Number.isFinite(ln)) {
      throw new BadRequestException('Valid lat and lng are required');
    }
    return this.discovery.listNearbyDistributors(
      la,
      ln,
      maxKm ? parseFloat(maxKm) : 50,
      limit ? parseInt(limit, 10) : 30,
    );
  }

  @Get('product-availability')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Rank distributors by stock + distance for a product' })
  async productAvailability(
    @Query('productId') productId: string,
    @Query('lat') lat: string,
    @Query('lng') lng: string,
    @Query('maxKm') maxKm?: string,
  ) {
    if (!productId?.trim()) {
      throw new BadRequestException('productId is required');
    }
    const la = parseFloat(lat);
    const ln = parseFloat(lng);
    if (!Number.isFinite(la) || !Number.isFinite(ln)) {
      throw new BadRequestException('Valid lat and lng are required');
    }
    const items = await this.discovery.nearbyForProduct({
      productId: productId.trim(),
      lat: la,
      lng: ln,
      maxKm: maxKm ? parseFloat(maxKm) : 100,
    });
    return { items };
  }
}
