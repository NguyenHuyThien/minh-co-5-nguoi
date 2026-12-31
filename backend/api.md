# BACKEND API DOCUMENTATION
## Dự án: Chợ truyền thống - Nhóm 5

Base URL: `/api`

---

## 1. AUTH – Xác thực người dùng

### POST /api/auth/register
Đăng ký tài khoản mới.

**Request Body:**
```json
{
  "email": "user@example.com",
  "password": "StrongPass123",
  "full_name": "Nguyễn Văn A",
  "role": "customer",
  "phone": "0901234567"
}
```

**Response (201):**
```json
{
  "user": {
    "id": "uuid",
    "email": "user@example.com",
    "full_name": "Nguyễn Văn A",
    "role": "customer",
    "status": "active",
    "created_at": "..."
  }
}
```

**Lỗi:** `400` (dữ liệu không hợp lệ hoặc role không được đăng ký công khai, ví dụ `admin`), `409` (email hoặc số điện thoại đã tồn tại), `500` (lỗi hệ thống).

### POST /api/auth/login
Đăng nhập. Giới hạn số lần đăng nhập **thất bại** theo IP (mặc định 10 lần / 15 phút, đăng nhập thành công không bị tính). Vượt giới hạn trả `429`.

**Request Body:**
```json
{
  "email": "user@example.com",
  "password": "StrongPass123"
}
```

**Response (200):**
```json
{
  "token": "<jwt>",
  "user": {
    "id": "uuid",
    "email": "user@example.com",
    "role": "customer"
  }
}
```

**Lỗi:** `400` (dữ liệu không hợp lệ), `401` (sai email hoặc mật khẩu), `403` (tài khoản không hoạt động/bị khóa), `429` (đăng nhập thất bại quá nhiều lần, thử lại sau), `500` (lỗi hệ thống).

### GET /api/auth/me
Lấy thông tin người dùng hiện tại. Yêu cầu JWT.

**Headers:** `Authorization: Bearer <jwt>`

**Response (200):**
```json
{
  "user": {
    "id": "uuid",
    "email": "user@example.com",
    "full_name": "Nguyễn Văn A",
    "role": "customer"
  }
}
```

**Lỗi:** `401` (thiếu/sai/hết hạn token, hoặc tài khoản không còn tồn tại), `403` (tài khoản đang bị khóa), `404` (không tìm thấy người dùng), `500` (lỗi hệ thống).

> **Áp dụng cho mọi API yêu cầu JWT:** ngoài việc xác minh token, hệ thống kiểm tra lại tài khoản trong database ở mỗi request. Tài khoản bị khóa sau khi đăng nhập sẽ nhận `403`, tài khoản đã bị xóa nhận `401`, dù token vẫn còn hạn. Role được lấy từ database tại thời điểm request.

---

## 2. MARKETS – Chợ

### GET /api/markets
Lấy danh sách tất cả chợ.

**Query Parameters:**
| Param | Type | Mô tả |
|---|---|---|
| status | string | Lọc theo trạng thái: `active`, `inactive` |

**Response (200):**
```json
{
  "data": [
    {
      "id": "uuid",
      "name": "Chợ Bến Thành",
      "address": "Quận 1, TP.HCM",
      "description": "...",
      "latitude": 10.7721,
      "longitude": 106.6980,
      "status": "active",
      "created_at": "..."
    }
  ]
}
```

### GET /api/markets/:id
Lấy chi tiết một chợ.

**Response (200):**
```json
{
  "data": {
    "id": "uuid",
    "name": "Chợ Bến Thành",
    "address": "...",
    "description": "...",
    "latitude": 10.7721,
    "longitude": 106.6980,
    "status": "active",
    "created_at": "..."
  }
}
```

**Response (404):** `{ "error": "Market not found" }`
**Response (400):** `{ "error": "Invalid ID format" }`

---

## 3. AREAS – Khu vực trong chợ

### GET /api/markets/:marketId/areas
Lấy danh sách khu vực thuộc một chợ.

**Response (200):**
```json
{
  "data": [
    {
      "id": "uuid",
      "market_id": "uuid",
      "name": "Khu A - Thực phẩm",
      "description": "...",
      "map_image_url": "...",
      "map_width": 800,
      "map_height": 600,
      "created_at": "..."
    }
  ]
}
```

**Response (404):** `{ "error": "Market not found" }` (nếu marketId không tồn tại)

### GET /api/areas/:id
Lấy chi tiết một khu vực.

**Response (200):**
```json
{
  "data": {
    "id": "uuid",
    "market_id": "uuid",
    "name": "Khu A - Thực phẩm",
    "description": "...",
    "map_image_url": "...",
    "created_at": "..."
  }
}
```

**Response (404):** `{ "error": "Area not found" }`

---

## 4. STALLS – Sạp hàng

### GET /api/stalls
Lấy danh sách sạp. Hỗ trợ bộ lọc.

**Query Parameters:**
| Param | Type | Mô tả |
|---|---|---|
| marketId | UUID | Lọc theo chợ |
| areaId | UUID | Lọc theo khu vực |
| status | string | Lọc theo trạng thái: `pending`, `approved`, `locked`, `rejected` |

**Response (200):**
```json
{
  "data": [
    {
      "id": "uuid",
      "market_id": "uuid",
      "area_id": "uuid",
      "stall_code": "A01",
      "name": "Sạp rau xanh",
      "description": "...",
      "owner_id": "uuid",
      "owner_name": "Nguyễn Văn B",
      "contact_phone": "090...",
      "status": "approved",
      "map_x": 10.5,
      "map_y": 20.3,
      "created_at": "...",
      "updated_at": "..."
    }
  ]
}
```

**Response (400):** `{ "error": "Invalid marketId format" }` (nếu UUID không hợp lệ)

### GET /api/stalls/:id
Lấy chi tiết sạp.

**Response (200):**
```json
{
  "data": {
    "id": "uuid",
    "market_id": "uuid",
    "area_id": "uuid",
    "stall_code": "A01",
    "name": "Sạp rau xanh",
    "owner_name": "Nguyễn Văn B",
    "status": "approved",
    "...": "..."
  }
}
```

**Response (404):** `{ "error": "Stall not found" }`

### PATCH /api/stalls/:id/status
Admin khóa hoặc mở khóa sạp. Chỉ cho phép `approved` → `locked` (khóa) và `locked` → `approved` (mở khóa). Không áp dụng cho sạp `pending` hoặc `rejected`. Chỉ cập nhật `status` và `updated_at`.

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `admin`
- **Request Body** (chỉ nhận duy nhất trường `status`, giá trị `locked` hoặc `approved`):
```json
{
  "status": "locked"
}
```
- **Response (200):**
```json
{
  "message": "Stall status updated successfully",
  "data": { "id": "uuid", "status": "locked", "updated_at": "..." }
}
```
- **Mã lỗi HTTP:** `400` (id không phải UUID, `status` không hợp lệ, thiếu body hoặc gửi thêm trường khác), `401` (thiếu/sai JWT), `403` (không phải admin hoặc tài khoản bị khóa), `404` (không tìm thấy sạp), `409` (sạp đang `pending`/`rejected`, đã ở trạng thái đích, hoặc vừa bị request khác đổi trạng thái), `500` (lỗi hệ thống).

---

## 5. PRODUCTS – Sản phẩm

### GET /api/products
Lấy danh sách sản phẩm công khai. Chỉ trả sản phẩm thỏa **cả ba** điều kiện: sản phẩm `approved`, sạp chứa nó `approved`, và chợ chứa sạp `active`. Sản phẩm của sạp `locked`/`pending`/`rejected` hoặc của chợ `inactive` không xuất hiện. Danh sách, tổng số (`pagination.total`), tìm kiếm và phân trang đều dùng cùng điều kiện lọc ở tầng truy vấn database. Hỗ trợ lọc, tìm kiếm, phân trang.

**Query Parameters:**
| Param | Type | Mô tả |
|---|---|---|
| stallId | UUID | Lọc theo sạp |
| marketId | UUID | Lọc theo chợ |
| areaId | UUID | Lọc theo khu vực |
| search | string | Tìm kiếm theo tên sản phẩm (ILIKE) |
| page | integer | Trang (mặc định: 1, tối thiểu: 1) |
| limit | integer | Số lượng mỗi trang (mặc định: 20, tối đa: 100) |

**Response (200):**
```json
{
  "data": [
    {
      "id": "uuid",
      "stall_id": "uuid",
      "name": "Rau muống",
      "description": "...",
      "price": 15000,
      "unit": "bó",
      "image_url": "https://...",
      "stock_quantity": 50,
      "is_in_stock": true,
      "status": "approved",
      "stall_name": "Sạp rau xanh",
      "market_id": "uuid",
      "area_id": "uuid",
      "created_at": "...",
      "updated_at": "..."
    }
  ],
  "pagination": {
    "page": 1,
    "limit": 20,
    "total": 150,
    "totalPages": 8
  }
}
```

**Response (400):**
- `{ "error": "Invalid stallId format" }` – UUID không hợp lệ
- `{ "error": "page must be a positive integer" }` – page < 1
- `{ "error": "limit must be an integer between 1 and 100" }` – limit ngoài phạm vi

### GET /api/products/:id
Lấy chi tiết một sản phẩm công khai. Áp dụng cùng điều kiện hiển thị như danh sách: sản phẩm không đủ điều kiện (chưa duyệt, ẩn, bị từ chối, sạp bị khóa/chưa duyệt, chợ không hoạt động) trả `404`.

**Response (200):**
```json
{
  "data": {
    "id": "uuid",
    "stall_id": "uuid",
    "name": "Rau muống",
    "price": 15000,
    "unit": "bó",
    "image_url": "https://...",
    "stock_quantity": 50,
    "is_in_stock": true,
    "status": "approved",
    "stall_name": "Sạp rau xanh",
    "market_id": "uuid",
    "area_id": "uuid"
  }
}
```

**Response (404):** `{ "error": "Product not found" }`

### PUT /api/products/:id/image
Upload ảnh sản phẩm lên Supabase Storage.

- **Headers:** `Authorization: Bearer <jwt>`, `Content-Type: image/jpeg | image/png | image/webp`
- **Body:** dữ liệu ảnh binary (tối đa 5 MB)
- **Quyền:** `admin` hoặc `merchant` đang `active` sở hữu sạp chứa sản phẩm (`users.id → stalls.owner_id → products.stall_id`)
- **Response (200):**
```json
{
  "message": "Tải ảnh sản phẩm thành công",
  "product_id": "uuid",
  "image_url": "https://..."
}
```
- **Mã lỗi HTTP:** `400` (ID hoặc chữ ký ảnh không hợp lệ), `401` (thiếu/sai JWT), `403` (không phải admin hoặc không sở hữu sản phẩm, hoặc tài khoản bị khóa), `404` (không tìm thấy sản phẩm), `415` (sai Content-Type), `502` (lỗi Storage).

### POST /api/products
Tiểu thương thêm sản phẩm mới vào sạp đã được duyệt (`approved`) và thuộc chợ đang hoạt động (`active`) do mình sở hữu. Trạng thái mặc định khi tạo là `pending`.

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `merchant` (`active`, sở hữu `stallId`)
- **Request Body:**
```json
{
  "stallId": "uuid",
  "name": "Rau muống",
  "description": "Rau muống tươi",
  "price": 15000,
  "unit": "bó",
  "stockQuantity": 50
}
```
- **Lưu ý:** Không chấp nhận `owner_id`, `status`, `id`, `created_at`, `updated_at`, `is_in_stock`, `image_url` từ client.
- **Response (201):**
```json
{
  "data": {
    "id": "uuid",
    "stall_id": "uuid",
    "name": "Rau muống",
    "description": "Rau muống tươi",
    "price": "15000.00",
    "unit": "bó",
    "image_url": null,
    "stock_quantity": 50,
    "is_in_stock": true,
    "status": "pending",
    "stall_name": "Sạp rau xanh",
    "stall_code": "A01",
    "stall_status": "approved",
    "market_id": "uuid",
    "market_name": "Chợ Bến Thành",
    "market_status": "active",
    "area_id": "uuid",
    "area_name": "Khu rau củ",
    "created_at": "...",
    "updated_at": "..."
  }
}
```
- **Mã lỗi HTTP:** `400` (dữ liệu không hợp lệ hoặc gửi trường hệ thống/định danh), `401` (thiếu/sai JWT), `403` (không phải merchant, tài khoản khóa, không sở hữu sạp, sạp chưa duyệt hoặc chợ ngừng hoạt động), `404` (không tìm thấy sạp), `500` (lỗi hệ thống).

### GET /api/products/mine
Tiểu thương xem danh sách sản phẩm thuộc tất cả các sạp do mình sở hữu.

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `merchant` (`active`)
- **Query Parameters:**
| Param | Type | Mô tả |
|---|---|---|
| stallId | UUID | Lọc theo một sạp cụ thể thuộc sở hữu |
| status | string | Lọc theo trạng thái: `pending`, `approved`, `hidden`, `rejected` |
| search | string | Tìm kiếm theo tên sản phẩm (ILIKE) |
| page | integer | Trang (mặc định: 1) |
| limit | integer | Số bản ghi mỗi trang (mặc định: 20, tối đa: 100) |
- **Response (200):**
```json
{
  "data": [
    {
      "id": "uuid",
      "stall_id": "uuid",
      "name": "Rau muống",
      "price": "15000.00",
      "unit": "bó",
      "stock_quantity": 50,
      "is_in_stock": true,
      "status": "pending",
      "stall_name": "Sạp rau xanh",
      "stall_code": "A01",
      "stall_status": "approved",
      "market_id": "uuid",
      "market_name": "Chợ Bến Thành",
      "area_id": "uuid",
      "area_name": "Khu rau củ"
    }
  ],
  "pagination": {
    "page": 1,
    "limit": 20,
    "total": 1,
    "totalPages": 1
  }
}
```
- **Mã lỗi HTTP:** `400` (query tham số không hợp lệ), `401` (thiếu/sai JWT), `403` (không phải merchant hoặc tài khoản bị khóa), `500` (lỗi hệ thống).

### GET /api/products/mine/:id
Tiểu thương xem chi tiết một sản phẩm thuộc sạp mình sở hữu.

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `merchant` (`active`, sở hữu sản phẩm qua sạp)
- **Response (200):** `{ "data": { "...": "..." } }`
- **Mã lỗi HTTP:** `400` (ID không đúng định dạng UUID), `401` (thiếu/sai JWT), `403` (không phải merchant hoặc sản phẩm thuộc merchant khác), `404` (không tìm thấy sản phẩm), `500` (lỗi hệ thống).

### PATCH /api/products/:id
Tiểu thương cập nhật thông tin cơ bản và tồn kho cho sản phẩm thuộc sạp mình sở hữu. Trigger database tự động đồng bộ `is_in_stock` theo `stock_quantity`.

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `merchant` (`active`, sở hữu sản phẩm qua sạp)
- **Request Body (ít nhất 1 trường):**
```json
{
  "name": "Rau muống sạch",
  "description": "Rau muống hữu cơ",
  "unit": "bó",
  "stock_quantity": 30
}
```
- **Lưu ý:** Có thể dùng `stockQuantity` hoặc `stock_quantity`. Không cho cập nhật `price`, `stall_id`, `status` hoặc các trường hệ thống tại endpoint này.
- **Response (200):** `{ "data": { "...": "..." } }`
- **Mã lỗi HTTP:** `400` (dữ liệu không hợp lệ hoặc gửi `price`/`stall_id`/`status`/trường hệ thống), `401` (thiếu/sai JWT), `403` (không phải merchant hoặc không sở hữu sản phẩm), `404` (không tìm thấy sản phẩm), `500` (lỗi hệ thống).

### PATCH /api/products/:id/price
Tiểu thương cập nhật giá sản phẩm trong transaction. Trigger database (`trg_record_product_price_change`) tự động ghi `price_history` khi giá thay đổi; backend không insert thủ công.

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `merchant` (`active`, sở hữu sản phẩm qua sạp)
- **Request Body:**
```json
{
  "price": 20000
}
```
- **Response (200):** `{ "data": { "id": "uuid", "price": "20000.00", "updated_at": "...", "...": "..." } }`
- **Mã lỗi HTTP:** `400` (giá âm hoặc không hợp lệ), `401` (thiếu/sai JWT), `403` (không phải merchant hoặc không sở hữu sản phẩm), `404` (không tìm thấy sản phẩm), `500` (lỗi hệ thống).

### PATCH /api/products/:id/status
Tiểu thương cập nhật trạng thái sản phẩm hợp lệ (hiện cho phép chuyển `approved` → `hidden`). Chặn tự duyệt (`pending`/`rejected` → `approved`) và chặn tự từ chối (`rejected`). Chưa mở chuyển đổi `hidden` → `approved`/`pending` do chưa chốt quy tắc hiển thị lại.

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `merchant` (`active`, sở hữu sản phẩm qua sạp)
- **Request Body:**
```json
{
  "status": "hidden"
}
```
- **Response (200):** `{ "data": { "id": "uuid", "status": "hidden", "updated_at": "...", "...": "..." } }`
- **Mã lỗi HTTP:** `400` (trạng thái không thuộc enum hợp lệ), `401` (thiếu/sai JWT), `403` (không phải merchant, không sở hữu sản phẩm, hoặc cố tự chuyển sang `approved`/`rejected`), `404` (không tìm thấy sản phẩm), `409` (chuyển đổi trạng thái không hợp lệ hoặc chưa được xác nhận nghiệp vụ), `500` (lỗi hệ thống).

### GET /api/products/admin
Admin xem danh sách sản phẩm ở **mọi trạng thái** (không lọc `status` thì trả tất cả). Dùng `status=pending` để xem hàng chờ duyệt.

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `admin`
- **Query:** `status` (`pending|approved|hidden|rejected`), `stallId`, `marketId`, `areaId` (UUID), `search`, `page`, `limit` (1–100)
- **Response (200):**
```json
{
  "data": [{ "id": "uuid", "name": "Cà chua", "status": "pending", "stall_id": "uuid", "stall_name": "...", "stall_owner_id": "uuid", "market_name": "...", "area_name": "...", "...": "..." }],
  "pagination": { "page": 1, "limit": 20, "total": 1, "totalPages": 1 }
}
```
- **Mã lỗi HTTP:** `400` (query không hợp lệ), `401`, `403` (không phải admin), `500`.

### GET /api/products/admin/:id
Admin xem chi tiết một sản phẩm ở mọi trạng thái.

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `admin`
- **Response (200):** `{ "data": { "id": "uuid", "status": "pending", "...": "..." } }`
- **Mã lỗi HTTP:** `400` (id không phải UUID), `401`, `403` (không phải admin), `404` (không tìm thấy sản phẩm), `500`.

### PATCH /api/products/:id/approve
Admin duyệt sản phẩm: `pending` → `approved`. Chỉ duyệt khi sạp chứa sản phẩm đang `approved` **và** chợ đang `active`. Thực hiện trong transaction: khóa lần lượt chợ (`FOR SHARE`) → sạp (`FOR UPDATE`) → sản phẩm (`FOR UPDATE`), rồi mới kiểm tra lại trạng thái, nên Admin khác khóa sạp hoặc đổi trạng thái chợ cùng lúc sẽ khiến request này chờ rồi trả `409`, không duyệt nhầm. Khóa luôn theo thứ tự này để tránh deadlock.

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `admin` (tiểu thương và khách hàng không được dùng)
- **Request Body:** rỗng (không gửi hoặc `{}`)
- **Response (200):** `{ "message": "Product approved successfully", "data": { "id": "uuid", "status": "approved", "updated_at": "...", "...": "..." } }`
- **Mã lỗi HTTP:** `400` (id không phải UUID hoặc body không rỗng), `401`, `403` (không phải admin), `404` (không tìm thấy sản phẩm), `409` (sản phẩm không ở trạng thái `pending`, sạp không ở trạng thái `approved`, hoặc chợ không `active`; trạng thái sản phẩm không bị thay đổi), `500`.

### PATCH /api/products/:id/reject
Admin từ chối sản phẩm: `pending` → `rejected`. Bảng `products` hiện **chưa có cột lưu lý do từ chối**, nên API không nhận `reason` (gửi sẽ trả `400`).

- **Headers:** `Authorization: Bearer <jwt>`
- **Quyền:** `admin`
- **Request Body:** rỗng (không gửi hoặc `{}`)
- **Response (200):** `{ "message": "Product rejected successfully", "data": { "id": "uuid", "status": "rejected", "updated_at": "...", "...": "..." } }`
- **Mã lỗi HTTP:** `400`, `401`, `403` (không phải admin), `404`, `409` (sản phẩm không ở trạng thái `pending`), `500`.

---

## 6. STALL APPLICATIONS – Đăng ký và xét duyệt mở sạp

Tất cả endpoint trong mục này đều yêu cầu header `Authorization: Bearer <jwt>`.

**Quy tắc số lượt mở sạp (đồng bộ `database/schema.sql`):**
- Mỗi tiểu thương được sở hữu **tối đa 2 sạp trong cùng một chợ**, nhưng có thể có sạp ở nhiều chợ khác nhau.
- Sạp có `status` là `pending`, `approved` hoặc `locked` đều **tính vào giới hạn**; sạp `rejected` **không tính**.
- Một yêu cầu đang chờ duyệt (`stall_applications.status = 'pending'`) **giữ 1 lượt**, không cho gửi thêm yêu cầu mới trong cùng chợ vượt số lượt còn lại; khi yêu cầu bị từ chối thì lượt đó được **giải phóng**.
- Không tính trùng yêu cầu đăng ký và sạp tương ứng (`stall_id`): đếm số sạp thực tế trong bảng `stalls`, kết hợp kiểm tra đơn `pending` để chốt lượt chờ duyệt.
- Các request gửi đồng thời được tuần tự hóa bằng `SELECT ... FOR UPDATE` trên dòng `users` và bởi database: `uq_one_pending_application`, `uq_pending_position`, `trg_check_stall_application_eligibility`, `trg_owner_slot`/`uq_owner_slot` (tự gán `owner_slot = 1 hoặc 2`), `trg_apply_position`. Backend ánh xạ lỗi trigger/index thành `409` kèm thông báo rõ nghĩa, không tạo sạp trùng hoặc cấp slot không hợp lệ.

### POST /api/stall-applications
Merchant gửi đơn đăng ký mở sạp. `applicant_id` luôn lấy từ JWT, không lấy từ body. Có thể chọn sẵn một vị trí sạp trống qua `stallId` (hoặc `stall_id`) hoặc để admin cấp sạp mới lúc duyệt.

**Request Body:**
```json
{
  "marketId": "uuid",
  "areaId": "uuid",
  "stallId": "uuid",
  "requestedStallName": "Sạp trái cây tươi",
  "businessDescription": "Kinh doanh trái cây",
  "contactPhone": "0900000001"
}
```
Trong đó `stallId` là tùy chọn; nếu có phải là UUID của sạp trống (`owner_id = null`, `status = 'pending'`) thuộc đúng `marketId`, `areaId` và chưa có đơn `pending` khác.

**Response (201):** `{ "data": { "id": "uuid", "status": "pending", "stall_id": "uuid|null", "market_name": "...", "area_name": "..." } }`

**Lỗi:** 400 (validation hoặc `stallId` sai chợ/khu vực), 401 (thiếu/sai JWT), 403 (không phải merchant), 404 (chợ/khu vực/vị trí sạp không tồn tại), 409 (đã giữ đủ 2 sạp trong chợ, đã có đơn `pending` trong chợ, vị trí sạp đã có chủ hoặc đã có đơn `pending` khác, hoặc vi phạm ràng buộc đồng thời của database).

### GET /api/stall-applications/mine
Merchant xem danh sách đơn của mình. Query: `status`, `marketId`, `areaId`, `page`, `limit`.

**Response (200):**
```json
{
  "data": [{ "id": "uuid", "status": "pending", "market_name": "Chợ Bến Thành" }],
  "pagination": { "page": 1, "limit": 20, "total": 1, "totalPages": 1 }
}
```

### GET /api/stall-applications/mine/:id
Merchant xem chi tiết một đơn của mình. Trả 404 nếu đơn thuộc người khác.

### GET /api/stall-applications
Admin xem danh sách tất cả đơn. Query: `status=pending|approved|rejected`, `marketId`, `areaId`, `page`, `limit`.

### GET /api/stall-applications/:id
Admin xem chi tiết một đơn.

### PATCH /api/stall-applications/:id/approve
Admin duyệt đơn. Trong một transaction: khóa dòng đơn và dòng người nộp đơn (`FOR UPDATE`), kiểm tra `status = 'pending'` và số sạp hiện có của chủ đơn trong chợ (< 2), rồi:
- Nếu đơn có `stall_id`: chuyển đơn sang `approved` trước để `trg_apply_position` không xử lý trùng, sau đó cập nhật đúng vị trí `stalls` đó thành `approved` với `owner_id = applicant_id`; `trg_owner_slot` tự gán `owner_slot` (1 hoặc 2).
- Nếu đơn không có `stall_id`: tạo sạp `approved` mới với mã sạp duy nhất trong chợ, `owner_id = applicant_id` (`trg_owner_slot` tự gán `owner_slot`), sau đó cập nhật đơn sang `approved` và `reviewed_at`.

**Request Body:** không bắt buộc.

**Response (200):** `{ "data": { "id": "uuid", "status": "approved", "stall_id": "uuid|null", "reviewed_at": "..." } }`

**Lỗi:** 403 (không phải admin), 404 (không tìm thấy đơn), 409 (đơn đã xử lý, chủ đơn đã giữ đủ 2 sạp trong chợ kể cả khi hai request chạy đồng thời, vị trí sạp không còn trống, hoặc `uq_owner_slot`/trigger từ chối).

### PATCH /api/stall-applications/:id/reject
Admin từ chối đơn đang chờ xử lý. Chỉ cập nhật `stall_applications.status = 'rejected'` (không xóa/sửa sạp đã duyệt của tiểu thương), nhờ đó **giải phóng 1 lượt đăng ký** trong chợ đó.

**Request Body:** `{ "reason": "Không đúng quy định" }`

**Response (200):** `{ "data": { "id": "uuid", "status": "rejected", "admin_note": "Không đúng quy định", "reviewed_at": "..." } }`

**Lỗi:** 400 (thiếu `reason`), 401 (thiếu/sai JWT), 403 (không phải admin), 404 (không tìm thấy đơn), 409 (đơn đã xử lý).

---

## 7. ORDERS – Đặt hàng và theo dõi đơn hàng

Tất cả endpoint trong mục này đều yêu cầu header `Authorization: Bearer <jwt>`.

### GET /api/orders
Admin xem danh sách tất cả đơn hàng.
- **Quyền:** `admin` (`active`)
- **Query Parameters:** `marketId` (hoặc `market_id`), `customerId` (hoặc `customer_id`), `status`, `page` (mặc định `1`), `limit` (mặc định `100`, tối đa `100`)
- **Response (200):** `{ "data": [...], "pagination": { "page": 1, "limit": 100, "total": ..., "totalPages": ... } }`

### POST /api/orders
Khách hàng tạo đơn hàng mới. Một đơn hàng chỉ thuộc **một chợ**, nhưng có thể chứa sản phẩm từ **nhiều sạp trong cùng chợ**. Toàn bộ thao tác kiểm tra trạng thái chợ/sạp/sản phẩm, khóa dòng chống đặt vượt tồn kho (`FOR SHARE` chợ/sạp → `FOR UPDATE` sản phẩm), trừ tồn kho, tạo `orders`, `order_items` và ghi `order_status_history` được thực hiện trong **một PostgreSQL transaction**.

- **Quyền:** `customer` (`active`)
- **Request Body:**
```json
{
  "marketId": "uuid (tùy chọn; nếu gửi sẽ đối chiếu khớp chợ của toàn bộ sản phẩm)",
  "deliveryAddress": "123 Nguyễn Trãi, Quận 1, TP.HCM",
  "deliveryNote": "Giao giờ hành chính",
  "deliverySlot": "2026-12-19T09:00:00.000Z",
  "items": [
    {
      "productId": "uuid",
      "quantity": 2,
      "note": "Chọn phần tươi"
    }
  ]
}
```
- **Lưu ý bảo mật & nghiệp vụ:**
  - `customer_id` luôn lấy từ JWT; từ chối (`400`) nếu client gửi `customer_id`, `customerId`, `user_id`, `userId`, `status`, `payment_status`, `subtotal`, `delivery_fee`, `total_amount`, `unit_price`, `price`, `line_total` hoặc các trường hệ thống.
  - Giá sản phẩm (`unit_price`), tên sản phẩm (`product_name`), đơn vị tính (`unit`) được chụp (snapshot) trực tiếp từ database tại thời điểm đặt hàng.
  - `subtotal`, `delivery_fee` (tạm theo `DEFAULT 0` của schema do chưa chốt công thức phí giao hàng) và `total_amount` do backend tính toán.
  - `orders.status` khởi tạo là `pending`; `orders.payment_status` khởi tạo là `pending`.
- **Response (201):**
```json
{
  "data": {
    "id": "uuid",
    "market_id": "uuid",
    "market_name": "Chợ Bến Thành",
    "market_address": "...",
    "customer_id": "uuid",
    "shopper_id": null,
    "assigned_by": null,
    "delivery_address": "123 Nguyễn Trãi, Quận 1, TP.HCM",
    "delivery_note": "Giao giờ hành chính",
    "delivery_slot": "2026-12-19T09:00:00.000Z",
    "subtotal": "30000.00",
    "delivery_fee": "0.00",
    "total_amount": "30000.00",
    "payment_status": "pending",
    "status": "pending",
    "created_at": "...",
    "updated_at": "...",
    "items": [
      {
        "id": "uuid",
        "order_id": "uuid",
        "market_id": "uuid",
        "product_id": "uuid",
        "stall_id": "uuid",
        "stall_name": "Sạp rau xanh",
        "stall_code": "B01",
        "stall_status": "approved",
        "area_id": "uuid",
        "area_name": "Khu rau củ",
        "product_name": "Rau muống",
        "unit": "bó",
        "unit_price": "15000.00",
        "quantity": 2,
        "note": "Chọn phần tươi",
        "line_total": "30000.00",
        "product_image_url": "..."
      }
    ],
    "status_history": [
      {
        "id": "uuid",
        "order_id": "uuid",
        "old_status": null,
        "new_status": "pending",
        "changed_by": "uuid",
        "note": "Đơn hàng được tạo",
        "created_at": "..."
      }
    ]
  }
}
```
- **Mã lỗi HTTP:** `400` (dữ liệu không hợp lệ, gửi trường bị cấm, hoặc sản phẩm thuộc nhiều chợ khác nhau), `401` (thiếu/sai JWT), `403` (không phải `customer` hoặc tài khoản bị khóa), `404` (không tìm thấy chợ hoặc sản phẩm), `409` (chợ ngừng hoạt động, sạp chưa duyệt/bị khóa, sản phẩm chưa duyệt/ẩn/từ chối, hoặc tồn kho không đủ), `500` (lỗi hệ thống).

### GET /api/orders/mine
Khách hàng xem danh sách đơn hàng của chính mình.
- **Quyền:** `customer` (`active`)
- **Query Parameters:** `status` (`all|pending|confirmed|preparing|ready|shopping|delivering|delivered|completed|cancelled`), `paymentStatus` (`pending|paid|failed|refunded`), `marketId` (UUID), `page` (mặc định `1`), `limit` (mặc định `20`, tối đa `100`).
- **Response (200):**
```json
{
  "data": [
    {
      "id": "uuid",
      "market_id": "uuid",
      "market_name": "Chợ Bến Thành",
      "customer_id": "uuid",
      "delivery_address": "...",
      "subtotal": "30000.00",
      "delivery_fee": "0.00",
      "total_amount": "30000.00",
      "payment_status": "pending",
      "status": "pending",
      "item_count": 1,
      "created_at": "...",
      "updated_at": "..."
    }
  ],
  "pagination": { "page": 1, "limit": 20, "total": 1, "totalPages": 1 }
}
```

### GET /api/orders/mine/:id
Khách hàng xem chi tiết một đơn hàng của chính mình (bao gồm danh sách sản phẩm, sạp hàng, số lượng, đơn giá, thành tiền và lịch sử trạng thái).
- **Quyền:** `customer` (`active`, là chủ đơn hàng)
- **Response (200):** `{ "data": { "...": "...", "items": [...], "status_history": [...] } }`
- **Mã lỗi HTTP:** `400` (ID không đúng định dạng UUID), `401` (thiếu/sai JWT), `403` (không phải `customer` hoặc đơn hàng thuộc khách hàng khác), `404` (không tìm thấy đơn hàng), `500`.

### PATCH /api/orders/:id/assign
Admin gán hoặc đổi shopper phân công cho đơn hàng. **Chốt chặn bắt buộc ở phía server** (không chỉ dựa vào danh sách mà admin app lọc): trong transaction có `SELECT ... FOR UPDATE` dòng đơn, kiểm tra shopper có `role = 'shopper'`, `status = 'active'` và `shopper.market_id = order.market_id`; đồng thời từ chối phân công lại khi đơn đã `delivered`, `completed` hoặc `cancelled`.
- **Quyền:** `admin` (`active`)
- **Request Body:** `{ "shopperId": "uuid" }` (chấp nhận `shopper_id`, không nhận thêm trường khác)
- **Response (200):** `{ "data": { "id": "uuid", "shopper_id": "uuid", "assigned_by": "uuid", "status": "...", "items": [...], "status_history": [...] } }`
- **Mã lỗi HTTP:** `400` (ID đơn hoặc `shopperId` sai định dạng/thừa trường), `401` (thiếu/sai JWT), `403` (không phải `admin` hoặc tài khoản admin bị khóa), `404` (không tìm thấy đơn), `409` (shopper không đúng role `shopper`, không `active`, thuộc chợ khác với đơn hàng, hoặc đơn đã kết thúc), `500`.

### GET /api/orders/assigned
Người đi chợ hộ (`shopper`) xem danh sách đơn hàng được phân công cho mình (đã hợp nhất bộ lọc từ `orders.routes.js` cũ, giữ nguyên `GET /api/orders` dành riêng cho `admin`).
- **Quyền:** `shopper` (`active`)
- **Query Parameters:**
  - `market_id` hoặc `marketId` (UUID, tùy chọn; không được xung đột)
  - `status` (`all|pending|confirmed|preparing|ready|shopping|delivering|delivered|completed|cancelled`, lọc chính xác từng trạng thái)
  - `date` (`YYYY-MM-DD`, lọc theo ngày tạo đơn theo múi giờ `UTC+7`)
  - `keyword` hoặc `q` (tìm theo mã đơn, tên chợ, tên/SĐT khách hàng, địa chỉ, lý do hủy, tên sản phẩm, tên/mã sạp; tối đa 200 ký tự)
  - `page` (mặc định `1`), `limit` (mặc định `20`, tối đa `100`)
- **Response (200):** `{ "data": [{ "...", "market_name": "...", "customer_name": "...", "customer_phone": "...", "item_count": 2, "complaint_count": 0 }], "pagination": { "page": 1, "limit": 20, "total": 1, "totalPages": 1 } }`
- **Mã lỗi HTTP:** `400` (tham số không hợp lệ hoặc xung đột), `401`, `403` (không phải `shopper` hoặc tài khoản bị khóa), `500`.

### GET /api/orders/:id
Xem chi tiết một đơn hàng (kèm thông tin chợ, khách hàng, shopper, `complaint_count`, `items` và `status_history`). Không trả `password_hash` hay thông tin nhạy cảm.
- **Quyền:** `admin` (`active`) xem mọi đơn; `customer` (`active`) chỉ xem đơn của mình; `shopper` (`active`) chỉ xem đơn được giao cho mình.
- **Response (200):** `{ "data": { "id": "uuid", "market_name": "...", "customer_name": "...", "shopper_name": "...", "complaint_count": 0, "items": [...], "status_history": [...] } }`
- **Mã lỗi HTTP:** `400` (ID không phải UUID), `401`, `403` (không có quyền xem đơn hàng này), `404` (không tìm thấy đơn hàng), `500`.

### PATCH /api/orders/:id/status
Cập nhật trạng thái đơn hàng theo quy trình chuẩn 9 trạng thái trong `constants/order-statuses.js` (giữ riêng `delivered` và `completed`, **không** tự gộp `completed` thành `delivered`). Mọi thay đổi đều chạy trong transaction (`FOR UPDATE`) và ghi vào `order_status_history`.

- **Phân quyền trạng thái:** Shopper được phân công chỉ cập nhật `ready → shopping → delivering → delivered`; không được cập nhật các trạng thái Admin (`confirmed`, `preparing`, `ready`), không được bỏ qua bước `shopping`, không được chuyển `delivered → completed` và không được hủy đơn. Admin tiếp tục dùng các chuyển trạng thái quản trị theo quy tắc bên dưới.
- **Quyền:**
  - Chuyển trạng thái xử lý: `admin` (`active`) hoặc `shopper` (`active`, được phân công cho đơn). `customer` bị từ chối `403`.
  - Chuyển sang `cancelled`: `admin` (`active`) hoặc `customer` (`active`, là chủ đơn). `shopper` bị từ chối `403`.
- **Luồng chuyển hợp lệ:**
  - `pending → confirmed | cancelled`
  - `confirmed → preparing | cancelled`
  - `preparing → ready | cancelled`
  - `ready → shopping | delivering | cancelled` (cần đã phân công `shopper_id` khi sang `shopping`)
  - `shopping → delivering | cancelled`
  - `delivering → delivered | cancelled` (chuyển sang `delivered` tự đặt `payment_status = 'paid'` nếu đang là `pending`/`unpaid`)
  - `delivered → completed` (không được hủy sau khi đã giao)
  - `completed`, `cancelled`: trạng thái kết thúc, không được chuyển sang trạng thái khác.
- **Request Body:** `{ "status": "confirmed", "note": "tùy chọn" }` (nếu `status = "cancelled"`, bắt buộc gửi `cancelReason` / `cancel_reason` / `reason`).
- **Response (200):** `{ "data": { "id": "uuid", "status": "...", "payment_status": "...", "items": [...], "status_history": [...] } }`
- **Mã lỗi HTTP:** `400` (thiếu/sai `status`, thiếu lý do khi hủy, trường lạ), `401`, `403` (sai vai trò hoặc không sở hữu/không được phân công), `404` (không tìm thấy đơn), `409` (sai thứ tự trạng thái, đơn đã kết thúc, chưa gán shopper cho `shopping`), `500`.

### PATCH /api/orders/:id/cancel
Hủy đơn hàng kèm lý do, hoàn tồn kho sản phẩm (khóa sản phẩm theo thứ tự ID tăng dần để tránh deadlock) và ghi lịch sử `order_status_history` trong cùng một PostgreSQL transaction.
- **Quyền:** `admin` (`active`) hoặc `customer` (`active`, là chủ đơn). `shopper` bị từ chối `403`.
- **Request Body:** `{ "cancelReason": "Đổi lịch nhận hàng" }` (chấp nhận `cancel_reason` hoặc `reason`, bắt buộc không rỗng, tối đa 2000 ký tự).
- **Response (200):** `{ "data": { "id": "uuid", "status": "cancelled", "cancellation_reason": "Đổi lịch nhận hàng", "items": [...], "status_history": [...] } }`
- **Mã lỗi HTTP:** `400` (thiếu/sai lý do, trường lạ, xung đột alias), `401`, `403` (không có quyền hủy đơn), `404` (không tìm thấy đơn), `409` (đơn đã `delivered`, `completed` hoặc `cancelled`), `500`.

> **Ghi chú tương thích schema:** Các endpoint trong `order.routes.js` chỉ đọc/ghi các cột có sẵn trong `database/schema.sql` (`status`, `payment_status`, `cancellation_reason`, `updated_at`, `shopper_id`, `assigned_by`). Các cột mở rộng từ `database/migrations/003_orders.sql` (`assigned_at`, `delivered_at`, `cancelled_at`, `stock_reserved`, `payment_method`) chưa có trong `schema.sql` nên chưa ghi trực tiếp vào DB. Router cũ `backend/src/routes/orders.routes.js` không được mount trong `app.js`.

---

## 8. SHOPPERS – Danh sách shopper theo chợ (Admin)

### GET /api/shoppers?market_id={marketId}
Ứng dụng admin lấy danh sách người đi chợ hộ đang hoạt động của **một chợ cụ thể** để phân công đơn hàng.
- **Quyền:** `admin` (`active`). Tài khoản `customer`, `merchant`, `shopper` hoặc admin bị khóa đều bị từ chối `403`.
- **Query Parameters:**
  - `market_id` (**bắt buộc**, UUID hợp lệ của chợ); chấp nhận `marketId` nếu không xung đột với `market_id`.
- **Điều kiện SQL (parameterized):** `role = 'shopper' AND status = 'active' AND market_id = $1 ORDER BY full_name ASC, id ASC`. Chỉ trả `id`, `full_name`, `phone`; **không trả** `password_hash`, email, trạng thái hay thông tin nhạy cảm khác.
- **Response (200):**
```json
{
  "success": true,
  "data": [
    {
      "id": "e0000000-0000-4000-8000-000000000001",
      "full_name": "Nguyễn Văn A",
      "phone": "0901000001"
    }
  ]
}
```
- Không có shopper phù hợp vẫn trả `200` với `"data": []`.
- **Mã lỗi HTTP:** `400` (thiếu `market_id`, sai định dạng UUID hoặc `market_id`/`marketId` xung đột), `401` (thiếu/sai JWT), `403` (không phải admin đang hoạt động), `500`.
- **Ví dụ gọi API:**
```bash
curl -X GET "http://localhost:3000/api/shoppers?market_id=11111111-1111-4111-8111-111111111111" \
  -H "Authorization: Bearer <ADMIN_JWT>"
```

---

## 9. ADMIN STATISTICS – Thống kê quản trị (Admin)

Tất cả endpoint bên dưới **chỉ dành cho tài khoản `admin` đang `active`**. Người dùng chưa đăng nhập bị trả `401`; tài khoản `customer`, `merchant`, `shopper` hoặc `admin` bị khóa bị trả `403`.

- **Múi giờ thống nhất:** `Asia/Ho_Chi_Minh` (`UTC+7`, offset `+07:00`). Mọi bộ lọc ngày/tháng/năm/khoảng ngày được quy đổi sang khoảng nửa mở `[start, end)` theo `UTC+7`.
- **Nguồn thời gian:**
  - **Doanh thu:** chỉ tính đơn hàng có `orders.status = 'completed'` **và có bản ghi lịch sử `new_status = 'completed'` trong `order_status_history`** (kể cả khi không lọc thời gian). Không tính `delivered`, `cancelled` hoặc các trạng thái đang xử lý. Doanh thu tính bằng `SUM(orders.total_amount)` (mỗi đơn tối đa 1 lần bằng `MAX(h.created_at)`) và lọc theo `order_status_history.created_at`, **không dùng `orders.created_at`**. Đơn `completed` thiếu lịch sử được báo riêng qua `missing_completed_at_count`.
  - **Đơn hàng & tỷ lệ hủy:** lọc theo `orders.created_at`. `cancellation_rate = (cancelled_orders / total_orders) * 100` (trả `0` nếu `total_orders = 0`).
  - **Sạp hoạt động:** chỉ tính `stalls.status = 'approved'` thuộc chợ `markets.status = 'active'`; thống kê riêng theo từng chợ và tổng toàn hệ thống.

### Query parameters thời gian (áp dụng cho `/overview`, `/revenue`, `/orders/status`)
- `market_id` (tùy chọn, UUID; chấp nhận `marketId` nếu không xung đột với `market_id`).
- `period` (tùy chọn: `day | month | year | range`; nếu bỏ trống server tự suy ra từ tham số được truyền).
- `date` (`YYYY-MM-DD`, dùng cho `period=day`).
- `month` (`YYYY-MM`, hoặc số `1..12` đi kèm `year`, dùng cho `period=month`).
- `year` (`YYYY`, dùng cho `period=year`).
- `from`, `to` (`YYYY-MM-DD`, lọc khoảng ngày bao gồm cả ngày đầu và ngày cuối, dùng cho `period=range`).
- `group_by` (chỉ `/revenue`, tùy chọn: `day | month | year`; chấp nhận `groupBy` nếu không xung đột; mặc định `month` khi `period=year|all`, ngược lại `day`).

### GET /api/admin/statistics/overview
Lấy thống kê tổng quan gồm doanh thu, tổng đơn, đơn hủy, tỷ lệ hủy và số sạp hoạt động.
- **Quyền:** `admin` (`active`)
- **Response (200):**
```json
{
  "success": true,
  "data": {
    "filters": {
      "period": "day",
      "timezone": "Asia/Ho_Chi_Minh",
      "offset": "+07:00",
      "market_id": null,
      "date": "2026-12-25",
      "month": null,
      "year": null,
      "from": null,
      "to": null,
      "start": "2026-12-25T00:00:00+07:00",
      "end": "2026-12-26T00:00:00+07:00"
    },
    "revenue": {
      "total_revenue": 280000,
      "subtotal_revenue": 250000,
      "delivery_fee_total": 30000,
      "completed_orders": 2,
      "missing_completed_at_count": 0,
      "time_field": "order_status_history.created_at (new_status = completed)"
    },
    "orders": {
      "total_orders": 5,
      "cancelled_orders": 1,
      "cancellation_rate": 20,
      "time_field": "orders.created_at"
    },
    "active_stalls": {
      "total_active_stalls": 3,
      "markets": [
        { "market_id": "uuid", "market_name": "Chợ Bến Thành", "active_stall_count": 2 },
        { "market_id": "uuid", "market_name": "Chợ Bình Tây", "active_stall_count": 1 }
      ]
    }
  }
}
```

### GET /api/admin/statistics/revenue
Lấy tổng doanh thu và chuỗi doanh thu theo ngày/tháng/năm.
- **Quyền:** `admin` (`active`)
- **Response (200):**
```json
{
  "success": true,
  "data": {
    "filters": {
      "period": "range",
      "timezone": "Asia/Ho_Chi_Minh",
      "offset": "+07:00",
      "market_id": null,
      "date": null,
      "month": null,
      "year": null,
      "from": "2026-12-25",
      "to": "2027-01-01",
      "start": "2026-12-25T00:00:00+07:00",
      "end": "2027-01-02T00:00:00+07:00",
      "group_by": "day"
    },
    "summary": {
      "total_revenue": 395000,
      "subtotal_revenue": 350000,
      "delivery_fee_total": 45000,
      "completed_orders": 3,
      "missing_completed_at_count": 0,
      "time_field": "order_status_history.created_at (new_status = completed)"
    },
    "series": [
      { "period": "2026-12-25", "total_revenue": 280000, "subtotal_revenue": 250000, "delivery_fee_total": 30000, "completed_orders": 2 },
      { "period": "2027-01-01", "total_revenue": 115000, "subtotal_revenue": 100000, "delivery_fee_total": 15000, "completed_orders": 1 }
    ]
  }
}
```

### GET /api/admin/statistics/active-stalls
Thống kê số lượng sạp đang hoạt động (`approved`) riêng theo từng chợ đang hoạt động (`active`) và tổng toàn hệ thống.
- **Quyền:** `admin` (`active`)
- **Query Parameters:** `market_id` (tùy chọn, UUID; chấp nhận `marketId`). Chợ `inactive` hoặc sạp `pending`/`locked`/`rejected` không được tính.
- **Response (200):**
```json
{
  "success": true,
  "data": {
    "market_id": null,
    "total_active_stalls": 3,
    "markets": [
      { "market_id": "uuid", "market_name": "Chợ Bến Thành", "active_stall_count": 2 },
      { "market_id": "uuid", "market_name": "Chợ Bình Tây", "active_stall_count": 1 },
      { "market_id": "uuid", "market_name": "Chợ Mới", "active_stall_count": 0 }
    ]
  }
}
```

### GET /api/admin/statistics/orders/status
Thống kê tình trạng đơn hàng theo đầy đủ 9 trạng thái (giữ riêng `delivered` và `completed`, lọc theo `created_at`).
- **Quyền:** `admin` (`active`)
- **Response (200):**
```json
{
  "success": true,
  "data": {
    "filters": {
      "period": "day",
      "timezone": "Asia/Ho_Chi_Minh",
      "offset": "+07:00",
      "market_id": null,
      "date": "2026-12-25",
      "month": null,
      "year": null,
      "from": null,
      "to": null,
      "start": "2026-12-25T00:00:00+07:00",
      "end": "2026-12-26T00:00:00+07:00"
    },
    "time_field": "orders.created_at",
    "total_orders": 6,
    "cancelled_orders": 1,
    "cancellation_rate": 16.67,
    "by_status": {
      "pending": 1,
      "confirmed": 0,
      "preparing": 0,
      "ready": 0,
      "shopping": 0,
      "delivering": 0,
      "delivered": 1,
      "completed": 3,
      "cancelled": 1
    },
    "statuses": [
      { "status": "pending", "count": 1 },
      { "status": "confirmed", "count": 0 },
      { "status": "preparing", "count": 0 },
      { "status": "ready", "count": 0 },
      { "status": "shopping", "count": 0 },
      { "status": "delivering", "count": 0 },
      { "status": "delivered", "count": 1 },
      { "status": "completed", "count": 3 },
      { "status": "cancelled", "count": 1 }
    ]
  }
}
```

- **Mã lỗi HTTP chung:** `400` (tham số ngày/tháng/năm không hợp lệ, `from > to`, trộn lẫn bộ lọc xung đột, `market_id`/`group_by`/`period` sai định dạng), `401` (thiếu/sai JWT), `403` (không phải admin đang hoạt động), `500` (lỗi hệ thống).

---

## 10. COMPLAINTS – Khiếu nại và hình ảnh khiếu nại

Tất cả endpoint trong mục này đều yêu cầu header `Authorization: Bearer <jwt>`.

**Lưu ý kiến trúc dữ liệu:**
- Theo `database/schema.sql`, bảng `complaints` không có cột `image_url`; ảnh khiếu nại được lưu trong bảng `complaint_images (id, complaint_id, image_url, created_at)` gắn khóa ngoại `complaint_id -> complaints(id)`.
- Migration mới [database/migrations/006_complaint_category.sql](../database/migrations/006_complaint_category.sql) bổ sung cột `category VARCHAR(100)` (cho phép `NULL`, không ảnh hưởng dữ liệu hiện có) phục vụ phân loại khiếu nại và chỉ mục `idx_complaints_status_created_at`. Cần người phụ trách Database áp dụng migration trước khi dùng trên Supabase.
- Xử lý khiếu nại **không tự động thay đổi** `orders.status` hoặc `orders.payment_status`.

**Trạng thái khiếu nại & quy tắc chuyển đổi:**
- `pending`: mới tạo, chờ Admin/BQL tiếp nhận (`pending → processing`, `pending → rejected`).
- `processing`: Admin/BQL đã tiếp nhận và đang xử lý (`processing → resolved`, `processing → rejected`).
- `resolved`: đã giải quyết và **đóng** (không được sửa đổi hay đổi trạng thái).
- `rejected`: đã từ chối và **đóng** (không được sửa đổi hay đổi trạng thái).

**Quy trình chuẩn trên Client / Admin:**
1. Khách hàng gọi `POST /api/complaints` với JSON `{ orderId, title, content }` → nhận về `complaintId` (`status = 'pending'`, HTTP `201`).
2. Nếu khách hàng có đính kèm ảnh, gọi `PUT /api/complaints/:complaintId/image` bằng `multipart/form-data` (kèm 1 file ảnh trường `image` hoặc `file`). Gọi lại trên cùng `complaintId` sẽ **thay thế ảnh cũ**, không tạo khiếu nại mới.
3. Khách hàng hoặc Admin gọi `GET /api/complaints/:id` để xem chi tiết khiếu nại (kèm ảnh, thông tin khách hàng, người xử lý và thông tin đơn hàng).
4. Admin/BQL gọi `GET /api/complaints` để lọc danh sách theo trạng thái, phân loại, chợ, khách hàng hoặc mã đơn hàng.
5. Admin/BQL gọi `PATCH /api/complaints/:id/accept` để tiếp nhận khiếu nại (`pending → processing`).
6. Admin/BQL gọi `PATCH /api/complaints/:id` để phân loại (`category`), ghi hướng xử lý (`resolution_method`) và gửi phản hồi khách hàng (`admin_response`).
7. Admin/BQL gọi `PATCH /api/complaints/:id/status` với `status = 'resolved'` (hoặc `'rejected'`) để cập nhật kết quả và đóng khiếu nại. Sau khi đóng, mọi chỉnh sửa hoặc tải ảnh tiếp theo đều bị chặn (`409`).

### GET /api/complaints
Admin/BQL xem danh sách toàn bộ khiếu nại kèm bộ lọc, phân trang, thông tin khách hàng, người xử lý, ảnh đại diện và tóm tắt đơn hàng.
- **Quyền:** `admin` (`active`)
- **Query Parameters:**
  - `marketId` (hoặc `market_id`, UUID)
  - `orderId` (hoặc `order_id`, UUID chính xác)
  - `customerId` (hoặc `customer_id`, UUID)
  - `status` (`pending|processing|resolved|rejected|all`)
  - `category` (chuỗi phân loại tối đa 100 ký tự)
  - `search` (hoặc `q`, `orderCode`, `order_code`, tối đa 200 ký tự — tìm theo mã/chuỗi `order_id`, `title`, hoặc `content`)
  - `page` (số nguyên dương, mặc định `1`)
  - `limit` (số nguyên `1..100`, mặc định `100`)
- **Response (200):**
```json
{
  "data": [
    {
      "id": "uuid",
      "order_id": "uuid",
      "customer_id": "uuid",
      "title": "Hàng bị dập khi giao",
      "content": "Bó rau muống bị dập nát, nhờ chợ hỗ trợ kiểm tra giúp.",
      "status": "processing",
      "category": "quality",
      "admin_response": "BQL đã tiếp nhận và đang liên hệ tiểu thương.",
      "handled_by": "uuid",
      "resolution_method": "Đổi trả / hoàn tiền",
      "created_at": "2026-12-26T12:00:00.000Z",
      "processed_at": "2026-12-26T13:00:00.000Z",
      "resolved_at": null,
      "market_id": "uuid",
      "market_name": "Chợ Bến Thành",
      "order_status": "completed",
      "order_payment_status": "paid",
      "order_total_amount": "150000.00",
      "customer_name": "Nguyễn Văn A",
      "customer_phone": "0901000001",
      "customer_email": "khach@example.com",
      "handler_name": "Admin BQL",
      "image_url": "https://.../complaints/<complaintId>/<uuid>.png",
      "image_count": 1
    }
  ],
  "pagination": {
    "page": 1,
    "limit": 100,
    "total": 1,
    "totalPages": 1
  }
}
```
- **Mã lỗi HTTP:** `400` (UUID sai, `status` sai, xung đột bộ lọc, phân trang sai), `401` (thiếu/sai JWT), `403` (không phải `admin` đang hoạt động), `500`.

### POST /api/complaints
Khách hàng tạo khiếu nại mới cho đơn hàng thuộc quyền sở hữu của mình.
- **Quyền:** `customer` (`active`)
- **Content-Type:** `application/json`
- **Request Body:**
```json
{
  "orderId": "uuid",
  "title": "Hàng bị dập khi giao",
  "content": "Bó rau muống bị dập nát, nhờ chợ hỗ trợ kiểm tra giúp."
}
```
- **Trường bắt buộc:** `orderId` (hoặc `order_id`, UUID hợp lệ), `title` (không rỗng, tối đa 200 ký tự), `content` (không rỗng, tối đa 5000 ký tự).
- **Bảo mật:** `customer_id` luôn lấy từ JWT và trạng thái khởi tạo luôn là `pending`. Từ chối (`400`) nếu client gửi `customer_id`/`customerId`/`user_id`/`userId`, `status`, `category`, `handled_by`, `processed_at`, `resolved_at`, `admin_response`, `resolution_method`, `id`, `image_url` hoặc trường không hợp lệ.
- **Response (201):**
```json
{
  "complaintId": "uuid",
  "data": {
    "id": "uuid",
    "complaintId": "uuid",
    "order_id": "uuid",
    "customer_id": "uuid",
    "title": "Hàng bị dập khi giao",
    "content": "Bó rau muống bị dập nát, nhờ chợ hỗ trợ kiểm tra giúp.",
    "status": "pending",
    "category": null,
    "image_url": null,
    "images": [],
    "admin_response": null,
    "handled_by": null,
    "resolution_method": null,
    "created_at": "2026-12-26T12:00:00.000Z",
    "processed_at": null,
    "resolved_at": null
  }
}
```
- **Mã lỗi HTTP:** `400` (thiếu trường, sai định dạng, vượt độ dài, gửi trường bị cấm), `401` (thiếu/sai JWT), `403` (không phải `customer`, tài khoản bị khóa, hoặc đơn hàng thuộc khách hàng khác), `404` (không tìm thấy đơn hàng), `500`.

### PUT /api/complaints/:complaintId/image
Chủ sở hữu khiếu nại tải lên lần đầu hoặc thay thế ảnh minh chứng của khiếu nại.
- **Quyền:** `customer` (`active`, là chủ sở hữu khiếu nại)
- **Content-Type:** `multipart/form-data`
- **File field:** 1 file ảnh duy nhất (tên trường khuyến nghị `image` hoặc `file`).
- **Ràng buộc tệp:** chỉ chấp nhận `image/jpeg`, `image/png`, `image/webp`; kiểm tra **magic bytes** thực tế khớp MIME type; dung lượng tối đa **5MB** (`5242880` bytes). Lưu trên Supabase Storage theo đường dẫn `complaints/{complaintId}/{uuid}.{ext}` (cùng bucket `STORAGE_BUCKET`, mặc định `product-images`).
- **Quy tắc trạng thái & nhất quán:**
  - Không cho phép cập nhật ảnh khi khiếu nại đã ở trạng thái `resolved` hoặc `rejected` (`409`).
  - Không tạo bản ghi `complaints` mới khi upload ảnh.
  - Nếu upload Storage thành công nhưng cập nhật database thất bại (hoặc kiểm tra lại `FOR UPDATE` thất bại), file mới tải lên sẽ bị xóa khỏi Storage để tránh file mồ côi.
  - Nếu thay thế ảnh thành công, ảnh cũ trên Storage (thuộc tiền tố `complaints/{complaintId}/`) sẽ được dọn sau khi transaction DB commit.
- **Response (200):**
```json
{
  "message": "Tải ảnh khiếu nại thành công",
  "complaintId": "uuid",
  "image_url": "https://<project>.supabase.co/storage/v1/object/public/product-images/complaints/<complaintId>/<uuid>.png"
}
```
- **Mã lỗi HTTP:** `400` (sai `complaintId`, thiếu file, gửi nhiều hơn 1 file, file rỗng, nội dung tệp không khớp chữ ký ảnh, boundary sai), `401` (thiếu/sai JWT), `403` (không phải `customer`, tài khoản bị khóa, hoặc khiếu nại thuộc người khác), `404` (không tìm thấy khiếu nại), `409` (khiếu nại đã `resolved` hoặc `rejected`), `413` (vượt quá 5MB), `415` (không phải `multipart/form-data` hoặc MIME không phải JPG/PNG/WEBP), `502` (lỗi Supabase Storage), `500`.

### GET /api/complaints/:id
Xem chi tiết một khiếu nại kèm ảnh (`image_url`, `images`), thông tin khách hàng, người xử lý, hướng xử lý, phản hồi và tóm tắt đơn hàng liên quan.
- **Quyền:** `admin` (`active`) xem được mọi khiếu nại; `customer` (`active`) chỉ xem được khiếu nại của chính mình.
- **Response (200):**
```json
{
  "data": {
    "id": "uuid",
    "complaintId": "uuid",
    "order_id": "uuid",
    "customer_id": "uuid",
    "title": "Hàng bị dập khi giao",
    "content": "Bó rau muống bị dập nát, nhờ chợ hỗ trợ kiểm tra giúp.",
    "status": "processing",
    "category": "quality",
    "image_url": "https://.../complaints/<complaintId>/<uuid>.png",
    "images": [
      {
        "id": "uuid",
        "image_url": "https://.../complaints/<complaintId>/<uuid>.png",
        "created_at": "2026-12-26T12:01:00.000Z"
      }
    ],
    "admin_response": "BQL đã tiếp nhận.",
    "handled_by": "uuid",
    "resolution_method": "Liên hệ tiểu thương đổi hàng",
    "created_at": "2026-12-26T12:00:00.000Z",
    "processed_at": "2026-12-26T13:00:00.000Z",
    "resolved_at": null,
    "customer": {
      "id": "uuid",
      "full_name": "Nguyễn Văn A",
      "phone": "0901000001",
      "email": "khach@example.com"
    },
    "handler": {
      "id": "uuid",
      "full_name": "Admin BQL"
    },
    "order": {
      "id": "uuid",
      "market_id": "uuid",
      "market_name": "Chợ Bến Thành",
      "status": "completed",
      "payment_status": "paid",
      "total_amount": "150000.00",
      "delivery_address": "123 Nguyễn Trãi, Quận 1, TP.HCM",
      "delivery_note": "Giao giờ hành chính",
      "created_at": "2026-12-25T10:00:00.000Z"
    }
  }
}
```
- **Mã lỗi HTTP:** `400` (ID không phải UUID), `401` (thiếu/sai JWT), `403` (role không hợp lệ, tài khoản bị khóa, hoặc khách hàng xem khiếu nại của người khác), `404` (không tìm thấy khiếu nại), `500`.

### PATCH /api/complaints/:id/accept
Admin/BQL tiếp nhận khiếu nại đang chờ (`pending → processing`), ghi nhận `handled_by` từ JWT và `processed_at`.
- **Quyền:** `admin` (`active`)
- **Request Body:** rỗng (hoặc `{}`). Từ chối (`400`) nếu gửi trường bất kỳ.
- **Response (200):** `{ "message": "Tiếp nhận khiếu nại thành công", "data": { ...chi tiết khiếu nại... } }`.
- **Mã lỗi HTTP:** `400` (ID sai UUID hoặc gửi field thừa), `401`, `403` (không phải `admin` đang hoạt động), `404` (không tìm thấy khiếu nại), `409` (khiếu nại không ở `pending` hoặc đã đóng `resolved`/`rejected`), `500`.

### PATCH /api/complaints/:id
Admin/BQL phân loại khiếu nại, ghi hướng xử lý hoặc gửi phản hồi khách hàng (khi khiếu nại chưa đóng).
- **Quyền:** `admin` (`active`)
- **Content-Type:** `application/json`
- **Request Body** (phải có ít nhất 1 trường):
```json
{
  "category": "quality",
  "resolution_method": "Liên hệ tiểu thương đổi hàng hoặc hoàn tiền",
  "admin_response": "BQL đã kiểm tra hình ảnh và đang làm việc với tiểu thương."
}
```
- Hỗ trợ cả camelCase (`resolutionMethod`, `adminResponse`) và snake_case (`resolution_method`, `admin_response`), chặn xung đột (`400`).
- **Bảo mật:** `handled_by` luôn lấy từ JWT; `processed_at` tự ghi nhận (`COALESCE(processed_at, NOW())`). Chặn (`400`) nếu client gửi `status`, `handled_by`, `processed_at`, `resolved_at`, `customer_id`, `order_id`, `title`, `content`, `id`, `image_url`, `images` hoặc trường lạ. Chặn (`409`) nếu khiếu nại đã đóng (`resolved`/`rejected`).
- **Response (200):** `{ "message": "Cập nhật xử lý khiếu nại thành công", "data": { ...chi tiết khiếu nại... } }`.
- **Mã lỗi HTTP:** `400`, `401`, `403`, `404`, `409` (`COMPLAINT_CLOSED`), `500`.

### PATCH /api/complaints/:id/status
Admin/BQL cập nhật kết quả xử lý hoặc đóng khiếu nại (`resolved` / `rejected`).
- **Quyền:** `admin` (`active`)
- **Content-Type:** `application/json`
- **Request Body:**
```json
{
  "status": "resolved",
  "category": "quality",
  "resolution_method": "Hoàn tiền mặt cho khách hàng",
  "admin_response": "BQL đã hoàn tất xử lý và bồi hoàn cho bạn."
}
```
- **Quy tắc chuyển đổi & đóng khiếu nại:**
  - `pending → processing | rejected`
  - `processing → resolved | rejected`
  - `resolved` / `rejected` là trạng thái đã đóng, không cho phép chuyển tiếp (`409 COMPLAINT_CLOSED`).
  - Khi chuyển sang `resolved`: bắt buộc có `resolution_method` và `admin_response` (đã lưu trước đó hoặc truyền trong request).
  - Khi chuyển sang `rejected`: bắt buộc có `admin_response` (đã lưu trước đó hoặc truyền trong request).
  - Tự động ghi `handled_by = admin.id`, `processed_at = COALESCE(processed_at, NOW())`, và `resolved_at = NOW()` khi đóng (`resolved`/`rejected`).
  - Không tự động thay đổi `orders.status` hoặc `orders.payment_status`.
- **Response (200):** `{ "message": "Cập nhật trạng thái khiếu nại thành công", "data": { ...chi tiết khiếu nại... } }`.
- **Mã lỗi HTTP:** `400` (thiếu/sai `status`, thiếu `resolution_method`/`admin_response` khi đóng, gửi trường bị cấm), `401`, `403`, `404`, `409` (`INVALID_STATUS_TRANSITION` hoặc `COMPLAINT_CLOSED`), `500`.

---

## Quy tắc chung
- Dữ liệu trao đổi sử dụng JSON.
- API cần xác thực JWT (trừ các endpoint công khai đọc dữ liệu).
- Mọi ID phải là UUID v4 hợp lệ.
- Kiểm tra dữ liệu đầu vào trước khi xử lý.
- Trả mã HTTP phù hợp: 200 OK, 201 Created, 400 Bad Request, 401 Unauthorized, 403 Forbidden, 404 Not Found, 409 Conflict, 429 Too Many Requests, 500 Internal Server Error.
- Response lỗi có dạng `{ "error": "<thông báo>" }`. Ở production lỗi hệ thống (5xx) luôn trả `{ "error": "Internal Server Error" }`, không kèm chi tiết hay stack trace.
- Đường dẫn không tồn tại trả `404` với `{ "error": "Route not found" }`.

### Biến môi trường liên quan (Render)
- `CORS_ORIGIN`: mặc định `*` (cho phép mọi origin), kể cả production. Chỉ đặt biến này khi muốn thay đổi; cấu hình CORS giữ như ban đầu, không bật `credentials`.
- `TRUST_PROXY`: số proxy tin cậy phía trước server. Mặc định production là `1` (Render), môi trường khác là tắt. Không dùng `true`.
- `LOGIN_RATE_LIMIT_MAX` (mặc định `10`) và `LOGIN_RATE_LIMIT_WINDOW_MINUTES` (mặc định `15`): giới hạn số lần đăng nhập thất bại theo IP. Chỉ áp dụng cho `POST /api/auth/login`.
  - **Giới hạn của bộ đếm RAM:** bộ đếm nằm trong bộ nhớ của tiến trình, nên bị xóa khi server khởi động lại (deploy, Render restart/ngủ đông) và không chia sẻ giữa nhiều instance (mỗi instance đếm riêng, giới hạn thực tế cao hơn). Chưa dùng Redis hay kho lưu trữ ngoài ở giai đoạn này.

### Đăng nhập: email phân biệt chữ hoa/thường
Email khi đăng nhập được so sánh **chính xác** với giá trị đã lưu (`User@gmail.com` khác `user@gmail.com`). Hệ thống chỉ cắt khoảng trắng thừa ở đầu/cuối, không đổi chữ hoa/thường khi đăng ký hoặc đăng nhập. Lưu ý: unique index hiện tại của database chuẩn hóa chữ thường, nên không thể tồn tại hai tài khoản chỉ khác nhau về chữ hoa/thường (đăng ký trùng sẽ trả `409`).

### Chạy kiểm thử
`npm test` (Node.js 20). Các test cần database PostgreSQL **cục bộ** đã nạp `database/schema.sql`; đặt `TEST_DATABASE_URL` (host cục bộ, tên database chứa `test`, ví dụ `postgresql://user:pass@127.0.0.1:5432/choapp_test?sslmode=disable`). Test từ chối chạy nếu URL trỏ ra ngoài (ví dụ Supabase) vì có xóa dữ liệu. Không đặt biến này thì chỉ chạy các test không cần database (bao gồm `tests/stall-application-two-stalls.test.js` và `tests/shopper-api.test.js` dùng repository mô phỏng).
