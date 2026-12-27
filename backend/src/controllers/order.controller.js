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

module.exports = {
  createOrder,
  getMyOrders,
  getMyOrderById,
  assignShopper,
};
