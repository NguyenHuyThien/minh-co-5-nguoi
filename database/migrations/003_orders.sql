BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;
ALTER TABLE orders
 ADD COLUMN IF NOT EXISTS assigned_at timestamptz,
 ADD COLUMN IF NOT EXISTS delivered_at timestamptz,
 ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
 ADD COLUMN IF NOT EXISTS cancellation_reason text,
 ADD COLUMN IF NOT EXISTS stock_reserved boolean NOT NULL DEFAULT false,
 ADD COLUMN IF NOT EXISTS payment_method text NOT NULL DEFAULT 'cash' CHECK(payment_method='cash'),
 DROP CONSTRAINT IF EXISTS orders_status_check,
 DROP CONSTRAINT IF EXISTS orders_payment_status_check;
ALTER TABLE orders ADD CONSTRAINT orders_status_check CHECK(status IN
 ('pending','confirmed','preparing','ready','shopping','delivering','delivered','completed','cancelled')),
 ADD CONSTRAINT orders_payment_status_check CHECK(payment_status IN ('pending','unpaid','paid','failed','refunded')),
 ALTER COLUMN payment_status SET DEFAULT 'unpaid';
UPDATE orders SET payment_status='unpaid' WHERE payment_status='pending';
CREATE INDEX IF NOT EXISTS idx_orders_market_created ON orders(market_id,created_at DESC);
ALTER TABLE order_status_history DROP CONSTRAINT IF EXISTS ck_order_history_status;
ALTER TABLE order_status_history ADD CONSTRAINT ck_order_history_status
    CHECK ((old_status IS NULL OR old_status IN
       ('pending','confirmed','preparing','ready','shopping','delivering','delivered','completed','cancelled'))
       AND new_status IN
       ('pending','confirmed','preparing','ready','shopping','delivering','delivered','completed','cancelled'));
COMMIT;
