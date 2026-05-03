-- How the retailer counts each line (pcs, pack, carton, …). Safe on existing DBs.
ALTER TABLE order_items
  ADD COLUMN IF NOT EXISTS order_unit VARCHAR(32) NOT NULL DEFAULT 'pcs';
