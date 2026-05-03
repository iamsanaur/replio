-- Open Food Facts and external catalog: barcode dedup + provenance
ALTER TABLE products
  ADD COLUMN IF NOT EXISTS barcode VARCHAR(32),
  ADD COLUMN IF NOT EXISTS data_source VARCHAR(32);

CREATE UNIQUE INDEX IF NOT EXISTS idx_products_barcode_unique
  ON products (barcode)
  WHERE barcode IS NOT NULL;
