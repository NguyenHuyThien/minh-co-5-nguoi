-- Chỉ chạy trên DB demo đã có dữ liệu nền.
BEGIN;
CREATE TEMP TABLE samples ON COMMIT DROP AS
SELECT md5('orders-v1/'||m.id||'/'||n)::uuid id,m.id mid,m.address,
 (SELECT id FROM users WHERE role='customer' AND status='active' AND market_id=m.id ORDER BY id LIMIT 1) cid,
 (SELECT id FROM users WHERE role='shopper' AND status='active' AND market_id=m.id ORDER BY id LIMIT 1) sid,
 (SELECT id FROM users WHERE role='admin' AND status='active' ORDER BY id LIMIT 1) aid,
 timestamptz '2026-12-22 07:00:00+07'+(n/5)*interval '24 hours'+(n%5)*interval '2 hours' t,
 (ARRAY['pending','confirmed','preparing','ready','shopping','delivering','delivered','cancelled'])[1+n%8] st,
 p.*,1+n%2 qty
FROM markets m CROSS JOIN generate_series(0,44) n
LEFT JOIN LATERAL (
 SELECT x.id pid,x.stall_id,x.name,x.unit,x.price FROM products x JOIN stalls s ON s.id=x.stall_id
 WHERE s.market_id=m.id AND s.status='approved' AND x.status='approved' AND x.stock_quantity>=2
 ORDER BY md5(x.id::text||'/'||n) LIMIT 1
) p ON true WHERE m.status='active';
DO $$ BEGIN
 IF NOT EXISTS(SELECT FROM samples) OR EXISTS(SELECT FROM samples WHERE cid IS NULL OR sid IS NULL OR aid IS NULL OR pid IS NULL)
 THEN RAISE EXCEPTION 'Thiếu chợ, tài khoản hoặc sản phẩm phù hợp. Kiểm tra dữ liệu nền.'; END IF;
END $$;
CREATE TEMP TABLE added ON COMMIT DROP AS
WITH ins AS (
 INSERT INTO orders(id,market_id,customer_id,shopper_id,assigned_by,assigned_at,delivery_address,delivery_slot,
 subtotal,delivery_fee,total_amount,status,payment_status,cancellation_reason,created_at,updated_at,delivered_at,cancelled_at)
 SELECT id,mid,cid,CASE WHEN st NOT IN ('pending','cancelled') THEN sid END,
 CASE WHEN st NOT IN ('pending','cancelled') THEN aid END,
 CASE WHEN st NOT IN ('pending','cancelled') THEN t+interval '1 min' END,
 'Điểm giao '||(1+extract(hour from t AT TIME ZONE 'Asia/Ho_Chi_Minh')::int)||', '||address,t+interval '90 minutes',
 price*qty,15000,price*qty+15000,st,CASE WHEN st='delivered' THEN 'paid' ELSE 'unpaid' END,
 CASE WHEN st='cancelled' THEN 'Khách đổi giờ nhận hàng' END,t,
 t+CASE st WHEN 'pending' THEN 0 WHEN 'cancelled' THEN 5 WHEN 'confirmed' THEN 10 WHEN 'preparing' THEN 20
 WHEN 'ready' THEN 30 WHEN 'shopping' THEN 40 WHEN 'delivering' THEN 50 ELSE 60 END*interval '1 min',
 CASE WHEN st='delivered' THEN t+interval '60 min' END,CASE WHEN st='cancelled' THEN t+interval '5 min' END
 FROM samples ON CONFLICT(id) DO NOTHING RETURNING id
) SELECT samples.* FROM samples JOIN ins USING(id);
INSERT INTO order_items(order_id,market_id,product_id,stall_id,product_name,unit,unit_price,quantity,line_total)
 SELECT id,mid,pid,stall_id,name,unit,price,qty,price*qty FROM added;
WITH flow AS (
 SELECT *,CASE WHEN st='cancelled' THEN ARRAY['pending','cancelled'] ELSE
 ARRAY['pending','confirmed','preparing','ready','shopping','delivering','delivered'] END steps FROM added
)
INSERT INTO order_status_history(order_id,old_status,new_status,changed_by,created_at,note)
 SELECT id,steps[i-1],steps[i],CASE WHEN i=1 OR st='cancelled' THEN cid ELSE sid END,
 t+CASE WHEN steps[i]='cancelled' THEN 5 ELSE (i-1)*10 END*interval '1 minute',
 CASE WHEN steps[i]='cancelled' THEN 'Khách đổi giờ nhận hàng' END
 FROM flow CROSS JOIN LATERAL generate_series(1,array_position(steps,st)) i;
SELECT mid, count(*) AS added_orders FROM added GROUP BY mid;
COMMIT;
