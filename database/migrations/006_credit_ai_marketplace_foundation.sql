-- Replio: credit intelligence, AI audit, payments, marketplace RFQ — idempotent additions.
-- Run after core schema. Safe: IF NOT EXISTS / CREATE TYPE IF NOT EXISTS where supported.

-- ---------------------------------------------------------------------------
-- Credit: Replio Score (300–900) + limit
-- ---------------------------------------------------------------------------
DO $$ BEGIN
  CREATE TYPE credit_risk_band AS ENUM ('GREEN', 'YELLOW', 'RED');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS retailer_credit_profiles (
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

CREATE INDEX IF NOT EXISTS idx_credit_band ON retailer_credit_profiles (band);

CREATE TABLE IF NOT EXISTS credit_score_history (
    id              BIGSERIAL PRIMARY KEY,
    retailer_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    score           SMALLINT NOT NULL CHECK (score >= 300 AND score <= 900),
    band            credit_risk_band NOT NULL,
    reason          VARCHAR(255),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_credit_hist_retailer ON credit_score_history (retailer_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- Payments (timeliness for credit + settlement)
-- ---------------------------------------------------------------------------
DO $$ BEGIN
  CREATE TYPE payment_status AS ENUM ('PENDING', 'PAID', 'PARTIAL', 'OVERDUE', 'WRITTEN_OFF');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS payments (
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
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_payments_order ON payments (order_id);
CREATE INDEX IF NOT EXISTS idx_payments_retailer_due ON payments (retailer_id, due_at);
CREATE INDEX IF NOT EXISTS idx_payments_status ON payments (status);

-- ---------------------------------------------------------------------------
-- AI agent audit
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS agent_runs (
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

CREATE INDEX IF NOT EXISTS idx_agent_runs_user ON agent_runs (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_agent_runs_agent ON agent_runs (agent, created_at DESC);

-- ---------------------------------------------------------------------------
-- Marketplace: RFQ + bids (MVP)
-- ---------------------------------------------------------------------------
DO $$ BEGIN
  CREATE TYPE requirement_status AS ENUM ('OPEN', 'AWARDED', 'CANCELLED', 'EXPIRED');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS retailer_requirements (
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

CREATE INDEX IF NOT EXISTS idx_req_retailer ON retailer_requirements (retailer_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_req_status ON retailer_requirements (status);

CREATE TABLE IF NOT EXISTS distributor_offers (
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

CREATE INDEX IF NOT EXISTS idx_offers_req ON distributor_offers (requirement_id);

-- ---------------------------------------------------------------------------
-- Fraud / monitoring flags
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS fraud_alerts (
    id              BIGSERIAL PRIMARY KEY,
    user_id         UUID REFERENCES users(id) ON DELETE SET NULL,
    rule_id         VARCHAR(64) NOT NULL,
    severity        VARCHAR(16) NOT NULL DEFAULT 'MEDIUM',
    payload         JSONB,
    resolved_at     TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_fraud_user ON fraud_alerts (user_id, created_at DESC);
