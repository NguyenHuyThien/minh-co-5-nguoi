// auth.repository.js
// Tầng repository truy vấn người dùng qua pg pool

const { pool } = require('../config/database');

// Danh sách cột được phép khi tạo người dùng
const ALLOWED_CREATE_FIELDS = ['email', 'password_hash', 'full_name', 'phone', 'role', 'status'];
// Tìm người dùng theo email, so sánh chính xác (phân biệt hoa/thường) với giá trị đã lưu
async function findByEmail(email) {
  const query = 'SELECT * FROM users WHERE email = $1';
  const { rows } = await pool.query(query, [email]);
  return rows[0];
}
// Tìm bản ghi theo ID
async function findById(id) {
  const query = 'SELECT * FROM users WHERE id = $1';
  const { rows } = await pool.query(query, [id]);
  return rows[0];
}
// Lấy các cột tối thiểu để xác thực request (id, role, status)
async function findAuthById(id) {
  const query = 'SELECT id, role, status FROM users WHERE id = $1';
  const { rows } = await pool.query(query, [id]);
  return rows[0];
}
// Tạo bản ghi mới trong database
async function create(user) {
  const fields = Object.keys(user).filter((key) => ALLOWED_CREATE_FIELDS.includes(key));
  const values = fields.map((key) => user[key]);
  const placeholders = fields.map((_, idx) => `$${idx + 1}`).join(', ');
  const query = `INSERT INTO users (${fields.join(', ')}) VALUES (${placeholders}) RETURNING *`;
  const { rows } = await pool.query(query, values);
  return rows[0];
}

module.exports = { findByEmail, findById, findAuthById, create };