// admin-statistics.repository.js
// Tầng repository thực hiện các truy vấn SQL tổng hợp thống kê cho admin

const { pool } = require('../config/database');

// Bảng ánh xạ tĩnh cho đơn vị gom nhóm doanh thu để không nối chuỗi trực tiếp từ người dùng
const GROUP_BY_SQL_CONFIG = {
  day: { unit: 'day', format: 'YYYY-MM-DD' },
  month: { unit: 'month', format: 'YYYY-MM' },
  year: { unit: 'year', format: 'YYYY' },
};

// Xây dựng điều kiện WHERE và mảng tham số cho khoảng thời gian [start, end)
function buildTimeCondition(columnExpression, filter, params) {
  const conditions = [];

  if (filter.start) {
    params.push(filter.start);
    conditions.push(`${columnExpression} >= $${params.length}::timestamptz`);
  }

  if (filter.end) {
    params.push(filter.end);
    conditions.push(`${columnExpression} < $${params.length}::timestamptz`);
  }

  return conditions;
}

// Truy vấn tổng doanh thu từ các đơn completed lọc theo thời điểm hoàn thành trong order_status_history
async function getRevenueSummary(filter, db = pool) {
  const marketParams = [];
  const baseConditions = ["o.status = 'completed'"];

  if (filter.marketId) {
    marketParams.push(filter.marketId);
    baseConditions.push(`o.market_id = $${marketParams.length}`);
  }

  const timeConditions = ['completed_at IS NOT NULL', ...buildTimeCondition('completed_at', filter, marketParams)];
  const completedFilter = timeConditions.join(' AND ');

  const query = `
    WITH completed_orders AS (
      SELECT
        o.id,
        o.market_id,
        o.subtotal,
        o.delivery_fee,
        o.total_amount,
        ch.completed_at
      FROM orders o
      LEFT JOIN LATERAL (
        SELECT MAX(h.created_at) AS completed_at
        FROM order_status_history h
        WHERE h.order_id = o.id
          AND h.new_status = 'completed'
      ) ch ON TRUE
      WHERE ${baseConditions.join(' AND ')}
    )
    SELECT
      COALESCE(SUM(total_amount) FILTER (WHERE ${completedFilter}), 0)::numeric(18,2) AS total_revenue,
      COALESCE(SUM(subtotal) FILTER (WHERE ${completedFilter}), 0)::numeric(18,2) AS subtotal_revenue,
      COALESCE(SUM(delivery_fee) FILTER (WHERE ${completedFilter}), 0)::numeric(18,2) AS delivery_fee_total,
      COUNT(*) FILTER (WHERE ${completedFilter})::int AS completed_orders,
      COUNT(*) FILTER (WHERE completed_at IS NULL)::int AS missing_completed_at_count
    FROM completed_orders
  `;

  const { rows } = await db.query(query, marketParams);
  return rows[0] || {
    total_revenue: '0.00',
    subtotal_revenue: '0.00',
    delivery_fee_total: '0.00',
    completed_orders: 0,
    missing_completed_at_count: 0,
  };
}

// Truy vấn chuỗi doanh thu gom nhóm theo ngày, tháng hoặc năm dựa trên thời điểm hoàn thành đơn
async function getRevenueSeries(filter, db = pool) {
  const groupConfig = GROUP_BY_SQL_CONFIG[filter.groupBy] || GROUP_BY_SQL_CONFIG.day;
  const params = [];
  const baseConditions = ["o.status = 'completed'"];

  if (filter.marketId) {
    params.push(filter.marketId);
    baseConditions.push(`o.market_id = $${params.length}`);
  }

  const timeConditions = ['completed_at IS NOT NULL', ...buildTimeCondition('completed_at', filter, params)];

  params.push(groupConfig.unit);
  const unitParam = `$${params.length}`;
  params.push(filter.timezone);
  const timezoneParam = `$${params.length}`;
  params.push(groupConfig.format);
  const formatParam = `$${params.length}`;

  const query = `
    WITH completed_orders AS (
      SELECT
        o.id,
        o.market_id,
        o.subtotal,
        o.delivery_fee,
        o.total_amount,
        ch.completed_at
      FROM orders o
      LEFT JOIN LATERAL (
        SELECT MAX(h.created_at) AS completed_at
        FROM order_status_history h
        WHERE h.order_id = o.id
          AND h.new_status = 'completed'
      ) ch ON TRUE
      WHERE ${baseConditions.join(' AND ')}
    ),
    bucketed_orders AS (
      SELECT
        date_trunc(${unitParam}::text, completed_at AT TIME ZONE ${timezoneParam}::text) AS period_start,
        subtotal,
        delivery_fee,
        total_amount
      FROM completed_orders
      WHERE ${timeConditions.join(' AND ')}
    )
    SELECT
      to_char(period_start, ${formatParam}::text) AS period_key,
      COALESCE(SUM(total_amount), 0)::numeric(18,2) AS total_revenue,
      COALESCE(SUM(subtotal), 0)::numeric(18,2) AS subtotal_revenue,
      COALESCE(SUM(delivery_fee), 0)::numeric(18,2) AS delivery_fee_total,
      COUNT(*)::int AS completed_orders
    FROM bucketed_orders
    GROUP BY period_start
    ORDER BY period_start ASC
  `;

  const { rows } = await db.query(query, params);
  return rows;
}

// Truy vấn số lượng sạp approved riêng theo từng chợ active (loại trừ sạp bị khóa và chợ inactive)
async function getActiveStallsByMarket(marketId = null, db = pool) {
  const params = [];
  const conditions = ["m.status = 'active'"];

  if (marketId) {
    params.push(marketId);
    conditions.push(`m.id = $${params.length}`);
  }

  const query = `
    SELECT
      m.id AS market_id,
      m.name AS market_name,
      COUNT(s.id)::int AS active_stall_count
    FROM markets m
    LEFT JOIN stalls s
      ON s.market_id = m.id
      AND s.status = 'approved'
    WHERE ${conditions.join(' AND ')}
    GROUP BY m.id, m.name
    ORDER BY m.name ASC, m.id ASC
  `;

  const { rows } = await db.query(query, params);
  return rows;
}

// Truy vấn số lượng đơn hàng theo từng trạng thái lọc theo thời điểm tạo đơn created_at
async function getOrderStatusCounts(filter, db = pool) {
  const params = [];
  const conditions = [];

  if (filter.marketId) {
    params.push(filter.marketId);
    conditions.push(`market_id = $${params.length}`);
  }

  conditions.push(...buildTimeCondition('created_at', filter, params));
  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

  const query = `
    SELECT
      status,
      COUNT(*)::int AS count
    FROM orders
    ${whereClause}
    GROUP BY status
    ORDER BY status ASC
  `;

  const { rows } = await db.query(query, params);
  return rows;
}

module.exports = {
  getRevenueSummary,
  getRevenueSeries,
  getActiveStallsByMarket,
  getOrderStatusCounts,
};
