# Đi chợ số hóa • API đơn hàng

Gói thay đổi cho NguyenHuyThien/minh-co-5-nguoi. Phạm vi gồm Express và PostgreSQL. Giao diện Android và Flutter do nhóm tích hợp.

## Cài đặt trên bản thử

1. Sao lưu DB. Dùng DB đã có schema của nhóm. Chạy database/migrations/003_orders.sql trong SQL Editor trước khi bật API mới. Bảng order_items đã có sẵn. Giữ nguyên bảng và đơn cũ.
2. Nếu cần dữ liệu demo, chạy database/seed_orders_demo.sql sau khi đã có dữ liệu nền. Không chạy lại schema.sql hoặc seed.sql trên DB đang dùng. Mỗi chợ đang hoạt động cần khách và shopper cùng chợ, có admin và ít nhất một món được duyệt còn 2 đơn vị tại sạp đã duyệt. Script thêm 5 đơn/chợ/ngày từ 22 đến hết 30/12/2026. Đơn cũ vẫn được tính khi lọc. Chạy lại không thêm trùng. Đơn mẫu không trừ kho.
3. Kiểm tra đăng ký route đơn hàng.

    app.use('/api/orders', require('./routes/orders.routes'));

4. Khởi động lại backend và dùng token thật của từng vai trò. Tài khoản mẫu SEED_ONLY_NOT_LOGIN không đăng nhập được. Người phụ trách Render triển khai sau khi kiểm tra DB.

## Hợp đồng cho nhóm

Gửi Authorization Bearer và Content-Type application/json. Mọi đường dẫn bên dưới tính từ /api. Danh sách trả {data: [...], pagination: {page, limit, total, totalPages}}. Chi tiết và thao tác ghi trả {data: {...}}. Lỗi nghiệp vụ trả {error: "..."}.

- GET /orders?market_id=UUID&date=2026-12-22&status=all&keyword=rau&page=1&limit=100. Lọc ngày đặt từ 00 giờ đến trước 00 giờ hôm sau theo UTC+7. Admin xem toàn bộ như API cũ, khách chỉ xem đơn của mình, shopper chỉ xem đơn được giao. Dùng pagination.total để đếm. Khi tính doanh thu, cộng totalAmount của các đơn paid đã giao trên tất cả các trang.
- GET /orders/UUID trả chi tiết. Cả hai GET đều có items và complaintCount. Dùng GET /complaints?order_id=UUID để đối chiếu bằng tài khoản admin.
- POST /orders dùng tài khoản khách. Thay UUID bằng mã thực tế. deliverySlot là thời điểm bắt đầu khung giao theo kiểu timestamptz hiện có.

~~~json
{
  "marketId": "UUID_CHO",
  "deliveryAddress": "42 Lê Lợi",
  "deliverySlot": "2026-12-25T10:00:00+07:00",
  "deliveryNote": null,
  "paymentMethod": "cash",
  "items": [{"productId": "UUID_MON", "quantity": 2}]
}
~~~

- Gộp món trùng trước khi gửi. Số lượng là số nguyên dương. Giá lấy từ DB, phí 15.000 đồng/đơn theo seed cũ. API trừ tồn kho khi tạo đơn và hoàn khi hủy đơn có giữ kho.
- PATCH /orders/UUID/assign với {"shopperId":"UUID"} cho admin gán hoặc đổi shopper đang hoạt động cùng chợ.
- PATCH /orders/UUID/status với {"status":"confirmed"} cho admin hoặc shopper được giao. Đi lần lượt pending → confirmed → preparing → ready → shopping → delivering → delivered. Cần shopper trước bước shopping. Giao thành công được hiểu là đã thu tiền mặt. completed được chấp nhận như delivered. Các lần chuyển lưu trong order_status_history.
- Khách sở hữu đơn hoặc admin dùng PATCH /orders/UUID/status với {"status":"cancelled","cancelReason":"Đổi lịch nhận"} hoặc PATCH /orders/UUID/cancel với {"cancelReason":"Đổi lịch nhận"}. Cho phép hủy đến trước khi hoàn tất giao. Đơn kết thúc không đổi được.
- Thời gian trả ISO UTC. Các trường mốc thời gian chưa từng được ghi trên đơn cũ có thể null.

## Kiểm thử riêng

Trong bản sao repo có database/schema.sql và database/seed.sql của nhóm, Chạy từ gốc bằng Node.js với các gói express, supertest, @electric-sql/pglite đã cài (có thể dùng npm install --no-save --package-lock=false express supertest @electric-sql/pglite trong bản sao thử). Chạy node test/orders.cjs.

Bài thử tạo PostgreSQL tạm trong bộ nhớ, bỏ lệnh nạp pgcrypto vì môi trường thử có sẵn gen_random_uuid, thay middleware xác thực bằng ID thử và thay pool bằng PGlite. Không dùng test làm server. Đã kiểm tra 27 yêu cầu HTTP, 27 nhóm chợ/ngày, chạy lặp migration và seed. Chưa kiểm tra JWT thật, truy cập đồng thời, giao diện hoặc Render.
