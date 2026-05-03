import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { UserRole } from '../../common/enums/user-role.enum';
import { DistributorProfile } from '../../database/entities/distributor-profile.entity';
import { RetailerProfile } from '../../database/entities/retailer-profile.entity';
import { User } from '../../database/entities/user.entity';
import { isGeoJsonPolygon } from '../../common/geo/geojson.util';
import { RatingsService } from '../ratings/ratings.service';
import { UpdateProfileDto } from './dto/update-profile.dto';

@Injectable()
export class UsersService {
  constructor(
    @InjectRepository(User) private readonly users: Repository<User>,
    @InjectRepository(RetailerProfile) private readonly retailers: Repository<RetailerProfile>,
    @InjectRepository(DistributorProfile) private readonly distributors: Repository<DistributorProfile>,
    private readonly ratings: RatingsService,
  ) {}

  async getMe(userId: string): Promise<User> {
    const user = await this.users.findOne({
      where: { id: userId },
      relations: { retailerProfile: true, distributorProfile: true },
    });
    if (!user) throw new NotFoundException('User not found');
    return user;
  }

  async upsertProfile(userId: string, role: UserRole, dto: UpdateProfileDto): Promise<User> {
    const user = await this.users.findOne({ where: { id: userId } });
    if (!user) throw new NotFoundException();

    if (role === UserRole.RETAILER) {
      let profile = await this.retailers.findOne({ where: { userId } });
      if (!profile) {
        profile = this.retailers.create({ userId, user });
      }
      Object.assign(profile, {
        businessName: dto.businessName ?? profile.businessName,
        gstin: dto.gstin ?? profile.gstin,
        addressLine: dto.addressLine ?? profile.addressLine,
        city: dto.city ?? profile.city,
        state: dto.state ?? profile.state,
        pincode: dto.pincode ?? profile.pincode,
        latitude: dto.latitude ?? profile.latitude,
        longitude: dto.longitude ?? profile.longitude,
      });
      await this.retailers.save(profile);
    }

    if (role === UserRole.DISTRIBUTOR) {
      let profile = await this.distributors.findOne({ where: { userId } });
      if (!profile) {
        profile = this.distributors.create({
          userId,
          user,
          businessName: dto.businessName ?? 'Business',
          city: dto.city ?? '',
          state: dto.state ?? '',
          latitude: dto.latitude ?? 0,
          longitude: dto.longitude ?? 0,
        });
      }
      Object.assign(profile, {
        businessName: dto.businessName ?? profile.businessName,
        gstin: dto.gstin ?? profile.gstin,
        addressLine: dto.addressLine ?? profile.addressLine,
        city: dto.city ?? profile.city,
        state: dto.state ?? profile.state,
        pincode: dto.pincode ?? profile.pincode,
        latitude: dto.latitude ?? profile.latitude,
        longitude: dto.longitude ?? profile.longitude,
        serviceRadiusKm: dto.serviceRadiusKm ?? profile.serviceRadiusKm,
      });
      if (dto.serviceAreaGeojson !== undefined) {
        if (dto.serviceAreaGeojson === null) {
          profile.serviceAreaGeojson = null;
        } else if (!isGeoJsonPolygon(dto.serviceAreaGeojson)) {
          throw new BadRequestException('serviceAreaGeojson must be a valid GeoJSON Polygon');
        } else {
          profile.serviceAreaGeojson = dto.serviceAreaGeojson as Record<string, unknown>;
        }
      }
      await this.distributors.save(profile);
    }

    if (dto.displayName !== undefined) {
      user.displayName = dto.displayName?.trim() || null;
    }
    if (dto.profileImageUrl !== undefined) {
      user.profileImageUrl = dto.profileImageUrl?.trim() || null;
    }
    if (dto.profileBio !== undefined) {
      user.profileBio = dto.profileBio?.trim() || null;
    }
    await this.users.save(user);

    return this.getMe(userId);
  }

  /** Public profile for counterparties (e.g. before ordering). */
  async getPublicProfile(userId: string) {
    const user = await this.users.findOne({
      where: { id: userId },
      relations: { retailerProfile: true, distributorProfile: true },
    });
    if (!user || !user.isActive) throw new NotFoundException('User not found');

    const ratingSummary =
      user.role === UserRole.DISTRIBUTOR
        ? await this.ratings.getSummary(user.id)
        : user.role === UserRole.RETAILER
          ? await this.ratings.getRetailerSummary(user.id)
          : { averageRating: null as number | null, ratingCount: 0 };

    return {
      id: user.id,
      role: user.role,
      displayName: user.displayName,
      profileImageUrl: user.profileImageUrl,
      profileBio: user.profileBio,
      retailerProfile: user.retailerProfile ?? null,
      distributorProfile: user.distributorProfile ?? null,
      ratingSummary,
    };
  }
}
