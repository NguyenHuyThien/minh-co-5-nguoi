// stall-unlock.repository.js
// Tầng repository cho bảng stall_unlock_requests – Truy vấn PostgreSQL qua pg pool

const { pool } = require('../config/database');

const UNLOCK_REQUEST_SELECT = `
  SELECT r.id,
         r.stall_id,
         r.market_id,
         r.merchant_id,
         r.lock_reason_snapshot,
         r.explanation,
         r.evidence_image_url,
         r.status,
         r.admin_note,
         r.reviewed_by,
         r.reviewed_at,
         r.created_at,
         r.updated_at,
         s.stall_code,
         s.name AS stall_name,
         s.status AS stall_status,
         s.rejection_reason AS current_stall_lock_reason,
         m.name AS market_name,
         ma.name AS area_name,
         u.full_name AS merchant_name,
         u.phone AS merchant_phone,
         adm.full_name AS reviewer_name
  FROM stall_unlock_requests r
  JOIN stalls s ON s.id = r.stall_id
  JOIN markets m ON m.id = r.market_id
  LEFT JOIN market_areas ma ON ma.id = s.area_id AND ma.market_id = s.market_id
  JOIN users u ON u.id = r.merchant_id
  LEFT JOIN users adm ON adm.id = r.reviewed_by
`;

// Tìm yêu cầu mở khóa đang chờ duyệt của một sạp
async function findPendingByStallId(stallId, db = pool) {
  const { rows } = await db.query(
    `SELECT * FROM stall_unlock_requests WHERE stall_id = $1 AND status = 'pending' LIMIT 1`,
    [stallId]
  );
  return rows[0] || null;
}

// Tạo mới yêu cầu mở khóa sạp của tiểu thương
async function createUnlockRequest(
  { stallId, marketId, merchantId, lockReasonSnapshot, explanation, evidenceImageUrl = null },
  db = pool
) {
  const query = `
    INSERT INTO stall_unlock_requests (
      stall_id,
      market_id,
      merchant_id,
      lock_reason_snapshot,
      explanation,
      evidence_image_url,
      status
    )
    VALUES ($1, $2, $3, $4, $5, $6, 'pending')
    RETURNING *
  `;
  const { rows } = await db.query(query, [
    stallId,
    marketId,
    merchantId,
    lockReasonSnapshot,
    explanation,
    evidenceImageUrl,
  ]);
  return rows[0];
}

// Truy vấn danh sách yêu cầu mở khóa có lọc và phân trang
async function findAll({ merchantId, stallId, marketId, status, page = 1, limit = 20 } = {}, db = pool) {
  const conditions = [];
  const params = [];

  if (merchantId) {
    params.push(merchantId);
    conditions.push(`r.merchant_id = $${params.length}`);
  }

  if (stallId) {
    params.push(stallId);
    conditions.push(`r.stall_id = $${params.length}`);
  }

  if (marketId) {
    params.push(marketId);
    conditions.push(`r.market_id = $${params.length}`);
  }

  if (status && status !== 'all') {
    params.push(status);
    conditions.push(`r.status = $${params.length}`);
  }

  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

  const countResult = await db.query(
    `SELECT COUNT(*)::int AS total FROM stall_unlock_requests r ${whereClause}`,
    params
  );
  const total = countResult.rows[0].total;

  const offset = (page - 1) * limit;
  params.push(limit);
  const limitPlaceholder = `$${params.length}`;
  params.push(offset);
  const offsetPlaceholder = `$${params.length}`;

  const { rows } = await db.query(
    `
      ${UNLOCK_REQUEST_SELECT}
      ${whereClause}
      ORDER BY r.created_at DESC, r.id DESC
      LIMIT ${limitPlaceholder} OFFSET ${offsetPlaceholder}
    `,
    params
  );

  return { rows, total };
}

// Lấy thông tin chi tiết một yêu cầu mở khóa kèm sạp, chợ, chủ sạp và người xét duyệt
async function findDetailById(requestId, db = pool) {
  const { rows } = await db.query(`${UNLOCK_REQUEST_SELECT} WHERE r.id = $1`, [requestId]);
  return rows[0] || null;
}

// Khóa ghi một dòng yêu cầu mở khóa trong transaction để chống hai Admin xử lý đồng thời
async function findByIdForUpdate(requestId, db) {
  const { rows } = await db.query(
    `SELECT * FROM stall_unlock_requests WHERE id = $1 FOR UPDATE`,
    [requestId]
  );
  return rows[0] || null;
}

// Cập nhật kết quả xét duyệt (approved/rejected) có điều kiện đang ở trạng thái pending
async function updateDecision(requestId, { status, adminNote = null, reviewedBy }, db) {
  const query = `
    UPDATE stall_unlock_requests
    SET status = $2,
        admin_note = $3,
        reviewed_by = $4,
        reviewed_at = NOW(),
        updated_at = NOW()
    WHERE id = $1 AND status = 'pending'
    RETURNING *
  `;
  const { rows } = await db.query(query, [requestId, status, adminNote, reviewedBy]);
  return rows[0] || null;
}

module.exports = {
  findPendingByStallId,
  createUnlockRequest,
  findAll,
  findDetailById,
  findByIdForUpdate,
  updateDecision,
};
