// auth.controller.js
// Tầng controller cho xác thực
// Nhận request, gọi service và trả response

const authService = require('../services/auth.service');
// Đăng ký tài khoản người dùng mới
async function register(req, res, next) {
  try {
    const result = await authService.register(req.body);
    res.status(201).json({ user: result });
  } catch (err) {
    next(err);
  }
}
// Xác thực thông tin đăng nhập và cấp JWT
async function login(req, res, next) {
  try {
    const { token, user } = await authService.login(req.body);
    res.json({ token, user });
  } catch (err) {
    next(err);
  }
}
// Lấy thông tin người dùng hiện tại
async function me(req, res, next) {
  try {
    const user = await authService.getUserById(req.user.id);
    res.json({ user });
  } catch (err) {
    next(err);
  }
}

module.exports = { register, login, me };
