// area.repository.js
// Repository layer for market_areas – PostgreSQL queries via pg pool

const { pool } = require('../config/database');

/**
 * Get all areas belonging to a specific market.
 */
async function findByMarketId(marketId) {
  const query = 'SELECT * FROM market_areas WHERE market_id = $1 ORDER BY created_at DESC';
  const { rows } = await pool.query(query, [marketId]);
  return rows;
}

/**
 * Get a single area by ID.
 */
async function findById(id) {
  const query = 'SELECT * FROM market_areas WHERE id = $1';
  const { rows } = await pool.query(query, [id]);
  return rows[0] || null;
}

module.exports = { findByMarketId, findById };
