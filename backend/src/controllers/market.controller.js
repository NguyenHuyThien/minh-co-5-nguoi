// market.controller.js
// Controller layer for markets – receives request, calls service, returns response

const marketService = require('../services/market.service');

// Xử lý request lấy danh sách chợ
async function getMarkets(req, res, next) {
  try {
    const { status } = req.query;
    const markets = await marketService.getAllMarkets({ status });
    res.json({ data: markets });
  } catch (err) {
    next(err);
  }
}

// Xử lý request lấy chi tiết một chợ
async function getMarketById(req, res, next) {
  try {
    const market = await marketService.getMarketById(req.params.id);
    res.json({ data: market });
  } catch (err) {
    next(err);
  }
}

module.exports = { getMarkets, getMarketById };
