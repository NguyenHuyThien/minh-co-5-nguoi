			BEGIN;
-- Moderatio	n demo: only seed products without existing order items.
UPDATE products p
SET status = CASE WHEN right(p.id::text, 3)::integer % 3 = 0 THEN 'pending'
                  WHEN right(p.id::text, 3)::integer % 3 = 1 THEN 'rejected'
                  ELSE 'approved' END
WHERE p.id::text ~ '^30000000-2026-4000-8000-000000000[0-9]{3}$'
  AND NOT EXISTS (SELECT 1 FROM order_items oi WHERE oi.product_id = p.id);
SELECT status, COUNT(*) FROM products GROUP BY status ORDER BY status;
COMMIT;
