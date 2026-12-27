BEGIN;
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
-- 1. CHỢ
INSERT INTO markets (id, name, address, description, latitude, longitude)
VALUES
('11111111-1111-1111-1111-111111111111',
 'Chợ Bến Thành', 'Đường Lê Lợi, Quận 1, TP. Hồ Chí Minh',
 'Chợ truyền thống nổi tiếng tại trung tâm TP. Hồ Chí Minh',
 10.7725, 106.6980),

('22222222-2222-2222-2222-222222222222',
 'Chợ Tân Định', 'Đường Hai Bà Trưng, Quận 1, TP. Hồ Chí Minh',
 'Chợ truyền thống Tân Định',
 10.7900, 106.6900),

('33333333-3333-3333-3333-333333333333',
 'Chợ Bình Tây', '57A Tháp Mười, Phường 2, Quận 6, TP. Hồ Chí Minh',
 'Chợ truyền thống Bình Tây tại Quận 6, TP. Hồ Chí Minh',
 NULL, NULL)
ON CONFLICT (id) DO UPDATE SET
 name = EXCLUDED.name,
 address = EXCLUDED.address,
 description = EXCLUDED.description,
 latitude = EXCLUDED.latitude,
 longitude = EXCLUDED.longitude;

-- Dùng trên DB thực hành sạch. Không xóa đơn, tài khoản hoặc sạp cũ.
DO $$ BEGIN
 IF EXISTS (SELECT FROM market_areas WHERE id='33333333-3333-3333-3333-333333333333')
 OR EXISTS (SELECT FROM stalls WHERE id='20000000-2026-4000-8000-000000000001') THEN
   RAISE EXCEPTION 'Phát hiện dữ liệu mẫu cũ. Hãy dùng database thực hành mới với schema.sql để tránh trộn hai bộ dữ liệu.';
 END IF;
END $$;

-- Mỗi nhóm bản ghi có một tiền tố UUID riêng. Giữ nguyên ID ba chợ.
CREATE TEMP TABLE cho ON COMMIT DROP AS
 SELECT m, ma, repeat(m::text,32)::uuid mid, duong FROM (VALUES
 (1,'BT','Lê Thánh Tôn, Quận 1'),(2,'TD','Trần Quang Khải, Quận 1'),
 (3,'BTY','Hậu Giang, Quận 6')) v(m,ma,duong);
CREATE OR REPLACE FUNCTION pg_temp.uid(k int,m int,n int) RETURNS uuid LANGUAGE sql STRICT IMMUTABLE AS $$
 SELECT ('ab26'||lpad(k::text,4,'0')||'-000'||m||'-4000-8000-'||lpad(n::text,12,'0'))::uuid
$$;

INSERT INTO market_areas(id,market_id,name,description,map_width,map_height)
 SELECT pg_temp.uid(1,m,a),mid,ten,'Khu '||chr(64+a)||' • '||ten,1000,800
 FROM cho CROSS JOIN (VALUES (1,'Rau củ'),(2,'Thịt cá'),(3,'Đồ gia dụng'),(4,'Đồ khô')) v(a,ten)
 ON CONFLICT(id) DO NOTHING;

-- Số điện thoại giả lập, tài khoản không dùng đăng nhập.
INSERT INTO users(id,market_id,full_name,email,password_hash,phone,role)
 SELECT pg_temp.uid(2,m,n),mid,
 (ARRAY['Nguyễn','Trần','Lê','Võ','Phạm','Đặng','Huỳnh'])[(n+m*2)%7+1]||' '||ten,
 lower(ma)||n||'@example.invalid','SEED_ONLY_NOT_LOGIN','000'||m||lpad(n::text,6,'0'),
 CASE WHEN n<=16 THEN 'merchant' WHEN n<=19 THEN 'shopper' WHEN n<=24 THEN 'customer' ELSE 'admin' END
 FROM cho CROSS JOIN unnest(ARRAY['Thị Lan','Văn Hòa','Mỹ Linh','Hữu Phước','Minh Tâm','Ngọc Hà',
 'Thanh Mai','Văn Lợi','Thu Hương','Quốc Bình','Thị Liên','Đức Hải','Kim Dung','Tấn Đạt','Bảo Châu','Hồng Anh',
 'Hoàng Long','Thùy Trang','Gia Huy','Minh Khang','Thảo Vy','Thanh Trúc','Hải Yến','Anh Tuấn','Bảo Ngọc'])
 WITH ORDINALITY v(ten,i) CROSS JOIN LATERAL (SELECT i::int n) x
 ON CONFLICT(id) DO NOTHING;

-- Mỗi khu 3 vị trí đã thuê. A05, B05 tạm khóa. Vị trí chưa thuê có owner_id NULL.
CREATE TEMP TABLE vitri ON COMMIT DROP AS
 SELECT *,pg_temp.uid(3,m,a*10+b) sid,pg_temp.uid(1,m,a) aid,chr(64+a)||'0'||b code,
 CASE WHEN b<=3 THEN CASE WHEN a=1 AND b=3 THEN 2 ELSE (a-1)*3+b END
      WHEN b=5 AND a<=2 THEN 12+a END chu
 FROM cho CROSS JOIN generate_series(1,4) a CROSS JOIN generate_series(1,5) b;
INSERT INTO stalls(id,market_id,area_id,stall_code,name,owner_id,contact_phone,map_x,map_y,status,rejection_reason)
 SELECT sid,mid,aid,code,CASE WHEN chu IS NULL THEN 'Vị trí '||code ELSE
 (ARRAY['Rau sạch','Thịt cá','Gia dụng','Đồ khô'])[a]||' '||split_part(u.full_name,' ',3)||' '||code END,
 u.id,u.phone,b*18-4,a*22-5,
 CASE WHEN chu IS NULL THEN 'pending' WHEN b=5 THEN 'locked' ELSE 'approved' END,
 CASE WHEN b=5 AND a<=2 THEN 'Cần bổ sung giấy xác nhận an toàn thực phẩm' END
 FROM vitri LEFT JOIN users u ON u.id=pg_temp.uid(2,m,chu)
 ON CONFLICT(id) DO NOTHING;

INSERT INTO merchant_violations(id,market_id,merchant_id,stall_id,reason,created_at)
 SELECT pg_temp.uid(4,m,a),mid,s.owner_id,sid,s.rejection_reason,now()-interval '2 days'
 FROM vitri JOIN stalls s ON s.id=sid WHERE b=5 AND a<=2 AND s.status='locked'
 ON CONFLICT(id) DO NOTHING;

INSERT INTO stall_applications(id,market_id,area_id,stall_id,applicant_id,requested_stall_name,
 business_description,contact_phone,status,admin_note,created_at,reviewed_at)
 SELECT pg_temp.uid(5,m,a*10+b),mid,aid,sid,u.id,coalesce(ten,s.name),'Kinh doanh '||lower(ar.name),u.phone,
 tt,lydo,now()-interval '10 days',CASE WHEN tt<>'pending' THEN now()-interval '8 days' END
 FROM vitri JOIN (VALUES
 ('A01',1,'approved',NULL,NULL),('B01',4,'approved',NULL,NULL),('C01',7,'approved',NULL,NULL),
 ('A04',15,'pending','Rau vườn Bảo Châu',NULL),('C04',16,'pending','Gia dụng Hồng Anh',NULL),
 ('D04',3,'rejected','Hạt khô Mỹ Linh','Thiếu chứng từ nguồn gốc hàng hóa')
 ) v(pos,n,tt,ten,lydo) ON code=pos
 JOIN users u ON u.id=pg_temp.uid(2,m,n) JOIN stalls s ON s.id=sid JOIN market_areas ar ON ar.id=aid
 WHERE NOT EXISTS (SELECT 1 FROM stall_applications prior WHERE prior.id=pg_temp.uid(5,m,a*10+b))
 ON CONFLICT(id) DO NOTHING;

-- 10 mặt hàng/khu. Dùng URL đầy đủ hoặc tên ảnh nguyên liệu trên Spoonacular.
CREATE TEMP TABLE hang ON COMMIT DROP AS
 SELECT m,mid,ma,sid,code,a,n,pg_temp.uid(6,m,a*10+n) pid,ten,dvt,gia+(m-1)*1000 gia_ban,anh
 FROM vitri JOIN (VALUES
 (1,1,'Cà rốt Đà Lạt','kg',28000,'carrots'),
 (1,2,'Dưa leo baby','kg',25000,'cucumber'),
 (1,3,'Cải bó xôi','bó',16000,'spinach'),
 (1,4,'Bắp cải trắng','kg',21000,'cabbage'),
 (1,5,'Bí đỏ hồ lô','kg',24000,'pumpkin'),
 (1,6,'Bông cải xanh','kg',48000,'broccoli'),
 (1,7,'Tỏi khô','kg',75000,'garlic'),
 (1,8,'Cà tím','kg',27000,'eggplant'),
 (1,9,'Bí ngòi xanh','kg',32000,'zucchini'),
 (1,10,'Hành tây tím','kg',39000,'red-onion'),
 (2,1,'Tôm thẻ tươi','kg',165000,'shrimp'),
 (2,2,'Ức gà phi lê','kg',82000,'chicken-breasts'),
 (2,3,'Sườn cốt lết','kg',125000,'pork-chops'),
 (2,4,'Cá hồi phi lê','kg',385000,'salmon'),
 (2,5,'Gà ta làm sạch 1,3 kg','con',155000,'whole-chicken'),
 (2,6,'Trứng gà 10 quả','vỉ',32000,'egg'),
 (2,7,'Cua thịt 350 g','con',132000,'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/catalog/30000000-2026-4000-8000-000000000021-123cec1e.png'),
 (2,8,'Mực ống','kg',215000,'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/catalog/30000000-2026-4000-8000-000000000017-0d07795b.webp'),
 (2,9,'Cá rô phi','kg',56000,'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/catalog/30000000-2026-4000-8000-000000000002-c22fc151.jpg'),
 (2,10,'Thăn bò','kg',265000,'beef-tenderloin'),
 (3,1,'Dao thái inox','cái',65000,'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/catalog/30000000-2026-4000-8000-000000000094-36456063.jpg'),
 (3,2,'Muỗng inox','cái',9000,'https://cdn.karaca.com/rcman/cw695h695q90gm/image/shopify_images/7209124/11-7209124.jpg'),
 (3,3,'Đũa tre 10 đôi','bộ',32000,'https://mumuso.co.in/cdn/shop/files/Natural-Bamboo-Chopsticks-10-Pairs-Mumuso-5463.jpg?v=1706804079&width=1500'),
 (3,4,'Tô sứ trắng','cái',24000,'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/catalog/30000000-2026-4000-8000-000000000099-a3451c55.jpg'),
 (3,5,'Chổi quét nhà','cây',44000,'https://sudospaces.com/super-mro/2023/11/choi-dot-choi-chit.jpg'),
 (3,6,'Miếng rửa chén','cái',7000,'https://mp-sellers-files.danubehome.com/sellers/AL-KHARJI/pi/179900022213/image_1695314222357.jpeg'),
 (3,7,'Xô nhựa 10 lít','cái',36000,'https://cdn.bmstores.co.uk/images/hpcProductImage/imgFull/303226-10lt-Red-Bucket1.jpg'),
 (3,8,'Xà phòng 90 g','bánh',15000,'https://www.restockit.com/cdn/shop/files/1064217385.jpg?v=1716087820'),
 (3,9,'Giấy vệ sinh','cuộn',8000,'https://assets.superwarehouse.com/image/cache/data/product_alt/70630-850x850-0.JPG'),
 (3,10,'Ấm trà gốm','cái',95000,'https://img.muji.net/img/item/4550512052296_1260.jpg'),
 (4,1,'Đậu phộng nhân','kg',58000,'peanuts'),
 (4,2,'Hạt điều rang 250 g','hộp',79000,'cashews'),
 (4,3,'Đậu đen xanh lòng','kg',68000,'black-beans'),
 (4,4,'Nho khô 200 g','gói',52000,'raisins'),
 (4,5,'Bột mì đa dụng','kg',29000,'flour'),
 (4,6,'Nui ống 400 g','gói',26000,'macaroni'),
 (4,7,'Hạnh nhân 200 g','gói',75000,'almonds'),
 (4,8,'Muối tinh','kg',12000,'salt'),
 (4,9,'Hạt chia 250 g','gói',69000,'chia-seeds'),
 (4,10,'Óc chó tách vỏ 200 g','gói',92000,'walnuts')
 ) v(k,n,ten,dvt,gia,anh) ON a=k AND b=1+(n-1)%3;
INSERT INTO products(id,stall_id,product_code,name,unit,price,image_url,stock_quantity,status,rejection_reason)
 SELECT pid,sid,ma||'-'||code||'-'||lpad(((n-1)/3+1)::text,2,'0'),ten,dvt,gia_ban,
 CASE WHEN anh LIKE 'https://%' THEN anh
 ELSE 'https://img.spoonacular.com/ingredients_250x250/'||anh||'.jpg' END,
 8+(n*a+m)%28,CASE WHEN n<=7 THEN 'approved' WHEN n<=9 THEN 'pending' ELSE 'rejected' END,
 CASE WHEN n=10 THEN (ARRAY['Thiếu thông tin vùng trồng','Thiếu chứng từ kiểm dịch','Thiếu thông tin nhà sản xuất','Chưa ghi hạn sử dụng'])[a] END
 FROM hang
 ON CONFLICT(id) DO UPDATE SET image_url = EXCLUDED.image_url
 WHERE products.product_code = EXCLUDED.product_code
   AND products.name = EXCLUDED.name
   AND (NULLIF(btrim(products.image_url), '') IS NULL
        OR products.image_url LIKE 'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/%.png');
INSERT INTO price_history(id,product_id,old_price,new_price,changed_by,effective_at)
 SELECT pg_temp.uid(7,m,a),pid,gia_ban+2000,gia_ban,s.owner_id,now()-interval '7 days'
 FROM hang JOIN stalls s ON s.id=sid WHERE n=1 ON CONFLICT(id) DO NOTHING;

-- 40 đơn, 10 đơn mỗi trạng thái, 2 dòng mỗi đơn.
CREATE TEMP TABLE don ON COMMIT DROP AS
 SELECT *,pg_temp.uid(8,m,i) oid,pg_temp.uid(2,m,20+i%5) kh,
 CASE WHEN i%4 IN (1,2) THEN pg_temp.uid(2,m,17+((i-1)/3)%3) END ship,
 (ARRAY['pending','preparing','completed','cancelled'])[i%4+1] tt,
 CASE WHEN i%4=3 THEN (ARRAY['Khách đổi địa chỉ ngoài phạm vi giao','Khách đặt trùng đơn','Khách không thể nhận đúng giờ'])[i/4%3+1] END lydo,
 now()-CASE WHEN i%4<2 THEN i*interval '1 minute' ELSE (i+12)*interval '2 hours' END luc
 FROM cho JOIN generate_series(1,40) i ON m=1+(i-1)%3;
CREATE TEMP TABLE dong ON COMMIT DROP AS
 SELECT d.oid,d.i,d.m,d.mid,j,h.pid,h.sid,h.ten,h.dvt,h.gia_ban,1+(i+j)%2 sl
 FROM don d CROSS JOIN generate_series(1,2) j JOIN hang h
 ON h.m=d.m AND h.a=1+(i/3+j-1)%4 AND h.n=1+(i+j*3)%7;
INSERT INTO orders(id,market_id,customer_id,shopper_id,assigned_by,delivery_address,delivery_note,delivery_slot,
 subtotal,delivery_fee,total_amount,payment_status,status,cancellation_reason,created_at,updated_at)
 SELECT oid,mid,kh,ship,CASE WHEN ship IS NOT NULL THEN pg_temp.uid(2,m,25) END,
 (18+i*3)||' '||duong||', TP. Hồ Chí Minh',CASE WHEN i%2=0 THEN 'Gọi trước khi đến' ELSE 'Giao tại cổng chính' END,
 luc+interval '90 min',tien,15000,tien+15000,CASE WHEN tt='completed' THEN 'paid' ELSE 'pending' END,tt,lydo,luc,
 luc+CASE tt WHEN 'completed' THEN interval '75 min' WHEN 'cancelled' THEN interval '10 min'
 WHEN 'preparing' THEN interval '1 min' ELSE interval '0' END
 FROM don JOIN (SELECT oid,sum(gia_ban*sl) tien FROM dong GROUP BY oid) t USING(oid)
 ON CONFLICT(id) DO NOTHING;
INSERT INTO order_items(id,order_id,market_id,product_id,stall_id,product_name,unit,unit_price,quantity,line_total)
 SELECT pg_temp.uid(9,m,i*10+j),oid,mid,pid,sid,ten,dvt,gia_ban,sl,gia_ban*sl FROM dong
 ON CONFLICT(id) DO NOTHING;
INSERT INTO order_status_history(id,order_id,old_status,new_status,changed_by,note,created_at)
 SELECT pg_temp.uid(10,m,i*10+step),oid,lag(st) OVER(PARTITION BY oid ORDER BY step),st,
 CASE WHEN step=1 OR st='cancelled' THEN kh ELSE ship END,CASE WHEN st='cancelled' THEN lydo END,
 luc+mins*interval '1 min'
 FROM don CROSS JOIN (VALUES (1,'pending',0),(2,'preparing',1),(3,'delivering',40),(4,'completed',75),(5,'cancelled',10)) v(step,st,mins)
 WHERE step=1 OR step=2 AND ship IS NOT NULL OR step IN (3,4) AND tt='completed' OR step=5 AND tt='cancelled'
 ON CONFLICT(id) DO NOTHING;

-- Chỉ lập khiếu nại cho đơn đã giao hoặc bị hủy. Chợ xác định qua orders.
WITH ds AS (
 SELECT *,row_number() OVER(PARTITION BY m ORDER BY i)::int rn FROM don WHERE tt IN ('completed','cancelled')
)
INSERT INTO complaints(id,order_id,customer_id,title,content,status,admin_response,handled_by,resolution_method,created_at,processed_at,resolved_at)
 SELECT pg_temp.uid(11,m,rn),oid,kh,
 CASE WHEN tt='cancelled' THEN 'Kiểm tra hủy đơn' ELSE 'Kiểm tra giao nhận' END,
 CASE WHEN tt='cancelled' THEN 'Nhờ kiểm tra lý do hủy và phí của đơn.' ELSE 'Nhờ đối chiếu số lượng hàng giao với hóa đơn.' END,
 CASE WHEN rn<=2 THEN 'pending' WHEN rn<=4 THEN 'resolved' ELSE 'rejected' END,
 CASE WHEN rn BETWEEN 3 AND 4 THEN CASE WHEN tt='cancelled' THEN 'Đã xác nhận đơn hủy không thu phí.' ELSE 'Đã giao bù phần hàng thiếu.' END
 WHEN rn=5 THEN CASE WHEN tt='cancelled' THEN 'Đơn được hủy theo yêu cầu đã xác nhận của khách.' ELSE 'Biên nhận và ảnh giao hàng xác nhận đủ số lượng.' END END,
 CASE WHEN rn>2 THEN pg_temp.uid(2,m,25) END,
 CASE WHEN rn BETWEEN 3 AND 4 THEN CASE WHEN tt='cancelled' THEN 'Đối soát phí' ELSE 'Giao bù' END END,
 luc+interval '2 hours',CASE WHEN rn>2 THEN luc+interval '3 hours' END,
 CASE WHEN rn BETWEEN 3 AND 4 THEN luc+interval '4 hours' END
 FROM ds WHERE rn<=5 ON CONFLICT(id) DO NOTHING;
COMMIT;
