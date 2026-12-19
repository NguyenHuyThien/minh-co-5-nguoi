// area.service.js
// Service layer for area business logic

const areaRepository = require('../repositories/area.repository');
const marketRepository = require('../repositories/market.repository');

// Lấy danh sách khu vực theo marketId, kiểm tra chợ tồn tại trước
async function getAreasByMarketId(marketId) {
  // Verify market exists
  const market = await marketRepository.findById(marketId);
  if (!market) {
    const err = new Error('Market not found');
    err.status = 404;
    throw err;
  }

  return await areaRepository.findByMarketId(marketId);
}

// Lấy chi tiết khu vực theo ID, trả lỗi 404 nếu không tìm thấy
async function getAreaById(id) {
  const area = await areaRepository.findById(id);
  if (!area) {
    const err = new Error('Area not found');
    err.status = 404;
    throw err;
  }
  return area;
}

module.exports = { getAreasByMarketId, getAreaById };
