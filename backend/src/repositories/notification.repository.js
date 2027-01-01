// notification.repository.js
// Tầng repository quản lý lưu trữ thông báo nội bộ (in-app) trong bảng notifications

const { pool } = require('../config/database');

// Tạo một bản ghi thông báo nội bộ mới cho người dùng
async function createNotification(
  { userId, type, title, message, entityType = null, entityId = null, metadata = null },
  db = pool
) {
  const query = `
    INSERT INTO notifications (
      user_id,
      type,
      title,
      message,
      entity_type,
      entity_id,
      metadata
    )
    VALUES ($1, $2, $3, $4, $5, $6, $7::jsonb)
    RETURNING *
  `;
  const values = [
    userId,
    type,
    title,
    message,
    entityType,
    entityId,
    metadata === null ? null : JSON.stringify(metadata),
  ];
  const { rows } = await db.query(query, values);
  return rows[0];
}

// Tạo hàng loạt bản ghi thông báo nội bộ trong cùng một transaction
async function createNotifications(notifications, db = pool) {
  const created = [];
  for (const item of notifications) {
    created.push(await createNotification(item, db));
  }
  return created;
}

// Lấy danh sách ID các tài khoản Admin đang hoạt động để gửi thông báo nghiệp vụ
async function findActiveAdminIds(db = pool) {
  const { rows } = await db.query(
    `SELECT id FROM users WHERE role = 'admin' AND status = 'active' ORDER BY id ASC`
  );
  return rows.map((row) => row.id);
}

// Lấy danh sách thông báo của một người dùng kèm bộ lọc đã đọc/chưa đọc và phân trang
async function findByUserId({ userId, isRead, page = 1, limit = 20 }, db = pool) {
  const conditions = ['user_id = $1'];
  const params = [userId];

  if (typeof isRead === 'boolean') {
    params.push(isRead);
    conditions.push(`is_read = $${params.length}`);
  }

  const whereClause = `WHERE ${conditions.join(' AND ')}`;

  const countResult = await db.query(
    `SELECT COUNT(*)::int AS total FROM notifications ${whereClause}`,
    params
  );
  const total = countResult.rows[0].total;

  const unreadResult = await db.query(
    `SELECT COUNT(*)::int AS unread_count FROM notifications WHERE user_id = $1 AND is_read = FALSE`,
    [userId]
  );
  const unreadCount = unreadResult.rows[0].unread_count;

  const offset = (page - 1) * limit;
  params.push(limit);
  const limitPlaceholder = `$${params.length}`;
  params.push(offset);
  const offsetPlaceholder = `$${params.length}`;

  const { rows } = await db.query(
    `
      SELECT id, user_id, type, title, message, entity_type, entity_id, metadata, is_read, read_at, created_at
      FROM notifications
      ${whereClause}
      ORDER BY created_at DESC, id DESC
      LIMIT ${limitPlaceholder} OFFSET ${offsetPlaceholder}
    `,
    params
  );

  return { rows, total, unreadCount };
}

// Tìm một thông báo theo ID để kiểm tra quyền sở hữu
async function findById(notificationId, db = pool) {
  const { rows } = await db.query(
    `
      SELECT id, user_id, type, title, message, entity_type, entity_id, metadata, is_read, read_at, created_at
      FROM notifications
      WHERE id = $1
    `,
    [notificationId]
  );
  return rows[0] || null;
}

// Đánh dấu một thông báo của người dùng là đã đọc
async function markAsRead(notificationId, userId, db = pool) {
  const { rows } = await db.query(
    `
      UPDATE notifications
      SET is_read = TRUE,
          read_at = COALESCE(read_at, NOW())
      WHERE id = $1 AND user_id = $2
      RETURNING id, user_id, type, title, message, entity_type, entity_id, metadata, is_read, read_at, created_at
    `,
    [notificationId, userId]
  );
  return rows[0] || null;
}

module.exports = {
  createNotification,
  createNotifications,
  findActiveAdminIds,
  findByUserId,
  findById,
  markAsRead,
};
