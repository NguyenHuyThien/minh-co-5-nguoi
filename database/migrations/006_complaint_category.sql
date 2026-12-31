-- Migration 006: Bổ sung phân loại khiếu nại và chỉ mục hỗ trợ Admin/BQL.
-- An toàn với dữ liệu cũ: category cho phép NULL; không thay đổi đơn hàng/thanh toán.
-- Có thể chạy lại nhiều lần (idempotent).
-- Rà soát tên bảng/cột với schema hiện tại trước khi chạy trên production.

BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;

-- 1. Thêm trường phân loại khiếu nại.
-- Dùng VARCHAR(100) để lưu tên/mã phân loại do Admin/BQL thống nhất.
-- Không áp đặt danh sách cố định khi chưa có danh mục chính thức.
ALTER TABLE public.complaints
    ADD COLUMN IF NOT EXISTS category VARCHAR(100);

COMMENT ON COLUMN public.complaints.category IS
    'Phân loại khiếu nại do Admin/BQL gán; NULL nghĩa là chưa phân loại.';

-- 2. Không cho phép category chỉ chứa khoảng trắng.
DO $do$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conrelid = 'public.complaints'::regclass
          AND conname = 'ck_complaint_category_nonblank'
    ) THEN
        ALTER TABLE public.complaints
            ADD CONSTRAINT ck_complaint_category_nonblank
            CHECK (category IS NULL OR btrim(category) <> '');
    END IF;
END
$do$;

-- 3. Hỗ trợ lọc khiếu nại theo trạng thái và xem mới nhất trước.
CREATE INDEX IF NOT EXISTS idx_complaints_status_created_at
    ON public.complaints (status, created_at DESC);

-- 4. Hỗ trợ Admin/BQL lọc khiếu nại theo phân loại.
CREATE INDEX IF NOT EXISTS idx_complaints_category
    ON public.complaints (category)
    WHERE category IS NOT NULL;

COMMIT;