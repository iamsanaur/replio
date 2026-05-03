import { ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { CreateManualProductDto } from './dto/create-manual-product.dto';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { Product } from '../../database/entities/product.entity';
import { SearchLog } from '../../database/entities/search-log.entity';
import { OpenFoodFactsService } from './open-food-facts.service';

const OFF_SOURCE = 'openfoodfacts';
const MANUAL_SOURCE = 'manual';

@Injectable()
export class ProductsService {
  constructor(
    @InjectRepository(Product) private readonly products: Repository<Product>,
    @InjectRepository(SearchLog) private readonly searchLogs: Repository<SearchLog>,
    private readonly openFoodFacts: OpenFoodFactsService,
  ) {}

  async list(params: { skip?: number; take?: number; category?: string; q?: string }): Promise<Product[]> {
    const qb = this.products.createQueryBuilder('p').where('p.is_active = true');
    if (params.category) {
      qb.andWhere('p.category = :cat', { cat: params.category });
    }
    const q = params.q?.trim();
    if (q) {
      qb.andWhere('(p.name ILIKE :t OR p.sku ILIKE :t OR p.brand ILIKE :t OR p.barcode ILIKE :t)', {
        t: `%${q}%`,
      });
    }
    qb.orderBy('p.name', 'ASC').skip(params.skip ?? 0).take(params.take ?? 50);
    return qb.getMany();
  }

  async createManual(dto: CreateManualProductDto): Promise<Product> {
    const sku = dto.sku
      .trim()
      .toUpperCase()
      .replace(/\s+/g, '-')
      .slice(0, 64);
    if (!sku) {
      throw new ConflictException('SKU is required');
    }
    if (await this.findBySku(sku)) {
      throw new ConflictException('This SKU is already used');
    }
    let barcode: string | null = null;
    if (dto.barcode?.trim()) {
      const clean = dto.barcode.replace(/\D/g, '');
      if (clean.length > 0) {
        const taken = await this.findByBarcode(clean);
        if (taken) {
          throw new ConflictException('This barcode is already used');
        }
        barcode = clean;
      }
    }
    const row = this.products.create({
      sku,
      name: dto.name.trim().slice(0, 255),
      description: dto.description?.trim() ? dto.description.trim().slice(0, 4000) : null,
      unit: (dto.unit?.trim() || 'unit').slice(0, 32),
      category: dto.category?.trim() ? dto.category.trim().slice(0, 100) : null,
      brand: dto.brand?.trim() ? dto.brand.trim().slice(0, 100) : null,
      imageUrl: dto.imageUrl?.trim() ? dto.imageUrl.trim().slice(0, 2000) : null,
      barcode,
      dataSource: MANUAL_SOURCE,
      isActive: true,
    });
    return this.products.save(row);
  }

  async searchAutocomplete(q: string, limit = 10): Promise<Pick<Product, 'id' | 'sku' | 'name'>[]> {
    const term = q.trim();
    if (term.length < 2) return [];

    return this.products
      .createQueryBuilder('p')
      .select(['p.id', 'p.sku', 'p.name'])
      .where('p.is_active = true')
      .andWhere('(p.name ILIKE :pre OR p.sku ILIKE :pre)', { pre: `%${term}%` })
      .orderBy('p.name', 'ASC')
      .take(limit)
      .getMany();
  }

  async searchFullQuery(q: string, skip = 0, take = 30): Promise<Product[]> {
    const term = q.trim();
    if (!term) return this.list({ skip, take });

    return this.products
      .createQueryBuilder('p')
      .where('p.is_active = true')
      .andWhere('(p.name ILIKE :t OR p.sku ILIKE :t OR p.brand ILIKE :t)', { t: `%${term}%` })
      .orderBy('p.name', 'ASC')
      .skip(skip)
      .take(take)
      .getMany();
  }

  async logSearch(
    userId: string | undefined,
    query: string,
    productId: string | null,
    lat?: number,
    lng?: number,
  ): Promise<void> {
    await this.searchLogs.save(
      this.searchLogs.create({
        userId: userId ?? null,
        query,
        productId,
        retailerLat: lat ?? null,
        retailerLng: lng ?? null,
      }),
    );
  }

  async findById(id: string): Promise<Product | null> {
    return this.products.findOne({ where: { id } });
  }

  async findBySku(sku: string): Promise<Product | null> {
    return this.products.findOne({ where: { sku: sku.toUpperCase() } });
  }

  async findByBarcode(barcode: string): Promise<Product | null> {
    const clean = barcode.replace(/\D/g, '');
    if (!clean) return null;
    return this.products.findOne({ where: { barcode: clean } });
  }

  /** Local DB hits + Open Food Facts suggestions (deduped by barcode already in DB). */
  async catalogSuggest(q: string, limit = 20): Promise<CatalogSuggestItem[]> {
    const term = q.trim();
    if (term.length < 2) return [];

    const half = Math.ceil(limit / 2);
    const local = await this.products
      .createQueryBuilder('p')
      .where('p.is_active = true')
      .andWhere('(p.name ILIKE :t OR p.sku ILIKE :t OR p.brand ILIKE :t OR p.barcode ILIKE :t)', {
        t: `%${term}%`,
      })
      .orderBy('p.name', 'ASC')
      .take(half)
      .getMany();

    let off = await this.openFoodFacts.searchSimple(term, Math.min(half + 10, 30), 1);
    // Text search.pl is flaky on some mirrors; barcode-only queries always use v0 product API.
    const digits = term.replace(/\D/g, '');
    if (off.length === 0 && digits.length >= 8 && digits.length <= 20) {
      const one = await this.openFoodFacts.fetchProduct(digits);
      if (one) {
        off = [
          {
            code: one.code,
            name: one.name,
            brand: one.brand,
            imageUrl: one.imageUrl,
          },
        ];
      }
    }
    const codes = off.map((h) => h.code).filter((c) => c.length > 0);
    const dupRows = codes.length
      ? await this.products.find({ select: ['barcode'], where: { barcode: In(codes) } })
      : [];
    const existingCodes = new Set(dupRows.map((r) => r.barcode).filter((b): b is string => !!b));
    for (const p of local) {
      if (p.barcode) existingCodes.add(p.barcode);
    }

    const external: CatalogSuggestItem[] = [];
    for (const hit of off) {
      if (!hit.code || existingCodes.has(hit.code)) continue;
      existingCodes.add(hit.code);
      external.push({
        kind: 'external',
        code: hit.code,
        name: hit.name,
        brand: hit.brand,
        imageUrl: hit.imageUrl,
      });
      if (external.length >= half) break;
    }

    const localItems: CatalogSuggestItem[] = local.map((p) => ({
      kind: 'local',
      product: p,
    }));

    return [...localItems, ...external].slice(0, limit);
  }

  /** Import or refresh a product from Open Food Facts by barcode. */
  async importFromOpenFoodFacts(rawCode: string): Promise<Product> {
    const clean = rawCode.replace(/\D/g, '');
    if (clean.length < 8) {
      throw new NotFoundException('Invalid product code');
    }

    const payload = await this.openFoodFacts.fetchProduct(clean);
    if (!payload) {
      throw new NotFoundException('Product not found in Open Food Facts');
    }

    const sku = `OFF-${clean}`;
    let row = await this.products.findOne({ where: { sku } });
    if (!row) row = await this.products.findOne({ where: { barcode: clean } });
    if (row && row.sku !== sku && row.barcode === clean) {
      throw new ConflictException('Barcode already linked to another SKU');
    }

    row =
      row ??
      this.products.create({
        sku,
        barcode: clean,
        dataSource: OFF_SOURCE,
      });

    row.sku = sku;
    row.barcode = clean;
    row.dataSource = OFF_SOURCE;
    row.name = payload.name.slice(0, 255);
    row.description = payload.description;
    row.unit = payload.unit.slice(0, 32) || 'unit';
    row.category = payload.category;
    row.brand = payload.brand;
    row.imageUrl = payload.imageUrl;
    row.isActive = true;

    return this.products.save(row);
  }

  /** Admin: paginate India-tagged products from OFF into local DB (rate-limited). */
  async bulkSyncOpenFoodFactsIndia(maxPages = 5, pageSize = 24): Promise<{ imported: number; skipped: number }> {
    let imported = 0;
    let skipped = 0;

    for (let page = 1; page <= maxPages; page++) {
      const params = new URLSearchParams({
        action: 'process',
        tagtype_0: 'countries',
        tag_contains_0: 'contains',
        tag_0: 'India',
        json: 'true',
        page_size: String(Math.min(pageSize, 100)),
        page: String(page),
      });

      const list = await this.openFoodFacts.searchPlProducts(params);
      if (list.length === 0) break;

      for (const raw of list) {
        const code = String(raw['code'] ?? '').replace(/\D/g, '');
        if (code.length < 8) {
          skipped++;
          continue;
        }
        const exists = await this.products.findOne({ where: { barcode: code } });
        if (exists) {
          skipped++;
          continue;
        }
        try {
          await this.importFromOpenFoodFacts(code);
          imported++;
        } catch {
          skipped++;
        }
        await new Promise((r) => setTimeout(r, 400));
      }
    }

    return { imported, skipped };
  }
}

export type CatalogSuggestItem =
  | { kind: 'local'; product: Product }
  | {
      kind: 'external';
      code: string;
      name: string;
      brand: string | null;
      imageUrl: string | null;
    };
