// market.repository.js
// Tầng repository cho bảng markets – PostgreSQL queries via pg pool

const { pool } = require('../config/database');
// Truy vấn danh sách bản ghi theo bộ lọc
async function findAll({ status } = {}) {
  let query = 'SELECT * FROM markets';
  const params = [];

  if (status) {
    params.push(status);
    query += ` WHERE status = $${params.length}`;
  }

  query += ' ORDER BY created_at DESC';

  const { rows } = await pool.query(query, params);
  return rows;
}
// Tìm bản ghi theo ID
async function findById(id) {
  const query = 'SELECT * FROM markets WHERE id = $1';
  const { rows } = await pool.query(query, [id]);
  return rows[0] || null;
}

module.exports = { findAll, findById };
