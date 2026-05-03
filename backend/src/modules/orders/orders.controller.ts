import { Body, Controller, Get, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../../common/decorators/current-user.decorator';
import { Roles } from '../../common/decorators/roles.decorator';
import { UserRole } from '../../common/enums/user-role.enum';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { JwtPayload } from '../../common/interfaces/jwt-payload.interface';
import { CreateOrderDto } from './dto/create-order.dto';
import { UpdateOrderStatusDto } from './dto/update-order-status.dto';
import { OrdersService } from './orders.service';

@ApiTags('orders')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('orders')
export class OrdersController {
  constructor(private readonly orders: OrdersService) {}

  @Post()
  @Roles(UserRole.RETAILER, UserRole.ADMIN)
  @ApiOperation({ summary: 'Create order' })
  async create(@CurrentUser() u: JwtPayload, @Body() dto: CreateOrderDto) {
    return this.orders.createOrder(u.sub, u.role, dto);
  }

  @Get()
  @Roles(UserRole.RETAILER, UserRole.DISTRIBUTOR, UserRole.ADMIN)
  @ApiOperation({ summary: 'Order history for current retailer or distributor' })
  async list(@CurrentUser() u: JwtPayload) {
    return this.orders.listForUser(u.sub, u.role);
  }

  @Patch(':id/status')
  @Roles(UserRole.DISTRIBUTOR, UserRole.RETAILER, UserRole.ADMIN)
  @ApiOperation({ summary: 'Update order status (accept/reject/fulfil)' })
  async patchStatus(
    @CurrentUser() u: JwtPayload,
    @Param('id') id: string,
    @Body() dto: UpdateOrderStatusDto,
  ) {
    return this.orders.updateStatus(u.sub, u.role, id, dto);
  }

  @Post(':id/payment/record-paid')
  @Roles(UserRole.DISTRIBUTOR, UserRole.ADMIN)
  @ApiOperation({ summary: 'Record retailer payment received for fulfilled order (creates receivable if missing)' })
  async recordPaid(@CurrentUser() u: JwtPayload, @Param('id') id: string) {
    return this.orders.recordPaymentReceived(u.sub, u.role, id);
  }
}
