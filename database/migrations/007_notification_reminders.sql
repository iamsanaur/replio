-- Reminder deduplication for push notifications (FCM)
ALTER TABLE orders ADD COLUMN IF NOT EXISTS reminder_pending_distributor_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS reminder_pending_retailer_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS reminder_fulfil_distributor_at TIMESTAMPTZ;

ALTER TABLE payments ADD COLUMN IF NOT EXISTS payment_reminder_sent_at TIMESTAMPTZ;
