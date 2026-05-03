import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../../common/decorators/current-user.decorator';
import { Roles } from '../../common/decorators/roles.decorator';
import { UserRole } from '../../common/enums/user-role.enum';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { JwtPayload } from '../../common/interfaces/jwt-payload.interface';
import { DemandService } from './demand.service';

@ApiTags('demand')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('demand')
export class DemandController {
  constructor(private readonly demand: DemandService) {}

  @Get('trending')
  @Roles(UserRole.ADMIN, UserRole.DISTRIBUTOR, UserRole.RETAILER)
  @ApiOperation({ summary: 'Trending SKUs from demand logs' })
  async trending(@Query('days') days?: string, @Query('limit') limit?: string) {
    return this.demand.trendingProducts(
      days ? parseInt(days, 10) : 7,
      limit ? parseInt(limit, 10) : 20,
    );
  }

  @Get('daily')
  @Roles(UserRole.DISTRIBUTOR, UserRole.ADMIN)
  @ApiOperation({ summary: 'Daily demand for current distributor' })
  async daily(@CurrentUser() u: JwtPayload, @Query('days') days?: string) {
    return this.demand.dailyDemandForDistributor(u.sub, days ? parseInt(days, 10) : 14);
  }

  @Get('suggestions/run-out')
  @Roles(UserRole.RETAILER, UserRole.ADMIN)
  @ApiOperation({ summary: 'You may run out soon — based on order cadence' })
  async runOut(@CurrentUser() u: JwtPayload) {
    return this.demand.runOutSuggestions(u.sub);
  }

  @Get('searches/top')
  @Roles(UserRole.ADMIN, UserRole.DISTRIBUTOR)
  @ApiOperation({ summary: 'Top search queries (demand intelligence)' })
  async topSearches(@Query('days') days?: string) {
    return this.demand.searchVolume(days ? parseInt(days, 10) : 7);
  }
}
