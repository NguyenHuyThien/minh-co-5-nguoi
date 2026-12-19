# Dữ liệu thực hành Đi chợ số hóa

Dùng PostgreSQL trên database mới, rỗng. Chạy toàn bộ database/schema.sql rồi database/seed.sql bằng cùng tài khoản quản lý schema. Không cần chạy seed_moderation.sql của phiên bản trước. Với database đã có bộ mẫu cũ, tạo database thực hành riêng. Script sẽ dừng nếu phát hiện bộ cũ để tránh trộn dữ liệu. Không chạy trên môi trường thật.

Các thay đổi về cấu trúc cũng nằm ở đầu seed.sql để dùng được với schema cũ chưa có dữ liệu. Tài khoản, số điện thoại và giá là giả lập. Các tài khoản này không đăng nhập được. Dùng tài khoản quản trị của nhóm khi gọi API. Cập nhật database trước khi chạy backend mới.

## Sơ đồ và mã

BT là Bến Thành, TD là Tân Định, BTY là Bình Tây. A rau củ, B thịt cá, C gia dụng, D đồ khô. Mã A01 đến D05 phân biệt theo chợ. Mã hàng BT-A01-01 là mặt hàng số 01 ở sạp A01 chợ Bến Thành. Trên sơ đồ, đọc occupancy_status (rented, vacant, locked). Vị trí trống có owner_id rỗng và status pending. Danh sách hồ sơ riêng nằm ở stall_applications.

## Kiểm tra API

Gửi Bearer token quản trị và thêm ?market_id=11111111-1111-1111-1111-111111111111 để thử với Bến Thành.

- GET /api/merchants trả về stalls và violations. PATCH /api/stalls/:id/status dùng ID vị trí, status locked kèm reason để khóa, approved để mở. Duyệt hồ sơ chờ qua ID vị trí với approved hoặc rejected kèm reason.
- GET /api/stall-applications trả 6 hồ sơ, GET /api/shoppers trả 3 người đi chợ hộ.
- GET /api/products với limit=100 trả 40 mặt hàng cho quản trị, khách thấy 28 mặt hàng đã duyệt mỗi chợ lúc mới nạp.
- GET /api/orders có 14 đơn ở Bến Thành và 13 đơn ở mỗi chợ còn lại. GET /api/complaints có 5 khiếu nại mỗi chợ.
- Ảnh sản phẩm cần Internet. Một số ảnh minh họa dùng Twemoji của Twitter và cộng tác viên theo [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), ảnh nguyên liệu từ Spoonacular. Giữ thông tin tác giả khi hiển thị biểu tượng.

## Đối chiếu sau khi nạp

~~~sql
SELECT market_id, status, count(*) FROM stalls GROUP BY 1,2;
SELECT market_id, status, count(*) FROM stall_applications GROUP BY 1,2;
SELECT s.market_id, p.status, count(*) FROM products p JOIN stalls s ON s.id=p.stall_id GROUP BY 1,2;
SELECT status, count(*) FROM orders GROUP BY 1;
SELECT o.market_id, count(*) FROM complaints c JOIN orders o ON o.id=c.order_id GROUP BY 1;
~~~
