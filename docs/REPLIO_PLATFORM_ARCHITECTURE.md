# Replio — Production Architecture & Delivery Pack

This document maps the **vision** (AI supply OS + B2B credit intelligence) to the **current repo**, defines **target modules**, **data model extensions**, **API contracts**, **AI orchestration**, **Redis usage**, **Docker**, and **deployment** on AWS/DigitalOcean.

---

## 1. Backend architecture (NestJS modules)

### 1.1 Current modules (implemented)

| Module | Responsibility |
|--------|----------------|
| `AuthModule` | Firebase-verified JWT; role claims |
| `UsersModule` | Profiles (retailer / distributor) |
| `ProductsModule` | Catalog, OpenFoodFacts import |
| `InventoryModule` | Stock + Redis cache |
| `OrdersModule` | Create/list orders, demand hooks |
| `DiscoveryModule` | Geo + service area + product availability |
| `RatingsModule` | Post-fulfilment ratings |
| `DemandModule` | Trending, daily demand, run-out suggestions |
| `NotificationsModule` | FCM scaffolding |
| `WhatsappModule` | NLP + order via WhatsApp |
| `UploadsModule` | Media |
| `HealthModule` | Liveness |
| `RedisModule` | `ioredis` + inventory cache |

### 1.2 Target modules (phased)

| Module | Purpose | Depends on |
|--------|---------|------------|
| **`CreditModule`** ✅ v0 | `GET /credit/me` (retailer), `GET /credit/retailers/:id` (distributor w/ shared orders); score from orders + search activity; persists `retailer_credit_profiles` | Payments optional next |
| **`PaymentsModule`** | Invoices / BNPL-style due dates / settlement | Orders, users |
| **`AiOrchestratorModule`** | Intent routing, tool registry, audit | All domain APIs |
| **`AgentsModule`** | Order, auto-reorder, inventory, recommendation, demand, credit, monitoring | Orchestrator + Redis pub/sub |
| **`MarketplaceModule`** | Retailer RFQs + distributor bids | Orders, notifications |
| **`AnalyticsModule`** | Materialized views, exports | Demand + orders |

**Principle:** Keep **domain logic in services**; agents call **tool functions** that are thin wrappers over existing services (no duplicate business rules).

---

## 2. Flutter app structure (Retailer + Distributor)

Current app: `flutter/supply_visibility/` (single codebase, **role-based** shells).

```
lib/
  core/
    api/              # Dio + ReplioApi
    config/
    models/
    router/           # go_router
    theme/
    widgets/
  features/
    auth/
    retailer/         # search, product detail, orders, suggestions
    distributor/      # stock, orders, analytics, service area
    profile/
```

**Recommended split (same repo, clarity):**

| Layer | Retailer | Distributor |
|-------|----------|-------------|
| **Home / dashboard** | `retailer_dashboard` — alerts, trending, credit summary | `distributor_dashboard` — pending orders, stock warnings |
| **Credit** | `retailer_credit` — score, limit, tips | `distributor_credit` — retailer risk badge on order/profile |
| **AI** | Chat / voice entry → order drafts | Same + inventory explanations |
| **Marketplace** | Post requirement, compare bids | Submit offer |

Use **`feature folders`** + **shared `core/`**; optional `packages/replio_ui` later for design system.

---

## 3. AI orchestrator and agents

### 3.1 Orchestrator responsibilities

1. Parse **user intent** (text / voice transcript).
2. Classify: `ORDER`, `REORDER_SUGGEST`, `STOCK_CHECK`, `CREDIT_QUERY`, `DEMAND_INSIGHT`, …
3. Load **session context** (user id, role, location, recent orders).
4. **Plan** steps (ReAct / tool loop): call REST tools with JWT service account or user token.
5. **Audit** every run: `agent_runs` table (see §5).

### 3.2 Tool surface (HTTP to own API)

| Tool | Method | Notes |
|------|--------|-------|
| `search_products` | `GET /products` | q, category |
| `get_inventory` | `GET /inventory/distributor/:id` | |
| `create_order` | `POST /orders` | distributorId, items[] |
| `list_orders` | `GET /orders` | |
| `get_credit` | `GET /credit/me` | retailer |
| `get_trending` | `GET /demand/trending` | |

### 3.3 Agent mapping

| Agent | Inputs | Tools | Output |
|-------|--------|-------|--------|
| **Order** | NL “20 packs Maggi” | search → discovery → create_order | Order confirmation |
| **Auto-reorder** | Cron + retailer id | consumption + inventory + create_order (draft) | Draft or auto-submit |
| **Inventory** | SKU / product id | get_inventory, discovery | Alternatives list |
| **Recommendation** | user id | orders history + trending + co-occurrence | Bundles |
| **Demand intelligence** | distributor id | daily demand + search_logs aggregate | Dashboard DTO |
| **Credit risk** | retailer id | payments + orders + ratings | Score + limit |
| **Monitoring** | schedules | orders status + inventory | Alerts via FCM |

**Stack:** OpenAI/Anthropic function-calling or **LangGraph** for stateful flows; **Redis** for session + idempotency keys on `create_order`.

---

## 4. Credit scoring engine (Replio Score)

### 4.1 Score range & bands

- **Raw score:** 300–900 (integer).
- **Bands:** Green (low risk) ≥ 720 · Yellow 600–719 · Red &lt; 600 (tune per portfolio).

### 4.2 Component weights (config-driven)

| Component | Weight | Signals |
|-----------|--------|---------|
| Payment timeliness | 30% | % on-time vs `due_at`; avg days late |
| Order consistency | 25% | Coefficient of variation of monthly order count |
| Order growth | 20% | YoY or trailing 6m trend |
| Distributor trust | 15% | Avg rating received (retailer-rated behaviour proxy) or separate trust index |
| App engagement | 10% | Sessions, search, order completion |

**Implementation:** `CreditScoringService` loads features from SQL views, outputs `score`, `band`, `limit_inr`, `fraud_flags[]`. Recompute on schedule (nightly) + on payment events.

### 4.3 Credit limit rule

Let `M` = trailing 90d **fulfilled** order value (INR). Band multipliers:

| Band | Multiplier on `M` |
|------|-------------------|
| Green | 2.0× |
| Yellow | 1.0× |
| Red | 0.5× |

Cap with absolute min/max for compliance.

### 4.4 Fraud heuristics (flags, not auto-debit)

- Order value &gt; 3× trailing 30d median.
- Spike in cancelled orders after acceptance.
- Repeated late payments &gt; threshold.

Persist in `fraud_alerts` + notify Monitoring agent.

---

## 5. Database schema (SQL)

**Existing:** `database/schema.sql` — users, profiles, products, inventory, orders, ratings, demand, consumption.

**Extension (greenfield):** included in `database/schema.sql` after `retailer_product_consumption`.

**Upgrade path:** `database/migrations/006_credit_ai_marketplace_foundation.sql` adds the same objects idempotently for **existing** databases that predate this section (run manually; **do not** mount alongside full `schema.sql` on first init or ENUMs may conflict).

**Tables added:**

- `retailer_credit_profiles` — current score, band, limit, feature snapshot JSON.
- `credit_score_history` — time series for “+20 this month” UX.
- `payments` — links to orders; `due_at`, `paid_at`, `status` for timeliness.
- `agent_runs` — audit trail for AI (model, tokens, tool_calls JSONB).
- `retailer_requirements` + `distributor_offers` — RFQ / bidding MVP.
- `fraud_alerts` — rule id, severity, payload JSONB.

**Vector DB (Pinecone/Weaviate):** product + document embeddings for semantic search; sync from `products` + marketing copy. Not in Postgres; document external index IDs in `products.embedding_ref` when added.

---

## 6. API contracts (request/response)

Global: `Authorization: Bearer <JWT>`, prefix `/api/v1` (see `API_PREFIX`).

### 6.1 Orders (existing)

`POST /orders`

```json
{
  "distributorId": "uuid",
  "notes": "string?",
  "items": [
    { "productId": "uuid", "quantity": 10, "orderUnit": "pack" }
  ]
}
```

`200` → `Order` with `items[]`, `orderNumber`, `status`.

### 6.2 Credit (target)

`GET /credit/me` (retailer)

```json
{
  "score": 742,
  "band": "GREEN",
  "creditLimitInr": 250000,
  "utilizationInr": 42000,
  "components": {
    "paymentTimeliness": 0.82,
    "orderConsistency": 0.71,
    "orderGrowth": 0.65,
    "distributorTrust": 0.88,
    "engagement": 0.55
  },
  "suggestions": ["Pay invoice #1234 by Friday to avoid downgrade"]
}
```

`GET /credit/retailers/:id` (distributor, fulfilled relationship or admin)

```json
{
  "score": 680,
  "band": "YELLOW",
  "riskBadge": "YELLOW",
  "suggestedLimitInr": 120000
}
```

### 6.3 AI orchestration (target)

`POST /ai/chat`

```json
{
  "message": "Order 10 cartons of Lahori Zeera from nearest stock",
  "sessionId": "uuid?"
}
```

```json
{
  "reply": "I found 2 distributors… Confirm?",
  "draftOrder": { "distributorId": "…", "items": [] },
  "agentRunId": "uuid"
}
```

---

## 7. Redis real-time setup

**Current:** `InventoryCacheService` — stock status by `(distributorId, productId)`.

**Patterns to add:**

| Pattern | Use |
|---------|-----|
| Key `inv:{distributorId}:{productId}` | TTL cache; invalidate on PATCH inventory |
| Pub/sub `replio:order:{id}` | Distributor app subscribes (via WebSocket gateway or FCM data message) |
| Stream `agent:runs` | Optional async agent logging |
| Rate limit | Already `ThrottlerModule`; Redis-backed for multi-instance |

**Horizontal scaling:** Sticky sessions not required for REST; use Redis for shared throttle + cache.

---

## 8. Docker configuration

**Current:** `docker-compose.yml` — `postgres`, `redis`, `api` (Nest build), `gateway` (nginx → api).

**Production additions:**

- Separate **`worker`** service for cron (auto-reorder, score recompute).
- **`VECTOR_SYNC`** optional sidecar or Lambda.
- Secrets via **AWS Secrets Manager** / DO App Platform env, not committed `.env`.

---

## 9. Deployment guide (AWS / DigitalOcean)

### 9.1 Minimal DO App Platform

1. **Postgres** managed + **Redis** managed.
2. **Build** Nest from `backend/Dockerfile`; env: `DATABASE_URL`, `REDIS_URL`, `JWT_SECRET`, Firebase credentials.
3. **Nginx** or DO load balancer → API; Flutter builds connect to `https://api.example.com/api/v1`.

### 9.2 AWS (outline)

- **ECS Fargate** or **EKS** for API + workers.
- **RDS Postgres**, **ElastiCache Redis**.
- **ALB** + ACM TLS.
- **S3** for uploads; **CloudFront** optional.
- **Secrets Manager** for keys.

### 9.3 CI/CD

- GitHub Actions: `lint` → `test` → `docker build` → push to registry → deploy.
- DB migrations: run **migration job** before rolling new API version.

---

## 10. Roadmap alignment

| Phase | Deliverable |
|-------|-------------|
| **Now** | Supply visibility, geo discovery, orders, demand analytics, ratings, WhatsApp MVP |
| **Next** | Payments ingestion + timeliness from `payments` table; distributor credit badge on order rows |
| **Next** | AiOrchestrator + Order agent + audit table |
| **Then** | Auto-reorder worker + Monitoring alerts |
| **Then** | Marketplace RFQ + bids + monetization |

---

## 11. Security checklist

- JWT + role guards (existing).
- **Rate limiting** (global + stricter on `/ai/*`, `/orders`).
- **PII**: phone/email encrypted at rest if required by policy.
- **Agent tools**: server-side only; never expose service keys to Flutter.
- **Webhooks**: verify signatures (WhatsApp, payment provider).

---

## 12. Monetization hooks

- `subscription_plans` table + Stripe/Razorpay subscription for distributors.
- `product_promotions` — boosted placement in search ranking.
- **Credit**: origination fee on financed orders (partner bank).
- **Analytics export** — premium tier for brands.

---

*This file is the single source of truth for cross-team alignment; update when modules ship.*
