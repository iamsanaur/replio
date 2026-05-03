-- Sample products for dev/demo (run after schema)
INSERT INTO products (id, sku, name, description, unit, category, brand, is_active)
VALUES
  ('a0000001-0000-4000-8000-000000000001', 'MAGGI-2MIN-70G', 'Maggi 2-Minute Noodles 70g', 'Instant noodles', 'carton', 'Instant Food', 'Maggi', true),
  ('a0000001-0000-4000-8000-000000000002', 'PARLE-G-800G', 'Parle-G Biscuit 800g', 'Glucose biscuits', 'carton', 'Biscuits', 'Parle', true),
  ('a0000001-0000-4000-8000-000000000003', 'AMUL-MILK-1L', 'Amul Taaza Toned Milk 1L', 'UHT milk', 'litre', 'Dairy', 'Amul', true)
ON CONFLICT (sku) DO NOTHING;
