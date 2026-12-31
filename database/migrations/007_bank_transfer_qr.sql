-- Migration 007: Hỗ trợ thanh toán chuyển khoản QR ngân hàng phương án 2 (BQL đối soát & xác nhận thủ công)
-- Lưu ý:
--   - Không chỉnh sửa các migration cũ (001..006).
--   - Giữ nguyên toàn bộ dữ liệu đơn hàng cũ (mặc định payment_method = 'cash', bảo toàn payment_status 'pending'/'unpaid'/'paid'/'failed'/'refunded').
--   - An toàn và idempotent, chạy được trên cả DB mới từ schema.sql lẫn DB đã chạy 003_orders.sql và 004.

BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;

-- 1. Bổ sung các cột phương thức thanh toán, mã đối soát duy nhất và audit xác nhận thủ công của BQL.
ALTER TABLE orders
    ADD COLUMN IF NOT EXISTS payment_method VARCHAR(30) NOT NULL DEFAULT 'cash',
    ADD COLUMN IF NOT EXISTS payment_reference VARCHAR(64),
    ADD COLUMN IF NOT EXISTS payment_confirmed_by UUID,
    ADD COLUMN IF NOT EXISTS payment_confirmed_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS payment_confirmation_note TEXT;

-- 2. Khóa ngoại cho người xác nhận thanh toán (idempotent).
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conrelid = 'public.orders'::regclass
          AND conname = 'fk_orders_payment_confirmed_by'
    ) THEN
        ALTER TABLE orders
            ADD CONSTRAINT fk_orders_payment_confirmed_by
            FOREIGN KEY (payment_confirmed_by) REFERENCES users(id);
    END IF;
END $$;

-- 3. Gỡ ràng buộc CHECK cũ khóa cứng payment_method='cash' (từ 003_orders.sql nếu có) rồi áp ràng buộc mới.
DO $$
DECLARE
    constraint_row RECORD;
BEGIN
    FOR constraint_row IN
        SELECT conname
        FROM pg_constraint
        WHERE conrelid = 'public.orders'::regclass
          AND contype = 'c'
          AND pg_get_constraintdef(oid) ILIKE '%payment_method%'
    LOOP
        EXECUTE format('ALTER TABLE public.orders DROP CONSTRAINT IF EXISTS %I', constraint_row.conname);
    END LOOP;
END $$;

ALTER TABLE orders
    ADD CONSTRAINT orders_payment_method_check
    CHECK (payment_method IN ('cash', 'bank_transfer'));

-- 4. Giữ tương thích payment_status cả 'pending' (schema.sql) và 'unpaid' (003_orders.sql).
ALTER TABLE orders
    DROP CONSTRAINT IF EXISTS orders_payment_status_check;

ALTER TABLE orders
    ADD CONSTRAINT orders_payment_status_check
    CHECK (payment_status IN ('pending', 'unpaid', 'paid', 'failed', 'refunded'));

-- 5. Ràng buộc định dạng mã đối soát, bắt buộc có mã đối soát cho đơn bank_transfer và tính nhất quán audit xác nhận.
ALTER TABLE orders
    DROP CONSTRAINT IF EXISTS ck_orders_payment_reference_format,
    DROP CONSTRAINT IF EXISTS ck_orders_bank_transfer_requires_reference,
    DROP CONSTRAINT IF EXISTS ck_orders_payment_confirmation_audit;

ALTER TABLE orders
    ADD CONSTRAINT ck_orders_payment_reference_format
        CHECK (payment_reference IS NULL OR payment_reference ~ '^[A-Z0-9]{6,32}$'),
    ADD CONSTRAINT ck_orders_bank_transfer_requires_reference
        CHECK (payment_method <> 'bank_transfer' OR payment_reference IS NOT NULL),
    ADD CONSTRAINT ck_orders_payment_confirmation_audit
        CHECK (payment_confirmed_at IS NULL OR payment_confirmed_by IS NOT NULL);

-- 6. Chỉ mục duy nhất cho mã đối soát chuyển khoản và chỉ mục hỗ trợ BQL lọc đơn theo chợ/phương thức/thanh toán.
CREATE UNIQUE INDEX IF NOT EXISTS uq_orders_payment_reference
    ON orders (payment_reference)
    WHERE payment_reference IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_orders_market_payment_method_status
    ON orders (market_id, payment_method, payment_status);

COMMIT;
