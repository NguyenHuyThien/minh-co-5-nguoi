// order.repository.js
// Tầng repository cho bảng orders và order_items – Truy vấn PostgreSQL qua pg pool

const { pool } = require('../config/database');

// Chạy các thao tác cơ sở dữ liệu trong một transaction và tự rollback nếu có lỗi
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

// Kiểm tra chợ có tồn tại trong database hay không
async function marketExists(marketId, db = pool) {
  const { rows } = await db.query(
    'SELECT EXISTS(SELECT 1 FROM markets WHERE id = $1) AS exists',
    [marketId]
  );
  return rows[0].exists;
}

// Lấy thông tin vị trí sạp và chợ hiện tại của danh sách sản phẩm
async function findProductLocationsByIds(productIds, db = pool) {
  const query = `
    SELECT p.id AS product_id,
           p.stall_id,
           s.market_id
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    WHERE p.id = ANY($1::uuid[])
  `;
  const { rows } = await db.query(query, [productIds]);
  return rows;
}

// Khóa chia sẻ các dòng chợ theo thứ tự ID tăng dần để ngăn đổi trạng thái chợ trong lúc đặt đơn
async function lockMarketsForShare(marketIds, db) {
  const query = `
    SELECT id, name, status
    FROM markets
    WHERE id = ANY($1::uuid[])
    ORDER BY id ASC
    FOR SHARE
  `;
  const { rows } = await db.query(query, [marketIds]);
  return rows;
}

// Khóa chia sẻ các dòng sạp theo thứ tự ID tăng dần để tránh deadlock và ngăn khóa sạp giữa chừng
async function lockStallsForShare(stallIds, db) {
  const query = `
    SELECT id, market_id, area_id, stall_code, name, status
    FROM stalls
    WHERE id = ANY($1::uuid[])
    ORDER BY id ASC
    FOR SHARE
  `;
  const { rows } = await db.query(query, [stallIds]);
  return rows;
}

// Khóa ghi các dòng sản phẩm theo thứ tự ID tăng dần để chống đặt vượt tồn kho khi đồng thời
async function lockProductsForUpdate(productIds, db) {
  const query = `
    SELECT id, stall_id, name, price, unit, stock_quantity, is_in_stock, status
    FROM products
    WHERE id = ANY($1::uuid[])
    ORDER BY id ASC
    FOR UPDATE
  `;
  const { rows } = await db.query(query, [productIds]);
  return rows;
}

// Trừ tồn kho nguyên tử có kiểm tra điều kiện đủ số lượng trong transaction
async function deductProductStock(productId, quantity, db) {
  const query = `
    UPDATE products
    SET stock_quantity = stock_quantity - $1,
        updated_at = NOW()
    WHERE id = $2 AND stock_quantity >= $1
    RETURNING id, stock_quantity, is_in_stock
  `;
  const { rows } = await db.query(query, [quantity, productId]);
  return rows[0] || null;
}

// Tạo bản ghi đơn hàng mới trong bảng orders
async function createOrder(orderData, db) {
  const query = `
    INSERT INTO orders (
      market_id,
      customer_id,
      delivery_address,
      delivery_note,
      delivery_slot,
      subtotal,
      delivery_fee,
      total_amount,
      payment_status,
      status
    )
    VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
    RETURNING *
  `;
  const values = [
    orderData.marketId,
    orderData.customerId,
    orderData.deliveryAddress,
    orderData.deliveryNote,
    orderData.deliverySlot,
    orderData.subtotal,
    orderData.deliveryFee,
    orderData.totalAmount,
    orderData.paymentStatus,
    orderData.status,
  ];
  const { rows } = await db.query(query, values);
  return rows[0];
}

// Lưu danh sách chi tiết mặt hàng của đơn hàng vào bảng order_items
async function createOrderItems(items, db) {
  const createdItems = [];
  const query = `
    INSERT INTO order_items (
      order_id,
      market_id,
      product_id,
      stall_id,
      product_name,
      unit,
      unit_price,
      quantity,
      note,
      line_total
    )
    VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
    RETURNING *
  `;

  for (const item of items) {
    const values = [
      item.orderId,
      item.marketId,
      item.productId,
      item.stallId,
      item.productName,
      item.unit,
      item.unitPrice,
      item.quantity,
      item.note,
      item.lineTotal,
    ];
    const { rows } = await db.query(query, values);
    createdItems.push(rows[0]);
  }

  return createdItems;
}

// Ghi nhận lịch sử trạng thái ban đầu của đơn hàng vào order_status_history
async function createOrderStatusHistory({ orderId, oldStatus, newStatus, changedBy, note }, db) {
  const query = `
    INSERT INTO order_status_history (order_id, old_status, new_status, changed_by, note)
    VALUES ($1, $2, $3, $4, $5)
    RETURNING *
  `;
  const { rows } = await db.query(query, [orderId, oldStatus, newStatus, changedBy, note]);
  return rows[0];
}

// Truy vấn danh sách đơn hàng của một khách hàng có lọc và phân trang
async function findMine(
  { customerId, status, paymentStatus, marketId, page = 1, limit = 20 } = {},
  db = pool
) {
  const conditions = ['o.customer_id = $1'];
  const params = [customerId];

  if (status && status !== 'all') {
    params.push(status);
    conditions.push(`o.status = $${params.length}`);
  }

  if (paymentStatus) {
    params.push(paymentStatus);
    conditions.push(`o.payment_status = $${params.length}`);
  }

  if (marketId) {
    params.push(marketId);
    conditions.push(`o.market_id = $${params.length}`);
  }

  const whereClause = `WHERE ${conditions.join(' AND ')}`;

  const countQuery = `
    SELECT COUNT(*)::int AS total
    FROM orders o
    ${whereClause}
  `;
  const countResult = await db.query(countQuery, params);
  const total = countResult.rows[0].total;

  const offset = (page - 1) * limit;
  params.push(limit);
  const limitPlaceholder = `$${params.length}`;
  params.push(offset);
  const offsetPlaceholder = `$${params.length}`;

  const dataQuery = `
    SELECT o.*,
           m.name AS market_name,
           (SELECT COUNT(*)::int FROM order_items oi WHERE oi.order_id = o.id) AS item_count
    FROM orders o
    JOIN markets m ON m.id = o.market_id
    ${whereClause}
    ORDER BY o.created_at DESC, o.id DESC
    LIMIT ${limitPlaceholder} OFFSET ${offsetPlaceholder}
  `;
  const { rows } = await db.query(dataQuery, params);

  return { rows, total };
}

// Truy vấn danh sách đơn hàng được phân công cho shopper (lọc theo chợ, ngày UTC+7, trạng thái, từ khóa và phân trang)
async function findAssignedToShopper(
  { shopperId, marketId, status, date, keyword, page = 1, limit = 20 } = {},
  db = pool
) {
  const conditions = ['o.shopper_id = $1'];
  const params = [shopperId];

  if (marketId) {
    params.push(marketId);
    conditions.push(`o.market_id = $${params.length}`);
  }

  if (status && status !== 'all') {
    params.push(status);
    conditions.push(`o.status = $${params.length}`);
  }

  if (date) {
    params.push(`${date}T00:00:00+07:00`);
    const startPlaceholder = `$${params.length}`;
    conditions.push(
      `o.created_at >= ${startPlaceholder}::timestamptz AND o.created_at < (${startPlaceholder}::timestamptz + INTERVAL '24 hours')`
    );
  }

  if (keyword) {
    params.push(keyword);
    const keyPlaceholder = `$${params.length}`;
    conditions.push(`(
      STRPOS(LOWER(CONCAT_WS(' ', o.id::text, m.name, c.full_name, c.phone, o.delivery_address, o.cancellation_reason)), LOWER(${keyPlaceholder})) > 0
      OR EXISTS (
        SELECT 1
        FROM order_items oi
        JOIN stalls st ON st.id = oi.stall_id
        WHERE oi.order_id = o.id
          AND STRPOS(LOWER(CONCAT_WS(' ', oi.product_name, st.name, st.stall_code)), LOWER(${keyPlaceholder})) > 0
      )
    )`);
  }

  const whereClause = `WHERE ${conditions.join(' AND ')}`;

  const countQuery = `
    SELECT COUNT(*)::int AS total
    FROM orders o
    JOIN markets m ON m.id = o.market_id
    JOIN users c ON c.id = o.customer_id
    ${whereClause}
  `;
  const countResult = await db.query(countQuery, params);
  const total = countResult.rows[0].total;

  const offset = (page - 1) * limit;
  params.push(limit);
  const limitPlaceholder = `$${params.length}`;
  params.push(offset);
  const offsetPlaceholder = `$${params.length}`;

  const dataQuery = `
    SELECT o.*,
           m.name AS market_name,
           c.full_name AS customer_name,
           c.phone AS customer_phone,
           (SELECT COUNT(*)::int FROM order_items oi WHERE oi.order_id = o.id) AS item_count,
           (SELECT COUNT(*)::int FROM order_items oi WHERE oi.order_id = o.id AND oi.item_status = 'active') AS active_item_count,
           (SELECT COUNT(*)::int FROM order_items oi WHERE oi.order_id = o.id AND oi.item_status = 'removed_stall_locked') AS removed_item_count,
           (SELECT COUNT(*)::int FROM complaints cp WHERE cp.order_id = o.id) AS complaint_count
    FROM orders o
    JOIN markets m ON m.id = o.market_id
    JOIN users c ON c.id = o.customer_id
    ${whereClause}
    ORDER BY o.created_at DESC, o.id DESC
    LIMIT ${limitPlaceholder} OFFSET ${offsetPlaceholder}
  `;
  const { rows } = await db.query(dataQuery, params);

  return { rows, total };
}

// Lấy thông tin tổng quan một đơn hàng kèm thông tin chợ, khách hàng, shopper và số khiếu nại theo ID
async function findOrderHeaderById(orderId, db = pool) {
  const query = `
    SELECT o.*,
           m.name AS market_name,
           m.address AS market_address,
           c.full_name AS customer_name,
           c.phone AS customer_phone,
           s.full_name AS shopper_name,
           s.phone AS shopper_phone,
           (SELECT COUNT(*)::int FROM order_items oi WHERE oi.order_id = o.id AND oi.item_status = 'active') AS active_item_count,
           (SELECT COUNT(*)::int FROM order_items oi WHERE oi.order_id = o.id AND oi.item_status = 'removed_stall_locked') AS removed_item_count,
           COALESCE((SELECT SUM(oi.line_total) FROM order_items oi WHERE oi.order_id = o.id), 0)::numeric(12,2) AS original_subtotal,
           (SELECT COUNT(*)::int FROM complaints cp WHERE cp.order_id = o.id) AS complaint_count
    FROM orders o
    JOIN markets m ON m.id = o.market_id
    JOIN users c ON c.id = o.customer_id
    LEFT JOIN users s ON s.id = o.shopper_id
    WHERE o.id = $1
  `;
  const { rows } = await db.query(query, [orderId]);
  return rows[0] || null;
}

// Lấy danh sách chi tiết mặt hàng của đơn hàng kèm thông tin sạp, khu vực và trạng thái giao hàng từng dòng
async function findOrderItemsByOrderId(orderId, db = pool) {
  const query = `
    SELECT oi.*,
           s.name AS stall_name,
           s.stall_code,
           s.status AS stall_status,
           s.rejection_reason AS stall_lock_reason,
           s.area_id,
           ma.name AS area_name,
           p.image_url AS product_image_url,
           (oi.item_status = 'active' AND s.status <> 'locked') AS is_deliverable
    FROM order_items oi
    JOIN stalls s ON s.id = oi.stall_id
    LEFT JOIN market_areas ma ON ma.id = s.area_id AND ma.market_id = s.market_id
    LEFT JOIN products p ON p.id = oi.product_id
    WHERE oi.order_id = $1
    ORDER BY s.stall_code ASC, oi.product_name ASC, oi.id ASC
  `;
  const { rows } = await db.query(query, [orderId]);
  return rows;
}

// Lấy lịch sử thay đổi trạng thái của một đơn hàng
async function findOrderStatusHistoryByOrderId(orderId, db = pool) {
  const query = `
    SELECT id, order_id, old_status, new_status, changed_by, note, created_at
    FROM order_status_history
    WHERE order_id = $1
    ORDER BY created_at ASC, id ASC
  `;
  const { rows } = await db.query(query, [orderId]);
  return rows;
}

// Khóa dòng đơn hàng trong transaction để phân công shopper an toàn khi có yêu cầu đồng thời
async function findOrderForUpdate(orderId, db = pool) {
  const query = `
    SELECT id, market_id, customer_id, shopper_id, assigned_by, status
    FROM orders
    WHERE id = $1
    FOR UPDATE
  `;
  const { rows } = await db.query(query, [orderId]);
  return rows[0] || null;
}

// Ghi nhận shopper được phân công cho đơn hàng (chỉ dùng các cột có trong schema.sql).
// Chỉ chuyển trạng thái pending -> preparing; đơn đã qua pending giữ nguyên status, không lùi trạng thái.
async function assignShopperToOrder(orderId, shopperId, adminId, db = pool) {
  const query = `
    UPDATE orders
    SET shopper_id = $2,
        assigned_by = $3,
        status = CASE WHEN status = 'pending' THEN 'preparing' ELSE status END,
        updated_at = NOW()
    WHERE id = $1
      AND status NOT IN ('completed', 'delivered', 'cancelled')
    RETURNING *
  `;
  const { rows } = await db.query(query, [orderId, shopperId, adminId]);
  return rows[0] || null;
}

// Lấy danh sách dòng đơn hàng đủ điều kiện hoàn tồn kho (đang active, đã trừ tồn và chưa hoàn)
async function findOrderItemsForRestock(orderId, db = pool) {
  const query = `
    SELECT id, order_id, product_id, stall_id, quantity
    FROM order_items
    WHERE order_id = $1
      AND item_status = 'active'
      AND stock_deducted = TRUE
      AND stock_restored_at IS NULL
    ORDER BY product_id ASC, id ASC
    FOR UPDATE
  `;
  const { rows } = await db.query(query, [orderId]);
  return rows;
}

// Ghi nhận lịch sử trừ tồn kho khi khách hàng đặt đơn mới
async function createStockDeductionMovement({ orderId, orderItemId, productId, quantity, performedBy, reason }, db) {
  const query = `
    INSERT INTO stock_movements (
      order_id,
      order_item_id,
      product_id,
      movement_type,
      quantity_delta,
      reason,
      performed_by
    )
    VALUES ($1, $2, $3, 'deduct_order', $4, $5, $6)
    RETURNING *
  `;
  const { rows } = await db.query(query, [
    orderId,
    orderItemId,
    productId,
    -Math.abs(quantity),
    reason,
    performedBy,
  ]);
  return rows[0];
}

// Ghi nhận lịch sử hoàn tồn kho duy nhất 1 lần cho mỗi dòng đơn hàng (nhờ unique index chống trùng)
async function recordRestoreMovementOnce(
  { orderId, orderItemId, productId, quantity, movementType, reason, performedBy },
  db
) {
  const query = `
    INSERT INTO stock_movements (
      order_id,
      order_item_id,
      product_id,
      movement_type,
      quantity_delta,
      reason,
      performed_by
    )
    VALUES ($1, $2, $3, $4, $5, $6, $7)
    ON CONFLICT DO NOTHING
    RETURNING id
  `;
  const { rows } = await db.query(query, [
    orderId,
    orderItemId,
    productId,
    movementType,
    Math.abs(quantity),
    reason,
    performedBy,
  ]);
  return rows[0] || null;
}

// Đánh dấu dòng đơn hàng đã hoàn tồn kho đúng 1 lần
async function markOrderItemRestored(orderItemId, quantity, db) {
  const query = `
    UPDATE order_items
    SET stock_restored_at = NOW(),
        restored_quantity = $2
    WHERE id = $1
      AND stock_restored_at IS NULL
    RETURNING id
  `;
  const { rows } = await db.query(query, [orderItemId, quantity]);
  return rows[0] || null;
}

// Kiểm tra đơn hàng còn dòng sản phẩm active thuộc sạp đang bị khóa hay không
async function findLockedActiveItemsInOrder(orderId, db = pool) {
  const query = `
    SELECT oi.id, oi.product_name, oi.stall_id, s.stall_code, s.name AS stall_name
    FROM order_items oi
    JOIN stalls s ON s.id = oi.stall_id
    WHERE oi.order_id = $1
      AND oi.item_status = 'active'
      AND s.status = 'locked'
  `;
  const { rows } = await db.query(query, [orderId]);
  return rows;
}

// Đếm số dòng sản phẩm đang active (có thể giao) trong một đơn hàng
async function countActiveItemsInOrder(orderId, db = pool) {
  const { rows } = await db.query(
    `SELECT COUNT(*)::int AS count FROM order_items WHERE order_id = $1 AND item_status = 'active'`,
    [orderId]
  );
  return rows[0].count;
}

// Hoàn lại tồn kho sản phẩm khi hủy đơn hàng hoặc loại món khỏi đơn hỗn hợp (trigger DB tự đồng bộ is_in_stock)
async function restockProduct(productId, quantity, db) {
  const query = `
    UPDATE products
    SET stock_quantity = stock_quantity + $1,
        updated_at = NOW()
    WHERE id = $2
    RETURNING id, stock_quantity, is_in_stock
  `;
  const { rows } = await db.query(query, [quantity, productId]);
  return rows[0] || null;
}

// Cập nhật trạng thái xử lý của đơn hàng và ghi nhận đã thu tiền mặt khi giao thành công (chỉ dùng cột schema.sql)
async function updateOrderStatusRow(orderId, newStatus, expectedStatus, db = pool) {
  const query = `
    UPDATE orders
    SET status = $2::varchar,
        payment_status = CASE
          WHEN $2 = 'delivered' AND payment_status IN ('pending', 'unpaid') THEN 'paid'
          ELSE payment_status
        END,
        updated_at = NOW()
    WHERE id = $1
      AND status = $3
    RETURNING *
  `;
  const { rows } = await db.query(query, [orderId, newStatus, expectedStatus]);
  return rows[0] || null;
}

// Chuyển đơn hàng sang trạng thái cancelled kèm lý do hủy (chỉ dùng cột schema.sql)
async function cancelOrderRow(orderId, reason, db = pool) {
  const query = `
    UPDATE orders
    SET status = 'cancelled',
        cancellation_reason = $2,
        updated_at = NOW()
    WHERE id = $1
      AND status NOT IN ('delivered', 'completed', 'cancelled')
    RETURNING *
  `;
  const { rows } = await db.query(query, [orderId, reason]);
  return rows[0] || null;
}

module.exports = {
  withTransaction,
  marketExists,
  findProductLocationsByIds,
  lockMarketsForShare,
  lockStallsForShare,
  lockProductsForUpdate,
  deductProductStock,
  restockProduct,
  createStockDeductionMovement,
  recordRestoreMovementOnce,
  markOrderItemRestored,
  findLockedActiveItemsInOrder,
  countActiveItemsInOrder,
  createOrder,
  createOrderItems,
  createOrderStatusHistory,
  findMine,
  findAssignedToShopper,
  findOrderHeaderById,
  findOrderItemsByOrderId,
  findOrderItemsForRestock,
  findOrderStatusHistoryByOrderId,
  findOrderForUpdate,
  assignShopperToOrder,
  updateOrderStatusRow,
  cancelOrderRow,
};
