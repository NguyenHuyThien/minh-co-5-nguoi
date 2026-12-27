// order.routes.js
// Router xử lý các endpoint đặt hàng và xem đơn hàng dành cho khách hàng (customer)

const express = require('express');
const orderController = require('../controllers/order.controller');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const { USER_ROLES } = require('../constants/roles');
const {
  validateIdParam,
  validateUuidQueryParams,
  validatePagination,
} = require('../validators/query.validator');
const {
  validateCreateOrder,
  validateMyOrdersQuery,
  validateAssignShopper,
} = require('../validators/order.validator');

const router = express.Router();

// POST /api/orders - Khách hàng tạo đơn hàng mới (có thể gồm nhiều sạp trong cùng một chợ)
router.post(
  '/',
  authMiddleware,
  roleMiddleware([USER_ROLES.CUSTOMER]),
  validateCreateOrder,
  orderController.createOrder
);

// GET /api/orders/mine - Khách hàng xem danh sách đơn hàng của chính mình
router.get(
  '/mine',
  authMiddleware,
  roleMiddleware([USER_ROLES.CUSTOMER]),
  validateUuidQueryParams(['marketId']),
  validateMyOrdersQuery,
  validatePagination,
  orderController.getMyOrders
);

// GET /api/orders/mine/:id - Khách hàng xem chi tiết một đơn hàng của chính mình
router.get(
  '/mine/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.CUSTOMER]),
  validateIdParam,
  orderController.getMyOrderById
);

// PATCH /api/orders/:id/assign - Admin phân công shopper cùng chợ cho đơn hàng
router.patch(
  '/:id/assign',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateAssignShopper,
  orderController.assignShopper
);

module.exports = router;
