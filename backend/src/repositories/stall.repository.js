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

// Cập nhật trạng thái sạp có điều kiện trạng thái hiện tại (an toàn khi nhiều request đồng thời)
async function updateStatusIfCurrent(id, currentStatus, newStatus) {
  const query = `
    UPDATE stalls
    SET status = $3,
        updated_at = NOW()
    WHERE id = $1 AND status = $2
    RETURNING id, status, updated_at
  `;
  const { rows } = await pool.query(query, [id, currentStatus, newStatus]);
  return rows[0] || null;
}

module.exports = { findAll, findById, updateStatusIfCurrent };
