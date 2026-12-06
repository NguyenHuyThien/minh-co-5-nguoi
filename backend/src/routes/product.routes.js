// product.routes.js
// Router xử lý các endpoint đọc sản phẩm công khai và quản lý sản phẩm cho tiểu thương

const express = require('express');
const {
  getProducts,
  getProductById,
  createProduct,
  getMyProducts,
  getMyProductById,
  updateProduct,
  updateProductPrice,
  updateProductStatus,
} = require('../controllers/product.controller');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const { USER_ROLES } = require('../constants/roles');
const {
  validateIdParam,
  validateUuidQueryParams,
  validatePagination,
} = require('../validators/query.validator');
const {
  validateCreateProduct,
  validateMyProductsQuery,
  validateUpdateProduct,
  validateUpdateProductPrice,
  validateUpdateProductStatus,
} = require('../validators/product.validator');

const router = express.Router();

// GET /api/products - Lấy danh sách sản phẩm công khai (hỗ trợ lọc, tìm kiếm, phân trang)
router.get(
  '/',
  validateUuidQueryParams(['stallId', 'marketId', 'areaId']),
  validatePagination,
  getProducts
);

// GET /api/products/mine - Tiểu thương lấy danh sách sản phẩm thuộc các sạp mình sở hữu
router.get(
  '/mine',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateUuidQueryParams(['stallId']),
  validateMyProductsQuery,
  validatePagination,
  getMyProducts
);

// GET /api/products/mine/:id - Tiểu thương xem chi tiết một sản phẩm thuộc sạp mình sở hữu
router.get(
  '/mine/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateIdParam,
  getMyProductById
);

// GET /api/products/:id - Lấy chi tiết sản phẩm công khai theo ID
router.get('/:id', validateIdParam, getProductById);

// POST /api/products - Tiểu thương thêm sản phẩm mới vào sạp đã được duyệt
router.post(
  '/',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateCreateProduct,
  createProduct
);

// PATCH /api/products/:id - Tiểu thương cập nhật thông tin cơ bản và tồn kho sản phẩm
router.patch(
  '/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateIdParam,
  validateUpdateProduct,
  updateProduct
);

// PATCH /api/products/:id/price - Tiểu thương cập nhật giá sản phẩm (trigger ghi price_history)
router.patch(
  '/:id/price',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateIdParam,
  validateUpdateProductPrice,
  updateProductPrice
);

// PATCH /api/products/:id/status - Tiểu thương cập nhật trạng thái sản phẩm hợp lệ
router.patch(
  '/:id/status',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateIdParam,
  validateUpdateProductStatus,
  updateProductStatus
);

module.exports = router;
