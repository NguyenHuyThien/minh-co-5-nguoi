BEGIN;
-- 0. NGUOI DUNG MAU
INSERT INTO users (
    id, full_name, email, password_hash, role
)
VALUES
(
    'aaaaaaaa-1111-1111-1111-111111111111',
    'Nguoi dang ky mau',
    'applicant@example.com',
    'SEED_ONLY_NOT_LOGIN',
    'merchant'
),
(
    'cccccccc-1111-1111-1111-111111111111',
    'Khach hang mau',
    'customer@example.com',
    'SEED_ONLY_NOT_LOGIN',
    'customer'
)
ON CONFLICT (id) DO UPDATE SET
    full_name = EXCLUDED.full_name,
    email = EXCLUDED.email,
    role = EXCLUDED.role;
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

-- 2. KHU VỰC
INSERT INTO market_areas (id, market_id, name, description, map_width, map_height)
VALUES
('33333333-3333-3333-3333-333333333333',
 '11111111-1111-1111-1111-111111111111',
 'Khu thực phẩm', 'Khu bán thực phẩm tươi sống', 1000, 800),

('44444444-4444-4444-4444-444444444444',
 '11111111-1111-1111-1111-111111111111',
 'Khu rau củ', 'Khu bán rau củ quả', 1000, 800),

('55555555-5555-5555-5555-555555555555',
 '22222222-2222-2222-2222-222222222222',
 'Khu hàng tiêu dùng', 'Khu bán hàng tiêu dùng', 800, 600)
ON CONFLICT (id) DO UPDATE SET
 name = EXCLUDED.name,
 description = EXCLUDED.description,
 map_width = EXCLUDED.map_width,
 map_height = EXCLUDED.map_height;

-- 3. SẠP
INSERT INTO stalls (
 id, market_id, area_id, stall_code, name,
 description, map_x, map_y, status
)
VALUES
('66666666-6666-6666-6666-666666666666',
 '11111111-1111-1111-1111-111111111111',
 '33333333-3333-3333-3333-333333333333',
 'A01', 'Sạp thịt tươi', 'Chuyên bán các loại thịt', 20, 30, 'approved'),

('77777777-7777-7777-7777-777777777777',
 '11111111-1111-1111-1111-111111111111',
 '44444444-4444-4444-4444-444444444444',
 'B01', 'Sạp rau sạch', 'Chuyên bán rau củ quả', 50, 40, 'approved'),

('88888888-8888-8888-8888-888888888888',
 '22222222-2222-2222-2222-222222222222',
 '55555555-5555-5555-5555-555555555555',
 'C01', 'Sạp đồ gia dụng', 'Đồ dùng gia đình', 30, 50, 'pending')
ON CONFLICT (id) DO UPDATE SET
 name = EXCLUDED.name,
 description = EXCLUDED.description,
 stall_code = EXCLUDED.stall_code,
 map_x = EXCLUDED.map_x,
 map_y = EXCLUDED.map_y,
 status = EXCLUDED.status;

-- 4. SẢN PHẨM
INSERT INTO products (
 id, stall_id, name, description, price,
 unit, stock_quantity, status
)
VALUES
('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
 '66666666-6666-6666-6666-666666666666',
 'Thịt heo ba rọi', 'Thịt heo tươi ngon', 150000, 'kg', 20, 'approved'),

('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
 '66666666-6666-6666-6666-666666666666',
 'Thịt heo nạc', 'Thịt heo nạc tươi', 130000, 'kg', 15, 'approved'),

('cccccccc-cccc-cccc-cccc-cccccccccccc',
 '77777777-7777-7777-7777-777777777777',
 'Rau muống', 'Rau muống tươi', 15000, 'bó', 50, 'approved'),

('dddddddd-dddd-dddd-dddd-dddddddddddd',
 '77777777-7777-7777-7777-777777777777',
 'Cà chua', 'Cà chua tươi', 25000, 'kg', 30, 'approved'),

('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee',
 '88888888-8888-8888-8888-888888888888',
 'Nồi inox', 'Nồi inox dùng trong gia đình', 180000, 'cái', 10, 'pending')
ON CONFLICT (id) DO UPDATE SET
 name = EXCLUDED.name,
 description = EXCLUDED.description,
 price = EXCLUDED.price,
 unit = EXCLUDED.unit,
 stock_quantity = EXCLUDED.stock_quantity,
 status = EXCLUDED.status;

-- 5. ĐƠN ĐĂNG KÝ SẠP
INSERT INTO stall_applications (
 id, market_id, area_id, applicant_id,
 requested_stall_name, business_description,
 contact_phone, status
)
VALUES (
 '99999999-9999-9999-9999-999999999999',
 '11111111-1111-1111-1111-111111111111',
 '33333333-3333-3333-3333-333333333333',
 'aaaaaaaa-1111-1111-1111-111111111111',
 'Sạp trái cây tươi',
 'Đăng ký kinh doanh trái cây',
 '0900000001',
 'pending'
)
ON CONFLICT (id) DO UPDATE SET
 requested_stall_name = EXCLUDED.requested_stall_name,
 business_description = EXCLUDED.business_description,
 contact_phone = EXCLUDED.contact_phone,
 status = EXCLUDED.status;

-- 6. ĐƠN HÀNG
INSERT INTO orders (
 id, market_id, customer_id, delivery_address,
 delivery_note, subtotal, delivery_fee,
 total_amount, status
)
VALUES (
 'bbbbbbbb-1111-1111-1111-111111111111',
 '11111111-1111-1111-1111-111111111111',
 'cccccccc-1111-1111-1111-111111111111',
 '123 Nguyễn Trãi, Quận 1, TP. Hồ Chí Minh',
 'Giao hàng trong giờ hành chính',
 180000, 15000, 195000, 'pending'
)
ON CONFLICT (id) DO UPDATE SET
 delivery_address = EXCLUDED.delivery_address,
 delivery_note = EXCLUDED.delivery_note,
 subtotal = EXCLUDED.subtotal,
 delivery_fee = EXCLUDED.delivery_fee,
 total_amount = EXCLUDED.total_amount,
 status = EXCLUDED.status;

-- 7. CHI TIẾT ĐƠN HÀNG
INSERT INTO order_items (
 id, order_id, market_id, product_id, stall_id,
 product_name, unit, unit_price, quantity, note, line_total
)
VALUES
('dddddddd-1111-1111-1111-111111111111',
 'bbbbbbbb-1111-1111-1111-111111111111',
 '11111111-1111-1111-1111-111111111111',
 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
 '66666666-6666-6666-6666-666666666666',
 'Thịt heo ba rọi', 'kg', 150000, 1, 'Cắt mỏng', 150000),

('eeeeeeee-1111-1111-1111-111111111111',
 'bbbbbbbb-1111-1111-1111-111111111111',
 '11111111-1111-1111-1111-111111111111',
 'cccccccc-cccc-cccc-cccc-cccccccccccc',
 '77777777-7777-7777-7777-777777777777',
 'Rau muống', 'bó', 15000, 2, 'Chọn rau tươi', 30000)
ON CONFLICT (id) DO UPDATE SET
 market_id = EXCLUDED.market_id,
 product_name = EXCLUDED.product_name,
 unit = EXCLUDED.unit,
 unit_price = EXCLUDED.unit_price,
 quantity = EXCLUDED.quantity,
 note = EXCLUDED.note,
 line_total = EXCLUDED.line_total;

-- 8. KHIẾU NẠI
INSERT INTO complaints (
 id, order_id, customer_id, title, content, status
)
VALUES (
 'ffffffff-1111-1111-1111-111111111111',
 'bbbbbbbb-1111-1111-1111-111111111111',
 'cccccccc-1111-1111-1111-111111111111',
 'Thiếu sản phẩm',
 'Đơn hàng bị thiếu một sản phẩm',
 'pending'
)
ON CONFLICT (id) DO UPDATE SET
 title = EXCLUDED.title,
 content = EXCLUDED.content,
 status = EXCLUDED.status;

-- 9. HÌNH ẢNH KHIẾU NẠI
INSERT INTO complaint_images (
 id, complaint_id, image_url
)
VALUES (
 '12121212-1212-1212-1212-121212121212',
 'ffffffff-1111-1111-1111-111111111111',
 'https://placehold.co/600x400?text=Sample+Complaint+Image'
)
ON CONFLICT (id) DO UPDATE SET
 image_url = EXCLUDED.image_url;

-- 10. LỊCH SỬ TRẠNG THÁI ĐƠN HÀNG
INSERT INTO order_status_history (
 id, order_id, old_status, new_status, note
)
VALUES (
 '13131313-1313-1313-1313-131313131313',
 'bbbbbbbb-1111-1111-1111-111111111111',
 NULL,
 'pending',
 'Đơn hàng được tạo'
)
ON CONFLICT (id) DO UPDATE SET
 old_status = EXCLUDED.old_status,
 new_status = EXCLUDED.new_status,
 note = EXCLUDED.note;


-- 11. LICH SU GIA MAU
INSERT INTO price_history (id, product_id, old_price, new_price, effective_at)
VALUES (
 '14141414-1414-1414-1414-141414141414',
 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
 140000, 150000, NOW()
)
ON CONFLICT (id) DO UPDATE SET
 old_price = EXCLUDED.old_price,
 new_price = EXCLUDED.new_price,
 effective_at = EXCLUDED.effective_at;


-- 12. DU LIEU DEMO BO SUNG (ID co dinh, chay lai khong tao ban ghi trung)
INSERT INTO market_areas (id,market_id,name,description,map_width,map_height) VALUES
('10000000-2026-4000-8000-000000000001', '22222222-2222-2222-2222-222222222222', 'Khu rau củ quả', 'Khu thực phẩm tươi', 800, 600),
('10000000-2026-4000-8000-000000000002', '33333333-3333-3333-3333-333333333333', 'Khu thực phẩm', 'Khu thực phẩm tươi', 1000, 800),
('10000000-2026-4000-8000-000000000003', '33333333-3333-3333-3333-333333333333', 'Khu hàng tiêu dùng', 'Khu đồ dùng và hàng khô', 1000, 800)
ON CONFLICT (id) DO NOTHING;
INSERT INTO stalls (id,market_id,area_id,stall_code,name,description,map_x,map_y,status) VALUES
('20000000-2026-4000-8000-000000000001', '11111111-1111-1111-1111-111111111111', '33333333-3333-3333-3333-333333333333', 'DEMO-01', 'Sạp cá tươi', 'Gian hàng mẫu Sạp cá tươi', 10, 15, 'approved'),
('20000000-2026-4000-8000-000000000002', '11111111-1111-1111-1111-111111111111', '33333333-3333-3333-3333-333333333333', 'DEMO-02', 'Sạp gia cầm', 'Gian hàng mẫu Sạp gia cầm', 20, 27, 'approved'),
('20000000-2026-4000-8000-000000000003', '11111111-1111-1111-1111-111111111111', '33333333-3333-3333-3333-333333333333', 'DEMO-03', 'Sạp hải sản', 'Gian hàng mẫu Sạp hải sản', 30, 39, 'approved'),
('20000000-2026-4000-8000-000000000004', '11111111-1111-1111-1111-111111111111', '44444444-4444-4444-4444-444444444444', 'DEMO-04', 'Sạp củ quả', 'Gian hàng mẫu Sạp củ quả', 40, 51, 'approved'),
('20000000-2026-4000-8000-000000000005', '11111111-1111-1111-1111-111111111111', '44444444-4444-4444-4444-444444444444', 'DEMO-05', 'Sạp rau xanh', 'Gian hàng mẫu Sạp rau xanh', 50, 63, 'approved'),
('20000000-2026-4000-8000-000000000006', '11111111-1111-1111-1111-111111111111', '44444444-4444-4444-4444-444444444444', 'DEMO-06', 'Sạp trái cây', 'Gian hàng mẫu Sạp trái cây', 60, 75, 'approved'),
('20000000-2026-4000-8000-000000000007', '22222222-2222-2222-2222-222222222222', '55555555-5555-5555-5555-555555555555', 'DEMO-07', 'Sạp gia vị', 'Gian hàng mẫu Sạp gia vị', 70, 15, 'approved'),
('20000000-2026-4000-8000-000000000008', '22222222-2222-2222-2222-222222222222', '55555555-5555-5555-5555-555555555555', 'DEMO-08', 'Sạp đồ khô', 'Gian hàng mẫu Sạp đồ khô', 80, 27, 'approved'),
('20000000-2026-4000-8000-000000000009', '22222222-2222-2222-2222-222222222222', '55555555-5555-5555-5555-555555555555', 'DEMO-09', 'Sạp gạo đậu', 'Gian hàng mẫu Sạp gạo đậu', 10, 39, 'approved'),
('20000000-2026-4000-8000-000000000010', '22222222-2222-2222-2222-222222222222', '10000000-2026-4000-8000-000000000001', 'DEMO-10', 'Sạp trái cây Tân Định', 'Gian hàng mẫu Sạp trái cây Tân Định', 20, 51, 'approved'),
('20000000-2026-4000-8000-000000000011', '22222222-2222-2222-2222-222222222222', '10000000-2026-4000-8000-000000000001', 'DEMO-11', 'Sạp rau củ Tân Định', 'Gian hàng mẫu Sạp rau củ Tân Định', 30, 63, 'approved'),
('20000000-2026-4000-8000-000000000012', '33333333-3333-3333-3333-333333333333', '10000000-2026-4000-8000-000000000002', 'DEMO-12', 'Sạp thực phẩm Bình Tây', 'Gian hàng mẫu Sạp thực phẩm Bình Tây', 40, 75, 'approved'),
('20000000-2026-4000-8000-000000000013', '33333333-3333-3333-3333-333333333333', '10000000-2026-4000-8000-000000000002', 'DEMO-13', 'Sạp rau Bình Tây', 'Gian hàng mẫu Sạp rau Bình Tây', 50, 15, 'approved'),
('20000000-2026-4000-8000-000000000014', '33333333-3333-3333-3333-333333333333', '10000000-2026-4000-8000-000000000003', 'DEMO-14', 'Sạp đồ bếp', 'Gian hàng mẫu Sạp đồ bếp', 60, 27, 'approved'),
('20000000-2026-4000-8000-000000000015', '33333333-3333-3333-3333-333333333333', '10000000-2026-4000-8000-000000000003', 'DEMO-15', 'Sạp đồ dùng gia đình', 'Gian hàng mẫu Sạp đồ dùng gia đình', 70, 39, 'approved'),
('20000000-2026-4000-8000-000000000016', '33333333-3333-3333-3333-333333333333', '10000000-2026-4000-8000-000000000003', 'DEMO-16', 'Sạp thực phẩm đóng gói', 'Gian hàng mẫu Sạp thực phẩm đóng gói', 80, 51, 'approved'),
('20000000-2026-4000-8000-000000000017', '33333333-3333-3333-3333-333333333333', '10000000-2026-4000-8000-000000000003', 'DEMO-17', 'Sạp vệ sinh gia đình', 'Gian hàng mẫu Sạp vệ sinh gia đình', 10, 63, 'approved')
ON CONFLICT (id) DO NOTHING;
INSERT INTO products (id,stall_id,name,description,price,unit,stock_quantity,status) VALUES
('30000000-2026-4000-8000-000000000001', '20000000-2026-4000-8000-000000000001', 'Cá lóc', 'Cá lóc - dữ liệu minh họa', 65000, 'kg', 30, 'approved'),
('30000000-2026-4000-8000-000000000002', '20000000-2026-4000-8000-000000000001', 'Cá rô phi', 'Cá rô phi - dữ liệu minh họa', 70000, 'kg', 35, 'approved'),
('30000000-2026-4000-8000-000000000003', '20000000-2026-4000-8000-000000000001', 'Cá basa', 'Cá basa - dữ liệu minh họa', 75000, 'kg', 40, 'approved'),
('30000000-2026-4000-8000-000000000004', '20000000-2026-4000-8000-000000000001', 'Cá thu', 'Cá thu - dữ liệu minh họa', 80000, 'kg', 45, 'approved'),
('30000000-2026-4000-8000-000000000005', '20000000-2026-4000-8000-000000000001', 'Cá diêu hồng', 'Cá diêu hồng - dữ liệu minh họa', 85000, 'kg', 50, 'approved'),
('30000000-2026-4000-8000-000000000006', '20000000-2026-4000-8000-000000000001', 'Cá trê', 'Cá trê - dữ liệu minh họa', 90000, 'kg', 55, 'approved'),
('30000000-2026-4000-8000-000000000007', '20000000-2026-4000-8000-000000000001', 'Cá nục', 'Cá nục - dữ liệu minh họa', 95000, 'kg', 60, 'approved'),
('30000000-2026-4000-8000-000000000008', '20000000-2026-4000-8000-000000000002', 'Ức gà', 'Ức gà - dữ liệu minh họa', 65000, 'kg', 30, 'approved'),
('30000000-2026-4000-8000-000000000009', '20000000-2026-4000-8000-000000000002', 'Đùi gà', 'Đùi gà - dữ liệu minh họa', 70000, 'kg', 35, 'approved'),
('30000000-2026-4000-8000-000000000010', '20000000-2026-4000-8000-000000000002', 'Cánh gà', 'Cánh gà - dữ liệu minh họa', 75000, 'kg', 40, 'approved'),
('30000000-2026-4000-8000-000000000011', '20000000-2026-4000-8000-000000000002', 'Gà nguyên con', 'Gà nguyên con - dữ liệu minh họa', 80000, 'kg', 45, 'approved'),
('30000000-2026-4000-8000-000000000012', '20000000-2026-4000-8000-000000000002', 'Thịt vịt', 'Thịt vịt - dữ liệu minh họa', 85000, 'kg', 50, 'approved'),
('30000000-2026-4000-8000-000000000013', '20000000-2026-4000-8000-000000000002', 'Mề gà', 'Mề gà - dữ liệu minh họa', 90000, 'kg', 55, 'approved'),
('30000000-2026-4000-8000-000000000014', '20000000-2026-4000-8000-000000000002', 'Gan gà', 'Gan gà - dữ liệu minh họa', 95000, 'kg', 60, 'approved'),
('30000000-2026-4000-8000-000000000015', '20000000-2026-4000-8000-000000000003', 'Tôm sú', 'Tôm sú - dữ liệu minh họa', 65000, 'kg', 30, 'approved'),
('30000000-2026-4000-8000-000000000016', '20000000-2026-4000-8000-000000000003', 'Tôm thẻ', 'Tôm thẻ - dữ liệu minh họa', 70000, 'kg', 35, 'approved'),
('30000000-2026-4000-8000-000000000017', '20000000-2026-4000-8000-000000000003', 'Mực ống', 'Mực ống - dữ liệu minh họa', 75000, 'kg', 40, 'approved'),
('30000000-2026-4000-8000-000000000018', '20000000-2026-4000-8000-000000000003', 'Bạch tuộc', 'Bạch tuộc - dữ liệu minh họa', 80000, 'kg', 45, 'approved'),
('30000000-2026-4000-8000-000000000019', '20000000-2026-4000-8000-000000000003', 'Nghêu', 'Nghêu - dữ liệu minh họa', 85000, 'kg', 50, 'approved'),
('30000000-2026-4000-8000-000000000020', '20000000-2026-4000-8000-000000000003', 'Sò huyết', 'Sò huyết - dữ liệu minh họa', 90000, 'kg', 55, 'approved'),
('30000000-2026-4000-8000-000000000021', '20000000-2026-4000-8000-000000000003', 'Cua biển', 'Cua biển - dữ liệu minh họa', 95000, 'kg', 60, 'approved'),
('30000000-2026-4000-8000-000000000022', '20000000-2026-4000-8000-000000000004', 'Cà rốt', 'Cà rốt - dữ liệu minh họa', 12000, 'kg', 30, 'approved'),
('30000000-2026-4000-8000-000000000023', '20000000-2026-4000-8000-000000000004', 'Khoai tây', 'Khoai tây - dữ liệu minh họa', 17000, 'kg', 35, 'approved'),
('30000000-2026-4000-8000-000000000024', '20000000-2026-4000-8000-000000000004', 'Khoai lang', 'Khoai lang - dữ liệu minh họa', 22000, 'kg', 40, 'approved'),
('30000000-2026-4000-8000-000000000025', '20000000-2026-4000-8000-000000000004', 'Bí đỏ', 'Bí đỏ - dữ liệu minh họa', 27000, 'kg', 45, 'approved'),
('30000000-2026-4000-8000-000000000026', '20000000-2026-4000-8000-000000000004', 'Củ cải trắng', 'Củ cải trắng - dữ liệu minh họa', 32000, 'kg', 50, 'approved'),
('30000000-2026-4000-8000-000000000027', '20000000-2026-4000-8000-000000000004', 'Hành tây', 'Hành tây - dữ liệu minh họa', 37000, 'kg', 55, 'approved'),
('30000000-2026-4000-8000-000000000028', '20000000-2026-4000-8000-000000000004', 'Su hào', 'Su hào - dữ liệu minh họa', 42000, 'kg', 60, 'approved'),
('30000000-2026-4000-8000-000000000029', '20000000-2026-4000-8000-000000000005', 'Cải ngọt', 'Cải ngọt - dữ liệu minh họa', 12000, 'bó', 30, 'approved'),
('30000000-2026-4000-8000-000000000030', '20000000-2026-4000-8000-000000000005', 'Cải thìa', 'Cải thìa - dữ liệu minh họa', 17000, 'bó', 35, 'approved'),
('30000000-2026-4000-8000-000000000031', '20000000-2026-4000-8000-000000000005', 'Cải xanh', 'Cải xanh - dữ liệu minh họa', 22000, 'bó', 40, 'approved'),
('30000000-2026-4000-8000-000000000032', '20000000-2026-4000-8000-000000000005', 'Rau dền', 'Rau dền - dữ liệu minh họa', 27000, 'bó', 45, 'approved'),
('30000000-2026-4000-8000-000000000033', '20000000-2026-4000-8000-000000000005', 'Mồng tơi', 'Mồng tơi - dữ liệu minh họa', 32000, 'bó', 50, 'approved'),
('30000000-2026-4000-8000-000000000034', '20000000-2026-4000-8000-000000000005', 'Rau ngót', 'Rau ngót - dữ liệu minh họa', 37000, 'bó', 55, 'approved'),
('30000000-2026-4000-8000-000000000035', '20000000-2026-4000-8000-000000000005', 'Rau cải cúc', 'Rau cải cúc - dữ liệu minh họa', 42000, 'bó', 60, 'approved'),
('30000000-2026-4000-8000-000000000036', '20000000-2026-4000-8000-000000000006', 'Chuối', 'Chuối - dữ liệu minh họa', 12000, 'kg', 30, 'approved'),
('30000000-2026-4000-8000-000000000037', '20000000-2026-4000-8000-000000000006', 'Cam', 'Cam - dữ liệu minh họa', 17000, 'kg', 35, 'approved'),
('30000000-2026-4000-8000-000000000038', '20000000-2026-4000-8000-000000000006', 'Ổi', 'Ổi - dữ liệu minh họa', 22000, 'kg', 40, 'approved'),
('30000000-2026-4000-8000-000000000039', '20000000-2026-4000-8000-000000000006', 'Xoài', 'Xoài - dữ liệu minh họa', 27000, 'kg', 45, 'approved'),
('30000000-2026-4000-8000-000000000040', '20000000-2026-4000-8000-000000000006', 'Táo', 'Táo - dữ liệu minh họa', 32000, 'kg', 50, 'approved'),
('30000000-2026-4000-8000-000000000041', '20000000-2026-4000-8000-000000000006', 'Lê', 'Lê - dữ liệu minh họa', 37000, 'kg', 55, 'approved'),
('30000000-2026-4000-8000-000000000042', '20000000-2026-4000-8000-000000000006', 'Thanh long', 'Thanh long - dữ liệu minh họa', 42000, 'kg', 60, 'approved'),
('30000000-2026-4000-8000-000000000043', '20000000-2026-4000-8000-000000000007', 'Muối', 'Muối - dữ liệu minh họa', 15000, 'gói', 30, 'approved'),
('30000000-2026-4000-8000-000000000044', '20000000-2026-4000-8000-000000000007', 'Đường', 'Đường - dữ liệu minh họa', 20000, 'gói', 35, 'approved'),
('30000000-2026-4000-8000-000000000045', '20000000-2026-4000-8000-000000000007', 'Tiêu xay', 'Tiêu xay - dữ liệu minh họa', 25000, 'gói', 40, 'approved'),
('30000000-2026-4000-8000-000000000046', '20000000-2026-4000-8000-000000000007', 'Bột ngọt', 'Bột ngọt - dữ liệu minh họa', 30000, 'gói', 45, 'approved'),
('30000000-2026-4000-8000-000000000047', '20000000-2026-4000-8000-000000000007', 'Bột nghệ', 'Bột nghệ - dữ liệu minh họa', 35000, 'gói', 50, 'approved'),
('30000000-2026-4000-8000-000000000048', '20000000-2026-4000-8000-000000000007', 'Bột quế', 'Bột quế - dữ liệu minh họa', 40000, 'gói', 55, 'approved'),
('30000000-2026-4000-8000-000000000049', '20000000-2026-4000-8000-000000000007', 'Hạt nêm', 'Hạt nêm - dữ liệu minh họa', 45000, 'gói', 60, 'approved'),
('30000000-2026-4000-8000-000000000050', '20000000-2026-4000-8000-000000000008', 'Miến dong', 'Miến dong - dữ liệu minh họa', 15000, 'gói', 30, 'approved'),
('30000000-2026-4000-8000-000000000051', '20000000-2026-4000-8000-000000000008', 'Bún khô', 'Bún khô - dữ liệu minh họa', 20000, 'gói', 35, 'approved'),
('30000000-2026-4000-8000-000000000052', '20000000-2026-4000-8000-000000000008', 'Phở khô', 'Phở khô - dữ liệu minh họa', 25000, 'gói', 40, 'approved'),
('30000000-2026-4000-8000-000000000053', '20000000-2026-4000-8000-000000000008', 'Nấm hương khô', 'Nấm hương khô - dữ liệu minh họa', 30000, 'gói', 45, 'approved'),
('30000000-2026-4000-8000-000000000054', '20000000-2026-4000-8000-000000000008', 'Mộc nhĩ', 'Mộc nhĩ - dữ liệu minh họa', 35000, 'gói', 50, 'approved'),
('30000000-2026-4000-8000-000000000055', '20000000-2026-4000-8000-000000000008', 'Tôm khô', 'Tôm khô - dữ liệu minh họa', 40000, 'gói', 55, 'approved'),
('30000000-2026-4000-8000-000000000056', '20000000-2026-4000-8000-000000000008', 'Cá cơm khô', 'Cá cơm khô - dữ liệu minh họa', 45000, 'gói', 60, 'approved'),
('30000000-2026-4000-8000-000000000057', '20000000-2026-4000-8000-000000000009', 'Gạo thơm', 'Gạo thơm - dữ liệu minh họa', 15000, 'kg', 30, 'approved'),
('30000000-2026-4000-8000-000000000058', '20000000-2026-4000-8000-000000000009', 'Gạo lứt', 'Gạo lứt - dữ liệu minh họa', 20000, 'kg', 35, 'approved'),
('30000000-2026-4000-8000-000000000059', '20000000-2026-4000-8000-000000000009', 'Nếp', 'Nếp - dữ liệu minh họa', 25000, 'kg', 40, 'approved'),
('30000000-2026-4000-8000-000000000060', '20000000-2026-4000-8000-000000000009', 'Đậu xanh', 'Đậu xanh - dữ liệu minh họa', 30000, 'kg', 45, 'approved'),
('30000000-2026-4000-8000-000000000061', '20000000-2026-4000-8000-000000000009', 'Đậu đỏ', 'Đậu đỏ - dữ liệu minh họa', 35000, 'kg', 50, 'approved'),
('30000000-2026-4000-8000-000000000062', '20000000-2026-4000-8000-000000000009', 'Đậu đen', 'Đậu đen - dữ liệu minh họa', 40000, 'kg', 55, 'approved'),
('30000000-2026-4000-8000-000000000063', '20000000-2026-4000-8000-000000000009', 'Đậu nành', 'Đậu nành - dữ liệu minh họa', 45000, 'kg', 60, 'approved'),
('30000000-2026-4000-8000-000000000064', '20000000-2026-4000-8000-000000000010', 'Dưa hấu', 'Dưa hấu - dữ liệu minh họa', 18000, 'kg', 30, 'approved'),
('30000000-2026-4000-8000-000000000065', '20000000-2026-4000-8000-000000000010', 'Dứa', 'Dứa - dữ liệu minh họa', 23000, 'kg', 35, 'approved'),
('30000000-2026-4000-8000-000000000066', '20000000-2026-4000-8000-000000000010', 'Đu đủ', 'Đu đủ - dữ liệu minh họa', 28000, 'kg', 40, 'approved'),
('30000000-2026-4000-8000-000000000067', '20000000-2026-4000-8000-000000000010', 'Chôm chôm', 'Chôm chôm - dữ liệu minh họa', 33000, 'kg', 45, 'approved'),
('30000000-2026-4000-8000-000000000068', '20000000-2026-4000-8000-000000000010', 'Mận', 'Mận - dữ liệu minh họa', 38000, 'kg', 50, 'approved'),
('30000000-2026-4000-8000-000000000069', '20000000-2026-4000-8000-000000000010', 'Nhãn', 'Nhãn - dữ liệu minh họa', 43000, 'kg', 55, 'approved'),
('30000000-2026-4000-8000-000000000070', '20000000-2026-4000-8000-000000000010', 'Bưởi', 'Bưởi - dữ liệu minh họa', 48000, 'kg', 60, 'approved'),
('30000000-2026-4000-8000-000000000071', '20000000-2026-4000-8000-000000000011', 'Dưa leo', 'Dưa leo - dữ liệu minh họa', 18000, 'kg', 30, 'approved'),
('30000000-2026-4000-8000-000000000072', '20000000-2026-4000-8000-000000000011', 'Cà tím', 'Cà tím - dữ liệu minh họa', 23000, 'kg', 35, 'approved'),
('30000000-2026-4000-8000-000000000073', '20000000-2026-4000-8000-000000000011', 'Khổ qua', 'Khổ qua - dữ liệu minh họa', 28000, 'kg', 40, 'approved'),
('30000000-2026-4000-8000-000000000074', '20000000-2026-4000-8000-000000000011', 'Bầu', 'Bầu - dữ liệu minh họa', 33000, 'kg', 45, 'approved'),
('30000000-2026-4000-8000-000000000075', '20000000-2026-4000-8000-000000000011', 'Bí xanh', 'Bí xanh - dữ liệu minh họa', 38000, 'kg', 50, 'approved'),
('30000000-2026-4000-8000-000000000076', '20000000-2026-4000-8000-000000000011', 'Đậu bắp', 'Đậu bắp - dữ liệu minh họa', 43000, 'kg', 55, 'approved'),
('30000000-2026-4000-8000-000000000077', '20000000-2026-4000-8000-000000000011', 'Ớt chuông', 'Ớt chuông - dữ liệu minh họa', 48000, 'kg', 60, 'approved'),
('30000000-2026-4000-8000-000000000078', '20000000-2026-4000-8000-000000000012', 'Thịt bò', 'Thịt bò - dữ liệu minh họa', 95000, 'kg', 30, 'approved'),
('30000000-2026-4000-8000-000000000079', '20000000-2026-4000-8000-000000000012', 'Thịt heo vai', 'Thịt heo vai - dữ liệu minh họa', 100000, 'kg', 35, 'approved'),
('30000000-2026-4000-8000-000000000080', '20000000-2026-4000-8000-000000000012', 'Sườn non', 'Sườn non - dữ liệu minh họa', 105000, 'kg', 40, 'approved'),
('30000000-2026-4000-8000-000000000081', '20000000-2026-4000-8000-000000000012', 'Thịt heo xay', 'Thịt heo xay - dữ liệu minh họa', 110000, 'kg', 45, 'approved'),
('30000000-2026-4000-8000-000000000082', '20000000-2026-4000-8000-000000000012', 'Bắp bò', 'Bắp bò - dữ liệu minh họa', 115000, 'kg', 50, 'approved'),
('30000000-2026-4000-8000-000000000083', '20000000-2026-4000-8000-000000000012', 'Thịt dê', 'Thịt dê - dữ liệu minh họa', 120000, 'kg', 55, 'approved'),
('30000000-2026-4000-8000-000000000084', '20000000-2026-4000-8000-000000000012', 'Thịt gà ta', 'Thịt gà ta - dữ liệu minh họa', 125000, 'kg', 60, 'approved'),
('30000000-2026-4000-8000-000000000085', '20000000-2026-4000-8000-000000000013', 'Xà lách', 'Xà lách - dữ liệu minh họa', 8000, 'bó', 30, 'approved'),
('30000000-2026-4000-8000-000000000086', '20000000-2026-4000-8000-000000000013', 'Rau thơm', 'Rau thơm - dữ liệu minh họa', 13000, 'bó', 35, 'approved'),
('30000000-2026-4000-8000-000000000087', '20000000-2026-4000-8000-000000000013', 'Húng quế', 'Húng quế - dữ liệu minh họa', 18000, 'bó', 40, 'approved'),
('30000000-2026-4000-8000-000000000088', '20000000-2026-4000-8000-000000000013', 'Tía tô', 'Tía tô - dữ liệu minh họa', 23000, 'bó', 45, 'approved'),
('30000000-2026-4000-8000-000000000089', '20000000-2026-4000-8000-000000000013', 'Diếp cá', 'Diếp cá - dữ liệu minh họa', 28000, 'bó', 50, 'approved'),
('30000000-2026-4000-8000-000000000090', '20000000-2026-4000-8000-000000000013', 'Hành lá', 'Hành lá - dữ liệu minh họa', 33000, 'bó', 55, 'approved'),
('30000000-2026-4000-8000-000000000091', '20000000-2026-4000-8000-000000000013', 'Ngò rí', 'Ngò rí - dữ liệu minh họa', 38000, 'bó', 60, 'approved'),
('30000000-2026-4000-8000-000000000092', '20000000-2026-4000-8000-000000000014', 'Chảo chống dính', 'Chảo chống dính - dữ liệu minh họa', 35000, 'cái', 30, 'approved'),
('30000000-2026-4000-8000-000000000093', '20000000-2026-4000-8000-000000000014', 'Thớt nhựa', 'Thớt nhựa - dữ liệu minh họa', 40000, 'cái', 35, 'approved'),
('30000000-2026-4000-8000-000000000094', '20000000-2026-4000-8000-000000000014', 'Dao bếp', 'Dao bếp - dữ liệu minh họa', 45000, 'cái', 40, 'approved'),
('30000000-2026-4000-8000-000000000095', '20000000-2026-4000-8000-000000000014', 'Rổ nhựa', 'Rổ nhựa - dữ liệu minh họa', 50000, 'cái', 45, 'approved'),
('30000000-2026-4000-8000-000000000096', '20000000-2026-4000-8000-000000000014', 'Vá inox', 'Vá inox - dữ liệu minh họa', 55000, 'cái', 50, 'approved'),
('30000000-2026-4000-8000-000000000097', '20000000-2026-4000-8000-000000000014', 'Kéo bếp', 'Kéo bếp - dữ liệu minh họa', 60000, 'cái', 55, 'approved'),
('30000000-2026-4000-8000-000000000098', '20000000-2026-4000-8000-000000000015', 'Ly thủy tinh', 'Ly thủy tinh - dữ liệu minh họa', 35000, 'cái', 30, 'approved'),
('30000000-2026-4000-8000-000000000099', '20000000-2026-4000-8000-000000000015', 'Chén sứ', 'Chén sứ - dữ liệu minh họa', 40000, 'cái', 35, 'approved'),
('30000000-2026-4000-8000-000000000100', '20000000-2026-4000-8000-000000000015', 'Đĩa sứ', 'Đĩa sứ - dữ liệu minh họa', 45000, 'cái', 40, 'approved'),
('30000000-2026-4000-8000-000000000101', '20000000-2026-4000-8000-000000000015', 'Hộp đựng thực phẩm', 'Hộp đựng thực phẩm - dữ liệu minh họa', 50000, 'cái', 45, 'approved'),
('30000000-2026-4000-8000-000000000102', '20000000-2026-4000-8000-000000000015', 'Bình nước', 'Bình nước - dữ liệu minh họa', 55000, 'cái', 50, 'approved'),
('30000000-2026-4000-8000-000000000103', '20000000-2026-4000-8000-000000000015', 'Khay nhựa', 'Khay nhựa - dữ liệu minh họa', 60000, 'cái', 55, 'approved'),
('30000000-2026-4000-8000-000000000104', '20000000-2026-4000-8000-000000000016', 'Mì gói', 'Mì gói - dữ liệu minh họa', 12000, 'gói', 30, 'approved'),
('30000000-2026-4000-8000-000000000105', '20000000-2026-4000-8000-000000000016', 'Bánh quy', 'Bánh quy - dữ liệu minh họa', 17000, 'gói', 35, 'approved'),
('30000000-2026-4000-8000-000000000106', '20000000-2026-4000-8000-000000000016', 'Bột mì', 'Bột mì - dữ liệu minh họa', 22000, 'gói', 40, 'approved'),
('30000000-2026-4000-8000-000000000107', '20000000-2026-4000-8000-000000000016', 'Bột gạo', 'Bột gạo - dữ liệu minh họa', 27000, 'gói', 45, 'approved'),
('30000000-2026-4000-8000-000000000108', '20000000-2026-4000-8000-000000000016', 'Ngũ cốc', 'Ngũ cốc - dữ liệu minh họa', 32000, 'gói', 50, 'approved'),
('30000000-2026-4000-8000-000000000109', '20000000-2026-4000-8000-000000000016', 'Bánh tráng', 'Bánh tráng - dữ liệu minh họa', 37000, 'gói', 55, 'approved'),
('30000000-2026-4000-8000-000000000110', '20000000-2026-4000-8000-000000000017', 'Nước rửa chén', 'Nước rửa chén - dữ liệu minh họa', 12000, 'chai', 30, 'approved'),
('30000000-2026-4000-8000-000000000111', '20000000-2026-4000-8000-000000000017', 'Nước lau sàn', 'Nước lau sàn - dữ liệu minh họa', 17000, 'chai', 35, 'approved'),
('30000000-2026-4000-8000-000000000112', '20000000-2026-4000-8000-000000000017', 'Nước giặt', 'Nước giặt - dữ liệu minh họa', 22000, 'chai', 40, 'approved'),
('30000000-2026-4000-8000-000000000113', '20000000-2026-4000-8000-000000000017', 'Nước xả vải', 'Nước xả vải - dữ liệu minh họa', 27000, 'chai', 45, 'approved'),
('30000000-2026-4000-8000-000000000114', '20000000-2026-4000-8000-000000000017', 'Nước lau kính', 'Nước lau kính - dữ liệu minh họa', 32000, 'chai', 50, 'approved'),
('30000000-2026-4000-8000-000000000115', '20000000-2026-4000-8000-000000000017', 'Xà phòng nước', 'Xà phòng nước - dữ liệu minh họa', 37000, 'chai', 55, 'approved')
ON CONFLICT (id) DO NOTHING;
UPDATE products AS p SET image_url = v.url FROM (VALUES
('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, 'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/thitheobaroi.webp'),
('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid, 'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/thitheonac.jpg'),
('cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, 'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/raumuong.jpg'),
('dddddddd-dddd-dddd-dddd-dddddddddddd'::uuid, 'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/cachua.jpg'),
('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee'::uuid, 'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/noiinox.jpg')
) AS v(id,url) WHERE p.id=v.id AND p.image_url IS NULL;
INSERT INTO orders (id,market_id,customer_id,delivery_address,delivery_note,subtotal,delivery_fee,total_amount,payment_status,status) VALUES
('40000000-2026-4000-8000-000000000001', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 1, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 130000, 15000, 145000, 'pending', 'pending'),
('40000000-2026-4000-8000-000000000002', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 2, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 45000, 15000, 60000, 'pending', 'confirmed'),
('40000000-2026-4000-8000-000000000003', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 3, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 95000, 15000, 110000, 'pending', 'preparing'),
('40000000-2026-4000-8000-000000000004', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 4, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 140000, 15000, 155000, 'pending', 'ready'),
('40000000-2026-4000-8000-000000000005', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 5, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 60000, 15000, 75000, 'pending', 'delivering'),
('40000000-2026-4000-8000-000000000006', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 6, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 100000, 15000, 115000, 'paid', 'completed'),
('40000000-2026-4000-8000-000000000007', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 7, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 150000, 15000, 165000, 'pending', 'cancelled'),
('40000000-2026-4000-8000-000000000008', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 8, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 75000, 15000, 90000, 'pending', 'pending'),
('40000000-2026-4000-8000-000000000009', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 9, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 105000, 15000, 120000, 'pending', 'confirmed'),
('40000000-2026-4000-8000-000000000010', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 10, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 160000, 15000, 175000, 'pending', 'preparing'),
('40000000-2026-4000-8000-000000000011', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 11, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 90000, 15000, 105000, 'pending', 'ready'),
('40000000-2026-4000-8000-000000000012', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 12, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 110000, 15000, 125000, 'pending', 'delivering'),
('40000000-2026-4000-8000-000000000013', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 13, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 170000, 15000, 185000, 'paid', 'completed'),
('40000000-2026-4000-8000-000000000014', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 14, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 105000, 15000, 120000, 'pending', 'cancelled'),
('40000000-2026-4000-8000-000000000015', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 15, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 115000, 15000, 130000, 'pending', 'pending'),
('40000000-2026-4000-8000-000000000016', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 16, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 180000, 15000, 195000, 'pending', 'confirmed'),
('40000000-2026-4000-8000-000000000017', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 17, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 120000, 15000, 135000, 'pending', 'preparing'),
('40000000-2026-4000-8000-000000000018', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 18, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 120000, 15000, 135000, 'pending', 'ready'),
('40000000-2026-4000-8000-000000000019', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 19, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 190000, 15000, 205000, 'pending', 'delivering'),
('40000000-2026-4000-8000-000000000020', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 20, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 135000, 15000, 150000, 'paid', 'completed'),
('40000000-2026-4000-8000-000000000021', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 21, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 125000, 15000, 140000, 'pending', 'cancelled'),
('40000000-2026-4000-8000-000000000022', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 22, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 130000, 15000, 145000, 'pending', 'pending'),
('40000000-2026-4000-8000-000000000023', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 23, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 45000, 15000, 60000, 'pending', 'confirmed'),
('40000000-2026-4000-8000-000000000024', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 24, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 8000, 15000, 23000, 'pending', 'preparing'),
('40000000-2026-4000-8000-000000000025', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 25, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 140000, 15000, 155000, 'pending', 'ready'),
('40000000-2026-4000-8000-000000000026', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 26, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 60000, 15000, 75000, 'pending', 'delivering'),
('40000000-2026-4000-8000-000000000027', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 27, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 13000, 15000, 28000, 'paid', 'completed'),
('40000000-2026-4000-8000-000000000028', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 28, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 150000, 15000, 165000, 'pending', 'cancelled'),
('40000000-2026-4000-8000-000000000029', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 29, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 75000, 15000, 90000, 'pending', 'pending'),
('40000000-2026-4000-8000-000000000030', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 30, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 18000, 15000, 33000, 'pending', 'confirmed'),
('40000000-2026-4000-8000-000000000031', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 31, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 160000, 15000, 175000, 'pending', 'preparing'),
('40000000-2026-4000-8000-000000000032', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 32, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 90000, 15000, 105000, 'pending', 'ready'),
('40000000-2026-4000-8000-000000000033', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 33, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 23000, 15000, 38000, 'pending', 'delivering'),
('40000000-2026-4000-8000-000000000034', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 34, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 170000, 15000, 185000, 'paid', 'completed'),
('40000000-2026-4000-8000-000000000035', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 35, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 105000, 15000, 120000, 'pending', 'cancelled'),
('40000000-2026-4000-8000-000000000036', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 36, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 28000, 15000, 43000, 'pending', 'pending'),
('40000000-2026-4000-8000-000000000037', '11111111-1111-1111-1111-111111111111', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 37, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 180000, 15000, 195000, 'pending', 'confirmed'),
('40000000-2026-4000-8000-000000000038', '22222222-2222-2222-2222-222222222222', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 38, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 120000, 15000, 135000, 'pending', 'preparing'),
('40000000-2026-4000-8000-000000000039', '33333333-3333-3333-3333-333333333333', 'cccccccc-1111-1111-1111-111111111111', 'Địa chỉ giao hàng mẫu 39, TP. Hồ Chí Minh', 'Đơn hàng minh họa', 33000, 15000, 48000, 'pending', 'ready')
ON CONFLICT (id) DO NOTHING;
INSERT INTO order_items (id,order_id,market_id,product_id,stall_id,product_name,unit,unit_price,quantity,line_total) VALUES
('50000000-2026-4000-8000-000000000001', '40000000-2026-4000-8000-000000000001', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000001', '20000000-2026-4000-8000-000000000001', 'Cá lóc', 'kg', 65000, 2, 130000),
('50000000-2026-4000-8000-000000000002', '40000000-2026-4000-8000-000000000002', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000043', '20000000-2026-4000-8000-000000000007', 'Muối', 'gói', 15000, 3, 45000),
('50000000-2026-4000-8000-000000000003', '40000000-2026-4000-8000-000000000003', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000078', '20000000-2026-4000-8000-000000000012', 'Thịt bò', 'kg', 95000, 1, 95000),
('50000000-2026-4000-8000-000000000004', '40000000-2026-4000-8000-000000000004', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000002', '20000000-2026-4000-8000-000000000001', 'Cá rô phi', 'kg', 70000, 2, 140000),
('50000000-2026-4000-8000-000000000005', '40000000-2026-4000-8000-000000000005', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000044', '20000000-2026-4000-8000-000000000007', 'Đường', 'gói', 20000, 3, 60000),
('50000000-2026-4000-8000-000000000006', '40000000-2026-4000-8000-000000000006', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000079', '20000000-2026-4000-8000-000000000012', 'Thịt heo vai', 'kg', 100000, 1, 100000),
('50000000-2026-4000-8000-000000000007', '40000000-2026-4000-8000-000000000007', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000003', '20000000-2026-4000-8000-000000000001', 'Cá basa', 'kg', 75000, 2, 150000),
('50000000-2026-4000-8000-000000000008', '40000000-2026-4000-8000-000000000008', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000045', '20000000-2026-4000-8000-000000000007', 'Tiêu xay', 'gói', 25000, 3, 75000),
('50000000-2026-4000-8000-000000000009', '40000000-2026-4000-8000-000000000009', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000080', '20000000-2026-4000-8000-000000000012', 'Sườn non', 'kg', 105000, 1, 105000),
('50000000-2026-4000-8000-000000000010', '40000000-2026-4000-8000-000000000010', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000004', '20000000-2026-4000-8000-000000000001', 'Cá thu', 'kg', 80000, 2, 160000),
('50000000-2026-4000-8000-000000000011', '40000000-2026-4000-8000-000000000011', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000046', '20000000-2026-4000-8000-000000000007', 'Bột ngọt', 'gói', 30000, 3, 90000),
('50000000-2026-4000-8000-000000000012', '40000000-2026-4000-8000-000000000012', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000081', '20000000-2026-4000-8000-000000000012', 'Thịt heo xay', 'kg', 110000, 1, 110000),
('50000000-2026-4000-8000-000000000013', '40000000-2026-4000-8000-000000000013', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000005', '20000000-2026-4000-8000-000000000001', 'Cá diêu hồng', 'kg', 85000, 2, 170000),
('50000000-2026-4000-8000-000000000014', '40000000-2026-4000-8000-000000000014', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000047', '20000000-2026-4000-8000-000000000007', 'Bột nghệ', 'gói', 35000, 3, 105000),
('50000000-2026-4000-8000-000000000015', '40000000-2026-4000-8000-000000000015', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000082', '20000000-2026-4000-8000-000000000012', 'Bắp bò', 'kg', 115000, 1, 115000),
('50000000-2026-4000-8000-000000000016', '40000000-2026-4000-8000-000000000016', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000006', '20000000-2026-4000-8000-000000000001', 'Cá trê', 'kg', 90000, 2, 180000),
('50000000-2026-4000-8000-000000000017', '40000000-2026-4000-8000-000000000017', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000048', '20000000-2026-4000-8000-000000000007', 'Bột quế', 'gói', 40000, 3, 120000),
('50000000-2026-4000-8000-000000000018', '40000000-2026-4000-8000-000000000018', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000083', '20000000-2026-4000-8000-000000000012', 'Thịt dê', 'kg', 120000, 1, 120000),
('50000000-2026-4000-8000-000000000019', '40000000-2026-4000-8000-000000000019', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000007', '20000000-2026-4000-8000-000000000001', 'Cá nục', 'kg', 95000, 2, 190000),
('50000000-2026-4000-8000-000000000020', '40000000-2026-4000-8000-000000000020', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000049', '20000000-2026-4000-8000-000000000007', 'Hạt nêm', 'gói', 45000, 3, 135000),
('50000000-2026-4000-8000-000000000021', '40000000-2026-4000-8000-000000000021', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000084', '20000000-2026-4000-8000-000000000012', 'Thịt gà ta', 'kg', 125000, 1, 125000),
('50000000-2026-4000-8000-000000000022', '40000000-2026-4000-8000-000000000022', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000008', '20000000-2026-4000-8000-000000000002', 'Ức gà', 'kg', 65000, 2, 130000),
('50000000-2026-4000-8000-000000000023', '40000000-2026-4000-8000-000000000023', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000050', '20000000-2026-4000-8000-000000000008', 'Miến dong', 'gói', 15000, 3, 45000),
('50000000-2026-4000-8000-000000000024', '40000000-2026-4000-8000-000000000024', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000085', '20000000-2026-4000-8000-000000000013', 'Xà lách', 'bó', 8000, 1, 8000),
('50000000-2026-4000-8000-000000000025', '40000000-2026-4000-8000-000000000025', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000009', '20000000-2026-4000-8000-000000000002', 'Đùi gà', 'kg', 70000, 2, 140000),
('50000000-2026-4000-8000-000000000026', '40000000-2026-4000-8000-000000000026', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000051', '20000000-2026-4000-8000-000000000008', 'Bún khô', 'gói', 20000, 3, 60000),
('50000000-2026-4000-8000-000000000027', '40000000-2026-4000-8000-000000000027', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000086', '20000000-2026-4000-8000-000000000013', 'Rau thơm', 'bó', 13000, 1, 13000),
('50000000-2026-4000-8000-000000000028', '40000000-2026-4000-8000-000000000028', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000010', '20000000-2026-4000-8000-000000000002', 'Cánh gà', 'kg', 75000, 2, 150000),
('50000000-2026-4000-8000-000000000029', '40000000-2026-4000-8000-000000000029', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000052', '20000000-2026-4000-8000-000000000008', 'Phở khô', 'gói', 25000, 3, 75000),
('50000000-2026-4000-8000-000000000030', '40000000-2026-4000-8000-000000000030', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000087', '20000000-2026-4000-8000-000000000013', 'Húng quế', 'bó', 18000, 1, 18000),
('50000000-2026-4000-8000-000000000031', '40000000-2026-4000-8000-000000000031', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000011', '20000000-2026-4000-8000-000000000002', 'Gà nguyên con', 'kg', 80000, 2, 160000),
('50000000-2026-4000-8000-000000000032', '40000000-2026-4000-8000-000000000032', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000053', '20000000-2026-4000-8000-000000000008', 'Nấm hương khô', 'gói', 30000, 3, 90000),
('50000000-2026-4000-8000-000000000033', '40000000-2026-4000-8000-000000000033', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000088', '20000000-2026-4000-8000-000000000013', 'Tía tô', 'bó', 23000, 1, 23000),
('50000000-2026-4000-8000-000000000034', '40000000-2026-4000-8000-000000000034', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000012', '20000000-2026-4000-8000-000000000002', 'Thịt vịt', 'kg', 85000, 2, 170000),
('50000000-2026-4000-8000-000000000035', '40000000-2026-4000-8000-000000000035', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000054', '20000000-2026-4000-8000-000000000008', 'Mộc nhĩ', 'gói', 35000, 3, 105000),
('50000000-2026-4000-8000-000000000036', '40000000-2026-4000-8000-000000000036', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000089', '20000000-2026-4000-8000-000000000013', 'Diếp cá', 'bó', 28000, 1, 28000),
('50000000-2026-4000-8000-000000000037', '40000000-2026-4000-8000-000000000037', '11111111-1111-1111-1111-111111111111', '30000000-2026-4000-8000-000000000013', '20000000-2026-4000-8000-000000000002', 'Mề gà', 'kg', 90000, 2, 180000),
('50000000-2026-4000-8000-000000000038', '40000000-2026-4000-8000-000000000038', '22222222-2222-2222-2222-222222222222', '30000000-2026-4000-8000-000000000055', '20000000-2026-4000-8000-000000000008', 'Tôm khô', 'gói', 40000, 3, 120000),
('50000000-2026-4000-8000-000000000039', '40000000-2026-4000-8000-000000000039', '33333333-3333-3333-3333-333333333333', '30000000-2026-4000-8000-000000000090', '20000000-2026-4000-8000-000000000013', 'Hành lá', 'bó', 33000, 1, 33000)
ON CONFLICT (id) DO NOTHING;
INSERT INTO order_status_history (id,order_id,old_status,new_status,note) VALUES
('60000000-2026-4000-8000-000000000001', '40000000-2026-4000-8000-000000000001', NULL, 'pending', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000002', '40000000-2026-4000-8000-000000000002', NULL, 'confirmed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000003', '40000000-2026-4000-8000-000000000003', NULL, 'preparing', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000004', '40000000-2026-4000-8000-000000000004', NULL, 'ready', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000005', '40000000-2026-4000-8000-000000000005', NULL, 'delivering', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000006', '40000000-2026-4000-8000-000000000006', NULL, 'completed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000007', '40000000-2026-4000-8000-000000000007', NULL, 'cancelled', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000008', '40000000-2026-4000-8000-000000000008', NULL, 'pending', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000009', '40000000-2026-4000-8000-000000000009', NULL, 'confirmed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000010', '40000000-2026-4000-8000-000000000010', NULL, 'preparing', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000011', '40000000-2026-4000-8000-000000000011', NULL, 'ready', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000012', '40000000-2026-4000-8000-000000000012', NULL, 'delivering', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000013', '40000000-2026-4000-8000-000000000013', NULL, 'completed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000014', '40000000-2026-4000-8000-000000000014', NULL, 'cancelled', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000015', '40000000-2026-4000-8000-000000000015', NULL, 'pending', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000016', '40000000-2026-4000-8000-000000000016', NULL, 'confirmed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000017', '40000000-2026-4000-8000-000000000017', NULL, 'preparing', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000018', '40000000-2026-4000-8000-000000000018', NULL, 'ready', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000019', '40000000-2026-4000-8000-000000000019', NULL, 'delivering', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000020', '40000000-2026-4000-8000-000000000020', NULL, 'completed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000021', '40000000-2026-4000-8000-000000000021', NULL, 'cancelled', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000022', '40000000-2026-4000-8000-000000000022', NULL, 'pending', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000023', '40000000-2026-4000-8000-000000000023', NULL, 'confirmed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000024', '40000000-2026-4000-8000-000000000024', NULL, 'preparing', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000025', '40000000-2026-4000-8000-000000000025', NULL, 'ready', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000026', '40000000-2026-4000-8000-000000000026', NULL, 'delivering', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000027', '40000000-2026-4000-8000-000000000027', NULL, 'completed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000028', '40000000-2026-4000-8000-000000000028', NULL, 'cancelled', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000029', '40000000-2026-4000-8000-000000000029', NULL, 'pending', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000030', '40000000-2026-4000-8000-000000000030', NULL, 'confirmed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000031', '40000000-2026-4000-8000-000000000031', NULL, 'preparing', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000032', '40000000-2026-4000-8000-000000000032', NULL, 'ready', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000033', '40000000-2026-4000-8000-000000000033', NULL, 'delivering', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000034', '40000000-2026-4000-8000-000000000034', NULL, 'completed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000035', '40000000-2026-4000-8000-000000000035', NULL, 'cancelled', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000036', '40000000-2026-4000-8000-000000000036', NULL, 'pending', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000037', '40000000-2026-4000-8000-000000000037', NULL, 'confirmed', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000038', '40000000-2026-4000-8000-000000000038', NULL, 'preparing', 'Trạng thái dữ liệu mẫu'),
('60000000-2026-4000-8000-000000000039', '40000000-2026-4000-8000-000000000039', NULL, 'ready', 'Trạng thái dữ liệu mẫu')
ON CONFLICT (id) DO NOTHING;
INSERT INTO complaints (id,order_id,customer_id,title,content,status) VALUES
('70000000-2026-4000-8000-000000000001', '40000000-2026-4000-8000-000000000006', 'cccccccc-1111-1111-1111-111111111111', 'Giao hàng chậm', 'Đơn mẫu giao trễ so với dự kiến', 'processing'),
('70000000-2026-4000-8000-000000000002', '40000000-2026-4000-8000-000000000013', 'cccccccc-1111-1111-1111-111111111111', 'Sai số lượng', 'Số lượng nhận không đúng đơn mẫu', 'resolved'),
('70000000-2026-4000-8000-000000000003', '40000000-2026-4000-8000-000000000020', 'cccccccc-1111-1111-1111-111111111111', 'Bao bì bị rách', 'Bao bì sản phẩm mẫu bị hỏng', 'rejected'),
('70000000-2026-4000-8000-000000000004', '40000000-2026-4000-8000-000000000027', 'cccccccc-1111-1111-1111-111111111111', 'Chất lượng sản phẩm', 'Khách mẫu phản ánh sản phẩm không đạt yêu cầu', 'pending')
ON CONFLICT (id) DO NOTHING;

-- Moderation demo: only seed products without existing order items.
UPDATE products p
SET status = CASE WHEN right(p.id::text, 3)::integer % 3 = 0 THEN 'pending'
                  WHEN right(p.id::text, 3)::integer % 3 = 1 THEN 'rejected'
                  ELSE 'approved' END
WHERE p.id::text ~ '^30000000-2026-4000-8000-000000000[0-9]{3}
  AND NOT EXISTS (SELECT 1 FROM order_items oi WHERE oi.product_id = p.id);

COMMIT;
