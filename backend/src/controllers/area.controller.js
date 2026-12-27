// area.controller.js
// Tầng controller cho khu vực – Nhận request, gọi service và trả response

const areaService = require('../services/area.service');
// Xử lý request lấy danh sách khu vực của chợ
async function getAreasByMarket(req, res, next) {
  try {
    const areas = await areaService.getAreasByMarketId(req.params.marketId);
    res.json({ data: areas });
  } catch (err) {
    next(err);
  }
}
// Lấy chi tiết khu vực theo ID
async function getAreaById(req, res, next) {
  try {
    const area = await areaService.getAreaById(req.params.id);
    res.json({ data: area });
  } catch (err) {
    next(err);
  }
}

module.exports = { getAreasByMarket, getAreaById };
