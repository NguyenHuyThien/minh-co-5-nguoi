-- Apply once after 001_align_erd.sql to an existing database.
-- Existing conflicts cause rollback; no business records are deleted.
BEGIN;

-- DATA INTEGRITY: one non-rejected stall per owner per market.
-- NULL owner remains valid for unassigned/demo stalls.
CREATE UNIQUE INDEX uq_stall_owner_market_active
    ON stalls (market_id, owner_id)
    WHERE owner_id IS NOT NULL AND status IN ('pending','approved','locked');

-- Prevent simultaneous duplicate applications and repeated approvals.
-- Rejected applications remain as history and may be resubmitted.
CREATE UNIQUE INDEX uq_application_market_applicant_active
    ON stall_applications (market_id, applicant_id)
    WHERE status IN ('pending','approved');

-- Reject new pending applications from owners already holding a stall.
CREATE OR REPLACE FUNCTION check_stall_application_eligibility()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.status = 'pending' AND EXISTS (
        SELECT 1 FROM stalls
        WHERE market_id = NEW.market_id AND owner_id = NEW.applicant_id
          AND status IN ('pending','approved','locked')
    ) THEN
        RAISE EXCEPTION 'Chủ sạp đã có gian hàng trong chợ này'
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_check_stall_application_eligibility
BEFORE INSERT OR UPDATE OF market_id, applicant_id, status
ON stall_applications FOR EACH ROW
EXECUTE FUNCTION check_stall_application_eligibility();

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

COMMIT;
