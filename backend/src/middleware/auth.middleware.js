// auth.middleware.js
// Middleware xác thực JWT và kiểm tra lại trạng thái tài khoản trong database

const { verifyToken } = require('../utils/jwt');
const authRepository = require('../repositories/auth.repository');

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Tạo lỗi xác thực kèm mã HTTP
function createAuthError(message, status) {
  const err = new Error(message);
  err.status = status;
  return err;
}

// Xác thực JWT, kiểm tra tài khoản còn hoạt động và gắn thông tin người dùng vào request
module.exports = async function (req, res, next) {
  let payload;

  // Bước 1: xác minh chữ ký và thời hạn của token
  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      throw new Error('Authentication token missing');
    }
    const token = authHeader.split(' ')[1];
    payload = verifyToken(token);
    if (!payload || typeof payload.id !== 'string' || !UUID_REGEX.test(payload.id)) {
      throw new Error('Invalid token payload');
    }
  } catch (error) {
    return next(createAuthError('Invalid authentication token', 401));
  }

  // Bước 2: kiểm tra trạng thái tài khoản hiện tại trong database
  try {
    const user = await authRepository.findAuthById(payload.id);

    // Tài khoản đã bị xóa: token không còn hợp lệ
    if (!user) {
      return next(createAuthError('Invalid authentication token', 401));
    }

    // Tài khoản bị khóa: từ chối dù token còn hạn
    if (user.status !== 'active') {
      return next(createAuthError('Account not active', 403));
    }

    // Role lấy từ database để thay đổi role có hiệu lực ngay, không phụ thuộc token cũ
    req.user = { id: user.id, role: user.role };
    return next();
  } catch (error) {
    // Lỗi database là lỗi hệ thống (500), không được coi là lỗi xác thực
    return next(error);
  }
};
