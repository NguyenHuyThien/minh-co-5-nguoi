// market.repository.js
// Repository layer for markets – PostgreSQL queries via pg pool

const { pool } = require('../config/database');

/**
 * Get all markets. Optionally filter by status.
 */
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

/**
 * Get a single market by ID.
 */
async function findById(id) {
  const query = 'SELECT * FROM markets WHERE id = $1';
  const { rows } = await pool.query(query, [id]);
  return rows[0] || null;
}

module.exports = { findAll, findById };
