// product.controller.js
// Controller layer for products – receives request, calls service, returns response

const productService = require('../services/product.service');

// Xử lý request lấy danh sách sản phẩm
async function getProducts(req, res, next) {
  try {
    const { stallId, marketId, areaId, search, page, limit } = req.query;
    const result = await productService.getAllProducts({
      stallId,
      marketId,
      areaId,
      search,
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
    const product = await productService.getProductById(req.params.id);
    res.json({ data: product });
  } catch (err) {
    next(err);
  }
}

module.exports = { getProducts, getProductById };
