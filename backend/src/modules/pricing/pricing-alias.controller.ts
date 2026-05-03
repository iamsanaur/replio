import { Body, Controller, Get, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../../common/decorators/current-user.decorator';
import { Roles } from '../../common/decorators/roles.decorator';
import { UserRole } from '../../common/enums/user-role.enum';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { JwtPayload } from '../../common/interfaces/jwt-payload.interface';
import { CreatePricingRuleDto } from './dto/create-pricing-rule.dto';
import { BestPriceQueryDto, PricingPreviewQueryDto } from './dto/pricing-query.dto';
import { PricingEngineService } from './pricing-engine.service';

/**
 * Short paths (same handlers as `/pricing/*`): `GET /best-price`, `GET /pricing-preview`.
 */
@ApiTags('pricing')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller()
export class PricingAliasController {
  constructor(private readonly engine: PricingEngineService) {}

  @Get('best-price')
  @Roles(UserRole.RETAILER, UserRole.ADMIN)
  @ApiOperation({ summary: 'Alias: micro-auction best deals (see /pricing/best-price)' })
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

  @Get('pricing-preview')
  @Roles(UserRole.RETAILER, UserRole.DISTRIBUTOR, UserRole.ADMIN)
  @ApiOperation({ summary: 'Alias: instant price preview (see /pricing/preview)' })
  async preview(@CurrentUser() u: JwtPayload, @Query() q: PricingPreviewQueryDto) {
    const retailerId = q.retailerId ?? (u.role === UserRole.RETAILER ? u.sub : undefined);
    return this.engine.getPreview({
      distributorId: q.distributorId,
      productId: q.productId,
      quantity: q.quantity,
      retailerId,
    });
  }

  @Post('pricing-rules')
  @Roles(UserRole.DISTRIBUTOR)
  @ApiOperation({ summary: 'Alias: upsert rule (see POST /pricing/rules)' })
  async createRule(@CurrentUser() u: JwtPayload, @Body() dto: CreatePricingRuleDto) {
    return this.engine.upsertRule(u.sub, dto);
  }

  @Get('pricing-rules')
  @Roles(UserRole.DISTRIBUTOR)
  @ApiOperation({ summary: 'Alias: list rules (see GET /pricing/rules)' })
  async listRules(@CurrentUser() u: JwtPayload) {
    return this.engine.listForDistributor(u.sub);
  }
}
