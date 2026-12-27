// utils/jwt.js
// Hàm tiện ích tạo và xác minh JWT
const jwt = require('jsonwebtoken');
const { config, assertRequiredVariables, JWT_REQUIRED_VARS } = require('../config/env');

// Đảm bảo các biến JWT đã được khai báo trước khi dùng
assertRequiredVariables(JWT_REQUIRED_VARS);

// Tạo JWT chứa thông tin định danh người dùng
function generateToken(payload) {
  return jwt.sign(payload, config.JWT_SECRET, { expiresIn: config.JWT_EXPIRES_IN });
}

// Xác minh chữ ký và thời hạn của JWT
function verifyToken(token) {
  return jwt.verify(token, config.JWT_SECRET);
}

module.exports = { generateToken, verifyToken };
