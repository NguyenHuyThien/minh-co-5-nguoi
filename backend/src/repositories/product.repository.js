// product.repository.js
// Repository layer for products – PostgreSQL queries via pg pool

const { pool } = require('../config/database');

/**
 * Get products with optional filters, search and pagination.
 *
 * @param {object} options
 * @param {string} [options.stallId]   - Filter by stall
 * @param {string} [options.marketId]  - Filter by market (through stalls)
 * @param {string} [options.areaId]    - Filter by area (through stalls)
 * @param {string} [options.search]    - Search by product name (ILIKE)
 * @param {number} [options.page]      - Page number (1-based)
 * @param {number} [options.limit]     - Items per page
 * @returns {{ rows: Array, total: number }}
 */
async function findAll({ stallId, marketId, areaId, search, status, isAdmin, page = 1, limit = 20 } = {}) {
  // Only return products that are approved (allowed to be sold)
  const conditions = [];
  const params = [];
  if (!isAdmin) conditions.push("p.status = 'approved'", "s.status = 'approved'");
  if (isAdmin && status && status !== 'all') {
    params.push(status);
    conditions.push(`p.status = $${params.length}`);
  }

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

  // Count total matching rows
  const countQuery = `
    SELECT COUNT(*) AS total
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    LEFT JOIN users u ON u.id = s.owner_id
    ${whereClause}
  `;
  const countResult = await pool.query(countQuery, params);
  const total = parseInt(countResult.rows[0].total, 10);

  // Fetch paginated rows
  const offset = (page - 1) * limit;
  params.push(limit);
  const limitPlaceholder = `$${params.length}`;
  params.push(offset);
  const offsetPlaceholder = `$${params.length}`;

  const dataQuery = `
    SELECT p.*, s.name AS stall_name, s.stall_code, s.market_id, s.area_id,
           s.owner_id, u.full_name AS owner_name
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    LEFT JOIN users u ON u.id = s.owner_id
    ${whereClause}
    ORDER BY p.created_at DESC, p.id
    LIMIT ${limitPlaceholder} OFFSET ${offsetPlaceholder}
  `;

  const dataResult = await pool.query(dataQuery, params);

  return {
    rows: dataResult.rows,
    total,
  };
}

/**
 * Get a single product by ID, including stall info.
 */
async function findById(id, isAdmin = false) {
  const query = `
    SELECT p.*, s.name AS stall_name, s.stall_code, s.market_id, s.area_id,
           s.owner_id, u.full_name AS owner_name
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    LEFT JOIN users u ON u.id = s.owner_id
    WHERE p.id = $1 AND ($2::boolean OR (p.status='approved' AND s.status='approved'))
  `;
  const { rows } = await pool.query(query, [id, isAdmin]);
  return rows[0] || null;
}

async function updateStatus(id, status, reason) {
  const { rows } = await pool.query(
    'UPDATE products SET status = $2, rejection_reason = $3, updated_at = now() WHERE id = $1 RETURNING *',
    [id, status, reason]
  );
  return rows[0] || null;
}

module.exports = { findAll, findById, updateStatus };

