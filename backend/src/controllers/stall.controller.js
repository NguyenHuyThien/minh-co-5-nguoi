// stall.controller.js
// Tầng controller cho sạp – Nhận request, gọi service và trả response

const stallService = require('../services/stall.service');
// Xử lý request lấy danh sách sạp
async function getStalls(req, res, next) {
  try {
    const { marketId, areaId, status } = req.query;
    const stalls = await stallService.getAllStalls({ marketId, areaId, status });
    res.json({ data: stalls });
  } catch (err) {
    next(err);
  }
}
// Lấy chi tiết sạp theo ID
async function getStallById(req, res, next) {
  try {
    const stall = await stallService.getStallById(req.params.id);
    res.json({ data: stall });
  } catch (err) {
    next(err);
  }
}

module.exports = { getStalls, getStallById };
