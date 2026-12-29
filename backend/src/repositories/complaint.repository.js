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

// Tạo mới bản ghi khiếu nại với trạng thái ban đầu là pending
async function createComplaint({ orderId, customerId, title, content }, db = pool) {
  const query = `
    INSERT INTO complaints (order_id, customer_id, title, content, status)
    VALUES ($1, $2, $3, $4, 'pending')
    RETURNING id, order_id, customer_id, title, content, status,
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

// Khóa bản ghi khiếu nại trong transaction khi thay thế ảnh để đảm bảo tính nhất quán đồng thời
async function findComplaintByIdForUpdate(complaintId, db = pool) {
  const query = `
    SELECT id, order_id, customer_id, status
    FROM complaints
    WHERE id = $1
    FOR UPDATE
  `;
  const { rows } = await db.query(query, [complaintId]);
  return rows[0] || null;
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

// Lấy chi tiết khiếu nại kèm thông tin đơn hàng và chợ liên quan (không lộ thông tin nhạy cảm)
async function findComplaintDetailById(complaintId, db = pool) {
  const query = `
    SELECT c.id,
           c.order_id,
           c.customer_id,
           c.title,
           c.content,
           c.status,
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
           o.created_at AS order_created_at,
           m.name AS market_name
    FROM complaints c
    JOIN orders o ON o.id = c.order_id
    JOIN markets m ON m.id = o.market_id
    WHERE c.id = $1
  `;
  const { rows } = await db.query(query, [complaintId]);
  return rows[0] || null;
}

module.exports = {
  withTransaction,
  findOrderOwnerById,
  createComplaint,
  findComplaintById,
  findComplaintByIdForUpdate,
  findImagesByComplaintId,
  replaceComplaintImage,
  findComplaintDetailById,
};
