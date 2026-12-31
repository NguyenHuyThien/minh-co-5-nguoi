// stall.repository.js
// Tầng repository cho bảng stalls – PostgreSQL queries via pg pool

const { pool } = require('../config/database');
// Truy vấn danh sách bản ghi theo bộ lọc
async function findAll({ marketId, areaId, status } = {}) {
  let query = `
    SELECT s.*, u.full_name AS owner_name,
      CASE WHEN s.status='locked' THEN 'locked' WHEN s.owner_id IS NULL THEN 'vacant' ELSE 'rented' END AS occupancy_status
    FROM stalls s
    LEFT JOIN users u ON u.id = s.owner_id
  `;
  const conditions = [];
  const params = [];

  if (marketId) {
    params.push(marketId);
    conditions.push(`s.market_id = $${params.length}`);
  }

  if (areaId) {
    params.push(areaId);
    conditions.push(`s.area_id = $${params.length}`);
  }

  if (status && status !== 'all') {
    params.push(status);
    conditions.push(`s.status = $${params.length}`);
  }

  if (conditions.length > 0) {
    query += ' WHERE ' + conditions.join(' AND ');
  }

  query += ' ORDER BY s.market_id, s.stall_code';

  const { rows } = await pool.query(query, params);
  return rows;
}
// Tìm bản ghi theo ID
async function findById(id) {
  const query = `
    SELECT s.*, u.full_name AS owner_name,
      CASE WHEN s.status='locked' THEN 'locked' WHEN s.owner_id IS NULL THEN 'vacant' ELSE 'rented' END AS occupancy_status
    FROM stalls s
    LEFT JOIN users u ON u.id = s.owner_id
    WHERE s.id = $1
  `;
  const { rows } = await pool.query(query, [id]);
  return rows[0] || null;
}

// Khóa dòng sạp trong transaction để ngăn đồng thời tạo đơn hoặc khóa/mở sạp lặp
async function lockStallForUpdate(id, db = pool) {
  const query = `
    SELECT id, market_id, area_id, stall_code, name, owner_id, status, rejection_reason, updated_at
    FROM stalls
    WHERE id = $1
    FOR UPDATE
  `;
  const { rows } = await db.query(query, [id]);
  return rows[0] || null;
}

// Cập nhật trạng thái sạp có điều kiện trạng thái hiện tại (an toàn khi nhiều request đồng thời)
// Khi chuyển sang locked và có reason, lưu rejection_reason trong cùng UPDATE để trigger 005 ghi nhận đúng lý do.
async function updateStatusIfCurrent(id, currentStatus, newStatus, options = {}, db = pool) {
  const reason =
    options && typeof options.reason === 'string' && options.reason.trim() !== ''
      ? options.reason.trim()
      : null;
  const query = `
    UPDATE stalls
    SET status = $3::varchar,
        rejection_reason = CASE
          WHEN $3::varchar = 'locked' THEN $4::text
          ELSE rejection_reason
        END,
        updated_at = NOW()
    WHERE id = $1 AND status = $2::varchar
    RETURNING id, market_id, stall_code, name, status, rejection_reason, updated_at
  `;
  const { rows } = await db.query(query, [id, currentStatus, newStatus, reason]);
  return rows[0] || null;
}

module.exports = { findAll, findById, lockStallForUpdate, updateStatusIfCurrent };
