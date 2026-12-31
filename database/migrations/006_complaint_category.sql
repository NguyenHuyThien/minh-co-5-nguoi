-- Migration 006: Bổ sung cột phân loại khiếu nại (category) và chỉ mục lọc trạng thái cho bảng complaints.
-- Lưu ý:
--   - Cột category cho phép NULL để an toàn tuyệt đối với toàn bộ dữ liệu khiếu nại hiện có.
--   - Không chỉnh sửa các migration cũ (001..005) và không làm thay đổi trạng thái đơn hàng/thanh toán.
--   - An toàn và có thể chạy lại nhiều lần (idempotent).
--   - Không chạy trực tiếp trên Supabase production từ mã nguồn backend; người phụ trách Database rà soát và áp dụng.

BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;

-- 1. Bổ sung cột phân loại khiếu nại (có thể để trống với các khiếu nại chưa được Admin/BQL phân loại).
ALTER TABLE complaints
    ADD COLUMN IF NOT EXISTS category VARCHAR(100);

-- 2. Chặn giá trị category chỉ chứa khoảng trắng nếu đã được gán.
DO $do$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conrelid = 'complaints'::regclass
          AND conname = 'ck_complaint_category_nonblank'
    ) THEN
        ALTER TABLE complaints
            ADD CONSTRAINT ck_complaint_category_nonblank
            CHECK (category IS NULL OR btrim(category) <> '');
    END IF;
END
$do$;

-- 3. Bổ sung chỉ mục hỗ trợ Admin/BQL lọc theo trạng thái và sắp xếp mới nhất trước.
-- Ghi chú: trên bảng production rất lớn, có thể tạo index ngoài transaction bằng CREATE INDEX CONCURRENTLY.
CREATE INDEX IF NOT EXISTS idx_complaints_status_created_at
    ON complaints (status, created_at DESC);

COMMIT;
