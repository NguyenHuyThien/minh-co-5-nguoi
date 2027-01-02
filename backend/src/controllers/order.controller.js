// order.controller.js
// Tầng controller cho đơn hàng của khách hàng – Nhận request, gọi service và trả response

const orderService = require('../services/order.service');

// Xử lý request khách hàng đặt đơn hàng mới
async function createOrder(req, res, next) {
  try {
    const order = await orderService.createOrder(req.user.id, req.body);
    res.status(201).json({ data: order });
  } catch (err) {
    next(err);
  }
}

// Xử lý request khách hàng xem danh sách đơn hàng của chính mình
async function getMyOrders(req, res, next) {
  try {
    const { status, paymentStatus, payment_status: paymentStatusSnake, marketId, page, limit } = req.query;
    const result = await orderService.getMyOrders(req.user.id, {
      status,
      paymentStatus: paymentStatus !== undefined ? paymentStatus : paymentStatusSnake,
      marketId,
      page,
      limit,
    });
    res.json(result);
  } catch (err) {
    next(err);
  }
}

// Xử lý request khách hàng xem chi tiết một đơn hàng của chính mình
async function getMyOrderById(req, res, next) {
  try {
    const order = await orderService.getMyOrderById(req.user.id, req.params.id);
    res.json({ data: order });
  } catch (err) {
    next(err);
  }
}

// Xử lý request admin phân công shopper cho đơn hàng
async function assignShopper(req, res, next) {
  try {
    const shopperId = req.validatedShopperId ||
      (req.body && (req.body.shopperId || req.body.shopper_id));
    const order = await orderService.assignShopper(req.user.id, req.params.id, shopperId);
    res.json({ data: order });
  } catch (err) {
    next(err);
  }
}

// Xử lý request shopper xem danh sách đơn hàng được phân công cho mình
async function getAssignedOrders(req, res, next) {
  try {
    const {
      marketId,
      market_id: marketIdSnake,
      status,
      date,
      keyword,
      q,
      page,
      limit,
    } = req.query;
    const result = await orderService.getAssignedOrders(req.user.id, {
      marketId: marketId !== undefined ? marketId : marketIdSnake,
      status,
      date,
      keyword: keyword !== undefined ? keyword : q,
      page,
      limit,
    });
    res.json(result);
  } catch (err) {
    next(err);
  }
}

// Xử lý request admin, khách hàng sở hữu hoặc shopper được giao xem chi tiết đơn hàng
async function getOrderById(req, res, next) {
  try {
    const order = await orderService.getOrderById(req.user.id, req.params.id);
    res.json({ data: order });
  } catch (err) {
    next(err);
  }
}

// Xử lý request cập nhật trạng thái đơn hàng theo quy trình chuẩn
async function updateOrderStatus(req, res, next) {
  try {
    const payload = req.validatedStatusPayload || req.body;
    const order = await orderService.updateOrderStatus(req.user.id, req.params.id, payload);
    res.json({ data: order });
  } catch (err) {
    next(err);
  }
}

// Xử lý request admin hoặc khách hàng sở hữu hủy đơn hàng kèm lý do
async function cancelOrder(req, res, next) {
  try {
    const reason =
      req.validatedCancelReason ||
      (req.body && (req.body.cancelReason || req.body.cancel_reason || req.body.reason));
    const order = await orderService.cancelOrder(req.user.id, req.params.id, reason);
    res.json({ data: order });
  } catch (err) {
    next(err);
  }
}

// Xử lý request BQL xác nhận đã nhận tiền chuyển khoản QR thủ công
async function confirmOrderPayment(req, res, next) {
  try {
    const payload = req.validatedPaymentConfirmPayload || req.body || {};
    const order = await orderService.confirmOrderPayment(req.user.id, req.params.id, payload);
    res.json({ data: order });
  } catch (err) {
    next(err);
  }
}

// Xử lý request BQL ghi nhận khoản chờ hoàn tiền thủ công cho đơn QR
async function createOrderRefund(req, res, next) {
  try {
    const payload = req.validatedCreateRefundPayload || req.body || {};
    const result = await orderService.createOrderRefund(req.user.id, req.params.id, payload);
    res.status(201).json({ data: result.order, refund: result.refund });
  } catch (err) {
    next(err);
  }
}

// Xử lý request BQL xác nhận đã hoàn tiền thủ công bên ngoài hệ thống
async function completeOrderRefund(req, res, next) {
  try {
    const payload = req.validatedCompleteRefundPayload || req.body || {};
    const result = await orderService.completeOrderRefund(
      req.user.id,
      req.params.id,
      req.params.refundId,
      payload
    );
    res.json({ data: result.order, refund: result.refund });
  } catch (err) {
    next(err);
  }
}

// Xử lý request Admin loại riêng một dòng sản phẩm thuộc sạp bị khóa khỏi đơn shopping/delivering
async function removeLockedOrderItem(req, res, next) {
  try {
    const payload = req.validatedRemoveLockedItemPayload || req.body || {};
    const result = await orderService.removeLockedOrderItem(
      req.user.id,
      req.params.id,
      req.params.itemId,
      payload
    );
    res.json({
      data: result.order,
      removed_item: result.removed_item,
      stock_restored: result.stock_restored,
      refund: result.refund,
      manual_review_cleared: result.manual_review_cleared,
    });
  } catch (err) {
    next(err);
  }
}

module.exports = {
  createOrder,
  getMyOrders,
  getMyOrderById,
  getAssignedOrders,
  getOrderById,
  assignShopper,
  updateOrderStatus,
  cancelOrder,
  confirmOrderPayment,
  createOrderRefund,
  completeOrderRefund,
  removeLockedOrderItem,
};
