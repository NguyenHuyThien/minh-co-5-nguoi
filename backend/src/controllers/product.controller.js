// product.controller.js
// Controller layer for products – receives request, calls service, returns response

const productService = require('../services/product.service');

// Xử lý request lấy danh sách sản phẩm
async function getProducts(req, res, next) {
  try {
    const { stallId, marketId = req.query.market_id, areaId, search, status, page, limit } = req.query;
    const result = await productService.getAllProducts({
      stallId,
      marketId,
      areaId,
      search,
      status,
      isAdmin: req.user?.role === 'admin',
      page,
      limit,
    });
    res.json(result);
  } catch (err) {
    next(err);
  }
}

// Xử lý request lấy chi tiết một sản phẩm
async function getProductById(req, res, next) {
  try {
    const product = await productService.getProductById(req.params.id, req.user?.role === 'admin');
    res.json({ data: product });
  } catch (err) {
    next(err);
  }
}

async function updateStatus(req, res, next) {
  try {
    const data = await productService.updateStatus(req.params.id, req.body);
    res.json({ data });
  } catch (err) { next(err); }
}

module.exports = { getProducts, getProductById, updateStatus };

