// product.routes.js
// Express router for product endpoints

const express = require('express');
const { getProducts, getProductById } = require('../controllers/product.controller');
const {
  validateIdParam,
  validateUuidQueryParams,
  validatePagination,
} = require('../validators/query.validator');

const router = express.Router();

// GET /api/products - Lấy danh sách sản phẩm (hỗ trợ filter, search, pagination)
router.get(
  '/',
  validateUuidQueryParams(['stallId', 'marketId', 'areaId']),
  validatePagination,
  getProducts
);

// GET /api/products/:id - Lấy chi tiết sản phẩm
router.get('/:id', validateIdParam, getProductById);

module.exports = router;
