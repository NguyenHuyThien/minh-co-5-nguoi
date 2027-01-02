-- Migration 008: Bổ sung thanh toán chuyển khoản QR ngân hàng (BQL đối soát & xác nhận thủ công),
-- lưu vết số tiền gốc / số tiền thực nhận, cờ rà soát thủ công cho đơn đang đi chợ / đang giao
-- và bảng order_refunds quản lý yêu cầu & kết quả hoàn tiền thủ công.
--
-- Phụ thuộc:
--   - database/schema.sql và các migration 001..006
--   - database/migrations/007_stall_lock_unlock_and_order_items.sql (nhánh backend)
--
-- Lưu ý an toàn:
--   - KHÔNG chỉnh sửa các migration cũ (001..007).
--   - KHÔNG sửa bảng order_items (giữ nguyên item_status 'active' / 'removed_stall_locked',
--     removal_reason, removed_at, removed_by, stock_deducted, stock_restored_at, restored_quantity).
--   - KHÔNG tạo thêm cột excluded_at, excluded_by, excluded_reason hay trạng thái excluded_stall_locked.
--   - KHÔNG sửa bảng stock_movements hoặc bảng notifications.
--   - Với dữ liệu demo cũ chưa từng trừ tồn kho khi tạo đơn, DBA cần kiểm tra và chủ động đặt
--     order_items.stock_deducted = FALSE cho các dòng đó trước khi áp dụng nghiệp vụ hoàn tồn/hoàn tiền.
--   - Idempotent: an toàn chạy lại nhiều lần.
--   - KHÔNG tự chạy trên Supabase production từ mã nguồn backend; DBA rà soát và áp dụng.

BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;

-- 1. Bổ sung cột phương thức thanh toán, mã đối soát, audit xác nhận thủ công của BQL,
--    số tiền gốc / thực nhận và cờ rà soát thủ công cho đơn đang đi chợ / đang giao.
ALTER TABLE orders
    ADD COLUMN IF NOT EXISTS payment_method VARCHAR(30) NOT NULL DEFAULT 'cash',
    ADD COLUMN IF NOT EXISTS payment_reference VARCHAR(64),
    ADD COLUMN IF NOT EXISTS payment_confirmed_by UUID,
    ADD COLUMN IF NOT EXISTS payment_confirmed_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS payment_confirmation_note TEXT,
    ADD COLUMN IF NOT EXISTS original_subtotal NUMERIC(12,2),
    ADD COLUMN IF NOT EXISTS original_total_amount NUMERIC(12,2),
    ADD COLUMN IF NOT EXISTS paid_amount NUMERIC(12,2),
    ADD COLUMN IF NOT EXISTS manual_review_required BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS manual_review_reason TEXT,
    ADD COLUMN IF NOT EXISTS manual_review_at TIMESTAMPTZ;

-- 2. Khóa ngoại người xác nhận thanh toán (idempotent).
DO $do$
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
END
$do$;

-- 3. Chỉ gỡ đúng ràng buộc CHECK cũ của riêng cột payment_method (mặc định từ 003_orders.sql:
--    orders_payment_method_check khóa cứng payment_method = 'cash'); không động tới constraint khác.
DO $do$
DECLARE
    constraint_row RECORD;
    constraint_def TEXT;
BEGIN
    FOR constraint_row IN
        SELECT conname, oid
        FROM pg_constraint
        WHERE conrelid = 'public.orders'::regclass
          AND contype = 'c'
          AND conname = 'orders_payment_method_check'
    LOOP
        EXECUTE format('ALTER TABLE public.orders DROP CONSTRAINT IF EXISTS %I', constraint_row.conname);
    END LOOP;

    -- Phòng trường hợp DB cũ đặt tên khác nhưng CHECK chỉ ràng buộc duy nhất cột payment_method = 'cash'
    FOR constraint_row IN
        SELECT conname, pg_get_constraintdef(oid) AS def
        FROM pg_constraint
        WHERE conrelid = 'public.orders'::regclass
          AND contype = 'c'
          AND conname <> 'orders_payment_method_check'
          AND pg_get_constraintdef(oid) ~* '^CHECK\s*\(\(\s*payment_method\s*=\s*''cash''(?:::text)?\s*\)\)$'
    LOOP
        EXECUTE format('ALTER TABLE public.orders DROP CONSTRAINT IF EXISTS %I', constraint_row.conname);
    END LOOP;
END
$do$;

ALTER TABLE orders
    ADD CONSTRAINT orders_payment_method_check
    CHECK (payment_method IN ('cash', 'bank_transfer'));

-- 4. Cập nhật ràng buộc payment_status (tương thích cả 'pending' từ schema.sql lẫn 'unpaid' từ 003_orders.sql).
ALTER TABLE orders
    DROP CONSTRAINT IF EXISTS orders_payment_status_check;

ALTER TABLE orders
    ADD CONSTRAINT orders_payment_status_check
    CHECK (payment_status IN ('pending', 'unpaid', 'paid', 'failed', 'refunded'));

-- 5. Ràng buộc định dạng mã đối soát, audit xác nhận thanh toán, số tiền gốc/thực nhận và cờ rà thủ công.
ALTER TABLE orders
    DROP CONSTRAINT IF EXISTS ck_orders_payment_reference_format,
    DROP CONSTRAINT IF EXISTS ck_orders_bank_transfer_requires_reference,
    DROP CONSTRAINT IF EXISTS ck_orders_payment_confirmation_audit,
    DROP CONSTRAINT IF EXISTS ck_orders_original_amounts,
    DROP CONSTRAINT IF EXISTS ck_orders_paid_amount,
    DROP CONSTRAINT IF EXISTS ck_orders_manual_review_audit;

ALTER TABLE orders
    ADD CONSTRAINT ck_orders_payment_reference_format
        CHECK (payment_reference IS NULL OR payment_reference ~ '^[A-Z0-9]{6,32}$'),
    ADD CONSTRAINT ck_orders_bank_transfer_requires_reference
        CHECK (payment_method <> 'bank_transfer' OR payment_reference IS NOT NULL),
    ADD CONSTRAINT ck_orders_payment_confirmation_audit
        CHECK (payment_confirmed_at IS NULL OR payment_confirmed_by IS NOT NULL),
    ADD CONSTRAINT ck_orders_original_amounts
        CHECK (
            (original_subtotal IS NULL OR original_subtotal >= 0)
            AND (original_total_amount IS NULL OR original_total_amount >= 0)
        ),
    ADD CONSTRAINT ck_orders_paid_amount
        CHECK (paid_amount IS NULL OR paid_amount >= 0),
    ADD CONSTRAINT ck_orders_manual_review_audit
        CHECK (manual_review_required = FALSE OR manual_review_at IS NOT NULL);

-- 6. Chỉ mục cho đối soát chuyển khoản QR và tra cứu đơn cần rà thủ công.
CREATE UNIQUE INDEX IF NOT EXISTS uq_orders_payment_reference
    ON orders (payment_reference)
    WHERE payment_reference IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_orders_market_payment_method_status
    ON orders (market_id, payment_method, payment_status);

CREATE INDEX IF NOT EXISTS idx_orders_manual_review_required
    ON orders (market_id, manual_review_at DESC)
    WHERE manual_review_required = TRUE;

-- 7. Bảng order_refunds lưu yêu cầu & kết quả hoàn tiền thủ công (toàn phần / một phần).
--    Dùng khóa ngoại kép (order_id, market_id) -> orders(id, market_id) với ON DELETE RESTRICT
--    để bảo toàn chứng từ tài chính và đảm bảo cùng chợ; trigger_stall_id cũng kiểm tra cùng chợ.
CREATE TABLE IF NOT EXISTS order_refunds (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL,
    market_id UUID NOT NULL,
    refund_type VARCHAR(20) NOT NULL,
    trigger_source VARCHAR(40) NOT NULL,
    trigger_stall_id UUID,
    amount NUMERIC(12,2) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'pending_manual',
    idempotency_key VARCHAR(160) NOT NULL,
    reason TEXT NOT NULL,
    created_by UUID,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_by UUID,
    completed_at TIMESTAMPTZ,
    external_reference VARCHAR(120),
    completion_note TEXT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_order_refunds_order FOREIGN KEY (order_id, market_id)
        REFERENCES orders(id, market_id) ON DELETE RESTRICT,
    CONSTRAINT fk_order_refunds_market FOREIGN KEY (market_id)
        REFERENCES markets(id),
    CONSTRAINT fk_order_refunds_stall FOREIGN KEY (trigger_stall_id, market_id)
        REFERENCES stalls(id, market_id),
    CONSTRAINT fk_order_refunds_created_by FOREIGN KEY (created_by)
        REFERENCES users(id),
    CONSTRAINT fk_order_refunds_completed_by FOREIGN KEY (completed_by)
        REFERENCES users(id),
    CONSTRAINT ck_order_refunds_type CHECK (refund_type IN ('full', 'partial')),
    CONSTRAINT ck_order_refunds_trigger_source CHECK (
        trigger_source IN (
            'stall_locked_cancel',
            'stall_locked_partial',
            'admin_manual_cancel',
            'qr_overpayment_after_adjustment',
            'cancelled_qr_unconfirmed_transfer',
            'admin_manual_adjustment'
        )
    ),
    CONSTRAINT ck_order_refunds_amount CHECK (amount > 0),
    CONSTRAINT ck_order_refunds_status CHECK (status IN ('pending_manual', 'completed', 'cancelled')),
    CONSTRAINT ck_order_refunds_reason_nonblank CHECK (btrim(reason) <> ''),
    CONSTRAINT ck_order_refunds_completed_audit CHECK (
        (status <> 'completed' AND completed_at IS NULL)
        OR (status = 'completed' AND completed_at IS NOT NULL AND completed_by IS NOT NULL)
    )
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_order_refunds_idempotency_key
    ON order_refunds (idempotency_key);

CREATE INDEX IF NOT EXISTS idx_order_refunds_order_created
    ON order_refunds (order_id, created_at ASC, id ASC);

CREATE INDEX IF NOT EXISTS idx_order_refunds_market_status
    ON order_refunds (market_id, status);

COMMIT;
