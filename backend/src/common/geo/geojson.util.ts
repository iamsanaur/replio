/**
 * GeoJSON helpers. Coordinates follow RFC 7946: Polygon rings are [lng, lat][].
 */

export type GeoJsonPolygon = {
  type: 'Polygon';
  coordinates: [number, number][][];
};

function isFinitePair(p: unknown): p is [number, number] {
  if (!Array.isArray(p) || p.length < 2) return false;
  const a = p[0];
  const b = p[1];
  return (
    typeof a === 'number' &&
    typeof b === 'number' &&
    Number.isFinite(a) &&
    Number.isFinite(b)
  );
}

export function isGeoJsonPolygon(value: unknown): value is GeoJsonPolygon {
  if (!value || typeof value !== 'object') return false;
  const v = value as Record<string, unknown>;
  if (v.type !== 'Polygon') return false;
  const coords = v.coordinates;
  if (!Array.isArray(coords) || coords.length === 0) return false;
  const ring = coords[0];
  if (!Array.isArray(ring) || ring.length < 4) return false;
  for (const pt of ring) {
    if (!isFinitePair(pt)) return false;
  }
  return true;
}

/** Ray-casting; vertices are [lng, lat]. */
export function pointInPolygonRing(lat: number, lng: number, ring: [number, number][]): boolean {
  const x = lng;
  const y = lat;
  let inside = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const xi = ring[i][0];
    const yi = ring[i][1];
    const xj = ring[j][0];
    const yj = ring[j][1];
    const intersect =
      yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi + Number.EPSILON) + xi;
    if (intersect) inside = !inside;
  }
  return inside;
}

export function pointInServicePolygon(lat: number, lng: number, polygon: GeoJsonPolygon): boolean {
  const outer = polygon.coordinates[0] as [number, number][];
  return pointInPolygonRing(lat, lng, outer);
}
