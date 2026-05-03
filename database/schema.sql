-- Replio B2B Supply Visibility — PostgreSQL schema
-- Production-oriented, normalized; extend with partitions for demand_logs at scale.

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pg_trgm"; -- for product search / autocomplete

-- ---------------------------------------------------------------------------
-- Users & profiles
-- ---------------------------------------------------------------------------
CREATE TYPE user_role AS ENUM ('RETAILER', 'DISTRIBUTOR', 'ADMIN');

CREATE TABLE users (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    firebase_uid    VARCHAR(128) NOT NULL UNIQUE,
    phone           VARCHAR(20),
    email           VARCHAR(255),
    role            user_role NOT NULL DEFAULT 'RETAILER',
    display_name    VARCHAR(255),
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_users_phone ON users (phone);
CREATE INDEX idx_users_role ON users (role);

CREATE TABLE retailer_profiles (
    user_id         UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    business_name   VARCHAR(255),
    gstin           VARCHAR(15),
    address_line    TEXT,
    city            VARCHAR(100),
    state           VARCHAR(100),
    pincode         VARCHAR(10),
    latitude        DOUBLE PRECISION,
    longitude       DOUBLE PRECISION,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE distributor_profiles (
    user_id         UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    business_name   VARCHAR(255) NOT NULL,
    gstin           VARCHAR(15),
    address_line    TEXT,
    city            VARCHAR(100) NOT NULL,
    state           VARCHAR(100) NOT NULL,
    pincode         VARCHAR(10),
    latitude        DOUBLE PRECISION NOT NULL,
    longitude       DOUBLE PRECISION NOT NULL,
    service_radius_km DECIMAL(8,2) NOT NULL DEFAULT 25,
    is_verified     BOOLEAN NOT NULL DEFAULT FALSE,
    service_area_geojson JSONB,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_distributor_geo ON distributor_profiles (latitude, longitude);

-- ---------------------------------------------------------------------------
-- Products (master catalog; can be seeded / admin-managed)
-- ---------------------------------------------------------------------------
CREATE TABLE products (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    sku             VARCHAR(64) NOT NULL UNIQUE,
    name            VARCHAR(255) NOT NULL,
    description     TEXT,
    unit            VARCHAR(32) NOT NULL DEFAULT 'unit', -- carton, piece, kg
    category        VARCHAR(100),
    brand           VARCHAR(100),
    image_url       TEXT,
    barcode         VARCHAR(32),
    data_source     VARCHAR(32),
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_products_name_trgm ON products USING gin (name gin_trgm_ops);
CREATE INDEX idx_products_sku ON products (sku);
CREATE INDEX idx_products_category ON products (category);
CREATE UNIQUE INDEX idx_products_barcode_unique ON products (barcode) WHERE barcode IS NOT NULL;

-- ---------------------------------------------------------------------------
-- Inventory per distributor per product
-- ---------------------------------------------------------------------------
CREATE TYPE stock_status AS ENUM ('IN_STOCK', 'LIMITED', 'OUT_OF_STOCK');

CREATE TABLE inventory (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    distributor_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    product_id          UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    status              stock_status NOT NULL DEFAULT 'IN_STOCK',
    quantity_hint       INTEGER, -- optional numeric hint for "limited"
    last_updated_by     UUID REFERENCES users(id),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (distributor_id, product_id)
);

CREATE INDEX idx_inventory_distributor ON inventory (distributor_id);
CREATE INDEX idx_inventory_product ON inventory (product_id);
CREATE INDEX idx_inventory_status ON inventory (status);

-- ---------------------------------------------------------------------------
-- Auto-pricing rules (quantity tiers, caps, retailer-specific)
-- ---------------------------------------------------------------------------
CREATE TABLE pricing_rules (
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

CREATE INDEX idx_pricing_dist_product ON pricing_rules (distributor_id, product_id);
CREATE INDEX idx_pricing_retailer ON pricing_rules (retailer_id) WHERE retailer_id IS NOT NULL;

CREATE UNIQUE INDEX uq_pricing_default ON pricing_rules (distributor_id, product_id) WHERE retailer_id IS NULL;
CREATE UNIQUE INDEX uq_pricing_retailer_row ON pricing_rules (distributor_id, product_id, retailer_id) WHERE retailer_id IS NOT NULL;

-- ---------------------------------------------------------------------------
-- Orders
-- ---------------------------------------------------------------------------
CREATE TYPE order_status AS ENUM (
    'PENDING',
    'ACCEPTED',
    'REJECTED',
    'FULFILLED',
    'CANCELLED'
);

CREATE TABLE orders (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_number        VARCHAR(32) NOT NULL UNIQUE,
    retailer_id         UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    distributor_id      UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    status              order_status NOT NULL DEFAULT 'PENDING',
    notes               TEXT,
    channel             VARCHAR(32) NOT NULL DEFAULT 'APP', -- APP, WHATSAPP
    reminder_pending_distributor_at TIMESTAMPTZ,
    reminder_pending_retailer_at TIMESTAMPTZ,
    reminder_fulfil_distributor_at TIMESTAMPTZ,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_orders_retailer ON orders (retailer_id, created_at DESC);
CREATE INDEX idx_orders_distributor ON orders (distributor_id, created_at DESC);
CREATE INDEX idx_orders_status ON orders (status);

CREATE TABLE order_items (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id        UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    product_id      UUID NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
    quantity        INTEGER NOT NULL CHECK (quantity > 0),
    order_unit      VARCHAR(32) NOT NULL DEFAULT 'pcs',
    unit_price_snapshot DECIMAL(14,2),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_order_items_order ON order_items (order_id);

-- ---------------------------------------------------------------------------
-- Distributor ratings (trust) — one rating per fulfilled order
-- ---------------------------------------------------------------------------
CREATE TABLE distributor_ratings (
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

-- ---------------------------------------------------------------------------
-- Demand intelligence: searches, views, daily aggregates
-- ---------------------------------------------------------------------------
CREATE TABLE search_logs (
    id              BIGSERIAL PRIMARY KEY,
    user_id         UUID REFERENCES users(id) ON DELETE SET NULL,
    query           VARCHAR(512) NOT NULL,
    product_id      UUID REFERENCES products(id) ON DELETE SET NULL,
    retailer_lat    DOUBLE PRECISION,
    retailer_lng    DOUBLE PRECISION,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_search_logs_created ON search_logs (created_at DESC);
CREATE INDEX idx_search_logs_product ON search_logs (product_id);

CREATE TABLE demand_logs (
    id              BIGSERIAL PRIMARY KEY,
    product_id      UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    distributor_id  UUID REFERENCES users(id) ON DELETE SET NULL,
    event_type      VARCHAR(32) NOT NULL, -- ORDER_PLACED, STOCK_VIEW, etc.
    quantity        INTEGER,
    metadata        JSONB,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_demand_logs_product_time ON demand_logs (product_id, created_at DESC);
CREATE INDEX idx_demand_logs_distributor ON demand_logs (distributor_id, created_at DESC);

-- Daily rollup for analytics (optional materialized path; table for explicit reporting)
CREATE TABLE daily_product_demand (
    id              BIGSERIAL PRIMARY KEY,
    product_id      UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    distributor_id  UUID REFERENCES users(id) ON DELETE CASCADE,
    demand_date     DATE NOT NULL,
    order_count     INTEGER NOT NULL DEFAULT 0,
    units_ordered   INTEGER NOT NULL DEFAULT 0,
    UNIQUE (product_id, distributor_id, demand_date)
);

CREATE INDEX idx_daily_demand_date ON daily_product_demand (demand_date DESC);

-- ---------------------------------------------------------------------------
-- Retailer purchase history hints for "run out soon" (simplified)
-- ---------------------------------------------------------------------------
CREATE TABLE retailer_product_consumption (
    retailer_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    product_id      UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    avg_days_between_orders DECIMAL(10,2),
    last_ordered_at TIMESTAMPTZ,
    avg_quantity    DECIMAL(12,2),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (retailer_id, product_id)
);

-- ---------------------------------------------------------------------------
-- Credit (Replio Score), payments, AI audit, marketplace RFQ
-- (Keep in sync with database/migrations/006_credit_ai_marketplace_foundation.sql)
-- ---------------------------------------------------------------------------
CREATE TYPE credit_risk_band AS ENUM ('GREEN', 'YELLOW', 'RED');

CREATE TABLE retailer_credit_profiles (
    retailer_id         UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    score               SMALLINT NOT NULL DEFAULT 600 CHECK (score >= 300 AND score <= 900),
    band                credit_risk_band NOT NULL DEFAULT 'YELLOW',
    credit_limit_inr    DECIMAL(14, 2) NOT NULL DEFAULT 0,
    utilization_inr     DECIMAL(14, 2) NOT NULL DEFAULT 0,
    monthly_order_value_inr DECIMAL(14, 2),
    feature_snapshot    JSONB,
    version             INTEGER NOT NULL DEFAULT 1,
    computed_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_credit_band ON retailer_credit_profiles (band);

CREATE TABLE credit_score_history (
    id              BIGSERIAL PRIMARY KEY,
    retailer_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    score           SMALLINT NOT NULL CHECK (score >= 300 AND score <= 900),
    band            credit_risk_band NOT NULL,
    reason          VARCHAR(255),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_credit_hist_retailer ON credit_score_history (retailer_id, created_at DESC);

CREATE TYPE payment_status AS ENUM ('PENDING', 'PAID', 'PARTIAL', 'OVERDUE', 'WRITTEN_OFF');

CREATE TABLE payments (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id        UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    retailer_id     UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    distributor_id  UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    amount_inr      DECIMAL(14, 2) NOT NULL CHECK (amount_inr >= 0),
    due_at          TIMESTAMPTZ NOT NULL,
    paid_at         TIMESTAMPTZ,
    status          payment_status NOT NULL DEFAULT 'PENDING',
    external_ref    VARCHAR(128),
    metadata        JSONB,
    payment_reminder_sent_at TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_payments_order ON payments (order_id);
CREATE INDEX idx_payments_retailer_due ON payments (retailer_id, due_at);
CREATE INDEX idx_payments_status ON payments (status);

CREATE TABLE agent_runs (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID REFERENCES users(id) ON DELETE SET NULL,
    agent           VARCHAR(64) NOT NULL,
    model           VARCHAR(64),
    input_redacted  TEXT,
    output_redacted TEXT,
    tool_calls      JSONB,
    tokens_in       INTEGER,
    tokens_out      INTEGER,
    latency_ms      INTEGER,
    error           TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_agent_runs_user ON agent_runs (user_id, created_at DESC);
CREATE INDEX idx_agent_runs_agent ON agent_runs (agent, created_at DESC);

CREATE TYPE requirement_status AS ENUM ('OPEN', 'AWARDED', 'CANCELLED', 'EXPIRED');

CREATE TABLE retailer_requirements (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    retailer_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title           VARCHAR(255) NOT NULL,
    description     TEXT,
    product_id      UUID REFERENCES products(id) ON DELETE SET NULL,
    quantity_needed INTEGER,
    order_unit      VARCHAR(32),
    city            VARCHAR(100),
    state           VARCHAR(100),
    needed_by       DATE,
    status          requirement_status NOT NULL DEFAULT 'OPEN',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_req_retailer ON retailer_requirements (retailer_id, created_at DESC);
CREATE INDEX idx_req_status ON retailer_requirements (status);

CREATE TABLE distributor_offers (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    requirement_id      UUID NOT NULL REFERENCES retailer_requirements(id) ON DELETE CASCADE,
    distributor_id      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    price_inr           DECIMAL(14, 2) NOT NULL,
    delivery_days       SMALLINT,
    notes               TEXT,
    status              VARCHAR(32) NOT NULL DEFAULT 'SUBMITTED',
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (requirement_id, distributor_id)
);

CREATE INDEX idx_offers_req ON distributor_offers (requirement_id);

CREATE TABLE fraud_alerts (
    id              BIGSERIAL PRIMARY KEY,
    user_id         UUID REFERENCES users(id) ON DELETE SET NULL,
    rule_id         VARCHAR(64) NOT NULL,
    severity        VARCHAR(16) NOT NULL DEFAULT 'MEDIUM',
    payload         JSONB,
    resolved_at     TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_fraud_user ON fraud_alerts (user_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- Triggers: updated_at
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER tr_users_updated BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE PROCEDURE set_updated_at();
CREATE TRIGGER tr_retailer_profiles_updated BEFORE UPDATE ON retailer_profiles
    FOR EACH ROW EXECUTE PROCEDURE set_updated_at();
CREATE TRIGGER tr_distributor_profiles_updated BEFORE UPDATE ON distributor_profiles
    FOR EACH ROW EXECUTE PROCEDURE set_updated_at();
CREATE TRIGGER tr_products_updated BEFORE UPDATE ON products
    FOR EACH ROW EXECUTE PROCEDURE set_updated_at();
CREATE TRIGGER tr_inventory_updated BEFORE UPDATE ON inventory
    FOR EACH ROW EXECUTE PROCEDURE set_updated_at();
CREATE TRIGGER tr_orders_updated BEFORE UPDATE ON orders
    FOR EACH ROW EXECUTE PROCEDURE set_updated_at();
CREATE TRIGGER tr_retailer_credit_updated BEFORE UPDATE ON retailer_credit_profiles
    FOR EACH ROW EXECUTE PROCEDURE set_updated_at();
CREATE TRIGGER tr_payments_updated BEFORE UPDATE ON payments
    FOR EACH ROW EXECUTE PROCEDURE set_updated_at();
CREATE TRIGGER tr_retailer_requirements_updated BEFORE UPDATE ON retailer_requirements
    FOR EACH ROW EXECUTE PROCEDURE set_updated_at();
