# Replio API contracts (v1)

Base path: `{BASE}/api/v1` unless noted. **Health** is exposed at `{BASE}/health` (no prefix).

Auth header for protected routes: `Authorization: Bearer <JWT>`.

---

## Auth

### `POST /auth/verify-otp`

**Request**

```json
{
  "idToken": "<Firebase ID token after phone OTP>",
  "role": "RETAILER"
}
```

`role` optional on first login; values: `RETAILER` | `DISTRIBUTOR` | `ADMIN`.

**Response `200`**

```json
{
  "accessToken": "<JWT>",
  "tokenType": "Bearer",
  "expiresIn": "7d",
  "user": {
    "id": "uuid",
    "phone": "+91...",
    "role": "RETAILER",
    "displayName": null
  }
}
```

**Errors** `401` invalid token, `400` missing phone on token.

---

## Users

### `GET /users/me` · JWT

**Response `200`**: `User` with `retailerProfile` / `distributorProfile` when present.

### `PATCH /users/me` · JWT

**Request** (partial)

```json
{
  "displayName": "Shop name",
  "businessName": "...",
  "gstin": "...",
  "city": "Mumbai",
  "state": "MH",
  "latitude": 19.07,
  "longitude": 72.87,
  "serviceRadiusKm": 25,
  "serviceAreaGeojson": {
    "type": "Polygon",
    "coordinates": [
      [
        [72.8, 19.1],
        [72.9, 19.1],
        [72.9, 19.2],
        [72.8, 19.2],
        [72.8, 19.1]
      ]
    ]
  }
}
```

Distributors: when `serviceAreaGeojson` is a valid GeoJSON **Polygon**, discovery uses point-in-polygon for coverage; otherwise **`serviceRadiusKm`** from hub `latitude` / `longitude` is used. Send **`"serviceAreaGeojson": null`** to clear the polygon and fall back to radius.

---

## Ratings

### `POST /ratings` · JWT · retailer

After an order is **`FULFILLED`**, rate once per order.

**Request**

```json
{
  "orderId": "uuid",
  "rating": 5,
  "comment": "On time delivery"
}
```

### `GET /ratings/order/:orderId` · JWT

**Response `200`**

```json
{
  "canRate": true,
  "existing": null
}
```

If already rated, `existing` contains the saved row.

### `GET /ratings/distributor/:id/summary`

**Response `200`**

```json
{
  "averageRating": 4.6,
  "ratingCount": 12
}
```

Discovery responses for distributors include **`averageRating`** and **`ratingCount`** when available.

---

## Products

`Product` includes optional catalog fields: `description`, `unit`, `category`, `brand`, `imageUrl`, `barcode` (when sourced from a barcode), `dataSource` (e.g. `openfoodfacts`).

**External catalog (FMCG-style packaged goods):** Distributor import and admin bulk sync use **[Open Food Facts](https://world.openfoodfacts.org/)** — a widely used open product database (barcodes, labels, ingredients, nutrition, CC-licensed photos). It is appropriate for FMCG-style SKUs sold in many countries, including India. Follow [their API guidelines](https://openfoodfacts.github.io/openfoodfacts-server/api/) (User-Agent, reasonable request rates). Commercial UPC databases exist but typically require contracts and API keys; OFF remains the default integration for Replio.

### `GET /products?skip=0&take=50&category=&q=`

Optional **`q`** filters by name, SKU, brand, or barcode (use with pagination for large catalogues).

**Response `200`**

```json
[ { "id": "uuid", "sku": "...", "name": "...", ... } ]
```

### `POST /products/manual` · JWT · roles: `DISTRIBUTOR`, `ADMIN`

Create a product in the shared catalogue without importing from an external database.

**Request**

```json
{
  "sku": "MY-SKU-001",
  "name": "Product display name",
  "description": "optional",
  "unit": "piece",
  "category": "optional",
  "brand": "optional",
  "imageUrl": "https://...",
  "barcode": "optional"
}
```

**Response `200`**: `{ "product": { /* Product, dataSource: manual */ } }`

**Errors** `409` if SKU or barcode already exists.

### `GET /products/autocomplete?q=mag&limit=10`

**Response `200`**

```json
{ "items": [ { "id": "uuid", "sku": "...", "name": "..." } ] }
```

### `GET /products/search?q=maggi&lat=&lng=` · JWT

Logs search analytics. **Response `200`**

```json
{ "items": [ /* Product[] */ ] }
```

### `GET /products/catalog-suggest?q=atta&limit=20` · JWT

Merges **local** catalogue matches with **external** catalogue search hits for distributor “add product” flows. External rows are omitted when the same barcode already exists locally. External text search is **India-first** (country tag India, then global results to fill the limit).

**Response `200`**

```json
{
  "items": [
    {
      "kind": "local",
      "product": { "id": "uuid", "sku": "...", "name": "...", "imageUrl": null }
    },
    {
      "kind": "external",
      "code": "8901030862345",
      "name": "Product name",
      "brand": "Brand",
      "imageUrl": "https://..."
    }
  ]
}
```

### `POST /products/import-openfoodfacts` · JWT · roles: `DISTRIBUTOR`, `ADMIN`

Imports or updates a product from **Open Food Facts** by barcode/code (full details and image). SKU is stored as `OFF-{digits}`.

**Request**

```json
{ "code": "8901030862345" }
```

**Response `200`**

```json
{ "product": { /* Product */ } }
```

**Errors** `404` unknown code or invalid code, `409` barcode conflict with another SKU.

### `POST /products/admin/sync-openfoodfacts-india` · JWT · roles: `ADMIN`

Bulk-imports paginated **India-tagged** products from Open Food Facts into the local DB (rate-limited; suitable for background seeding, not a full world dump).

**Request** (optional)

```json
{ "maxPages": 5, "pageSize": 24 }
```

**Response `200`**

```json
{ "imported": 120, "skipped": 40 }
```

---

## Inventory

### `PATCH /inventory` · JWT · roles: `DISTRIBUTOR`, `ADMIN`

**Request**

```json
{
  "productId": "uuid",
  "status": "IN_STOCK",
  "quantityHint": 12
}
```

`status`: `IN_STOCK` | `LIMITED` | `OUT_OF_STOCK`.

**Response `200`**: `Inventory` row with nested `product`.

### `GET /inventory/distributor/:id?productIds=` · JWT

**Response `200`**: `Inventory[]`.

---

## Orders

### `POST /orders` · JWT · roles: `RETAILER`, `ADMIN`

**Request**

```json
{
  "distributorId": "uuid",
  "items": [ { "productId": "uuid", "quantity": 2 } ],
  "notes": "Morning delivery"
}
```

**Response `201`**: `Order` with `items[].product`, `retailer`, `distributor`.

### `GET /orders` · JWT

Returns orders for the current retailer or distributor.

### `PATCH /orders/:id/status` · JWT

**Request**

```json
{ "status": "ACCEPTED", "notes": "" }
```

Distributor: `ACCEPTED` | `REJECTED` | `FULFILLED`. Retailer: `CANCELLED` (only when order is `PENDING`).

---

## Discovery

### `GET /discovery/nearby?lat=&lng=&maxKm=&limit=` · JWT

**Response `200`**

```json
{
  "items": [
    {
      "distributorId": "uuid",
      "businessName": "...",
      "city": "...",
      "distanceKm": 3.42,
      "averageRating": 4.5,
      "ratingCount": 10
    }
  ]
}
```

### `GET /discovery/product-availability?productId=&lat=&lng=&maxKm=` · JWT

**Response `200`**

```json
{
  "items": [
    {
      "distributorId": "uuid",
      "businessName": "...",
      "city": "...",
      "distanceKm": 2.1,
      "productId": "uuid",
      "availability": "IN_STOCK",
      "score": 2.31,
      "averageRating": 4.5,
      "ratingCount": 10
    }
  ]
}
```

---

## Demand (intelligence)

### `GET /demand/trending?days=7&limit=20` · JWT

### `GET /demand/daily?days=14` · JWT · distributor/admin

### `GET /demand/suggestions/run-out` · JWT · retailer

### `GET /demand/searches/top?days=7` · JWT · admin/distributor

---

## WhatsApp (Evolution)

### `POST /webhooks/whatsapp/evolution`

**Headers**: `x-webhook-secret: <EVOLUTION_WEBHOOK_SECRET>` (if configured).

**Body** (shape varies by Evolution version; map fields in controller as needed)

```json
{
  "event": "messages.upsert",
  "data": {
    "key": { "remoteJid": "9198xxxxxxx@s.whatsapp.net" },
    "message": { "conversation": "Maggi available?" },
    "pushName": "Retailer"
  }
}
```

**Response `200`**: `{ "ok": true }`. Server may send reply via Evolution HTTP API.

---

## Health

### `GET /health`

**Response `200`**

```json
{ "status": "ok", "ts": "2026-04-10T12:00:00.000Z" }
```

---

## OpenAPI

Run the API with `SWAGGER_ENABLED=true` and open `{BASE}/api/v1/docs` for interactive schemas.
