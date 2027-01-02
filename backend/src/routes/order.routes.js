// order.routes.js
// Router chính xử lý toàn bộ endpoint đơn hàng cho khách hàng, người đi chợ hộ và quản trị viên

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
  validateAssignedOrdersQuery,
  validateAssignShopper,
  validateUpdateOrderStatus,
  validateCancelOrder,
  validateConfirmOrderPayment,
  validateRefundIdParam,
  validateItemIdParam,
  validateCreateOrderRefund,
  validateCompleteOrderRefund,
  validateRemoveLockedOrderItem,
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

// GET /api/orders/assigned - Shopper xem danh sách đơn hàng được phân công cho mình
router.get(
  '/assigned',
  authMiddleware,
  roleMiddleware([USER_ROLES.SHOPPER]),
  validateAssignedOrdersQuery,
  validatePagination,
  orderController.getAssignedOrders
);

// GET /api/orders/:id - Admin, khách hàng sở hữu hoặc shopper được giao xem chi tiết đơn hàng
router.get(
  '/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN, USER_ROLES.CUSTOMER, USER_ROLES.SHOPPER]),
  validateIdParam,
  orderController.getOrderById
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

// PATCH /api/orders/:id/status - Admin hoặc shopper được giao cập nhật trạng thái; admin hoặc khách sở hữu hủy đơn
router.patch(
  '/:id/status',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN, USER_ROLES.CUSTOMER, USER_ROLES.SHOPPER]),
  validateIdParam,
  validateUpdateOrderStatus,
  orderController.updateOrderStatus
);

// PATCH /api/orders/:id/cancel - Admin hoặc khách hàng sở hữu hủy đơn hàng kèm lý do và hoàn tồn kho
router.patch(
  '/:id/cancel',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN, USER_ROLES.CUSTOMER]),
  validateIdParam,
  validateCancelOrder,
  orderController.cancelOrder
);

// PATCH /api/orders/:id/payment/confirm - BQL đối soát và xác nhận đã nhận tiền chuyển khoản QR thủ công
router.patch(
  '/:id/payment/confirm',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateConfirmOrderPayment,
  orderController.confirmOrderPayment
);

// POST /api/orders/:id/refunds - BQL ghi nhận khoản chờ hoàn tiền thủ công cho đơn QR
router.post(
  '/:id/refunds',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateCreateOrderRefund,
  orderController.createOrderRefund
);

// PATCH /api/orders/:id/refunds/:refundId/complete - BQL xác nhận đã hoàn tiền thủ công bên ngoài hệ thống
router.patch(
  '/:id/refunds/:refundId/complete',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateRefundIdParam,
  validateCompleteOrderRefund,
  orderController.completeOrderRefund
);

// PATCH /api/orders/:id/items/:itemId/remove-locked - Admin loại riêng dòng sản phẩm thuộc sạp bị khóa trong đơn shopping/delivering
router.patch(
  '/:id/items/:itemId/remove-locked',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateItemIdParam,
  validateRemoveLockedOrderItem,
  orderController.removeLockedOrderItem
);

module.exports = router;
