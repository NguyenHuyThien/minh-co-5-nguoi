// market.service.js
// Tầng service chứa nghiệp vụ chợ

const marketRepository = require('../repositories/market.repository');
// Lấy danh sách chợ theo trạng thái
async function getAllMarkets({ status } = {}) {
  return await marketRepository.findAll({ status });
}
// Lấy chi tiết chợ theo ID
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
