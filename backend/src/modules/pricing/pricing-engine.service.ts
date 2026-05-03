import {
  BadRequestException,
  ForbiddenException,
  Inject,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { randomUUID } from 'crypto';
import Redis from 'ioredis';
import { In, IsNull, Repository } from 'typeorm';
import { PricingRule, PricingTierJson } from '../../database/entities/pricing-rule.entity';
import { REDIS_CLIENT } from '../../infrastructure/redis/io-redis.module';
import { DiscoveryService } from '../discovery/discovery.service';
import { CreatePricingRuleDto, UpdatePricingRuleDto } from './dto/create-pricing-rule.dto';

const CACHE_PREFIX = 'pr:v1';
const DEAL_PREFIX = 'deal:v1';
const CACHE_TTL_SEC = 60;
const DEAL_LOCK_SEC = 45;
const AUCTION_MS = 140;

export type ComputedPrice = {
  unitPriceInr: number;
  lineTotalInr: number;
  discountPercentApplied: number;
  floorPriceInr: number;
  rawUnitPriceInr: number;
};

export type BestPriceOffer = {
  distributorId: string;
  businessName: string;
  distanceKm: number;
  availability: string;
  averageRating: number | null;
  ratingCount: number;
  profileImageUrl: string | null;
  rawUnitPriceInr: number;
  bargainedUnitPriceInr: number;
  lineTotalInr: number;
  bargainApplied: boolean;
  score: number;
};

function parseDec(s: string): number {
  const n = parseFloat(s);
  return Number.isFinite(n) ? n : 0;
}

/** Highest tier where quantity meets minQty (tiers sorted by minQty desc). */
export function tierDiscountPercent(tiers: PricingTierJson[], quantity: number): number {
  const rows = [...(tiers || [])].sort((a, b) => b.minQty - a.minQty);
  for (const row of rows) {
    if (quantity >= row.minQty) {
      return Math.min(100, Math.max(0, row.discountPercent));
    }
  }
  return 0;
}

@Injectable()
export class PricingEngineService {
  private readonly logger = new Logger(PricingEngineService.name);

  constructor(
    @InjectRepository(PricingRule) private readonly rules: Repository<PricingRule>,
    @Inject(REDIS_CLIENT) private readonly redis: Redis,
    private readonly discovery: DiscoveryService,
  ) {}

  computeFromRule(rule: PricingRule, quantity: number, retailerId?: string): ComputedPrice {
    const base = parseDec(rule.basePriceInr);
    const maxD = parseDec(rule.maxDiscountPercent);
    const tierD = tierDiscountPercent(rule.tiers ?? [], quantity);
    const extra =
      rule.retailerId && retailerId && rule.retailerId === retailerId
        ? parseDec(rule.retailerExtraDiscountPercent)
        : 0;
    const totalD = Math.min(maxD, tierD + extra);
    const rawUnit = Math.round(base * (1 - totalD / 100) * 100) / 100;
    const floor = Math.round(base * (1 - maxD / 100) * 100) / 100;
    const lineTotal = Math.round(rawUnit * quantity * 100) / 100;
    return {
      unitPriceInr: rawUnit,
      lineTotalInr: lineTotal,
      discountPercentApplied: totalD,
      floorPriceInr: floor,
      rawUnitPriceInr: rawUnit,
    };
  }

  private bargainAdjust(rawUnit: number, floorUnit: number, bestCompetitorRaw: number | null): {
    unit: number;
    applied: boolean;
  } {
    if (bestCompetitorRaw == null || bestCompetitorRaw <= 0) {
      return { unit: rawUnit, applied: false };
    }
    if (rawUnit <= bestCompetitorRaw) {
      return { unit: rawUnit, applied: false };
    }
    const target = Math.min(rawUnit, bestCompetitorRaw * 1.012);
    const next = Math.max(floorUnit, Math.round(target * 100) / 100);
    return { unit: next, applied: next < rawUnit - 0.0001 };
  }

  async findRule(
    distributorId: string,
    productId: string,
    retailerId?: string,
  ): Promise<PricingRule | null> {
    if (retailerId) {
      const specific = await this.rules.findOne({
        where: {
          distributorId,
          productId,
          retailerId,
          isActive: true,
        },
      });
      if (specific) return specific;
    }
    return this.rules.findOne({
      where: {
        distributorId,
        productId,
        retailerId: IsNull(),
        isActive: true,
      },
    });
  }

  async listForDistributor(distributorId: string): Promise<PricingRule[]> {
    return this.rules.find({
      where: { distributorId, retailerId: IsNull() },
      relations: { product: true },
      order: { updatedAt: 'DESC' },
    });
  }

  async upsertRule(actorId: string, dto: CreatePricingRuleDto): Promise<PricingRule> {
    const distributorId = actorId;

    let row = await this.rules.findOne({
      where: dto.retailerId
        ? { distributorId, productId: dto.productId, retailerId: dto.retailerId }
        : { distributorId, productId: dto.productId, retailerId: IsNull() },
    });
    const tiers = (dto.tiers ?? [{ minQty: 1, discountPercent: 0 }]).map((t) => ({
      minQty: t.minQty,
      discountPercent: t.discountPercent,
    }));

    if (!row) {
      row = this.rules.create({
        distributorId,
        productId: dto.productId,
        retailerId: dto.retailerId ?? null,
        basePriceInr: String(dto.basePriceInr),
        maxDiscountPercent: String(dto.maxDiscountPercent ?? 25),
        tiers,
        retailerExtraDiscountPercent: String(dto.retailerExtraDiscountPercent ?? 0),
        isActive: dto.isActive ?? true,
      });
    } else {
      row.basePriceInr = String(dto.basePriceInr);
      if (dto.maxDiscountPercent != null) row.maxDiscountPercent = String(dto.maxDiscountPercent);
      row.tiers = tiers;
      if (dto.retailerExtraDiscountPercent != null) {
        row.retailerExtraDiscountPercent = String(dto.retailerExtraDiscountPercent);
      }
      if (dto.isActive != null) row.isActive = dto.isActive;
    }

    return this.rules.save(row);
  }

  async updateRule(actorId: string, ruleId: string, dto: UpdatePricingRuleDto): Promise<PricingRule> {
    const row = await this.rules.findOne({ where: { id: ruleId } });
    if (!row) throw new NotFoundException('Rule not found');
    if (row.distributorId !== actorId) {
      throw new ForbiddenException();
    }
    if (dto.basePriceInr != null) row.basePriceInr = String(dto.basePriceInr);
    if (dto.maxDiscountPercent != null) row.maxDiscountPercent = String(dto.maxDiscountPercent);
    if (dto.tiers != null) {
      row.tiers = dto.tiers.map((t) => ({ minQty: t.minQty, discountPercent: t.discountPercent }));
    }
    if (dto.retailerExtraDiscountPercent != null) {
      row.retailerExtraDiscountPercent = String(dto.retailerExtraDiscountPercent);
    }
    if (dto.isActive != null) row.isActive = dto.isActive;
    return this.rules.save(row);
  }

  async getPreview(params: {
    distributorId: string;
    productId: string;
    quantity: number;
    retailerId?: string;
  }): Promise<{ priced: boolean; computed?: ComputedPrice; ruleId?: string }> {
    const cacheKey = `${CACHE_PREFIX}:p:${params.productId}:d:${params.distributorId}:q:${params.quantity}:r:${params.retailerId ?? 'all'}`;
    try {
      const hit = await this.redis.get(cacheKey);
      if (hit) {
        return JSON.parse(hit) as { priced: boolean; computed?: ComputedPrice; ruleId?: string };
      }
    } catch (e) {
      this.logger.debug(`Redis get: ${e}`);
    }

    const rule = await this.findRule(params.distributorId, params.productId, params.retailerId);
    if (!rule) {
      const miss = { priced: false };
      try {
        await this.redis.set(cacheKey, JSON.stringify(miss), 'EX', CACHE_TTL_SEC);
      } catch (_) {}
      return miss;
    }
    const computed = this.computeFromRule(rule, params.quantity, params.retailerId);
    const body = { priced: true, computed, ruleId: rule.id };
    try {
      await this.redis.set(cacheKey, JSON.stringify(body), 'EX', CACHE_TTL_SEC);
    } catch (_) {}
    return body;
  }

  async getBestPrice(params: {
    productId: string;
    quantity: number;
    lat: number;
    lng: number;
    retailerId?: string;
    maxKm?: number;
    limit?: number;
  }): Promise<{
    sessionId: string;
    lockExpiresInSec: number;
    auctionMs: number;
    offers: BestPriceOffer[];
  }> {
    const cacheKey = `${CACHE_PREFIX}:best:${params.productId}:q:${params.quantity}:${params.lat.toFixed(3)}:${params.lng.toFixed(3)}:${params.retailerId ?? 'all'}`;
    try {
      const hit = await this.redis.get(cacheKey);
      if (hit) {
        return JSON.parse(hit) as {
          sessionId: string;
          lockExpiresInSec: number;
          auctionMs: number;
          offers: BestPriceOffer[];
        };
      }
    } catch (_) {}

    const nearby = await this.discovery.nearbyForProduct({
      productId: params.productId,
      lat: params.lat,
      lng: params.lng,
      maxKm: params.maxKm ?? 80,
      limit: params.limit ?? 25,
    });

    const ids = [...new Set(nearby.map((n) => n.distributorId))];
    if (!ids.length) {
      return { sessionId: randomUUID(), lockExpiresInSec: 0, auctionMs: AUCTION_MS, offers: [] };
    }

    const ruleRows = await this.rules.find({
      where: {
        distributorId: In(ids),
        productId: params.productId,
        isActive: true,
      },
    });

    const byDist = new Map<string, { def?: PricingRule; spec?: PricingRule }>();
    for (const r of ruleRows) {
      if (r.retailerId && r.retailerId !== params.retailerId) continue;
      let e = byDist.get(r.distributorId);
      if (!e) {
        e = {};
        byDist.set(r.distributorId, e);
      }
      if (r.retailerId == null) e.def = r;
      else if (params.retailerId && r.retailerId === params.retailerId) e.spec = r;
    }

    const pickRule = (did: string): PricingRule | null => {
      const e = byDist.get(did);
      if (!e) return null;
      return e.spec ?? e.def ?? null;
    };

    type Row = {
      row: (typeof nearby)[0];
      rule: PricingRule;
      raw: ComputedPrice;
    };
    const built: Row[] = [];
    for (const row of nearby) {
      const rule = pickRule(row.distributorId);
      if (!rule) continue;
      const raw = this.computeFromRule(rule, params.quantity, params.retailerId);
      built.push({ row, rule, raw });
    }

    const rawUnits = built.map((b) => b.raw.rawUnitPriceInr);
    const offersPre: BestPriceOffer[] = built.map((b, i) => {
      const others = rawUnits.filter((_, j) => j !== i);
      const bestComp = others.length ? Math.min(...others) : null;
      const barg = this.bargainAdjust(b.raw.rawUnitPriceInr, b.raw.floorPriceInr, bestComp);
      const unit = barg.unit;
      const line = Math.round(unit * params.quantity * 100) / 100;
      return {
        distributorId: b.row.distributorId,
        businessName: b.row.businessName,
        distanceKm: b.row.distanceKm,
        availability: b.row.availability,
        averageRating: b.row.averageRating,
        ratingCount: b.row.ratingCount,
        profileImageUrl: b.row.profileImageUrl,
        rawUnitPriceInr: b.raw.rawUnitPriceInr,
        bargainedUnitPriceInr: unit,
        lineTotalInr: line,
        bargainApplied: barg.applied,
        score: b.row.score,
      };
    });

    await new Promise((r) => setTimeout(r, AUCTION_MS));
    offersPre.sort((a, b) => a.bargainedUnitPriceInr - b.bargainedUnitPriceInr || a.distanceKm - b.distanceKm);

    const sessionId = randomUUID();
    const payload = {
      sessionId,
      lockExpiresInSec: DEAL_LOCK_SEC,
      auctionMs: AUCTION_MS,
      offers: offersPre,
    };

    try {
      await this.redis.set(
        `${DEAL_PREFIX}:${sessionId}`,
        JSON.stringify({
          productId: params.productId,
          quantity: params.quantity,
          retailerId: params.retailerId ?? null,
          createdAt: Date.now(),
          offers: offersPre,
          topOffer: offersPre[0] ?? null,
        }),
        'EX',
        DEAL_LOCK_SEC,
      );
      await this.redis.set(cacheKey, JSON.stringify(payload), 'EX', CACHE_TTL_SEC);
    } catch (e) {
      this.logger.debug(`Redis deal cache: ${e}`);
    }

    return payload;
  }

  /**
   * Validates a micro-auction lock and returns the bargained unit price for the chosen distributor.
   * Consumes the session (one order) by deleting the Redis key.
   */
  async consumeDealSession(params: {
    sessionId: string;
    retailerId: string;
    distributorId: string;
    productId: string;
    quantity: number;
  }): Promise<{ bargainedUnitPriceInr: number }> {
    const key = `${DEAL_PREFIX}:${params.sessionId}`;
    const raw = await this.redis.get(key);
    if (!raw) {
      throw new BadRequestException('Deal session expired or already used');
    }
    let data: {
      productId: string;
      quantity: number;
      retailerId: string | null;
      offers?: BestPriceOffer[];
      topOffer?: BestPriceOffer | null;
    };
    try {
      data = JSON.parse(raw) as typeof data;
    } catch {
      throw new BadRequestException('Invalid deal session');
    }
    if (data.retailerId && data.retailerId !== params.retailerId) {
      throw new ForbiddenException('This price lock belongs to another account');
    }
    if (data.productId !== params.productId) {
      throw new BadRequestException('Product does not match locked deal');
    }
    if (data.quantity !== params.quantity) {
      throw new BadRequestException('Quantity does not match locked deal');
    }
    const offers =
      data.offers && data.offers.length > 0
        ? data.offers
        : data.topOffer
          ? [data.topOffer]
          : [];
    const match = offers.find((o) => o.distributorId === params.distributorId);
    if (!match) {
      throw new BadRequestException('Distributor was not part of this price lock');
    }
    await this.redis.del(key);
    return { bargainedUnitPriceInr: match.bargainedUnitPriceInr };
  }
}
