import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Not, Repository } from 'typeorm';
import { isGeoJsonPolygon, pointInServicePolygon } from '../../common/geo/geojson.util';
import { StockStatus } from '../../common/enums/stock-status.enum';
import { DistributorProfile } from '../../database/entities/distributor-profile.entity';
import { Inventory } from '../../database/entities/inventory.entity';
import { Product } from '../../database/entities/product.entity';
import { User } from '../../database/entities/user.entity';
import { RatingsService } from '../ratings/ratings.service';

function haversineKm(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const R = 6371;
  const toRad = (d: number) => (d * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c;
}

function statusWeight(s: StockStatus): number {
  switch (s) {
    case StockStatus.IN_STOCK:
      return 3;
    case StockStatus.LIMITED:
      return 2;
    default:
      return 1;
  }
}

/** True if retailer location is inside polygon or within radius of hub. */
function isLocationServiceable(
  lat: number,
  lng: number,
  profile: DistributorProfile,
): boolean {
  const raw = profile.serviceAreaGeojson;
  if (raw && isGeoJsonPolygon(raw)) {
    try {
      return pointInServicePolygon(lat, lng, raw);
    } catch {
      // Corrupt or odd GeoJSON in DB — fall back to radius so discovery does not 500.
    }
  }
  const dist = haversineKm(lat, lng, profile.latitude, profile.longitude);
  const radius = parseFloat(String(profile.serviceRadiusKm ?? 25));
  return dist <= radius;
}

export type NearbyDistributorRow = {
  distributorId: string;
  businessName: string;
  city: string;
  distanceKm: number;
  productId: string;
  availability: StockStatus;
  score: number;
  averageRating: number | null;
  ratingCount: number;
  profileImageUrl: string | null;
};

@Injectable()
export class DiscoveryService {
  constructor(
    @InjectRepository(DistributorProfile) private readonly profiles: Repository<DistributorProfile>,
    @InjectRepository(Inventory) private readonly inventory: Repository<Inventory>,
    @InjectRepository(Product) private readonly products: Repository<Product>,
    @InjectRepository(User) private readonly users: Repository<User>,
    private readonly ratings: RatingsService,
  ) {}

  async nearbyForProduct(params: {
    productId: string;
    lat: number;
    lng: number;
    maxKm?: number;
    limit?: number;
  }): Promise<NearbyDistributorRow[]> {
    const product = await this.products.findOne({ where: { id: params.productId } });
    if (!product) return [];

    const maxKm = params.maxKm ?? 100;

    const invRows = await this.inventory.find({
      where: { productId: params.productId, status: Not(StockStatus.OUT_OF_STOCK) },
      relations: { distributor: true },
    });

    const result: NearbyDistributorRow[] = [];
    const distributorIds: string[] = [];

    for (const inv of invRows) {
      const profile = await this.profiles.findOne({ where: { userId: inv.distributorId } });
      if (!profile) continue;

      const dist = haversineKm(params.lat, params.lng, profile.latitude, profile.longitude);
      const raw = profile.serviceAreaGeojson;
      const hasPolygon = raw != null && isGeoJsonPolygon(raw);
      // Hub distance can exceed maxKm while the retailer is still inside a polygon
      // drawn away from the hub — only apply maxKm for radius-based service areas.
      if (hasPolygon) {
        if (!isLocationServiceable(params.lat, params.lng, profile)) continue;
      } else {
        if (dist > maxKm) continue;
        if (!isLocationServiceable(params.lat, params.lng, profile)) continue;
      }

      distributorIds.push(inv.distributorId);

      result.push({
        distributorId: inv.distributorId,
        businessName: profile.businessName,
        city: profile.city,
        distanceKm: Math.round(dist * 100) / 100,
        productId: params.productId,
        availability: inv.status,
        score: 0, // filled after ratings
        averageRating: null,
        ratingCount: 0,
        profileImageUrl: null,
      });
    }

    const ratingMap = await this.ratings.getAggregatesByDistributorIds(distributorIds);

    const uniqueIds = [...new Set(distributorIds)];
    const userRows =
      uniqueIds.length > 0
        ? await this.users.find({
            where: { id: In(uniqueIds) },
            select: ['id', 'profileImageUrl'],
          })
        : [];
    const avatarMap = new Map(userRows.map((u) => [u.id, u.profileImageUrl]));

    for (const row of result) {
      row.profileImageUrl = avatarMap.get(row.distributorId) ?? null;
      const agg = ratingMap.get(row.distributorId);
      const avg = agg?.avg ?? null;
      const cnt = agg?.count ?? 0;
      row.averageRating = avg != null ? Math.round(avg * 100) / 100 : null;
      row.ratingCount = cnt;

      const dist = row.distanceKm;
      const wAvail = statusWeight(row.availability);
      const wDist = 1 / (1 + dist);
      const trust = cnt > 0 && avg != null ? avg / 5 : 0.5;
      row.score = 0.42 * wAvail + 0.33 * wDist + 0.25 * trust;
    }

    result.sort((a, b) => b.score - a.score);
    return result.slice(0, params.limit ?? 20);
  }

  async listNearbyDistributors(lat: number, lng: number, maxKm = 50, limit = 30) {
    const all = await this.profiles.find();
    const candidates: { distributorId: string; businessName: string; city: string; distanceKm: number }[] =
      [];

    for (const p of all) {
      const dist = haversineKm(lat, lng, p.latitude, p.longitude);
      const raw = p.serviceAreaGeojson;
      const hasPolygon = raw != null && isGeoJsonPolygon(raw);
      if (hasPolygon) {
        if (!isLocationServiceable(lat, lng, p)) continue;
      } else {
        if (dist > maxKm) continue;
        if (!isLocationServiceable(lat, lng, p)) continue;
      }
      candidates.push({
        distributorId: p.userId,
        businessName: p.businessName,
        city: p.city,
        distanceKm: Math.round(dist * 100) / 100,
      });
    }

    candidates.sort((a, b) => a.distanceKm - b.distanceKm);
    const slice = candidates.slice(0, limit);
    const ids = slice.map((x) => x.distributorId);
    const ratingMap = await this.ratings.getAggregatesByDistributorIds(ids);

    const userRows =
      ids.length > 0
        ? await this.users.find({
            where: { id: In(ids) },
            select: ['id', 'profileImageUrl'],
          })
        : [];
    const avatarMap = new Map(userRows.map((u) => [u.id, u.profileImageUrl]));

    return {
      items: slice.map((x) => {
        const agg = ratingMap.get(x.distributorId);
        return {
          ...x,
          profileImageUrl: avatarMap.get(x.distributorId) ?? null,
          averageRating:
            agg != null ? Math.round(agg.avg * 100) / 100 : null,
          ratingCount: agg?.count ?? 0,
        };
      }),
    };
  }
}
