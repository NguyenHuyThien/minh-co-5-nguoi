// role.middleware.js
// Middleware kiểm tra role cho các route được bảo vệ

// Kiểm tra role người dùng trước khi cho phép truy cập route
module.exports = function (allowedRoles) {
  return function (req, res, next) {
    try {
      if (!req.user || !req.user.role) {
        const err = new Error('User role not found');
        err.status = 403;
        throw err;
      }
      if (!allowedRoles.includes(req.user.role)) {
        const err = new Error('Forbidden: insufficient role');
        err.status = 403;
        throw err;
      }
      next();
    } catch (error) {
      next(error);
    }
  };
};