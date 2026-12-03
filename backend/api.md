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

### POST /api/auth/login
Đăng nhập.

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

---

## 5. PRODUCTS – Sản phẩm

### GET /api/products
Lấy danh sách sản phẩm (chỉ sản phẩm có status `approved`). Hỗ trợ lọc, tìm kiếm, phân trang.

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
Lấy chi tiết một sản phẩm.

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
Upload ảnh sản phẩm (đã triển khai trước đó).

- **Headers:** `Authorization: Bearer <jwt>`, `Content-Type: image/jpeg | image/png | image/webp`
- **Body:** dữ liệu ảnh binary (tối đa 5 MB)
- **Quyền:** admin hoặc chủ sạp sở hữu sản phẩm

---

## 5. STALL APPLICATIONS – Đăng ký và xét duyệt mở sạp

Tất cả endpoint trong mục này đều yêu cầu header `Authorization: Bearer <jwt>`.

### POST /api/stall-applications
Merchant gửi đơn đăng ký mở sạp. `applicant_id` luôn lấy từ JWT, không lấy từ body.

**Request Body:**
```json
{
  "marketId": "uuid",
  "areaId": "uuid",
  "requestedStallName": "Sạp trái cây tươi",
  "businessDescription": "Kinh doanh trái cây",
  "contactPhone": "0900000001"
}
```

**Response (201):** `{ "data": { "id": "uuid", "status": "pending", "market_name": "...", "area_name": "..." } }`

**Lỗi:** 400 (validation), 401 (thiếu/sai JWT), 403 (không phải merchant), 404 (chợ/khu vực không tồn tại), 409 (đơn pending/approved trùng tại cùng chợ + khu vực).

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
Admin duyệt đơn. Trong một transaction: khóa đơn, kiểm tra trạng thái `pending`, tạo sạp `approved` với mã sạp duy nhất trong chợ, cập nhật `status=approved` và `reviewed_at`.

**Request Body:** không bắt buộc.

**Response (200):** `{ "data": { "id": "uuid", "status": "approved", "reviewed_at": "..." } }`

**Lỗi:** 403 (không phải admin), 404 (không tìm thấy đơn), 409 (đơn đã xử lý hoặc đã có sạp duyệt trùng).

### PATCH /api/stall-applications/:id/reject
Admin từ chối đơn đang chờ xử lý.

**Request Body:** `{ "reason": "Không đúng quy định" }`

**Response (200):** `{ "data": { "id": "uuid", "status": "rejected", "admin_note": "Không đúng quy định", "reviewed_at": "..." } }`

---

## Quy tắc chung
- Dữ liệu trao đổi sử dụng JSON.
- API cần xác thực JWT (trừ các endpoint công khai đọc dữ liệu).
- Mọi ID phải là UUID v4 hợp lệ.
- Kiểm tra dữ liệu đầu vào trước khi xử lý.
- Trả mã HTTP phù hợp: 200 OK, 201 Created, 400 Bad Request, 401 Unauthorized, 403 Forbidden, 404 Not Found, 500 Internal Server Error.
