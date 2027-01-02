// stall.repository.js
// Tầng repository cho bảng stalls, lịch sử khóa/mở khóa và xử lý đơn bị ảnh hưởng khi khóa sạp

const { pool } = require('../config/database');

// Chạy các thao tác cơ sở dữ liệu trong một transaction và tự rollback khi có lỗi
async function withTransaction(callback) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await callback(client);
    await client.query('COMMIT');
    return result;
  } catch (error) {
    try {
      await client.query('ROLLBACK');
    } catch (rollbackError) {
      error.rollbackError = rollbackError.message;
    }
    throw error;
  } finally {
    client.release();
  }
}

// Truy vấn danh sách sạp theo bộ lọc
async function findAll({ marketId, areaId, status } = {}) {
  let query = `
    SELECT s.*, u.full_name AS owner_name,
      CASE WHEN s.status='locked' THEN 'locked' WHEN s.owner_id IS NULL THEN 'vacant' ELSE 'rented' END AS occupancy_status
    FROM stalls s
    LEFT JOIN users u ON u.id = s.owner_id
  `;
  const conditions = [];
  const params = [];

  if (marketId) {
    params.push(marketId);
    conditions.push(`s.market_id = $${params.length}`);
  }

  if (areaId) {
    params.push(areaId);
    conditions.push(`s.area_id = $${params.length}`);
  }

  if (status && status !== 'all') {
    params.push(status);
    conditions.push(`s.status = $${params.length}`);
  }

  if (conditions.length > 0) {
    query += ' WHERE ' + conditions.join(' AND ');
  }

  query += ' ORDER BY s.market_id, s.stall_code';

  const { rows } = await pool.query(query, params);
  return rows;
}

// Tìm sạp theo ID kèm tên chủ sạp và trạng thái lấp đầy
async function findById(id, db = pool) {
  const query = `
    SELECT s.*, u.full_name AS owner_name,
      CASE WHEN s.status='locked' THEN 'locked' WHEN s.owner_id IS NULL THEN 'vacant' ELSE 'rented' END AS occupancy_status
    FROM stalls s
    LEFT JOIN users u ON u.id = s.owner_id
    WHERE s.id = $1
  `;
  const { rows } = await db.query(query, [id]);
  return rows[0] || null;
}

// Lấy thông tin vị trí chợ của sạp để khóa theo thứ tự cha -> con tránh deadlock
async function findMarketIdByStallId(stallId, db = pool) {
  const { rows } = await db.query('SELECT market_id FROM stalls WHERE id = $1', [stallId]);
  return rows[0] ? rows[0].market_id : null;
}

// Khóa chia sẻ dòng chợ trước khi khóa sạp để đồng nhất thứ tự khóa với đặt hàng và duyệt sản phẩm
async function lockMarketForShare(marketId, db) {
  const { rows } = await db.query(
    'SELECT id, name, status FROM markets WHERE id = $1 FOR SHARE',
    [marketId]
  );
  return rows[0] || null;
}

// Khóa ghi dòng sạp trong transaction để ngăn cập nhật trạng thái đồng thời
async function findByIdForUpdate(stallId, db) {
  const { rows } = await db.query(
    `
      SELECT s.*,
             m.name AS market_name,
             m.status AS market_status,
             u.full_name AS owner_name
      FROM stalls s
      JOIN markets m ON m.id = s.market_id
      LEFT JOIN users u ON u.id = s.owner_id
      WHERE s.id = $1
      FOR UPDATE OF s
    `,
    [stallId]
  );
  return rows[0] || null;
}

// Khóa sạp (approved -> locked) và lưu lý do vào rejection_reason để trigger trg_record_lock ghi vi phạm
async function lockStallRow(id, reason, db) {
  const query = `
    UPDATE stalls
    SET status = 'locked',
        rejection_reason = $2,
        updated_at = NOW()
    WHERE id = $1 AND status = 'approved'
    RETURNING id, market_id, area_id, stall_code, name, owner_id, status, rejection_reason, updated_at
  `;
  const { rows } = await db.query(query, [id, reason]);
  return rows[0] || null;
}

// Mở khóa sạp (locked -> approved) và xóa lý do khóa hiện tại (không xóa lịch sử merchant_violations)
async function unlockStallRow(id, db) {
  const query = `
    UPDATE stalls
    SET status = 'approved',
        rejection_reason = NULL,
        updated_at = NOW()
    WHERE id = $1 AND status = 'locked'
    RETURNING id, market_id, area_id, stall_code, name, owner_id, status, rejection_reason, updated_at
  `;
  const { rows } = await db.query(query, [id]);
  return rows[0] || null;
}

// Ghi nhận lịch sử khóa hoặc mở khóa sạp vào bảng stall_status_history
async function insertStallStatusHistory(
  { stallId, marketId, oldStatus, newStatus, action, reason = null, unlockRequestId = null, changedBy = null },
  db
) {
  const query = `
    INSERT INTO stall_status_history (
      stall_id,
      market_id,
      old_status,
      new_status,
      action,
      reason,
      unlock_request_id,
      changed_by
    )
    VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
    RETURNING *
  `;
  const { rows } = await db.query(query, [
    stallId,
    marketId,
    oldStatus,
    newStatus,
    action,
    reason,
    unlockRequestId,
    changedBy,
  ]);
  return rows[0];
}

// Lấy danh sách sạp thuộc sở hữu của tiểu thương kèm lý do khóa và yêu cầu mở khóa mới nhất
async function findMyStalls(ownerId, db = pool) {
  const query = `
    SELECT s.*,
           m.name AS market_name,
           m.status AS market_status,
           ma.name AS area_name,
           (SELECT COUNT(*)::int FROM products p WHERE p.stall_id = s.id) AS product_count,
           (SELECT COUNT(*)::int FROM products p WHERE p.stall_id = s.id AND p.status = 'approved') AS approved_product_count,
           (
             SELECT json_build_object(
               'id', r.id,
               'status', r.status,
               'explanation', r.explanation,
               'evidence_image_url', r.evidence_image_url,
               'admin_note', r.admin_note,
               'lock_reason_snapshot', r.lock_reason_snapshot,
               'reviewed_at', r.reviewed_at,
               'created_at', r.created_at
             )
             FROM stall_unlock_requests r
             WHERE r.stall_id = s.id
             ORDER BY r.created_at DESC, r.id DESC
             LIMIT 1
           ) AS latest_unlock_request
    FROM stalls s
    JOIN markets m ON m.id = s.market_id
    LEFT JOIN market_areas ma ON ma.id = s.area_id AND ma.market_id = s.market_id
    WHERE s.owner_id = $1
    ORDER BY s.market_id, s.stall_code
  `;
  const { rows } = await db.query(query, [ownerId]);
  return rows;
}

// Tìm các đơn hàng chưa kết thúc còn chứa sản phẩm active của sạp vừa bị khóa
async function findAffectedOrderIdsByStall(stallId, db) {
  const query = `
    SELECT DISTINCT o.id
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.id
    WHERE oi.stall_id = $1
      AND oi.item_status = 'active'
      AND o.status NOT IN ('delivered', 'completed', 'cancelled')
    ORDER BY o.id ASC
  `;
  const { rows } = await db.query(query, [stallId]);
  return rows.map((row) => row.id);
}

// Khóa ghi danh sách đơn hàng bị ảnh hưởng theo thứ tự ID tăng dần để tránh deadlock
async function lockOrdersByIds(orderIds, db) {
  if (orderIds.length === 0) {
    return [];
  }
  const query = `
    SELECT id,
           market_id,
           customer_id,
           shopper_id,
           status,
           subtotal,
           delivery_fee,
           total_amount,
           original_subtotal,
           original_total_amount,
           paid_amount,
           manual_review_required,
           manual_review_reason,
           manual_review_at,
           COALESCE(payment_method, 'cash') AS payment_method,
           payment_status,
           payment_reference
    FROM orders
    WHERE id = ANY($1::uuid[])
    ORDER BY id ASC
    FOR UPDATE
  `;
  const { rows } = await db.query(query, [orderIds]);
  return rows;
}

// Lấy và khóa toàn bộ dòng chi tiết của các đơn hàng bị ảnh hưởng theo thứ tự nhất quán
async function lockOrderItemsByOrderIds(orderIds, db) {
  if (orderIds.length === 0) {
    return [];
  }
  const query = `
    SELECT id, order_id, product_id, stall_id, product_name, unit, quantity, line_total,
           item_status, stock_deducted, stock_restored_at
    FROM order_items
    WHERE order_id = ANY($1::uuid[])
    ORDER BY product_id ASC, id ASC
    FOR UPDATE
  `;
  const { rows } = await db.query(query, [orderIds]);
  return rows;
}

// Đánh dấu một dòng sản phẩm thuộc sạp bị khóa bị loại khỏi phần giao hàng (không xóa bản ghi lịch sử)
async function markOrderItemRemovedStallLocked(orderItemId, reason, performedBy, db) {
  const query = `
    UPDATE order_items
    SET item_status = 'removed_stall_locked',
        removal_reason = $2,
        removed_at = NOW(),
        removed_by = $3
    WHERE id = $1
      AND item_status = 'active'
    RETURNING *
  `;
  const { rows } = await db.query(query, [orderItemId, reason, performedBy]);
  return rows[0] || null;
}

// Tính lại subtotal và total_amount của đơn hỗn hợp từ các dòng active (giữ nguyên delivery_fee và đóng băng tổng gốc)
async function recalculateOrderTotalsFromActiveItems(orderId, db) {
  const query = `
    UPDATE orders o
    SET original_subtotal = COALESCE(o.original_subtotal, o.subtotal),
        original_total_amount = COALESCE(o.original_total_amount, o.total_amount),
        subtotal = COALESCE((
          SELECT SUM(oi.line_total)
          FROM order_items oi
          WHERE oi.order_id = o.id
            AND oi.item_status = 'active'
        ), 0),
        total_amount = COALESCE((
          SELECT SUM(oi.line_total)
          FROM order_items oi
          WHERE oi.order_id = o.id
            AND oi.item_status = 'active'
        ), 0) + o.delivery_fee,
        updated_at = NOW()
    WHERE o.id = $1
    RETURNING id, subtotal, delivery_fee, total_amount, original_subtotal, original_total_amount
  `;
  const { rows } = await db.query(query, [orderId]);
  return rows[0] || null;
}

// Cập nhật trạng thái sạp có điều kiện trạng thái hiện tại (giữ tương thích cho các lời gọi đơn giản)
async function updateStatusIfCurrent(id, currentStatus, newStatus) {
  const query = `
    UPDATE stalls
    SET status = $3,
        updated_at = NOW()
    WHERE id = $1 AND status = $2
    RETURNING id, status, updated_at
  `;
  const { rows } = await pool.query(query, [id, currentStatus, newStatus]);
  return rows[0] || null;
}

module.exports = {
  withTransaction,
  findAll,
  findById,
  findMarketIdByStallId,
  lockMarketForShare,
  findByIdForUpdate,
  lockStallRow,
  unlockStallRow,
  insertStallStatusHistory,
  findMyStalls,
  findAffectedOrderIdsByStall,
  lockOrdersByIds,
  lockOrderItemsByOrderIds,
  markOrderItemRemovedStallLocked,
  recalculateOrderTotalsFromActiveItems,
  updateStatusIfCurrent,
};
