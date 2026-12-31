-- Migration 004: Đồng bộ ràng buộc trạng thái đơn hàng (giữ riêng delivered và completed)
-- và bổ sung partial index tối ưu truy vấn doanh thu từ order_status_history.
-- Lưu ý:
--   - Không xóa hoặc làm mất dữ liệu lịch sử đơn hàng.
--   - Không thêm cột completed_at vào bảng orders.
--   - Không chỉnh sửa các migration cũ (001, 002, 003).
--   - An toàn và có thể chạy lại nhiều lần (idempotent), chạy được cả trước hoặc sau 003_orders.sql.

BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;

-- 1. Đảm bảo bảng orders cho phép đầy đủ các trạng thái, giữ delivered và completed riêng biệt.
ALTER TABLE orders
    DROP CONSTRAINT IF EXISTS orders_status_check;

ALTER TABLE orders
    ADD CONSTRAINT orders_status_check
    CHECK (status IN (
        'pending',
        'confirmed',
        'preparing',
        'ready',
        'shopping',
        'delivering',
        'delivered',
        'completed',
        'cancelled'
    ));

-- 2. Đảm bảo bảng order_status_history cho phép cả delivered và completed (khớp orders.status).
ALTER TABLE order_status_history
    DROP CONSTRAINT IF EXISTS ck_order_history_status;

ALTER TABLE order_status_history
    ADD CONSTRAINT ck_order_history_status
    CHECK (
        (old_status IS NULL OR old_status IN (
            'pending',
            'confirmed',
            'preparing',
            'ready',
            'shopping',
            'delivering',
            'delivered',
            'completed',
            'cancelled'
        ))
        AND new_status IN (
            'pending',
            'confirmed',
            'preparing',
            'ready',
            'shopping',
            'delivering',
            'delivered',
            'completed',
            'cancelled'
        )
    );

-- 3. Bổ sung partial index tối ưu truy vấn lấy thời điểm hoàn thành (MAX(created_at)) cho đơn completed.
-- Ghi chú: trên bảng production rất lớn, có thể tạo index bên ngoài transaction bằng CREATE INDEX CONCURRENTLY.
CREATE INDEX IF NOT EXISTS idx_order_status_history_completed
ON order_status_history (order_id, created_at DESC)
WHERE new_status = 'completed';

COMMIT;
