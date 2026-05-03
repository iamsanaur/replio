import {
  BadRequestException,
  Injectable,
  Logger,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { UserRole } from '../../common/enums/user-role.enum';
import { JwtPayload } from '../../common/interfaces/jwt-payload.interface';
import { User } from '../../database/entities/user.entity';
import { VerifyOtpDto } from './dto/verify-otp.dto';
import { FirebaseAdminNotConfiguredError, FirebaseAdminService } from './firebase-admin.service';

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);

  constructor(
    private readonly jwt: JwtService,
    private readonly firebase: FirebaseAdminService,
    @InjectRepository(User) private readonly users: Repository<User>,
  ) {}

  async verifyFirebaseAndIssueJwt(dto: VerifyOtpDto): Promise<{ accessToken: string; user: User }> {
    let decoded;
    try {
      decoded = await this.firebase.verifyIdToken(dto.idToken);
    } catch (e) {
      if (e instanceof FirebaseAdminNotConfiguredError) {
        throw new ServiceUnavailableException(
          'Firebase Admin is not configured on this API. Set GOOGLE_APPLICATION_CREDENTIALS to your Firebase service account JSON path, or set FIREBASE_SERVICE_ACCOUNT_JSON. The file must be from the same Firebase project as the mobile app.',
        );
      }
      this.logger.warn(`Firebase verifyIdToken failed: ${e}`);
      throw new UnauthorizedException('Invalid Firebase ID token');
    }

    const phone = decoded.phone_number as string | undefined;
    const emailFromToken = (decoded.email as string | undefined)?.trim().toLowerCase() ?? null;
    if (!phone && !emailFromToken) {
      throw new BadRequestException('Firebase token must include a phone number or email');
    }

    const firebaseUid = decoded.uid;
    let user = await this.users.findOne({ where: { firebaseUid } });

    const role = dto.role ?? UserRole.RETAILER;
    if (!user) {
      user = this.users.create({
        firebaseUid,
        phone: phone ?? null,
        email: emailFromToken,
        role,
        displayName: (decoded.name as string) ?? null,
      });
      user = await this.users.save(user);
    } else if (dto.role && user.role !== dto.role && user.role !== UserRole.ADMIN) {
      // First-time role selection for new flows — optional policy: lock role after create
      user.role = dto.role;
      user = await this.users.save(user);
    }

    const payload: JwtPayload = {
      sub: user.id,
      role: user.role,
      ...(user.phone ? { phone: user.phone } : {}),
    };
    const accessToken = await this.jwt.signAsync(payload);

    return { accessToken, user };
  }

  async validateUser(userId: string): Promise<User | null> {
    return this.users.findOne({ where: { id: userId, isActive: true } });
  }
}
