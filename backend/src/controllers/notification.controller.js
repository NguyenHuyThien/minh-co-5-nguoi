// notification.controller.js
// Tầng controller xử lý các endpoint thông báo nội bộ (in-app) cho người dùng đã đăng nhập

const notificationService = require('../services/notification.service');

// Xử lý request lấy danh sách thông báo nội bộ của người dùng hiện tại
async function getMyNotifications(req, res, next) {
  try {
    const isReadRaw = req.query.isRead !== undefined ? req.query.isRead : req.query.is_read;
    const result = await notificationService.getMyNotifications(req.user.id, {
      isRead: isReadRaw,
      page: req.query.page,
      limit: req.query.limit,
    });
    return res.status(200).json(result);
  } catch (err) {
    return next(err);
  }
}

// Xử lý request đánh dấu một thông báo là đã đọc
async function markNotificationRead(req, res, next) {
  try {
    const notification = await notificationService.markNotificationRead(req.user.id, req.params.id);
    return res.status(200).json({ data: notification });
  } catch (err) {
    return next(err);
  }
}

module.exports = {
  getMyNotifications,
  markNotificationRead,
};
