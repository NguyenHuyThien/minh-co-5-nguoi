// cart.controller.js
// Tầng controller xử lý API kiểm tra khả dụng giỏ hàng từ dữ liệu database

const cartService = require('../services/cart.service');

// Xử lý request kiểm tra danh sách sản phẩm trong giỏ hàng trước khi đặt đơn
async function validateCart(req, res, next) {
  try {
    const result = await cartService.validateCart(req.validatedCartItems);
    return res.status(200).json({ data: result });
  } catch (err) {
    return next(err);
  }
}

module.exports = { validateCart };
