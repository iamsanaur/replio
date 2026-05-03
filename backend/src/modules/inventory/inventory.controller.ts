import { Body, Controller, Get, Param, Patch, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../../common/decorators/current-user.decorator';
import { Roles } from '../../common/decorators/roles.decorator';
import { UserRole } from '../../common/enums/user-role.enum';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { JwtPayload } from '../../common/interfaces/jwt-payload.interface';
import { UpdateStockDto } from './dto/update-stock.dto';
import { InventoryService } from './inventory.service';

@ApiTags('inventory')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('inventory')
export class InventoryController {
  constructor(private readonly inventory: InventoryService) {}

  @Patch()
  @Roles(UserRole.DISTRIBUTOR, UserRole.ADMIN)
  @ApiOperation({ summary: 'Upsert stock row for current distributor' })
  async update(@CurrentUser() u: JwtPayload, @Body() dto: UpdateStockDto) {
    return this.inventory.updateStock(u.sub, u.role, dto);
  }

  @Get('distributor/:id')
  @Roles(UserRole.RETAILER, UserRole.DISTRIBUTOR, UserRole.ADMIN)
  @ApiOperation({ summary: 'List stock for a distributor' })
  async forDistributor(@Param('id') id: string, @Query('productIds') productIds?: string) {
    const pids = productIds?.split(',').filter(Boolean);
    return this.inventory.getDistributorStock(id, pids);
  }
}
