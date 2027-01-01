// notification.service.js
// Tầng service xử lý đọc và đánh dấu đã đọc thông báo nội bộ (in-app notifications)

const notificationRepository = require('../repositories/notification.repository');

// Tạo đối tượng lỗi HTTP kèm mã trạng thái và mã nghiệp vụ
function createError(message, status, code) {
  const error = new Error(message);
  error.status = status;
  error.code = code;
  return error;
}

// Lấy danh sách thông báo nội bộ của người dùng hiện tại kèm số chưa đọc
async function getMyNotifications(userId, { isRead, page, limit } = {}) {
  const parsedPage = Math.max(parseInt(page, 10) || 1, 1);
  const parsedLimit = Math.min(Math.max(parseInt(limit, 10) || 20, 1), 100);

  let parsedIsRead;
  if (isRead === 'true' || isRead === true) {
    parsedIsRead = true;
  } else if (isRead === 'false' || isRead === false) {
    parsedIsRead = false;
  }

  const { rows, total, unreadCount } = await notificationRepository.findByUserId({
    userId,
    isRead: parsedIsRead,
    page: parsedPage,
    limit: parsedLimit,
  });

  return {
    data: rows,
    unread_count: unreadCount,
    delivery_channel: 'in_app_db',
    push_notification_enabled: false,
    pagination: {
      page: parsedPage,
      limit: parsedLimit,
      total,
      totalPages: Math.ceil(total / parsedLimit),
    },
  };
}

// Đánh dấu một thông báo thuộc sở hữu của người dùng là đã đọc
async function markNotificationRead(userId, notificationId) {
  const existing = await notificationRepository.findById(notificationId);
  if (!existing) {
    throw createError('Notification not found', 404, 'NOTIFICATION_NOT_FOUND');
  }
  if (existing.user_id !== userId) {
    throw createError('You do not have permission to access this notification', 403, 'FORBIDDEN');
  }
  return notificationRepository.markAsRead(notificationId, userId);
}

module.exports = {
  getMyNotifications,
  markNotificationRead,
};
