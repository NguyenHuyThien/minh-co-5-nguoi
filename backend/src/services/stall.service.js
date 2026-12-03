// stall.service.js
// Tầng service chứa nghiệp vụ sạp

const stallRepository = require('../repositories/stall.repository');
// Lấy danh sách sạp theo bộ lọc
async function getAllStalls({ marketId, areaId, status } = {}) {
  return await stallRepository.findAll({ marketId, areaId, status });
}
// Lấy chi tiết sạp theo ID
async function getStallById(id) {
  const stall = await stallRepository.findById(id);
  if (!stall) {
    const err = new Error('Stall not found');
    err.status = 404;
    throw err;
  }
  return stall;
}

module.exports = { getAllStalls, getStallById };
