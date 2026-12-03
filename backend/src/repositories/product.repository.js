// product.repository.js
// Tầng repository cho bảng products – PostgreSQL queries via pg pool

const { pool } = require('../config/database');
// Truy vấn danh sách bản ghi theo bộ lọc
async function findAll({ stallId, marketId, areaId, search, page = 1, limit = 20 } = {}) {
  // Chỉ trả sản phẩm đã được duyệt
  const conditions = ["p.status = 'approved'"];
  const params = [];

  if (stallId) {
    params.push(stallId);
    conditions.push(`p.stall_id = $${params.length}`);
  }

  if (marketId) {
    params.push(marketId);
    conditions.push(`s.market_id = $${params.length}`);
  }

  if (areaId) {
    params.push(areaId);
    conditions.push(`s.area_id = $${params.length}`);
  }

  if (search && String(search).trim() !== '') {
    params.push(`%${search.trim()}%`);
    conditions.push(`p.name ILIKE $${params.length}`);
  }

  const whereClause = conditions.length > 0
    ? 'WHERE ' + conditions.join(' AND ')
    : '';

  // Đếm tổng số bản ghi thỏa điều kiện
  const countQuery = `
    SELECT COUNT(*) AS total
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    ${whereClause}
  `;
  const countResult = await pool.query(countQuery, params);
  const total = parseInt(countResult.rows[0].total, 10);

  // Lấy các bản ghi theo trang
  const offset = (page - 1) * limit;
  params.push(limit);
  const limitPlaceholder = `$${params.length}`;
  params.push(offset);
  const offsetPlaceholder = `$${params.length}`;

  const dataQuery = `
    SELECT p.*, s.name AS stall_name, s.market_id, s.area_id
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    ${whereClause}
    ORDER BY p.created_at DESC
    LIMIT ${limitPlaceholder} OFFSET ${offsetPlaceholder}
  `;

  const dataResult = await pool.query(dataQuery, params);

  return {
    rows: dataResult.rows,
    total,
  };
}
// Tìm bản ghi theo ID
async function findById(id) {
  const query = `
    SELECT p.*, s.name AS stall_name, s.market_id, s.area_id
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    WHERE p.id = $1
  `;
  const { rows } = await pool.query(query, [id]);
  return rows[0] || null;
}

module.exports = { findAll, findById };
