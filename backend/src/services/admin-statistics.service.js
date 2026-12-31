// admin-statistics.service.js
// Tầng service xử lý nghiệp vụ thống kê doanh thu, sạp hoạt động và đơn hàng cho admin

const authRepository = require('../repositories/auth.repository');
const adminStatisticsRepository = require('../repositories/admin-statistics.repository');
const { USER_ROLES } = require('../constants/roles');
const { ORDER_STATUSES } = require('../constants/order-statuses');
const { DEFAULT_TIMEZONE, DEFAULT_TIMEZONE_OFFSET } = require('../validators/admin-statistics.validator');

// Tạo đối tượng lỗi HTTP kèm mã trạng thái và mã nghiệp vụ
function createError(message, status, code) {
  const error = new Error(message);
  error.status = status;
  error.code = code;
  return error;
}

// Kiểm tra tài khoản admin còn tồn tại, đang hoạt động và đúng role admin trong database
async function requireActiveAdmin(adminId) {
  const user = await authRepository.findById(adminId);
  if (!user || user.status !== 'active' || user.role !== USER_ROLES.ADMIN) {
    throw createError('Admin access required', 403, 'FORBIDDEN');
  }
  return user;
}

// Chuyển đổi giá trị tiền tệ từ database sang số thực làm tròn 2 chữ số thập phân
function parseMoney(value) {
  const num = Number(value || 0);
  if (!Number.isFinite(num)) return 0;
  return Math.round(num * 100) / 100;
}

// Tính tỷ lệ hủy đơn (%) dựa trên tổng số đơn được tạo trong cùng khoảng lọc
function calculateCancellationRate(cancelledOrders, totalOrders) {
  if (!totalOrders || totalOrders <= 0) {
    return 0;
  }
  return Math.round((cancelledOrders / totalOrders) * 10000) / 100;
}

// Tổng hợp số lượng đơn hàng theo đầy đủ 7 trạng thái, tổng đơn, đơn hủy và tỷ lệ hủy
function buildOrderSummary(statusRows) {
  const byStatus = {};
  for (const status of ORDER_STATUSES) {
    byStatus[status] = 0;
  }

  let totalOrders = 0;
  for (const row of statusRows || []) {
    const count = Number(row.count || 0);
    if (Object.prototype.hasOwnProperty.call(byStatus, row.status)) {
      byStatus[row.status] += count;
    } else {
      byStatus[row.status] = count;
    }
    totalOrders += count;
  }

  const cancelledOrders = byStatus.cancelled || 0;
  const cancellationRate = calculateCancellationRate(cancelledOrders, totalOrders);

  return {
    total_orders: totalOrders,
    cancelled_orders: cancelledOrders,
    cancellation_rate: cancellationRate,
    by_status: byStatus,
    statuses: Object.entries(byStatus).map(([status, count]) => ({
      status,
      count,
    })),
  };
}

// Định dạng kết quả số lượng sạp hoạt động theo từng chợ và tổng toàn hệ thống
function buildActiveStallsSummary(marketRows) {
  const markets = (marketRows || []).map((row) => ({
    market_id: row.market_id,
    market_name: row.market_name,
    active_stall_count: Number(row.active_stall_count || 0),
  }));

  const totalActiveStalls = markets.reduce((sum, item) => sum + item.active_stall_count, 0);

  return {
    total_active_stalls: totalActiveStalls,
    markets,
  };
}

// Xây dựng metadata bộ lọc để client hiển thị rõ khoảng thời gian và múi giờ áp dụng
function buildFilterMetadata(filter, includeGroupBy = false) {
  const meta = {
    period: filter.period || 'all',
    timezone: filter.timezone || DEFAULT_TIMEZONE,
    offset: filter.offset || DEFAULT_TIMEZONE_OFFSET,
    market_id: filter.marketId || null,
    date: filter.date || null,
    month: filter.month || null,
    year: filter.year || null,
    from: filter.from || null,
    to: filter.to || null,
    start: filter.start || null,
    end: filter.end || null,
  };

  if (includeGroupBy) {
    meta.group_by = filter.groupBy || 'day';
  }

  return meta;
}

// Định dạng khối tổng hợp doanh thu từ kết quả truy vấn database
function buildRevenueSummary(row) {
  return {
    total_revenue: parseMoney(row?.total_revenue),
    subtotal_revenue: parseMoney(row?.subtotal_revenue),
    delivery_fee_total: parseMoney(row?.delivery_fee_total),
    completed_orders: Number(row?.completed_orders || 0),
    missing_completed_at_count: Number(row?.missing_completed_at_count || 0),
    time_field: 'order_status_history.created_at (new_status = completed)',
  };
}

// Lấy thống kê tổng quan: doanh thu, tổng đơn, đơn hủy, tỷ lệ hủy và tổng sạp hoạt động
async function getOverviewStatistics(adminId, filter) {
  await requireActiveAdmin(adminId);

  const [revenueRow, orderStatusRows, activeStallRows] = await Promise.all([
    adminStatisticsRepository.getRevenueSummary(filter),
    adminStatisticsRepository.getOrderStatusCounts(filter),
    adminStatisticsRepository.getActiveStallsByMarket(filter.marketId),
  ]);

  const revenue = buildRevenueSummary(revenueRow);
  const orders = buildOrderSummary(orderStatusRows);
  const activeStalls = buildActiveStallsSummary(activeStallRows);

  return {
    filters: buildFilterMetadata(filter),
    revenue,
    orders: {
      total_orders: orders.total_orders,
      cancelled_orders: orders.cancelled_orders,
      cancellation_rate: orders.cancellation_rate,
      time_field: 'orders.created_at',
    },
    active_stalls: activeStalls,
  };
}

// Lấy thống kê doanh thu tổng và chuỗi theo ngày, tháng hoặc năm (chỉ đơn completed)
async function getRevenueStatistics(adminId, filter) {
  await requireActiveAdmin(adminId);

  const [summaryRow, seriesRows] = await Promise.all([
    adminStatisticsRepository.getRevenueSummary(filter),
    adminStatisticsRepository.getRevenueSeries(filter),
  ]);

  const summary = buildRevenueSummary(summaryRow);
  const series = (seriesRows || []).map((row) => ({
    period: row.period_key,
    total_revenue: parseMoney(row.total_revenue),
    subtotal_revenue: parseMoney(row.subtotal_revenue),
    delivery_fee_total: parseMoney(row.delivery_fee_total),
    completed_orders: Number(row.completed_orders || 0),
  }));

  return {
    filters: buildFilterMetadata(filter, true),
    summary,
    series,
  };
}

// Lấy thống kê số lượng sạp hoạt động riêng theo từng chợ đang hoạt động
async function getActiveStallsStatistics(adminId, filter) {
  await requireActiveAdmin(adminId);

  const marketRows = await adminStatisticsRepository.getActiveStallsByMarket(filter.marketId);
  const summary = buildActiveStallsSummary(marketRows);

  return {
    market_id: filter.marketId || null,
    total_active_stalls: summary.total_active_stalls,
    markets: summary.markets,
  };
}

// Lấy thống kê tình trạng đơn hàng theo từng trạng thái lọc theo created_at
async function getOrderStatusStatistics(adminId, filter) {
  await requireActiveAdmin(adminId);

  const statusRows = await adminStatisticsRepository.getOrderStatusCounts(filter);
  const summary = buildOrderSummary(statusRows);

  return {
    filters: buildFilterMetadata(filter),
    time_field: 'orders.created_at',
    ...summary,
  };
}

module.exports = {
  ORDER_STATUSES,
  calculateCancellationRate,
  buildOrderSummary,
  buildActiveStallsSummary,
  getOverviewStatistics,
  getRevenueStatistics,
  getActiveStallsStatistics,
  getOrderStatusStatistics,
};
