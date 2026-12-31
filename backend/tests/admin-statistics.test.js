// admin-statistics.test.js
// Kiểm thử toàn diện API thống kê admin: validator, phân quyền, đối chiếu số liệu thủ công, múi giờ và SQL parameterized

const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');
const t = require('./helpers/test-env');

t.setupEnv();

const MARKET_1 = '11111111-1111-4111-8111-111111111111';
const MARKET_2 = '22222222-2222-4222-8222-222222222222';
const MARKET_INACTIVE = '33333333-3333-4333-8333-333333333333';
const MARKET_EMPTY = '44444444-4444-4444-8444-444444444444';

const ADMIN_ID = 'a0000000-0000-4000-8000-000000000001';
const LOCKED_ADMIN_ID = 'a0000000-0000-4000-8000-000000000002';
const CUSTOMER_ID = 'c0000000-0000-4000-8000-000000000001';
const MERCHANT_ID = 'd0000000-0000-4000-8000-000000000001';
const SHOPPER_ID = 'e0000000-0000-4000-8000-000000000001';

const users = {
  admin: { id: ADMIN_ID, role: 'admin', status: 'active' },
  lockedAdmin: { id: LOCKED_ADMIN_ID, role: 'admin', status: 'locked' },
  customer: { id: CUSTOMER_ID, role: 'customer', status: 'active' },
  merchant: { id: MERCHANT_ID, role: 'merchant', status: 'active' },
  shopper: { id: SHOPPER_ID, role: 'shopper', status: 'active' },
};

// Dữ liệu chợ mô phỏng (2 chợ active có sạp, 1 chợ active rỗng sạp, 1 chợ inactive)
const markets = [
  { id: MARKET_1, name: 'Chợ Bến Thành', status: 'active' },
  { id: MARKET_2, name: 'Chợ Bình Tây', status: 'active' },
  { id: MARKET_EMPTY, name: 'Chợ Mới', status: 'active' },
  { id: MARKET_INACTIVE, name: 'Chợ Tạm Ngưng', status: 'inactive' },
];

// Dữ liệu sạp mô phỏng để đối chiếu sạp approved/locked/pending/rejected và chợ inactive
const stalls = [
  { id: 's1', market_id: MARKET_1, status: 'approved' },
  { id: 's2', market_id: MARKET_1, status: 'approved' },
  { id: 's3', market_id: MARKET_1, status: 'locked' },
  { id: 's4', market_id: MARKET_1, status: 'pending' },
  { id: 's5', market_id: MARKET_1, status: 'rejected' },
  { id: 's6', market_id: MARKET_2, status: 'approved' },
  { id: 's7', market_id: MARKET_INACTIVE, status: 'approved' },
];

// Dữ liệu đơn hàng và lịch sử trạng thái để kiểm tra doanh thu, thời điểm hoàn thành, múi giờ UTC+7 và tỷ lệ hủy
// Đơn o1: tạo 2026-12-31T16:30:00Z (23:30 UTC+7 ngày 31/12), hoàn thành 2026-12-31T17:15:00Z (00:15 UTC+7 ngày 01/01/2027) -> total 115000
// Đơn o2: tạo 2026-12-24T17:30:00Z (00:30 UTC+7 ngày 25/12), hoàn thành 2026-12-25T02:00:00Z (09:00 UTC+7 ngày 25/12) -> total 215000
// Đơn o3: tạo 2026-12-25T03:00:00Z (10:00 UTC+7 ngày 25/12), đang pending -> KHÔNG tính doanh thu
// Đơn o4: tạo 2026-12-25T04:00:00Z (11:00 UTC+7 ngày 25/12), đã cancelled -> tính vào tổng đơn và đơn hủy
// Đơn o5: tạo 2026-12-25T05:00:00Z (12:00 UTC+7 ngày 25/12), completed nhưng THIẾU dòng lịch sử completed -> KHÔNG gán nhầm vào created_at
// Đơn o6: chợ 2, tạo 2026-12-25T01:00:00Z (08:00 UTC+7 ngày 25/12), completed lúc 2026-12-25T06:00:00Z -> total 65000
// Đơn o7: chợ 1, tạo 2026-12-25T02:00:00Z (09:00 UTC+7 ngày 25/12), đã delivered lúc 2026-12-25T03:30:00Z -> KHÔNG tính doanh thu
const orders = [
  { id: 'o1', market_id: MARKET_1, status: 'completed', subtotal: 100000, delivery_fee: 15000, total_amount: 115000, created_at: '2026-12-31T16:30:00Z' },
  { id: 'o2', market_id: MARKET_1, status: 'completed', subtotal: 200000, delivery_fee: 15000, total_amount: 215000, created_at: '2026-12-24T17:30:00Z' },
  { id: 'o3', market_id: MARKET_1, status: 'pending', subtotal: 80000, delivery_fee: 15000, total_amount: 95000, created_at: '2026-12-25T03:00:00Z' },
  { id: 'o4', market_id: MARKET_1, status: 'cancelled', subtotal: 50000, delivery_fee: 15000, total_amount: 65000, created_at: '2026-12-25T04:00:00Z' },
  { id: 'o5', market_id: MARKET_1, status: 'completed', subtotal: 40000, delivery_fee: 15000, total_amount: 55000, created_at: '2026-12-25T05:00:00Z' },
  { id: 'o6', market_id: MARKET_2, status: 'completed', subtotal: 50000, delivery_fee: 15000, total_amount: 65000, created_at: '2026-12-25T01:00:00Z' },
  { id: 'o7', market_id: MARKET_1, status: 'delivered', subtotal: 170000, delivery_fee: 15000, total_amount: 185000, created_at: '2026-12-25T02:00:00Z' },
];

const orderStatusHistory = [
  // Đơn o1 có 2 bản ghi completed để kiểm tra không cộng trùng doanh thu và lấy MAX(created_at)
  { order_id: 'o1', new_status: 'completed', created_at: '2026-12-31T16:50:00Z' },
  { order_id: 'o1', new_status: 'completed', created_at: '2026-12-31T17:15:00Z' },
  { order_id: 'o2', new_status: 'completed', created_at: '2026-12-25T02:00:00Z' },
  { order_id: 'o4', new_status: 'cancelled', created_at: '2026-12-25T04:10:00Z' },
  { order_id: 'o6', new_status: 'completed', created_at: '2026-12-25T06:00:00Z' },
  { order_id: 'o7', new_status: 'delivered', created_at: '2026-12-25T03:30:00Z' },
];

// Tìm người dùng theo id trong tập mô phỏng
function findUserById(id) {
  return Object.values(users).find((u) => u.id === id) || null;
}

// Kiểm tra một mốc thời gian có nằm trong khoảng nửa mở [start, end) hay không
function inTimeRange(timestamp, filter) {
  if (!filter.start && !filter.end) return true;
  if (!timestamp) return false;
  const ms = Date.parse(timestamp);
  if (filter.start && ms < Date.parse(filter.start)) return false;
  if (filter.end && ms >= Date.parse(filter.end)) return false;
  return true;
}

// Lấy thời điểm hoàn thành của đơn từ lịch sử trạng thái mô phỏng
function getCompletedAt(orderId) {
  const matches = orderStatusHistory
    .filter((h) => h.order_id === orderId && h.new_status === 'completed')
    .sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at));
  return matches[0]?.created_at || null;
}

// Format mốc thời gian UTC sang khóa ngày/tháng/năm theo múi giờ UTC+7
function formatVietnamBucket(isoString, groupBy) {
  const shifted = new Date(Date.parse(isoString) + 7 * 60 * 60 * 1000);
  const y = shifted.getUTCFullYear();
  const m = String(shifted.getUTCMonth() + 1).padStart(2, '0');
  const d = String(shifted.getUTCDate()).padStart(2, '0');
  if (groupBy === 'year') return String(y);
  if (groupBy === 'month') return `${y}-${m}`;
  return `${y}-${m}-${d}`;
}

// Mô phỏng repository xác thực người dùng
const fakeAuthRepository = {
  findById: findUserById,
  findAuthById: findUserById,
};

// Mô phỏng repository thống kê với đúng logic SQL đã thiết kế
const fakeStatsRepository = {
  getRevenueSummary: async (filter) => {
    const completed = orders.filter(
      (o) => o.status === 'completed' && (!filter.marketId || o.market_id === filter.marketId)
    );
    const missingCount = completed.filter((o) => !getCompletedAt(o.id)).length;
    const matched = completed.filter((o) => {
      const completedAt = getCompletedAt(o.id);
      if (!completedAt) return false;
      if (!filter.start && !filter.end) return true;
      return inTimeRange(completedAt, filter);
    });
    const sum = (field) => matched.reduce((acc, o) => acc + o[field], 0);
    return {
      total_revenue: sum('total_amount').toFixed(2),
      subtotal_revenue: sum('subtotal').toFixed(2),
      delivery_fee_total: sum('delivery_fee').toFixed(2),
      completed_orders: matched.length,
      missing_completed_at_count: missingCount,
    };
  },
  getRevenueSeries: async (filter) => {
    const buckets = new Map();
    for (const o of orders) {
      if (o.status !== 'completed') continue;
      if (filter.marketId && o.market_id !== filter.marketId) continue;
      const completedAt = getCompletedAt(o.id);
      if (!completedAt || !inTimeRange(completedAt, filter)) continue;
      const key = formatVietnamBucket(completedAt, filter.groupBy);
      const current = buckets.get(key) || {
        period_key: key,
        total_revenue: 0,
        subtotal_revenue: 0,
        delivery_fee_total: 0,
        completed_orders: 0,
      };
      current.total_revenue += o.total_amount;
      current.subtotal_revenue += o.subtotal;
      current.delivery_fee_total += o.delivery_fee;
      current.completed_orders += 1;
      buckets.set(key, current);
    }
    return [...buckets.values()].sort((a, b) => a.period_key.localeCompare(b.period_key));
  },
  getActiveStallsByMarket: async (marketId) => {
    return markets
      .filter((m) => m.status === 'active' && (!marketId || m.id === marketId))
      .sort((a, b) => a.name.localeCompare(b.name))
      .map((m) => ({
        market_id: m.id,
        market_name: m.name,
        active_stall_count: stalls.filter((s) => s.market_id === m.id && s.status === 'approved').length,
      }));
  },
  getOrderStatusCounts: async (filter) => {
    const counts = new Map();
    for (const o of orders) {
      if (filter.marketId && o.market_id !== filter.marketId) continue;
      if (!inTimeRange(o.created_at, filter)) continue;
      counts.set(o.status, (counts.get(o.status) || 0) + 1);
    }
    return [...counts.entries()].map(([status, count]) => ({ status, count }));
  },
};

// Gắn repository mô phỏng trước khi nạp ứng dụng Express
const originalLoad = Module._load;
Module._load = function load(request, parent, isMain) {
  if (request === '../repositories/auth.repository') return fakeAuthRepository;
  if (request === '../repositories/admin-statistics.repository') return fakeStatsRepository;
  return originalLoad.call(this, request, parent, isMain);
};

const { generateToken } = require('../src/utils/jwt');
const realRepository = require('../src/repositories/admin-statistics.repository');
const validator = require('../src/validators/admin-statistics.validator');

let app;
const tokenFor = (key) => generateToken({ id: users[key].id, role: users[key].role });

describe('API thống kê Admin (/api/admin/statistics/*)', () => {
  before(async () => {
    app = await t.startApp();
  });

  after(async () => {
    Module._load = originalLoad;
    if (app) await app.close();
  });

  it('chặn người dùng chưa đăng nhập, không phải admin hoặc admin bị khóa', async () => {
    const endpoints = [
      '/api/admin/statistics/overview',
      '/api/admin/statistics/revenue',
      '/api/admin/statistics/active-stalls',
      '/api/admin/statistics/orders/status',
    ];
    for (const url of endpoints) {
      assert.equal((await app.call('GET', url)).status, 401);
      assert.equal((await app.call('GET', url, { token: tokenFor('customer') })).status, 403);
      assert.equal((await app.call('GET', url, { token: tokenFor('merchant') })).status, 403);
      assert.equal((await app.call('GET', url, { token: tokenFor('shopper') })).status, 403);
      assert.equal((await app.call('GET', url, { token: tokenFor('lockedAdmin') })).status, 403);
    }
  });

  it('tính đúng tổng quan không lọc thời gian và đối chiếu thủ công', async () => {
    const res = await app.call('GET', '/api/admin/statistics/overview', { token: tokenFor('admin') });
    assert.equal(res.status, 200);
    assert.equal(res.json.success, true);

    // Doanh thu CHỈ tính đơn completed có lịch sử completed (không tính o5 thiếu lịch sử, o7 delivered, o4 cancelled, o3 pending)
    // o1(115000, dù có 2 bản ghi completed vẫn tính 1 lần) + o2(215000) + o6(65000) = 395000
    assert.equal(res.json.data.revenue.total_revenue, 395000);
    assert.equal(res.json.data.revenue.subtotal_revenue, 350000);
    assert.equal(res.json.data.revenue.delivery_fee_total, 45000);
    assert.equal(res.json.data.revenue.completed_orders, 3);
    assert.equal(res.json.data.revenue.missing_completed_at_count, 1);

    // Tổng đơn: 7, hủy: 1 -> 1/7 * 100 = 14.29%
    assert.equal(res.json.data.orders.total_orders, 7);
    assert.equal(res.json.data.orders.cancelled_orders, 1);
    assert.equal(res.json.data.orders.cancellation_rate, 14.29);

    // Sạp hoạt động: Chợ Bến Thành(2) + Chợ Bình Tây(1) + Chợ Mới(0) = 3 (loại chợ inactive và sạp locked/pending/rejected)
    assert.equal(res.json.data.active_stalls.total_active_stalls, 3);
    assert.equal(res.json.data.active_stalls.markets.length, 3);
  });

  it('phân biệt ranh giới ngày UTC+7 giữa created_at và completed_at', async () => {
    // Ngày 2026-12-31 UTC+7: o1 được tạo lúc 23:30 nhưng hoàn thành sang 01/01/2027
    const dec31 = await app.call('GET', `/api/admin/statistics/overview?period=day&date=2026-12-31&market_id=${MARKET_1}`, {
      token: tokenFor('admin'),
    });
    assert.equal(dec31.status, 200);
    assert.equal(dec31.json.data.revenue.total_revenue, 0);
    assert.equal(dec31.json.data.revenue.completed_orders, 0);
    assert.equal(dec31.json.data.orders.total_orders, 1);
    assert.equal(dec31.json.data.orders.cancelled_orders, 0);
    assert.equal(dec31.json.data.orders.cancellation_rate, 0);

    // Ngày 2027-01-01 UTC+7: o1 ghi nhận doanh thu 115000, nhưng 0 đơn tạo mới
    const jan01 = await app.call('GET', `/api/admin/statistics/overview?period=day&date=2027-01-01&market_id=${MARKET_1}`, {
      token: tokenFor('admin'),
    });
    assert.equal(jan01.status, 200);
    assert.equal(jan01.json.data.revenue.total_revenue, 115000);
    assert.equal(jan01.json.data.revenue.completed_orders, 1);
    assert.equal(jan01.json.data.orders.total_orders, 0);
    assert.equal(jan01.json.data.orders.cancellation_rate, 0);
  });

  it('lọc đúng ngày 2026-12-25 UTC+7 và không tính đơn thiếu completed_at vào created_at', async () => {
    const res = await app.call('GET', `/api/admin/statistics/overview?date=2026-12-25&market_id=${MARKET_1}`, {
      token: tokenFor('admin'),
    });
    assert.equal(res.status, 200);
    // Chỉ o2(215000) có completed_at trong ngày 25/12; o5 thiếu completed_at không bị fallback về created_at
    assert.equal(res.json.data.revenue.total_revenue, 215000);
    assert.equal(res.json.data.revenue.completed_orders, 1);
    assert.equal(res.json.data.revenue.missing_completed_at_count, 1);
    // Đơn tạo ngày 25/12 tại chợ 1: o2, o3, o4, o5, o7 = 5 đơn, 1 hủy -> 20%
    assert.equal(res.json.data.orders.total_orders, 5);
    assert.equal(res.json.data.orders.cancelled_orders, 1);
    assert.equal(res.json.data.orders.cancellation_rate, 20);
  });

  it('gom nhóm doanh thu đúng theo ngày, tháng, năm và khoảng thời gian', async () => {
    const byRange = await app.call('GET', '/api/admin/statistics/revenue?from=2026-12-25&to=2027-01-01&group_by=day', {
      token: tokenFor('admin'),
    });
    assert.equal(byRange.status, 200);
    assert.equal(byRange.json.data.summary.total_revenue, 395000);
    assert.deepEqual(
      byRange.json.data.series.map((x) => ({ period: x.period, total: x.total_revenue, orders: x.completed_orders })),
      [
        { period: '2026-12-25', total: 280000, orders: 2 },
        { period: '2027-01-01', total: 115000, orders: 1 },
      ]
    );

    const byMonth = await app.call('GET', '/api/admin/statistics/revenue?month=2026-12', {
      token: tokenFor('admin'),
    });
    assert.equal(byMonth.status, 200);
    assert.equal(byMonth.json.data.summary.total_revenue, 280000);
    assert.equal(byMonth.json.data.summary.completed_orders, 2);

    const byYear = await app.call('GET', '/api/admin/statistics/revenue?year=2027&group_by=month', {
      token: tokenFor('admin'),
    });
    assert.equal(byYear.status, 200);
    assert.equal(byYear.json.data.summary.total_revenue, 115000);
    assert.deepEqual(byYear.json.data.series.map((x) => x.period), ['2027-01']);
  });

  it('thống kê riêng sạp hoạt động từng chợ và loại trừ chợ inactive', async () => {
    const res = await app.call('GET', '/api/admin/statistics/active-stalls', { token: tokenFor('admin') });
    assert.equal(res.status, 200);
    assert.equal(res.json.data.total_active_stalls, 3);
    assert.deepEqual(res.json.data.markets, [
      { market_id: MARKET_1, market_name: 'Chợ Bến Thành', active_stall_count: 2 },
      { market_id: MARKET_2, market_name: 'Chợ Bình Tây', active_stall_count: 1 },
      { market_id: MARKET_EMPTY, market_name: 'Chợ Mới', active_stall_count: 0 },
    ]);

    const inactive = await app.call(`GET`, `/api/admin/statistics/active-stalls?market_id=${MARKET_INACTIVE}`, {
      token: tokenFor('admin'),
    });
    assert.equal(inactive.status, 200);
    assert.equal(inactive.json.data.total_active_stalls, 0);
    assert.deepEqual(inactive.json.data.markets, []);
  });

  it('thống kê tình trạng đơn hàng tách riêng delivered và completed, tỷ lệ hủy đúng khi không có dữ liệu', async () => {
    const res = await app.call('GET', '/api/admin/statistics/orders/status?date=2026-12-25', {
      token: tokenFor('admin'),
    });
    assert.equal(res.status, 200);
    assert.equal(res.json.data.total_orders, 6);
    assert.equal(res.json.data.cancelled_orders, 1);
    assert.equal(res.json.data.cancellation_rate, 16.67);
    assert.deepEqual(res.json.data.by_status, {
      pending: 1,
      confirmed: 0,
      preparing: 0,
      ready: 0,
      shopping: 0,
      delivering: 0,
      delivered: 1,
      completed: 3,
      cancelled: 1,
    });

    const empty = await app.call('GET', '/api/admin/statistics/orders/status?date=2025-01-01', {
      token: tokenFor('admin'),
    });
    assert.equal(empty.status, 200);
    assert.equal(empty.json.data.total_orders, 0);
    assert.equal(empty.json.data.cancelled_orders, 0);
    assert.equal(empty.json.data.cancellation_rate, 0);
  });

  it('từ chối tham số không hợp lệ với HTTP 400', async () => {
    const badUrls = [
      '/api/admin/statistics/overview?period=week',
      '/api/admin/statistics/overview?period=day',
      '/api/admin/statistics/overview?date=2026-02-30',
      '/api/admin/statistics/overview?month=2026-13',
      '/api/admin/statistics/overview?month=12',
      '/api/admin/statistics/overview?from=2026-12-31&to=2026-12-01',
      '/api/admin/statistics/overview?date=2026-12-25&from=2026-12-01',
      '/api/admin/statistics/overview?market_id=not-a-uuid',
      `/api/admin/statistics/overview?market_id=${MARKET_1}&marketId=${MARKET_2}`,
      '/api/admin/statistics/revenue?group_by=quarter',
      '/api/admin/statistics/active-stalls?market_id=bad',
    ];
    for (const url of badUrls) {
      const res = await app.call('GET', url, { token: tokenFor('admin') });
      assert.equal(res.status, 400, `Expected 400 for ${url}, got ${res.status}`);
    }
  });

  it('kiểm tra hồi quy route /health vẫn hoạt động bình thường', async () => {
    const res = await app.call('GET', '/health');
    assert.equal(res.status, 200);
    assert.equal(res.json.thanhCong, true);
  });
});

describe('Validator thời gian và câu SQL parameterized của repository thống kê', () => {
  it('hỗ trợ năm nhuận hợp lệ và chuyển tháng 12 sang tháng 1 năm sau', () => {
    const leap = validator.parseTimeFilter({ date: '2024-02-29' });
    assert.equal(leap.start, '2024-02-29T00:00:00+07:00');
    assert.equal(leap.end, '2024-03-01T00:00:00+07:00');

    const dec = validator.parseTimeFilter({ period: 'month', month: '12', year: '2026' });
    assert.equal(dec.start, '2026-12-01T00:00:00+07:00');
    assert.equal(dec.end, '2027-01-01T00:00:00+07:00');
  });

  it('getRevenueSummary dùng SQL parameterized, lọc status completed và order_status_history', async () => {
    let captured = null;
    await realRepository.getRevenueSummary(
      { marketId: MARKET_1, start: '2026-12-01T00:00:00+07:00', end: '2027-01-01T00:00:00+07:00' },
      { query: async (sql, params) => { captured = { sql, params }; return { rows: [{}] }; } }
    );
    assert.deepEqual(captured.params, [MARKET_1, '2026-12-01T00:00:00+07:00', '2027-01-01T00:00:00+07:00']);
    assert.match(captured.sql, /o\.status = 'completed'/);
    assert.match(captured.sql, /completed_at IS NOT NULL/);
    assert.match(captured.sql, /order_status_history/);
    assert.match(captured.sql, /new_status = 'completed'/);
    assert.match(captured.sql, /::numeric\(18,2\)/);
    assert.equal(captured.sql.includes(MARKET_1), false);
  });

  it('getRevenueSeries dùng tham số cho unit, timezone, format và không nối chuỗi input', async () => {
    let captured = null;
    await realRepository.getRevenueSeries(
      { marketId: MARKET_1, start: '2026-12-01T00:00:00+07:00', end: '2027-01-01T00:00:00+07:00', groupBy: 'day', timezone: 'Asia/Ho_Chi_Minh' },
      { query: async (sql, params) => { captured = { sql, params }; return { rows: [] }; } }
    );
    assert.deepEqual(captured.params, [
      MARKET_1,
      '2026-12-01T00:00:00+07:00',
      '2027-01-01T00:00:00+07:00',
      'day',
      'Asia/Ho_Chi_Minh',
      'YYYY-MM-DD',
    ]);
    assert.match(captured.sql, /AT TIME ZONE/);
    assert.match(captured.sql, /bucketed_orders/);
    assert.match(captured.sql, /::text/);
    assert.match(captured.sql, /GROUP BY period_start/);
    assert.match(captured.sql, /::numeric\(18,2\)/);
    assert.equal(captured.sql.includes('Asia/Ho_Chi_Minh'), false);
  });

  it('từ chối tham số mảng trùng lặp và hỗ trợ khoảng một chiều (chỉ from hoặc chỉ to)', () => {
    assert.throws(() => validator.parseTimeFilter({ date: ['2026-12-25', '2026-12-26'] }), { status: 400 });
    assert.throws(() => validator.parseOptionalMarketId({ market_id: [MARKET_1, MARKET_2] }), { status: 400 });

    const onlyFrom = validator.parseTimeFilter({ from: '2026-12-25' });
    assert.equal(onlyFrom.start, '2026-12-25T00:00:00+07:00');
    assert.equal(onlyFrom.end, null);

    const onlyTo = validator.parseTimeFilter({ to: '2026-12-25' });
    assert.equal(onlyTo.start, null);
    assert.equal(onlyTo.end, '2026-12-26T00:00:00+07:00');

    const singleDayRange = validator.parseTimeFilter({ from: '2026-12-25', to: '2026-12-25' });
    assert.equal(singleDayRange.start, '2026-12-25T00:00:00+07:00');
    assert.equal(singleDayRange.end, '2026-12-26T00:00:00+07:00');
  });

  it('getActiveStallsByMarket lọc đúng m.status active và s.status approved theo từng chợ', async () => {
    let captured = null;
    await realRepository.getActiveStallsByMarket(MARKET_1, {
      query: async (sql, params) => { captured = { sql, params }; return { rows: [] }; },
    });
    assert.deepEqual(captured.params, [MARKET_1]);
    assert.match(captured.sql, /m\.status = 'active'/);
    assert.match(captured.sql, /s\.status = 'approved'/);
    assert.match(captured.sql, /GROUP BY m\.id, m\.name/);
  });

  it('getOrderStatusCounts lọc theo created_at bằng tham số', async () => {
    let captured = null;
    await realRepository.getOrderStatusCounts(
      { marketId: MARKET_2, start: '2026-12-25T00:00:00+07:00', end: '2026-12-26T00:00:00+07:00' },
      { query: async (sql, params) => { captured = { sql, params }; return { rows: [] }; } }
    );
    assert.deepEqual(captured.params, [MARKET_2, '2026-12-25T00:00:00+07:00', '2026-12-26T00:00:00+07:00']);
    assert.match(captured.sql, /created_at >= \$2::timestamptz/);
    assert.match(captured.sql, /created_at < \$3::timestamptz/);
    assert.match(captured.sql, /GROUP BY status/);
  });
});
