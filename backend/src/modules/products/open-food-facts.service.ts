import { Injectable, Logger } from '@nestjs/common';

/**
 * Open Food Facts — community-built open database of packaged food & consumer goods
 * (barcodes, ingredients, nutrition, photos). Suitable for FMCG-style cataloguing.
 * @see https://world.openfoodfacts.org https://wiki.openfoodfacts.org/API
 *
 * Note: `world.openfoodfacts.org/cgi/search.pl` often serves a maintenance HTML page instead
 * of JSON. We try regional mirrors first (e.g. fr.) which typically still return JSON.
 * Product API `api/v0/product/{code}.json` on world is usually stable.
 *
 * **India-first:** text search requests products with `countries` containing **India** first,
 * then fills remaining slots from a global search (deduped by barcode) so Replio stays
 * relevant for Indian distributors without hiding international SKUs entirely.
 */
@Injectable()
export class OpenFoodFactsService {
  private readonly logger = new Logger(OpenFoodFactsService.name);
  /** v0 product read API — keep world; same barcode works globally. */
  private readonly productBase = 'https://world.openfoodfacts.org';
  /**
   * search.pl mirrors — order matters. `fr` often works when `world` returns HTML maintenance.
   */
  private readonly searchHosts = [
    'https://fr.openfoodfacts.org',
    'https://de.openfoodfacts.org',
    'https://world.openfoodfacts.org',
  ];
  private readonly ua = 'Replio/1.0 (https://github.com/replio/supply-visibility; contact=dev@local)';

  async searchSimple(q: string, pageSize: number, page = 1): Promise<OffSearchHit[]> {
    const term = q.trim();
    if (term.length < 2) return [];

    const cap = Math.min(pageSize, 50);

    const paramsIndia = new URLSearchParams({
      search_terms: term,
      search_simple: '1',
      action: 'process',
      json: 'true',
      page_size: String(cap),
      page: String(page),
      tagtype_0: 'countries',
      tag_contains_0: 'contains',
      tag_0: 'India',
    });

    const rawIndia = (await this.fetchSearchProductsArray(paramsIndia)) ?? [];
    let hits = rawIndia.map((p) => this.mapSearchRow(p)).filter((x) => x.code.length > 0);

    if (hits.length >= cap) {
      return hits.slice(0, cap);
    }

    const paramsGlobal = new URLSearchParams({
      search_terms: term,
      search_simple: '1',
      action: 'process',
      json: 'true',
      page_size: String(cap),
      page: String(page),
    });

    const rawGlobal = (await this.fetchSearchProductsArray(paramsGlobal)) ?? [];
    const hitsGlobal = rawGlobal.map((p) => this.mapSearchRow(p)).filter((x) => x.code.length > 0);

    const seen = new Set(hits.map((h) => h.code));
    for (const h of hitsGlobal) {
      if (seen.has(h.code)) continue;
      seen.add(h.code);
      hits.push(h);
      if (hits.length >= cap) break;
    }

    return hits.slice(0, cap);
  }

  /** India-tagged bulk import — same search.pl mirrors as text search. */
  async searchPlProducts(params: URLSearchParams): Promise<Record<string, unknown>[]> {
    return (await this.fetchSearchProductsArray(params)) ?? [];
  }

  /** Full product document for import (richer than search row). */
  async fetchProduct(code: string): Promise<OffProductPayload | null> {
    const clean = code.replace(/\D/g, '');
    if (clean.length < 8) return null;

    const res = await fetch(`${this.productBase}/api/v0/product/${clean}.json`, {
      headers: { 'User-Agent': this.ua, Accept: 'application/json' },
    });
    if (!res.ok) return null;
    const data = (await res.json()) as { status?: number; product?: Record<string, unknown> };
    if (data.status !== 1 || !data.product) return null;
    return this.normalizeProduct(data.product, clean);
  }

  /**
   * Try regional mirrors until we get JSON with a `products` array (not HTML maintenance page).
   */
  private async fetchSearchProductsArray(params: URLSearchParams): Promise<Record<string, unknown>[] | null> {
    for (const host of this.searchHosts) {
      const url = `${host}/cgi/search.pl?${params.toString()}`;
      try {
        const res = await fetch(url, {
          headers: {
            'User-Agent': this.ua,
            Accept: 'application/json, text/plain, */*',
          },
        });
        const text = await res.text();
        const trimmed = text.trimStart();
        if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) {
          this.logger.warn(`OFF search: non-JSON from ${host} (status ${res.status}, len ${text.length})`);
          continue;
        }
        const data = JSON.parse(text) as { products?: Record<string, unknown>[] };
        if (Array.isArray(data.products)) {
          if (host !== this.searchHosts[0]) {
            this.logger.log(`OFF search: using mirror ${host}`);
          }
          return data.products;
        }
      } catch (e) {
        this.logger.warn(`OFF search failed ${host}: ${e instanceof Error ? e.message : e}`);
      }
    }
    this.logger.warn('OFF search: all mirrors failed or returned no products array');
    return null;
  }

  private mapSearchRow(p: Record<string, unknown>): OffSearchHit {
    const rawCode = p['code'] ?? p['_id'];
    const code =
      rawCode !== undefined && rawCode !== null
        ? String(rawCode).replace(/\D/g, '')
        : '';
    const name =
      (p['product_name'] as string) ||
      (p['product_name_en'] as string) ||
      (p['generic_name'] as string) ||
      '';
    const brand = String(p['brands'] ?? '')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean)[0];
    const imageUrl =
      (p['image_front_small_url'] as string) ||
      (p['image_front_url'] as string) ||
      (p['image_url'] as string) ||
      null;
    return {
      code,
      name: name || 'Product',
      brand: brand ?? null,
      imageUrl,
    };
  }

  private normalizeProduct(p: Record<string, unknown>, code: string): OffProductPayload {
    const name =
      (p['product_name'] as string) ||
      (p['product_name_en'] as string) ||
      (p['generic_name'] as string) ||
      'Unknown product';
    const brands = String(p['brands'] ?? '');
    const brand =
      brands
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean)[0] ?? null;
    const categories = String(p['categories'] ?? '');
    const category =
      categories
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean)[0] ?? null;
    const quantity = String(p['quantity'] ?? '').trim();
    const ingredients = String(p['ingredients_text'] ?? '').trim();
    const nutriments = p['nutriments'] as Record<string, unknown> | undefined;
    const nutritionBits: string[] = [];
    if (nutriments) {
      const energy = nutriments['energy-kcal_100g'] ?? nutriments['energy-kcal'];
      if (energy != null) nutritionBits.push(`Energy (per 100g): ${energy} kcal`);
      const fat = nutriments['fat_100g'];
      const sugars = nutriments['sugars_100g'];
      const salt = nutriments['salt_100g'];
      if (fat != null) nutritionBits.push(`Fat: ${fat}g`);
      if (sugars != null) nutritionBits.push(`Sugars: ${sugars}g`);
      if (salt != null) nutritionBits.push(`Salt: ${salt}g`);
    }
    const descParts = [ingredients ? `Ingredients: ${ingredients}` : '', nutritionBits.join(' · ')].filter(
      Boolean,
    );
    const imageUrl =
      (p['image_front_url'] as string) ||
      (p['image_url'] as string) ||
      (p['image_small_url'] as string) ||
      null;

    return {
      code,
      name: name.trim() || 'Unknown product',
      brand,
      category,
      unit: quantity || 'unit',
      description: descParts.join('\n\n') || null,
      imageUrl,
    };
  }
}

export interface OffSearchHit {
  code: string;
  name: string;
  brand: string | null;
  imageUrl: string | null;
}

export interface OffProductPayload {
  code: string;
  name: string;
  brand: string | null;
  category: string | null;
  unit: string;
  description: string | null;
  imageUrl: string | null;
}
