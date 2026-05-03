import { Body, Controller, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthService } from './auth.service';
import { VerifyOtpDto } from './dto/verify-otp.dto';

@ApiTags('auth')
@Controller('auth')
export class AuthController {
  constructor(private readonly auth: AuthService) {}

  @Post('verify-otp')
  @ApiOperation({ summary: 'Exchange Firebase ID token for API JWT (phone OTP or email/password)' })
  async verifyOtp(@Body() body: VerifyOtpDto) {
    const { accessToken, user } = await this.auth.verifyFirebaseAndIssueJwt(body);
    return {
      accessToken,
      tokenType: 'Bearer',
      expiresIn: process.env.JWT_EXPIRES_IN ?? '7d',
      user: {
        id: user.id,
        phone: user.phone,
        email: user.email,
        role: user.role,
        displayName: user.displayName,
      },
    };
  }
}
