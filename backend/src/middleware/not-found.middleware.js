// not-found.middleware.js
// Middleware xử lý route không tồn tại, trả JSON thống nhất

// Trả 404 cho mọi đường dẫn không khớp route nào
module.exports = (req, res) => {
  res.status(404).json({ error: 'Route not found' });
};
