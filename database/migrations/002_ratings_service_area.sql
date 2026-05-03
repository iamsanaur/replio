-- Ratings + distributor service area (GeoJSON Polygon). Run after schema.sql on existing DBs.

ALTER TABLE distributor_profiles
  ADD COLUMN IF NOT EXISTS service_area_geojson JSONB;

COMMENT ON COLUMN distributor_profiles.service_area_geojson IS 'GeoJSON Polygon for service area; if null, service_radius_km from hub lat/lng is used';

CREATE TABLE IF NOT EXISTS distributor_ratings (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id            UUID NOT NULL UNIQUE REFERENCES orders(id) ON DELETE CASCADE,
    retailer_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    distributor_id      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    rating              SMALLINT NOT NULL CHECK (rating >= 1 AND rating <= 5),
    comment             VARCHAR(1000),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_ratings_distributor ON distributor_ratings (distributor_id);
CREATE INDEX idx_ratings_retailer ON distributor_ratings (retailer_id);
