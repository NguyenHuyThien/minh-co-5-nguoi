// error.middleware.js
// Middleware xử lý lỗi tập trung

// Xử lý lỗi tập trung và trả response thống nhất
module.exports = (err, req, res, next) => {
  // Mã trạng thái và thông báo mặc định
  const status = err.status || 500;
  const message = err.message || 'Internal Server Error';

  // Không trả stack trace khi chạy production
  const response = {
    error: message,
  };

  if (process.env.NODE_ENV !== 'production' && err.stack) {
    response.stack = err.stack;
  }

  res.status(status).json(response);
};