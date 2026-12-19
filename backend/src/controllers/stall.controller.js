// stall.controller.js
// Controller layer for stalls – receives request, calls service, returns response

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

// Xử lý request lấy chi tiết một sạp
async function getStallById(req, res, next) {
  try {
    const stall = await stallService.getStallById(req.params.id);
    res.json({ data: stall });
  } catch (err) {
    next(err);
  }
}

async function updateStatus(req, res, next) {
  try {
    const data = await stallService.updateStatus(req.params.id, req.body);
    res.json({ data });
  } catch (err) { next(err); }
}

module.exports = { getStalls, getStallById, updateStatus };
