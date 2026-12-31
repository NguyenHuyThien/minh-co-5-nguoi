CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. CHO
CREATE TABLE markets (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(150) NOT NULL,
    address TEXT NOT NULL,
    description TEXT,
    latitude NUMERIC(10, 7),
    longitude NUMERIC(10, 7),
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'inactive')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CHECK (latitude IS NULL OR latitude BETWEEN -90 AND 90),
    CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180)
);

-- 2. KHU VUC TRONG CHO
CREATE TABLE market_areas (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    market_id UUID NOT NULL,
    name VARCHAR(100) NOT NULL,
    description TEXT,
    map_image_url TEXT,
    map_width INTEGER,
    map_height INTEGER,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_area_market FOREIGN KEY (market_id) REFERENCES markets(id) ON DELETE CASCADE,
    CONSTRAINT uq_area_id_market UNIQUE (id, market_id),
    CHECK (map_width IS NULL OR map_width > 0),
    CHECK (map_height IS NULL OR map_height > 0)
);

-- 3. NGUOI DUNG
CREATE TABLE users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    full_name VARCHAR(150) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    phone VARCHAR(20) UNIQUE,
    role VARCHAR(30) NOT NULL DEFAULT 'customer'
        CHECK (role IN ('customer', 'shopper', 'merchant', 'admin')),
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'locked')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. SAP
CREATE TABLE stalls (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    market_id UUID NOT NULL,
    area_id UUID NOT NULL,
    stall_code VARCHAR(30) NOT NULL,
    name VARCHAR(150) NOT NULL,
    description TEXT,
    owner_id UUID,
    contact_phone VARCHAR(20),
    rejection_reason TEXT,
    map_x NUMERIC(6,2),
    map_y NUMERIC(6,2),
    status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'approved', 'locked', 'rejected')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_stall_area FOREIGN KEY (area_id, market_id)
        REFERENCES market_areas(id, market_id),
    CONSTRAINT fk_stalls_owner FOREIGN KEY (owner_id) REFERENCES users(id),
    CONSTRAINT uq_stall_code_market UNIQUE (market_id, stall_code),
    CONSTRAINT uq_stall_id_market UNIQUE (id, market_id),
    CHECK (map_x IS NULL OR map_x BETWEEN 0 AND 100),
    CHECK (map_y IS NULL OR map_y BETWEEN 0 AND 100)
);

-- 5. SAN PHAM
CREATE TABLE products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    stall_id UUID NOT NULL,
    name VARCHAR(150) NOT NULL,
    description TEXT,
    price NUMERIC(12,2) NOT NULL CHECK (price >= 0),
    unit VARCHAR(30) NOT NULL DEFAULT 'san pham',
    image_url TEXT,
    stock_quantity INTEGER NOT NULL DEFAULT 0 CHECK (stock_quantity >= 0),
    is_in_stock BOOLEAN NOT NULL DEFAULT TRUE,
    status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'approved', 'hidden', 'rejected')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_product_stall FOREIGN KEY (stall_id) REFERENCES stalls(id),
    CONSTRAINT uq_product_id_stall UNIQUE (id, stall_id)
);

-- 6. DON DANG KY SAP
CREATE TABLE stall_applications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    market_id UUID NOT NULL,
    area_id UUID NOT NULL,
    applicant_id UUID NOT NULL,
    requested_stall_name VARCHAR(150) NOT NULL,
    business_description TEXT,
    contact_phone VARCHAR(20),
    status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'approved', 'rejected')),
    admin_note TEXT,
    reviewed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_application_market FOREIGN KEY (market_id) REFERENCES markets(id),
    CONSTRAINT fk_application_area FOREIGN KEY (area_id, market_id)
        REFERENCES market_areas(id, market_id),
    CONSTRAINT fk_applications_applicant FOREIGN KEY (applicant_id) REFERENCES users(id)
);

-- 7. DON HANG
CREATE TABLE orders (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    market_id UUID NOT NULL,
    customer_id UUID NOT NULL,
    shopper_id UUID,
    assigned_by UUID,
    delivery_address TEXT NOT NULL,
    delivery_note TEXT,
    delivery_slot TIMESTAMPTZ,
    subtotal NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
    delivery_fee NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (delivery_fee >= 0),
    total_amount NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
    payment_status VARCHAR(30) NOT NULL DEFAULT 'pending'
        CHECK (payment_status IN ('pending', 'paid', 'failed', 'refunded')),
    status VARCHAR(30) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'confirmed', 'preparing', 'ready', 'delivering', 'completed', 'cancelled')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_order_market FOREIGN KEY (market_id) REFERENCES markets(id),
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id) REFERENCES users(id),
    CONSTRAINT fk_orders_shopper FOREIGN KEY (shopper_id) REFERENCES users(id),
    CONSTRAINT fk_orders_assigned_by FOREIGN KEY (assigned_by) REFERENCES users(id),
    CONSTRAINT uq_order_id_market UNIQUE (id, market_id)
);

-- 8. CHI TIET DON HANG
CREATE TABLE order_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL,
    market_id UUID NOT NULL,
    product_id UUID NOT NULL,
    stall_id UUID NOT NULL,
    product_name VARCHAR(150) NOT NULL,
    unit VARCHAR(30) NOT NULL,
    unit_price NUMERIC(12,2) NOT NULL CHECK (unit_price >= 0),
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    note TEXT,
    line_total NUMERIC(12,2) NOT NULL CHECK (line_total >= 0),
    CONSTRAINT fk_item_order_market FOREIGN KEY (order_id, market_id)
        REFERENCES orders(id, market_id) ON DELETE CASCADE,
    CONSTRAINT fk_item_product_stall FOREIGN KEY (product_id, stall_id)
        REFERENCES products(id, stall_id)
);

-- 9. KHIẾU NẠI
CREATE TABLE complaints (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL,
    customer_id UUID NOT NULL,
    title VARCHAR(200) NOT NULL,
    content TEXT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'processing', 'resolved', 'rejected')),
    admin_response TEXT,
    handled_by UUID,
    resolution_method TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    processed_at TIMESTAMPTZ,
    resolved_at TIMESTAMPTZ,
    CONSTRAINT fk_complaint_order FOREIGN KEY (order_id) REFERENCES orders(id),
    CONSTRAINT fk_complaints_customer FOREIGN KEY (customer_id) REFERENCES users(id),
    CONSTRAINT fk_complaints_handler FOREIGN KEY (handled_by) REFERENCES users(id)
);

-- 10. HINH ANH KHIẾU NẠI
CREATE TABLE complaint_images (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    complaint_id UUID NOT NULL,
    image_url TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_image_complaint FOREIGN KEY (complaint_id)
        REFERENCES complaints(id) ON DELETE CASCADE
);

-- 11. LICH SU TRANG THAI DON HANG
CREATE TABLE order_status_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL,
    old_status VARCHAR(30),
    new_status VARCHAR(30) NOT NULL,
    changed_by UUID,
    note TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_history_order FOREIGN KEY (order_id)
        REFERENCES orders(id) ON DELETE CASCADE,
    CONSTRAINT fk_history_user FOREIGN KEY (changed_by) REFERENCES users(id)
);

-- 12. LICH SU GIA
CREATE TABLE price_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id UUID NOT NULL,
    old_price NUMERIC(12,2) NOT NULL CHECK (old_price >= 0),
    new_price NUMERIC(12,2) NOT NULL CHECK (new_price >= 0),
    changed_by UUID,
    effective_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_price_history_product FOREIGN KEY (product_id)
        REFERENCES products(id) ON DELETE CASCADE,
    CONSTRAINT fk_price_history_user FOREIGN KEY (changed_by) REFERENCES users(id)
);

-- INDEXES
CREATE INDEX idx_areas_market ON market_areas(market_id);
CREATE INDEX idx_stalls_market ON stalls(market_id);
CREATE INDEX idx_stalls_area ON stalls(area_id);
CREATE INDEX idx_products_stall ON products(stall_id);
CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_shopper ON orders(shopper_id);
CREATE INDEX idx_orders_status ON orders(status);
CREATE INDEX idx_order_items_order ON order_items(order_id);
CREATE INDEX idx_complaints_order ON complaints(order_id);
CREATE INDEX idx_history_order ON order_status_history(order_id);
CREATE INDEX idx_price_history_product_time ON price_history(product_id, effective_at DESC);


-- Enforce that every ordered product's stall belongs to the order's market.
CREATE OR REPLACE FUNCTION check_order_item_market()
RETURNS TRIGGER AS $$
DECLARE
    order_market UUID;
    product_market UUID;
BEGIN
    SELECT market_id INTO order_market
    FROM orders WHERE id = NEW.order_id;

    SELECT s.market_id INTO product_market
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    WHERE p.id = NEW.product_id AND p.stall_id = NEW.stall_id;

    IF order_market IS NULL OR product_market IS NULL OR order_market <> product_market THEN
        RAISE EXCEPTION 'Sản phẩm và đơn hàng phải thuộc cùng một chợ';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_check_order_item_market
BEFORE INSERT OR UPDATE OF order_id, product_id, stall_id
ON order_items
FOR EACH ROW
EXECUTE FUNCTION check_order_item_market();


-- Keep the availability flag consistent with stock quantity.
CREATE OR REPLACE FUNCTION sync_product_stock_flag()
RETURNS TRIGGER AS $$
BEGIN
    NEW.is_in_stock := (NEW.stock_quantity > 0);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_sync_product_stock_flag ON products;
CREATE TRIGGER trg_sync_product_stock_flag
BEFORE INSERT OR UPDATE OF stock_quantity
ON products FOR EACH ROW EXECUTE FUNCTION sync_product_stock_flag();

-- Record every product price change automatically.
CREATE OR REPLACE FUNCTION record_product_price_change()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.price IS DISTINCT FROM OLD.price THEN
        INSERT INTO price_history (product_id, old_price, new_price, effective_at)
        VALUES (NEW.id, OLD.price, NEW.price, NOW());
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_record_product_price_change ON products;
CREATE TRIGGER trg_record_product_price_change
AFTER UPDATE OF price
ON products FOR EACH ROW EXECUTE FUNCTION record_product_price_change();


-- Case-insensitive uniqueness for identifiers and email.
CREATE UNIQUE INDEX uq_stall_code_market_normalized
    ON stalls (market_id, lower(btrim(stall_code)));
CREATE UNIQUE INDEX uq_users_email_normalized
    ON users (lower(btrim(email)));
CREATE UNIQUE INDEX uq_area_name_market_normalized
    ON market_areas (market_id, lower(btrim(name)));

-- A complaint must belong to the actual customer of the referenced order.
ALTER TABLE orders ADD CONSTRAINT uq_order_id_customer UNIQUE (id, customer_id);
ALTER TABLE complaints ADD CONSTRAINT fk_complaint_order_customer
    FOREIGN KEY (order_id, customer_id) REFERENCES orders(id, customer_id);

-- Enforce product/stall market relationship on both insert and later updates.
ALTER TABLE order_items ADD CONSTRAINT fk_item_stall_market
    FOREIGN KEY (stall_id, market_id) REFERENCES stalls(id, market_id);

-- Monetary values must agree with their component values.
ALTER TABLE orders ADD CONSTRAINT ck_order_total
    CHECK (total_amount = subtotal + delivery_fee);
ALTER TABLE order_items ADD CONSTRAINT ck_item_line_total
    CHECK (line_total = unit_price * quantity);

-- Reject blank required business fields.
ALTER TABLE markets ADD CONSTRAINT ck_market_required_text
    CHECK (btrim(name) <> '' AND btrim(address) <> '');
ALTER TABLE market_areas ADD CONSTRAINT ck_area_name_nonblank
    CHECK (btrim(name) <> '');
ALTER TABLE users ADD CONSTRAINT ck_user_required_text
    CHECK (btrim(full_name) <> '' AND btrim(email) <> '' AND btrim(password_hash) <> '');
ALTER TABLE stalls ADD CONSTRAINT ck_stall_required_text
    CHECK (btrim(stall_code) <> '' AND btrim(name) <> '');
ALTER TABLE products ADD CONSTRAINT ck_product_required_text
    CHECK (btrim(name) <> '' AND btrim(unit) <> '');
ALTER TABLE stall_applications ADD CONSTRAINT ck_application_name_nonblank
    CHECK (btrim(requested_stall_name) <> '');
ALTER TABLE orders ADD CONSTRAINT ck_order_address_nonblank
    CHECK (btrim(delivery_address) <> '');
ALTER TABLE order_items ADD CONSTRAINT ck_item_required_text
    CHECK (btrim(product_name) <> '' AND btrim(unit) <> '');
ALTER TABLE complaints ADD CONSTRAINT ck_complaint_required_text
    CHECK (btrim(title) <> '' AND btrim(content) <> '');
ALTER TABLE complaint_images ADD CONSTRAINT ck_complaint_image_nonblank
    CHECK (btrim(image_url) <> '');

-- Prevent invalid status labels in order history.
ALTER TABLE order_status_history ADD CONSTRAINT ck_order_history_status
    CHECK ((old_status IS NULL OR old_status IN
       ('pending','confirmed','preparing','ready','delivering','completed','cancelled'))
       AND new_status IN
       ('pending','confirmed','preparing','ready','delivering','completed','cancelled'));

-- Prevent inconsistent availability even when flag is changed directly.
DROP TRIGGER IF EXISTS trg_sync_product_stock_flag ON products;
CREATE TRIGGER trg_sync_product_stock_flag
BEFORE INSERT OR UPDATE OF stock_quantity, is_in_stock
ON products FOR EACH ROW EXECUTE FUNCTION sync_product_stock_flag();

-- Bổ sung cho sơ đồ, kiểm duyệt, phân công và lịch sử khóa.
ALTER TABLE users ADD COLUMN IF NOT EXISTS market_id uuid REFERENCES markets(id);
ALTER TABLE products ADD COLUMN IF NOT EXISTS product_code varchar(32) UNIQUE,
    ADD COLUMN IF NOT EXISTS rejection_reason text;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS cancellation_reason text;
ALTER TABLE stall_applications ADD COLUMN IF NOT EXISTS stall_id uuid;
CREATE UNIQUE INDEX IF NOT EXISTS uq_stall_area_market ON stalls(id,area_id,market_id);
DO $$ BEGIN
 IF NOT EXISTS (SELECT FROM pg_constraint WHERE conrelid='stall_applications'::regclass AND conname='fk_requested_position') THEN
   ALTER TABLE stall_applications ADD CONSTRAINT fk_requested_position
     FOREIGN KEY(stall_id,area_id,market_id) REFERENCES stalls(id,area_id,market_id);
 END IF;
END $$;
CREATE UNIQUE INDEX IF NOT EXISTS uq_pending_position ON stall_applications(stall_id) WHERE status='pending';
CREATE TABLE IF NOT EXISTS merchant_violations (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 merchant_id uuid NOT NULL REFERENCES users(id),
 market_id uuid NOT NULL,
 stall_id uuid NOT NULL,
 reason text NOT NULL CHECK (btrim(reason)<>''),
 created_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(stall_id,market_id) REFERENCES stalls(id,market_id)
);
CREATE OR REPLACE FUNCTION public.record_stall_lock()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.status = 'approved' AND NEW.status = 'locked' AND NEW.owner_id IS NOT NULL THEN
    INSERT INTO public.merchant_violations (merchant_id, market_id, stall_id, reason)
    VALUES (
      NEW.owner_id, NEW.market_id, NEW.id,
      COALESCE(
        NULLIF(regexp_replace(NEW.rejection_reason, '^[[:space:]]+|[[:space:]]+$', '', 'g'), ''),
        'Admin khóa sạp (không có lý do cụ thể).'
      )
    );
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_record_lock ON stalls;
CREATE TRIGGER trg_record_lock AFTER UPDATE OF status ON stalls
 FOR EACH ROW EXECUTE FUNCTION record_stall_lock();
-- Hai suất thuê mỗi tiểu thương trong một chợ. Chỉ mục bảo vệ cả khi ghi đồng thời.
ALTER TABLE stalls ADD COLUMN IF NOT EXISTS owner_slot smallint NOT NULL DEFAULT 1 CHECK(owner_slot IN (1,2));
CREATE UNIQUE INDEX IF NOT EXISTS uq_owner_slot ON stalls(market_id,owner_id,owner_slot)
 WHERE owner_id IS NOT NULL AND status<>'rejected';
DROP INDEX IF EXISTS uq_stall_owner_market_active;
CREATE OR REPLACE FUNCTION choose_owner_slot() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.owner_id IS NOT NULL AND NEW.status<>'rejected' THEN
  NEW.owner_slot := CASE WHEN EXISTS(SELECT FROM stalls WHERE market_id=NEW.market_id
    AND owner_id=NEW.owner_id AND id<>NEW.id AND status<>'rejected' AND owner_slot=1) THEN 2 ELSE 1 END;
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_owner_slot ON stalls;
CREATE TRIGGER trg_owner_slot BEFORE INSERT OR UPDATE OF owner_id,market_id,status ON stalls
 FOR EACH ROW EXECUTE FUNCTION choose_owner_slot();
CREATE UNIQUE INDEX IF NOT EXISTS uq_one_pending_application ON stall_applications(market_id,applicant_id)
 WHERE status='pending';
DROP INDEX IF EXISTS uq_application_market_applicant_active;
CREATE OR REPLACE FUNCTION check_stall_application_eligibility() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.status='pending' THEN
  IF (SELECT count(*) FROM stalls WHERE market_id=NEW.market_id AND owner_id=NEW.applicant_id AND status<>'rejected')>=2 THEN
   RAISE EXCEPTION 'Đã giữ đủ hai sạp' USING ERRCODE='23514';
  END IF;
  IF NEW.stall_id IS NOT NULL AND NOT EXISTS(SELECT FROM stalls WHERE id=NEW.stall_id AND owner_id IS NULL AND status='pending' FOR UPDATE) THEN
   RAISE EXCEPTION 'Vị trí không trống' USING ERRCODE='23514';
  END IF;
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_check_stall_application_eligibility ON stall_applications;
CREATE TRIGGER trg_check_stall_application_eligibility BEFORE INSERT OR UPDATE OF market_id,applicant_id,status,stall_id
 ON stall_applications FOR EACH ROW EXECUTE FUNCTION check_stall_application_eligibility();
-- PATCH sạp trên sơ đồ cũng xử lý hồ sơ đang chờ của đúng vị trí.
CREATE OR REPLACE FUNCTION review_position() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE ap stall_applications%ROWTYPE;
BEGIN
 IF OLD.owner_id IS NULL AND OLD.status='pending' AND NEW.status IN ('approved','rejected') THEN
   SELECT * INTO ap FROM stall_applications WHERE stall_id=OLD.id AND status='pending' FOR UPDATE;
   IF FOUND THEN
     UPDATE stall_applications SET status=NEW.status,admin_note=NEW.rejection_reason,reviewed_at=now() WHERE id=ap.id;
     IF NEW.status='approved' THEN
       NEW.owner_id:=ap.applicant_id;
       NEW.name:=ap.requested_stall_name;
       NEW.contact_phone:=ap.contact_phone;
     ELSE
       NEW.status:='pending';
       NEW.rejection_reason:=NULL;
     END IF;
   ELSIF NEW.status='approved' AND NEW.owner_id IS NULL THEN
     RAISE EXCEPTION 'Chưa có hồ sơ cho vị trí này' USING ERRCODE='23514';
   END IF;
 END IF;
 RETURN NEW;
END $$;
-- PostgreSQL thực thi trigger theo thứ tự tên, trước khi chọn suất thuê.
DROP TRIGGER IF EXISTS trg_apply_position ON stalls;
CREATE TRIGGER trg_apply_position BEFORE UPDATE OF status ON stalls
 FOR EACH ROW EXECUTE FUNCTION review_position();

-- Bổ sung thanh toán chuyển khoản QR ngân hàng (đồng bộ migration 007_bank_transfer_qr.sql).
ALTER TABLE orders
    ADD COLUMN IF NOT EXISTS payment_method VARCHAR(30) NOT NULL DEFAULT 'cash',
    ADD COLUMN IF NOT EXISTS payment_reference VARCHAR(64),
    ADD COLUMN IF NOT EXISTS payment_confirmed_by UUID REFERENCES users(id),
    ADD COLUMN IF NOT EXISTS payment_confirmed_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS payment_confirmation_note TEXT;
ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_payment_method_check;
ALTER TABLE orders ADD CONSTRAINT orders_payment_method_check
    CHECK (payment_method IN ('cash', 'bank_transfer'));
ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_payment_status_check;
ALTER TABLE orders ADD CONSTRAINT orders_payment_status_check
    CHECK (payment_status IN ('pending', 'unpaid', 'paid', 'failed', 'refunded'));
ALTER TABLE orders DROP CONSTRAINT IF EXISTS ck_orders_payment_reference_format;
ALTER TABLE orders ADD CONSTRAINT ck_orders_payment_reference_format
    CHECK (payment_reference IS NULL OR payment_reference ~ '^[A-Z0-9]{6,32}$');
ALTER TABLE orders DROP CONSTRAINT IF EXISTS ck_orders_bank_transfer_requires_reference;
ALTER TABLE orders ADD CONSTRAINT ck_orders_bank_transfer_requires_reference
    CHECK (payment_method <> 'bank_transfer' OR payment_reference IS NOT NULL);
ALTER TABLE orders DROP CONSTRAINT IF EXISTS ck_orders_payment_confirmation_audit;
ALTER TABLE orders ADD CONSTRAINT ck_orders_payment_confirmation_audit
    CHECK (payment_confirmed_at IS NULL OR payment_confirmed_by IS NOT NULL);
CREATE UNIQUE INDEX IF NOT EXISTS uq_orders_payment_reference
    ON orders (payment_reference)
    WHERE payment_reference IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_orders_market_payment_method_status
    ON orders (market_id, payment_method, payment_status);

-- Bổ sung xử lý khóa sạp C03 & hoàn tiền thủ công đơn QR (đồng bộ migration 008_stall_lock_and_manual_refunds.sql).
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
