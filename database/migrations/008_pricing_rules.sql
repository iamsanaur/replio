-- Auto-pricing: quantity tiers, caps, optional retailer-specific rows
-- Requires uuid_generate_v4() (same as main schema).
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

CREATE TABLE IF NOT EXISTS pricing_rules (
    id                      UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    distributor_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    product_id            UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    retailer_id           UUID REFERENCES users(id) ON DELETE CASCADE,
    base_price_inr        DECIMAL(14, 2) NOT NULL CHECK (base_price_inr >= 0),
    max_discount_percent  DECIMAL(5, 2) NOT NULL DEFAULT 0 CHECK (max_discount_percent >= 0 AND max_discount_percent <= 100),
    tiers                 JSONB NOT NULL DEFAULT '[]'::jsonb,
    retailer_extra_discount_percent DECIMAL(5, 2) NOT NULL DEFAULT 0
        CHECK (retailer_extra_discount_percent >= 0 AND retailer_extra_discount_percent <= 50),
    is_active             BOOLEAN NOT NULL DEFAULT TRUE,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_pricing_dist_product ON pricing_rules (distributor_id, product_id);
CREATE INDEX IF NOT EXISTS idx_pricing_retailer ON pricing_rules (retailer_id) WHERE retailer_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_pricing_default
    ON pricing_rules (distributor_id, product_id)
    WHERE retailer_id IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_pricing_retailer_row
    ON pricing_rules (distributor_id, product_id, retailer_id)
    WHERE retailer_id IS NOT NULL;
