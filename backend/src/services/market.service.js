// market.service.js
// Service layer for market business logic

const marketRepository = require('../repositories/market.repository');

// Lấy danh sách tất cả chợ, có thể lọc theo trạng thái
async function getAllMarkets({ status } = {}) {
  return await marketRepository.findAll({ status });
}

// Lấy chi tiết một chợ theo ID, trả lỗi 404 nếu không tìm thấy
async function getMarketById(id) {
  const market = await marketRepository.findById(id);
  if (!market) {
    const err = new Error('Market not found');
    err.status = 404;
    throw err;
  }
  return market;
}

module.exports = { getAllMarkets, getMarketById };
