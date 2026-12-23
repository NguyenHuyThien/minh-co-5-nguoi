// product.routes.js
// Router xử lý các endpoint đọc sản phẩm công khai và quản lý sản phẩm cho tiểu thương

const express = require('express');
const {
  getAdminProducts,
  getAdminProductById,
  approveProduct,
  rejectProduct,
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
  validateReviewProductBody,
  validateUpdateProduct,
  validateUpdateProductPrice,
  validateUpdateProductStatus,
} = require('../validators/product.validator');

const router = express.Router();

// GET /api/products - Lấy danh sách sản phẩm công khai (Admin có token được xem và lọc mọi trạng thái)
router.get(
  '/',
  (req, res, next) => (req.headers.authorization ? authMiddleware(req, res, next) : next()),
  validateUuidQueryParams(['stallId', 'marketId', 'market_id', 'areaId']),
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

// GET /api/products/admin - Admin lấy danh sách sản phẩm mọi trạng thái (lọc status=pending để xem hàng chờ duyệt)
router.get(
  '/admin',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateUuidQueryParams(['stallId', 'marketId', 'areaId']),
  validateMyProductsQuery,
  validatePagination,
  getAdminProducts
);

// GET /api/products/admin/:id - Admin xem chi tiết sản phẩm ở mọi trạng thái
router.get(
  '/admin/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  getAdminProductById
);

// GET /api/products/:id - Lấy chi tiết sản phẩm (khách: chỉ sản phẩm công khai; Admin có token: mọi trạng thái)
router.get(
  '/:id',
  (req, res, next) => (req.headers.authorization ? authMiddleware(req, res, next) : next()),
  validateIdParam,
  getProductById
);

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

// PATCH /api/products/:id/status - Tiểu thương ẩn sản phẩm hoặc Admin cập nhật trạng thái kiểm duyệt
router.patch(
  '/:id/status',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT, USER_ROLES.ADMIN]),
  validateIdParam,
  (req, res, next) => {
    if (req.user.role === USER_ROLES.ADMIN) {
      return next();
    }
    return validateUpdateProductStatus(req, res, next);
  },
  updateProductStatus
);

// PATCH /api/products/:id/approve - Admin duyệt sản phẩm (pending -> approved)
router.patch(
  '/:id/approve',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateReviewProductBody,
  approveProduct
);

// PATCH /api/products/:id/reject - Admin từ chối sản phẩm (pending -> rejected)
router.patch(
  '/:id/reject',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateReviewProductBody,
  rejectProduct
);

module.exports = router;
