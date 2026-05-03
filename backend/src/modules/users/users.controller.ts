import { Body, Controller, Get, Param, Patch, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../../common/decorators/current-user.decorator';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { JwtPayload } from '../../common/interfaces/jwt-payload.interface';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { UsersService } from './users.service';

@ApiTags('users')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('users')
export class UsersController {
  constructor(private readonly users: UsersService) {}

  @Get('me')
  @ApiOperation({ summary: 'Current user with profiles' })
  async me(@CurrentUser() u: JwtPayload) {
    return this.users.getMe(u.sub);
  }

  @Patch('me')
  @ApiOperation({ summary: 'Update retailer/distributor profile' })
  async updateMe(@CurrentUser() u: JwtPayload, @Body() dto: UpdateProfileDto) {
    return this.users.upsertProfile(u.sub, u.role, dto);
  }

  @Get(':id/public')
  @ApiOperation({ summary: 'Public profile + rating summary (any signed-in user)' })
  async publicProfile(@Param('id') id: string) {
    return this.users.getPublicProfile(id);
  }
}
