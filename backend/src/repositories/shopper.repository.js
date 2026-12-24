// shopper.repository.js
// Tầng repository truy vấn danh sách người đi chợ hộ (shopper) từ bảng users

const { pool } = require('../config/database');

// Lấy danh sách shopper đang hoạt động thuộc một chợ cụ thể (không trả trường nhạy cảm)
async function findActiveByMarketId(marketId, db = pool) {
  const query = `
    SELECT id, full_name, phone
    FROM users
    WHERE role = 'shopper'
      AND status = 'active'
      AND market_id = $1
    ORDER BY full_name ASC, id ASC
  `;
  const { rows } = await db.query(query, [marketId]);
  return rows;
}

// Kiểm tra một shopper cụ thể đang hoạt động và thuộc đúng chợ cần phân công
async function findActiveShopperInMarket(shopperId, marketId, db = pool) {
  const query = `
    SELECT id, full_name, phone
    FROM users
    WHERE id = $1
      AND role = 'shopper'
      AND status = 'active'
      AND market_id = $2
    LIMIT 1
  `;
  const { rows } = await db.query(query, [shopperId, marketId]);
  return rows[0] || null;
}

module.exports = {
  findActiveByMarketId,
  findActiveShopperInMarket,
};
