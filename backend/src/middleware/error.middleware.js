// error.middleware.js
// Middleware xử lý lỗi tập trung

// Che chuỗi kết nối database (có thể chứa mật khẩu) trước khi ghi log
function redact(message) {
  return String(message).replace(/postgres(?:ql)?:\/\/\S+/gi, '[redacted connection string]');
}

// Xử lý lỗi tập trung và trả response thống nhất
module.exports = (err, req, res, next) => {
  // Lỗi đã gửi header thì giao cho Express xử lý mặc định
  if (res.headersSent) {
    return next(err);
  }

  // Chỉ chấp nhận mã HTTP lỗi hợp lệ, còn lại coi là lỗi hệ thống
  const status = Number.isInteger(err.status) && err.status >= 400 && err.status <= 599 ? err.status : 500;
  const isProduction = process.env.NODE_ENV === 'production';

  // Ghi log phía server cho lỗi hệ thống (không gửi chi tiết cho client)
  if (status >= 500) {
    console.error(`[error] ${req.method} ${req.originalUrl}: ${redact(err.message)}`);
  }

  // Production: không trả chi tiết lỗi hệ thống (có thể chứa thông tin database)
  const message =
    status >= 500 && isProduction ? 'Internal Server Error' : err.message || 'Internal Server Error';

  const response = {
    error: message,
  };

  // Không trả stack trace khi chạy production
  if (!isProduction && err.stack) {
    response.stack = err.stack;
  }

  res.status(status).json(response);
};
