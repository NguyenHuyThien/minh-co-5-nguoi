// complaint.repository.js
// Tầng repository cho bảng complaints và complaint_images – Truy vấn PostgreSQL qua pg pool

const { pool } = require('../config/database');

// Thực thi các thao tác cơ sở dữ liệu trong một transaction và tự rollback khi có lỗi
async function withTransaction(callback) {
  const client = await pool.connect();

  try {
    await client.query('BEGIN');
    const result = await callback(client);
    await client.query('COMMIT');
    return result;
  } catch (error) {
    try {
      await client.query('ROLLBACK');
    } catch (rollbackError) {
      error.rollbackError = rollbackError.message;
    }
    throw error;
  } finally {
    client.release();
  }
}

// Tìm thông tin đơn hàng tối thiểu để kiểm tra tồn tại và quyền sở hữu khi tạo khiếu nại
async function findOrderOwnerById(orderId, db = pool) {
  const query = `
    SELECT id, customer_id, market_id, status
    FROM orders
    WHERE id = $1
  `;
  const { rows } = await db.query(query, [orderId]);
  return rows[0] || null;
}

// Thoát các ký tự đại diện trong chuỗi tìm kiếm ILIKE để tránh khớp ngoài ý muốn
function escapeLikePattern(value) {
  return String(value).replace(/[\\%_]/g, '\\$&');
}

// Tạo mới bản ghi khiếu nại với trạng thái ban đầu là pending
async function createComplaint({ orderId, customerId, title, content }, db = pool) {
  const query = `
    INSERT INTO complaints (order_id, customer_id, title, content, status)
    VALUES ($1, $2, $3, $4, 'pending')
    RETURNING id, order_id, customer_id, title, content, status, category,
              admin_response, handled_by, resolution_method,
              created_at, processed_at, resolved_at
  `;
  const { rows } = await db.query(query, [orderId, customerId, title, content]);
  return rows[0];
}

// Tìm thông tin cơ bản của khiếu nại theo ID để kiểm tra quyền và trạng thái trước khi tải ảnh
async function findComplaintById(complaintId, db = pool) {
  const query = `
    SELECT id, order_id, customer_id, status
    FROM complaints
    WHERE id = $1
  `;
  const { rows } = await db.query(query, [complaintId]);
  return rows[0] || null;
}

// Khóa bản ghi khiếu nại trong transaction khi thay thế ảnh hoặc Admin cập nhật xử lý
async function findComplaintByIdForUpdate(complaintId, db = pool) {
  const query = `
    SELECT id, order_id, customer_id, status, category,
           admin_response, handled_by, resolution_method,
           processed_at, resolved_at
    FROM complaints
    WHERE id = $1
    FOR UPDATE
  `;
  const { rows } = await db.query(query, [complaintId]);
  return rows[0] || null;
}

// Lấy danh sách khiếu nại có phân trang và bộ lọc cho Admin/BQL (không lộ mật khẩu)
async function findComplaints(filters = {}, db = pool) {
  const params = [];
  const conditions = [];

  if (filters.marketId) {
    params.push(filters.marketId);
    conditions.push(`o.market_id = $${params.length}`);
  }
  if (filters.orderId) {
    params.push(filters.orderId);
    conditions.push(`c.order_id = $${params.length}`);
  }
  if (filters.customerId) {
    params.push(filters.customerId);
    conditions.push(`c.customer_id = $${params.length}`);
  }
  if (filters.status && filters.status !== 'all') {
    params.push(filters.status);
    conditions.push(`c.status = $${params.length}`);
  }
  if (filters.category) {
    params.push(filters.category);
    conditions.push(`c.category = $${params.length}`);
  }
  if (filters.search) {
    params.push(`%${escapeLikePattern(filters.search)}%`);
    const placeholder = `$${params.length}`;
    conditions.push(
      `(c.order_id::text ILIKE ${placeholder} ESCAPE '\\' OR c.title ILIKE ${placeholder} ESCAPE '\\' OR c.content ILIKE ${placeholder} ESCAPE '\\')`
    );
  }

  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';
  const fromClause = `
    FROM complaints c
    JOIN orders o ON o.id = c.order_id
    JOIN markets m ON m.id = o.market_id
    JOIN users cu ON cu.id = c.customer_id
    LEFT JOIN users hu ON hu.id = c.handled_by
  `;

  const countQuery = `SELECT COUNT(*) AS total ${fromClause} ${whereClause}`;
  const countResult = await db.query(countQuery, params);
  const total = Number(countResult.rows[0]?.total || 0);

  const page = filters.page || 1;
  const limit = filters.limit || 100;
  const offset = (page - 1) * limit;

  const listParams = [...params, limit, offset];
  const limitPlaceholder = `$${listParams.length - 1}`;
  const offsetPlaceholder = `$${listParams.length}`;

  const listQuery = `
    SELECT c.id,
           c.order_id,
           c.customer_id,
           c.title,
           c.content,
           c.status,
           c.category,
           c.admin_response,
           c.handled_by,
           c.resolution_method,
           c.created_at,
           c.processed_at,
           c.resolved_at,
           o.market_id,
           m.name AS market_name,
           o.status AS order_status,
           o.payment_status AS order_payment_status,
           o.total_amount AS order_total_amount,
           cu.full_name AS customer_name,
           cu.phone AS customer_phone,
           cu.email AS customer_email,
           hu.full_name AS handler_name,
           img.image_url,
           COALESCE(img.image_count, 0)::int AS image_count
    ${fromClause}
    LEFT JOIN LATERAL (
      SELECT (array_agg(ci.image_url ORDER BY ci.created_at DESC, ci.id DESC))[1] AS image_url,
             COUNT(*)::int AS image_count
      FROM complaint_images ci
      WHERE ci.complaint_id = c.id
    ) img ON TRUE
    ${whereClause}
    ORDER BY c.created_at DESC, c.id ASC
    LIMIT ${limitPlaceholder} OFFSET ${offsetPlaceholder}
  `;
  const { rows } = await db.query(listQuery, listParams);
  return { rows, total };
}

// Lấy danh sách hình ảnh đã gắn với một khiếu nại theo thứ tự mới nhất trước
async function findImagesByComplaintId(complaintId, db = pool) {
  const query = `
    SELECT id, complaint_id, image_url, created_at
    FROM complaint_images
    WHERE complaint_id = $1
    ORDER BY created_at DESC, id DESC
  `;
  const { rows } = await db.query(query, [complaintId]);
  return rows;
}

// Thay thế toàn bộ ảnh hiện tại của khiếu nại bằng ảnh mới trong transaction và trả về các URL cũ
async function replaceComplaintImage(complaintId, imageUrl, db = pool) {
  const oldResult = await db.query(
    `SELECT id, image_url
     FROM complaint_images
     WHERE complaint_id = $1`,
    [complaintId]
  );

  await db.query(
    `DELETE FROM complaint_images
     WHERE complaint_id = $1`,
    [complaintId]
  );

  const insertResult = await db.query(
    `INSERT INTO complaint_images (complaint_id, image_url)
     VALUES ($1, $2)
     RETURNING id, complaint_id, image_url, created_at`,
    [complaintId, imageUrl]
  );

  return {
    image: insertResult.rows[0],
    previousUrls: oldResult.rows.map((row) => row.image_url),
  };
}

// Lấy chi tiết khiếu nại kèm thông tin khách hàng, người xử lý, đơn hàng và chợ (không lộ mật khẩu)
async function findComplaintDetailById(complaintId, db = pool) {
  const query = `
    SELECT c.id,
           c.order_id,
           c.customer_id,
           c.title,
           c.content,
           c.status,
           c.category,
           c.admin_response,
           c.handled_by,
           c.resolution_method,
           c.created_at,
           c.processed_at,
           c.resolved_at,
           o.market_id,
           o.status AS order_status,
           o.payment_status AS order_payment_status,
           o.total_amount AS order_total_amount,
           o.delivery_address AS order_delivery_address,
           o.delivery_note AS order_delivery_note,
           o.created_at AS order_created_at,
           m.name AS market_name,
           cu.full_name AS customer_name,
           cu.phone AS customer_phone,
           cu.email AS customer_email,
           hu.full_name AS handler_name
    FROM complaints c
    JOIN orders o ON o.id = c.order_id
    JOIN markets m ON m.id = o.market_id
    JOIN users cu ON cu.id = c.customer_id
    LEFT JOIN users hu ON hu.id = c.handled_by
    WHERE c.id = $1
  `;
  const { rows } = await db.query(query, [complaintId]);
  return rows[0] || null;
}

// Cập nhật thông tin xử lý khiếu nại trong transaction bằng truy vấn SQL parameterized
async function updateComplaintRecord(complaintId, fields = {}, db = pool) {
  const setClauses = [];
  const params = [];

  if (Object.prototype.hasOwnProperty.call(fields, 'status')) {
    params.push(fields.status);
    setClauses.push(`status = $${params.length}`);
  }
  if (Object.prototype.hasOwnProperty.call(fields, 'category')) {
    params.push(fields.category);
    setClauses.push(`category = $${params.length}`);
  }
  if (Object.prototype.hasOwnProperty.call(fields, 'resolution_method')) {
    params.push(fields.resolution_method);
    setClauses.push(`resolution_method = $${params.length}`);
  }
  if (Object.prototype.hasOwnProperty.call(fields, 'admin_response')) {
    params.push(fields.admin_response);
    setClauses.push(`admin_response = $${params.length}`);
  }
  if (Object.prototype.hasOwnProperty.call(fields, 'handled_by')) {
    params.push(fields.handled_by);
    setClauses.push(`handled_by = $${params.length}`);
  }
  if (fields.markProcessed) {
    setClauses.push('processed_at = COALESCE(processed_at, NOW())');
  }
  if (fields.markResolved) {
    setClauses.push('resolved_at = NOW()');
  }

  params.push(complaintId);
  const query = `
    UPDATE complaints
    SET ${setClauses.join(', ')}
    WHERE id = $${params.length}
    RETURNING id, order_id, customer_id, title, content, status, category,
              admin_response, handled_by, resolution_method,
              created_at, processed_at, resolved_at
  `;
  const { rows } = await db.query(query, params);
  return rows[0] || null;
}

module.exports = {
  withTransaction,
  findOrderOwnerById,
  createComplaint,
  findComplaintById,
  findComplaintByIdForUpdate,
  findComplaints,
  findImagesByComplaintId,
  replaceComplaintImage,
  findComplaintDetailById,
  updateComplaintRecord,
};
