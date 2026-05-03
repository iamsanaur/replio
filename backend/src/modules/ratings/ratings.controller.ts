import { Body, Controller, Get, Param, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../../common/decorators/current-user.decorator';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { JwtPayload } from '../../common/interfaces/jwt-payload.interface';
import { CreateRatingDto } from './dto/create-rating.dto';
import { RatingsService } from './ratings.service';

@ApiTags('ratings')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('ratings')
export class RatingsController {
  constructor(private readonly ratings: RatingsService) {}

  @Post()
  @ApiOperation({ summary: 'Rate a distributor after a fulfilled order (one per order)' })
  async create(@CurrentUser() u: JwtPayload, @Body() dto: CreateRatingDto) {
    const row = await this.ratings.createRating(u.sub, u.role, dto);
    return {
      id: row.id,
      orderId: row.orderId,
      distributorId: row.distributorId,
      rating: row.rating,
      comment: row.comment,
      createdAt: row.createdAt,
    };
  }

  @Get('distributor/:id/summary')
  @ApiOperation({ summary: 'Average rating and count for a distributor' })
  async summary(@Param('id') id: string) {
    return this.ratings.getSummary(id);
  }

  @Get('order/:orderId')
  @ApiOperation({ summary: 'Whether retailer can rate this order + existing rating' })
  async forOrder(@CurrentUser() u: JwtPayload, @Param('orderId') orderId: string) {
    return this.ratings.getRatingForOrder(u.sub, orderId);
  }

  @Post('retailer')
  @ApiOperation({ summary: 'Rate a retailer after a fulfilled order (distributor; one per order)' })
  async createRetailer(@CurrentUser() u: JwtPayload, @Body() dto: CreateRatingDto) {
    const row = await this.ratings.createRetailerRating(u.sub, u.role, dto);
    return {
      id: row.id,
      orderId: row.orderId,
      retailerId: row.retailerId,
      rating: row.rating,
      comment: row.comment,
      createdAt: row.createdAt,
    };
  }

  @Get('retailer/:id/summary')
  @ApiOperation({ summary: 'Average rating and count for a retailer' })
  async retailerSummary(@Param('id') id: string) {
    return this.ratings.getRetailerSummary(id);
  }

  @Get('retailer/order/:orderId')
  @ApiOperation({ summary: 'Whether distributor can rate this order + existing retailer rating' })
  async retailerForOrder(@CurrentUser() u: JwtPayload, @Param('orderId') orderId: string) {
    return this.ratings.getRetailerRatingForOrder(u.sub, orderId);
  }
}
