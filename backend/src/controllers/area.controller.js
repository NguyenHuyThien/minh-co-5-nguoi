// area.controller.js
// Controller layer for areas – receives request, calls service, returns response

const areaService = require('../services/area.service');

// Xử lý request lấy danh sách khu vực theo chợ
async function getAreasByMarket(req, res, next) {
  try {
    const areas = await areaService.getAreasByMarketId(req.params.marketId);
    res.json({ data: areas });
  } catch (err) {
    next(err);
  }
}

// Xử lý request lấy chi tiết một khu vực
async function getAreaById(req, res, next) {
  try {
    const area = await areaService.getAreaById(req.params.id);
    res.json({ data: area });
  } catch (err) {
    next(err);
  }
}

module.exports = { getAreasByMarket, getAreaById };
