// shopper.controller.js
// Tầng controller tiếp nhận request danh sách shopper và trả response JSON theo chuẩn snake_case

const shopperService = require('../services/shopper.service');

// Xử lý request admin lấy danh sách shopper đang hoạt động theo market_id
async function getShoppersByMarket(req, res, next) {
  try {
    const marketId = req.validatedMarketId || req.query.market_id || req.query.marketId;
    const shoppers = await shopperService.listActiveShoppersByMarket(req.user.id, marketId);
    res.status(200).json({
      success: true,
      data: shoppers,
    });
  } catch (error) {
    next(error);
  }
}

module.exports = {
  getShoppersByMarket,
};
