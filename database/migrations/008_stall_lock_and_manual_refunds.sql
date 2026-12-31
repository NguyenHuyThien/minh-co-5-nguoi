-- Migration 008: Xử lý khóa sạp C03 (loại món không xóa snapshot, rà thủ công đơn đang giao)
-- và lưu nghiệp vụ hoàn tiền thủ công cho đơn QR ngân hàng đã thanh toán / chuyển dư.
-- Lưu ý:
--   - Không sửa các migration cũ (001..007).
--   - Giữ nguyên toàn bộ dữ liệu đơn hàng cũ (item_status mặc định 'active', giữ nguyên phí/tổng cũ).
--   - Idempotent, chạy an toàn trên cả DB mới từ schema.sql lẫn DB đã chạy 001..007.

BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;

-- 1. Cột trạng thái dòng order_items để loại riêng món thuộc sạp bị khóa mà không xóa lịch sử và không hồi sinh khi mở sạp.
ALTER TABLE order_items
    ADD COLUMN IF NOT EXISTS item_status VARCHAR(30) NOT NULL DEFAULT 'active',
    ADD COLUMN IF NOT EXISTS excluded_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS excluded_by UUID,
    ADD COLUMN IF NOT EXISTS excluded_reason TEXT;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.order_items'::regclass
          AND conname = 'fk_order_items_excluded_by'
    ) THEN
        ALTER TABLE order_items
            ADD CONSTRAINT fk_order_items_excluded_by
            FOREIGN KEY (excluded_by) REFERENCES users(id);
    END IF;
END $$;

ALTER TABLE order_items
    DROP CONSTRAINT IF EXISTS ck_order_items_item_status,
    DROP CONSTRAINT IF EXISTS ck_order_items_excluded_audit;

ALTER TABLE order_items
    ADD CONSTRAINT ck_order_items_item_status
        CHECK (item_status IN ('active', 'excluded_stall_locked')),
    ADD CONSTRAINT ck_order_items_excluded_audit
        CHECK (
            (item_status = 'active' AND excluded_at IS NULL)
            OR (item_status = 'excluded_stall_locked' AND excluded_at IS NOT NULL)
        );

CREATE INDEX IF NOT EXISTS idx_order_items_stall_status
    ON order_items (stall_id, item_status);

-- 2. Cột đối soát số tiền gốc / số tiền thực nhận và cờ rà soát thủ công cho đơn đang đi chợ/đang giao.
ALTER TABLE orders
    ADD COLUMN IF NOT EXISTS original_subtotal NUMERIC(12,2),
    ADD COLUMN IF NOT EXISTS original_total_amount NUMERIC(12,2),
    ADD COLUMN IF NOT EXISTS paid_amount NUMERIC(12,2),
    ADD COLUMN IF NOT EXISTS manual_review_required BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS manual_review_reason TEXT,
    ADD COLUMN IF NOT EXISTS manual_review_at TIMESTAMPTZ;

ALTER TABLE orders
    DROP CONSTRAINT IF EXISTS ck_orders_original_amounts,
    DROP CONSTRAINT IF EXISTS ck_orders_paid_amount;

ALTER TABLE orders
    ADD CONSTRAINT ck_orders_original_amounts
        CHECK (
            (original_subtotal IS NULL OR original_subtotal >= 0)
            AND (original_total_amount IS NULL OR original_total_amount >= 0)
        ),
    ADD CONSTRAINT ck_orders_paid_amount
        CHECK (paid_amount IS NULL OR paid_amount >= 0);

-- 3. Bảng order_refunds lưu yêu cầu & kết quả hoàn tiền thủ công (toàn phần / một phần), có idempotency_key chống ghi lặp.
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
    CONSTRAINT fk_order_refunds_order FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE,
    CONSTRAINT fk_order_refunds_market FOREIGN KEY (market_id) REFERENCES markets(id),
    CONSTRAINT fk_order_refunds_stall FOREIGN KEY (trigger_stall_id) REFERENCES stalls(id),
    CONSTRAINT fk_order_refunds_created_by FOREIGN KEY (created_by) REFERENCES users(id),
    CONSTRAINT fk_order_refunds_completed_by FOREIGN KEY (completed_by) REFERENCES users(id),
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
