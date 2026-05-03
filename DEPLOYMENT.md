# Replio deployment guide

## Architecture (logical)

- **Clients**: Flutter apps (retailer / distributor) + WhatsApp (Evolution API webhook → Nest API).
- **Edge**: Nginx API gateway (`gateway/nginx.conf`) — TLS termination when paired with certbot or load balancer certificates.
- **App**: NestJS container (`backend/Dockerfile`).
- **Data**: PostgreSQL (OLTP schema in `database/schema.sql`), Redis (cache + pub/sub for inventory events).
- **Auth**: Firebase Authentication (email/password or phone) → `POST /auth/verify-otp` exchanges ID token for JWT.

## Prerequisites

- Docker & Docker Compose, or Kubernetes / ECS / Droplet with Docker.
- Firebase project with Phone auth enabled; service account JSON for **Firebase Admin** (server verifies ID tokens).
- Evolution API instance for WhatsApp (optional until go-live).
- Secrets manager for `JWT_SECRET`, DB password, Firebase JSON, Evolution keys.

## Local Docker Compose

```bash
cp backend/.env.example backend/.env
# Set JWT_SECRET, optionally GOOGLE_APPLICATION_CREDENTIALS or FIREBASE_SERVICE_ACCOUNT_JSON

docker compose up --build
```

### Sign-in fails (401 / “Invalid Firebase ID token”)

1. **Backend must verify tokens** with **Firebase Admin** using a **service account JSON from the same Firebase project** as `flutter/supply_visibility/lib/firebase_options.dart` (download: Firebase Console → Project settings → Service accounts → Generate new private key).
2. Local API: set `GOOGLE_APPLICATION_CREDENTIALS=./secrets/firebase-adminsdk.json` (path relative to where you run `nest start`) **or** paste JSON into `FIREBASE_SERVICE_ACCOUNT_JSON` (single line in `.env` is awkward; prefer file path).
3. **Docker Compose `api` service** does not mount credentials by default — add a volume for your JSON and set `GOOGLE_APPLICATION_CREDENTIALS` inside the container, or the app cannot exchange Firebase ID tokens for JWTs.
4. **Android emulator** uses `http://10.0.2.2:3000/api/v1` (see `AppConfig`); the host machine must listen on `0.0.0.0:3000` and the API must be running.
5. Enable **Email/Password** in Firebase Console → Authentication → Sign-in method.

If Admin is missing, the API now responds with **503** and an explicit message instead of a misleading 401.

- API: `http://localhost:3000/api/v1`
- Health (no prefix): `http://localhost:3000/health`
- Gateway (optional): `http://localhost:8080/api/v1` and `http://localhost:8080/health`
- Postgres: `localhost:5432` (user/password/db: `replio` / `replio` / `replio`)
- Redis: `localhost:6379`

Apply seed data (optional):

```bash
docker compose exec postgres psql -U replio -d replio -f /path/on/host/database/seed.sql
# Or copy seed into container and run psql -f
```

## DigitalOcean (single Droplet)

1. Create Droplet (Ubuntu LTS), install Docker Engine + Compose plugin.
2. Clone repo, add `.env` with production `JWT_SECRET`, `DATABASE_URL`, `REDIS_URL`.
3. Use managed Postgres/Redis **or** keep Compose services; for managed DB, remove `postgres`/`redis` services and point `DATABASE_URL` / `REDIS_URL` to provider.
4. Put TLS in front: **Caddy** or **Nginx + Let’s Encrypt**, proxy to `gateway` on port 80/443.
5. Set `CORS_ORIGIN=https://your-app` for Flutter web (if used).

## AWS (outline)

- **ECS Fargate** or **EKS**: run API container; use **RDS PostgreSQL** and **ElastiCache Redis**.
- **Application Load Balancer** → target group on container port 3000 (or gateway 80).
- Store secrets in **Secrets Manager**; inject as env vars.
- Enable RDS backups, Multi-AZ for production.

## Firebase & FCM

- Mobile: add `google-services.json` / `GoogleService-Info.plist` per Flutter flavor.
- Server: set `GOOGLE_APPLICATION_CREDENTIALS` to service account path **or** `FIREBASE_SERVICE_ACCOUNT_JSON` for container-friendly injection.
- FCM: set `FCM_ENABLED=true` when ready to send topic/device pushes from `NotificationsService`.

## Evolution API (WhatsApp)

- Configure webhook URL: `https://<api-host>/api/v1/webhooks/whatsapp/evolution`.
- Set shared secret `EVOLUTION_WEBHOOK_SECRET` and send the same in `x-webhook-secret` header (controller).
- Set `EVOLUTION_API_URL`, `EVOLUTION_API_KEY`, `EVOLUTION_INSTANCE` for outbound replies.
- Verify payload mapping against your Evolution version; adjust `WhatsappController` body extraction if needed.

## Operations

- **Migrations**: production should use `synchronize: false` (already tied to `NODE_ENV=production` in code) and explicit migrations — add TypeORM migrations or use `schema.sql` + migration tool in CI.
- **Scaling**: run multiple API replicas; sticky sessions not required (JWT is stateless). Redis must be shared for cache/pub-sub coherence.
- **Observability**: add OpenTelemetry or CloudWatch logs; extend `/health` with DB/Redis checks for orchestrators.
