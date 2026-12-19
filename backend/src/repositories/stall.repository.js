// stall.repository.js
// Repository layer for stalls – PostgreSQL queries via pg pool

const { pool } = require('../config/database');

/**
 * Get stalls with optional filters: marketId, areaId, status.
 */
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

/**
 * Get a single stall by ID with owner info.
 */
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

async function updateStatus(id, status, reason) {
  const { rows } = await pool.query(
    'UPDATE stalls SET status = $2, rejection_reason = $3, updated_at = now() WHERE id = $1 RETURNING *',
    [id, status, reason]
  );
  return rows[0] || null;
}

module.exports = { findAll, findById, updateStatus };

