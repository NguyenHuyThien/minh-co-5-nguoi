-- Migration 007: Bổ sung nghiệp vụ khóa/mở khóa sạp, yêu cầu mở khóa,
-- xử lý một phần đơn hàng khi sạp bị khóa, lịch sử tồn kho chống hoàn trùng
-- và bảng thông báo nội bộ (in-app notifications).
-- Lưu ý:
--   - KHÔNG chỉnh sửa các migration cũ (001..006).
--   - KHÔNG thay đổi owner_slot, uq_owner_slot, uq_one_pending_application,
--     merchant_violations hay trigger trg_record_lock hiện có.
--   - KHÔNG thay đổi logic/cột thanh toán (payment_status, payment_method).
--   - An toàn và có thể chạy lại nhiều lần (idempotent).
--   - KHÔNG tự chạy trên Supabase production từ mã nguồn backend; DBA rà soát và áp dụng.
--   - Với dữ liệu demo cũ chưa từng trừ tồn kho khi tạo đơn, DBA cần chủ động cập nhật
--     order_items.stock_deducted = FALSE cho các dòng đó để tránh hoàn tồn kho thừa.

BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;

-- 1. Bảng lưu yêu cầu mở khóa sạp của tiểu thương
CREATE TABLE IF NOT EXISTS stall_unlock_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    stall_id UUID NOT NULL,
    market_id UUID NOT NULL,
    merchant_id UUID NOT NULL REFERENCES users(id),
    lock_reason_snapshot TEXT,
    explanation TEXT NOT NULL CHECK (btrim(explanation) <> ''),
    evidence_image_url TEXT,
    status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'approved', 'rejected')),
    admin_note TEXT,
    reviewed_by UUID REFERENCES users(id),
    reviewed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_unlock_req_stall_market FOREIGN KEY (stall_id, market_id)
        REFERENCES stalls(id, market_id)
);

-- Đảm bảo mỗi sạp chỉ có tối đa 1 yêu cầu mở khóa đang chờ duyệt tại cùng thời điểm
CREATE UNIQUE INDEX IF NOT EXISTS uq_stall_unlock_one_pending
    ON stall_unlock_requests (stall_id)
    WHERE status = 'pending';

CREATE INDEX IF NOT EXISTS idx_stall_unlock_requests_status_created
    ON stall_unlock_requests (status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_stall_unlock_requests_merchant_created
    ON stall_unlock_requests (merchant_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_stall_unlock_requests_stall_created
    ON stall_unlock_requests (stall_id, created_at DESC);

-- 2. Bảng lưu lịch sử khóa/mở khóa sạp (giữ vĩnh viễn kể cả khi xóa stalls.rejection_reason)
CREATE TABLE IF NOT EXISTS stall_status_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    stall_id UUID NOT NULL,
    market_id UUID NOT NULL,
    old_status VARCHAR(20) NOT NULL,
    new_status VARCHAR(20) NOT NULL,
    action VARCHAR(30) NOT NULL
        CHECK (action IN ('lock', 'unlock', 'unlock_approved')),
    reason TEXT,
    unlock_request_id UUID REFERENCES stall_unlock_requests(id),
    changed_by UUID REFERENCES users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_stall_history_stall_market FOREIGN KEY (stall_id, market_id)
        REFERENCES stalls(id, market_id)
);

CREATE INDEX IF NOT EXISTS idx_stall_status_history_stall_created
    ON stall_status_history (stall_id, created_at DESC);

-- 3. Bổ sung trạng thái dòng chi tiết đơn hàng và dấu vết hoàn tồn kho trên order_items
ALTER TABLE order_items
    ADD COLUMN IF NOT EXISTS item_status VARCHAR(30) NOT NULL DEFAULT 'active',
    ADD COLUMN IF NOT EXISTS removal_reason TEXT,
    ADD COLUMN IF NOT EXISTS removed_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS removed_by UUID REFERENCES users(id),
    ADD COLUMN IF NOT EXISTS stock_deducted BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS stock_restored_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS restored_quantity INTEGER;

DO $do$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'order_items'::regclass
          AND conname = 'ck_order_item_status'
    ) THEN
        ALTER TABLE order_items
            ADD CONSTRAINT ck_order_item_status
            CHECK (item_status IN ('active', 'removed_stall_locked'));
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'order_items'::regclass
          AND conname = 'ck_order_item_restored_qty'
    ) THEN
        ALTER TABLE order_items
            ADD CONSTRAINT ck_order_item_restored_qty
            CHECK (restored_quantity IS NULL OR restored_quantity >= 0);
    END IF;
END
$do$;

CREATE INDEX IF NOT EXISTS idx_order_items_stall_active
    ON order_items (stall_id, order_id)
    WHERE item_status = 'active';

-- 4. Bảng lịch sử biến động tồn kho (có unique index chống hoàn tồn kho trùng cho từng dòng đơn)
CREATE TABLE IF NOT EXISTS stock_movements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID REFERENCES orders(id),
    order_item_id UUID REFERENCES order_items(id),
    product_id UUID NOT NULL REFERENCES products(id),
    movement_type VARCHAR(40) NOT NULL
        CHECK (movement_type IN (
            'deduct_order',
            'restore_order_cancelled',
            'restore_item_removed_stall_locked'
        )),
    quantity_delta INTEGER NOT NULL,
    reason TEXT,
    performed_by UUID REFERENCES users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_stock_movement_restore_item
    ON stock_movements (order_item_id)
    WHERE order_item_id IS NOT NULL
      AND movement_type IN ('restore_order_cancelled', 'restore_item_removed_stall_locked');

CREATE INDEX IF NOT EXISTS idx_stock_movements_order
    ON stock_movements (order_id);

CREATE INDEX IF NOT EXISTS idx_stock_movements_product_created
    ON stock_movements (product_id, created_at DESC);

-- 5. Bảng thông báo nội bộ (in-app notifications; chưa tích hợp push FCM/APNs/WebSocket)
CREATE TABLE IF NOT EXISTS notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id),
    type VARCHAR(60) NOT NULL,
    title VARCHAR(200) NOT NULL CHECK (btrim(title) <> ''),
    message TEXT NOT NULL CHECK (btrim(message) <> ''),
    entity_type VARCHAR(40),
    entity_id UUID,
    metadata JSONB,
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    read_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_created
    ON notifications (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_notifications_user_unread
    ON notifications (user_id)
    WHERE is_read = FALSE;

COMMIT;
