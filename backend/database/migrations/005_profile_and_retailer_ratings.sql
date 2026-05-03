-- Profile fields on users + retailer ratings (distributor rates retailer per order)

ALTER TABLE users
  ADD COLUMN IF NOT EXISTS profile_image_url VARCHAR(1024) NULL,
  ADD COLUMN IF NOT EXISTS profile_bio TEXT NULL;

CREATE TABLE IF NOT EXISTS retailer_ratings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  retailer_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  distributor_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  rating SMALLINT NOT NULL CHECK (rating >= 1 AND rating <= 5),
  comment VARCHAR(1000) NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT uq_retailer_ratings_order UNIQUE (order_id)
);

CREATE INDEX IF NOT EXISTS idx_retailer_ratings_retailer ON retailer_ratings (retailer_id);
CREATE INDEX IF NOT EXISTS idx_retailer_ratings_distributor ON retailer_ratings (distributor_id);
