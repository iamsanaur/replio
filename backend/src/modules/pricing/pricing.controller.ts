import { Body, Controller, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../../common/decorators/current-user.decorator';
import { Roles } from '../../common/decorators/roles.decorator';
import { UserRole } from '../../common/enums/user-role.enum';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { JwtPayload } from '../../common/interfaces/jwt-payload.interface';
import { CreatePricingRuleDto, UpdatePricingRuleDto } from './dto/create-pricing-rule.dto';
import { BestPriceQueryDto, PricingPreviewQueryDto } from './dto/pricing-query.dto';
import { PricingEngineService } from './pricing-engine.service';

@ApiTags('pricing')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('pricing')
export class PricingController {
  constructor(private readonly engine: PricingEngineService) {}

  @Get('preview')
  @Roles(UserRole.RETAILER, UserRole.DISTRIBUTOR, UserRole.ADMIN)
  @ApiOperation({ summary: 'Instant price for a distributor + product + quantity (cached)' })
  async preview(@CurrentUser() u: JwtPayload, @Query() q: PricingPreviewQueryDto) {
    const retailerId = q.retailerId ?? (u.role === UserRole.RETAILER ? u.sub : undefined);
    return this.engine.getPreview({
      distributorId: q.distributorId,
      productId: q.productId,
      quantity: q.quantity,
      retailerId,
    });
  }

  @Get('best-price')
  @Roles(UserRole.RETAILER, UserRole.ADMIN)
  @ApiOperation({ summary: 'Micro-auction: ranked best deals near location (Redis lock session)' })
  async bestPrice(@CurrentUser() u: JwtPayload, @Query() q: BestPriceQueryDto) {
    return this.engine.getBestPrice({
      productId: q.productId,
      quantity: q.quantity,
      lat: q.lat,
      lng: q.lng,
      maxKm: q.maxKm,
      limit: q.limit,
      retailerId: q.retailerId ?? u.sub,
    });
  }

  @Get('rules')
  @Roles(UserRole.DISTRIBUTOR)
  @ApiOperation({ summary: 'List my pricing rules (default rows per product)' })
  async listRules(@CurrentUser() u: JwtPayload) {
    return this.engine.listForDistributor(u.sub);
  }

  @Post('rules')
  @Roles(UserRole.DISTRIBUTOR)
  @ApiOperation({ summary: 'Create or replace default pricing rule for a product' })
  async createRule(@CurrentUser() u: JwtPayload, @Body() dto: CreatePricingRuleDto) {
    return this.engine.upsertRule(u.sub, dto);
  }

  @Patch('rules/:id')
  @Roles(UserRole.DISTRIBUTOR)
  @ApiOperation({ summary: 'Update a pricing rule' })
  async patchRule(
    @CurrentUser() u: JwtPayload,
    @Param('id') id: string,
    @Body() dto: UpdatePricingRuleDto,
  ) {
    return this.engine.updateRule(u.sub, id, dto);
  }
}
