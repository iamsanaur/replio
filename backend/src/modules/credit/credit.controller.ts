import { Controller, Get, Param, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../../common/decorators/current-user.decorator';
import { Roles } from '../../common/decorators/roles.decorator';
import { UserRole } from '../../common/enums/user-role.enum';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { JwtPayload } from '../../common/interfaces/jwt-payload.interface';
import { CreditService } from './credit.service';

@ApiTags('credit')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('credit')
export class CreditController {
  constructor(private readonly credit: CreditService) {}

  @Get('me')
  @Roles(UserRole.RETAILER, UserRole.ADMIN)
  @ApiOperation({ summary: 'Replio Score + limit (retailer)' })
  async me(@CurrentUser() u: JwtPayload) {
    return this.credit.getMe(u.sub);
  }

  @Get('retailers/:retailerId')
  @Roles(UserRole.DISTRIBUTOR, UserRole.ADMIN)
  @ApiOperation({ summary: 'View retailer credit (requires shared order history for distributors)' })
  async forRetailer(@CurrentUser() u: JwtPayload, @Param('retailerId') retailerId: string) {
    return this.credit.getForRetailerViewer(u.sub, u.role, retailerId);
  }
}
