// shopper-api.test.js
// Kiểm thử API danh sách shopper theo chợ và phân công shopper với repository mô phỏng (không cần database)

const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');
const t = require('./helpers/test-env');

t.setupEnv();

const MARKET_1 = '11111111-1111-4111-8111-111111111111';
const MARKET_2 = '22222222-2222-4222-8222-222222222222';
const MARKET_3 = '33333333-3333-4333-8333-333333333333';
const ORDER_1 = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const ORDER_2 = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

const ADMIN_ID = 'a0000000-0000-4000-8000-000000000001';
const SHOPPER_A_ID = 'e0000000-0000-4000-8000-000000000001';
const SHOPPER_B_ID = 'e0000000-0000-4000-8000-000000000002';
const SHOPPER_LOCKED_ID = 'e0000000-0000-4000-8000-000000000003';

const users = {
  admin: { id: ADMIN_ID, role: 'admin', status: 'active', full_name: 'Admin Cho', phone: '0900000001' },
  lockedAdmin: { id: 'a0000000-0000-4000-8000-000000000002', role: 'admin', status: 'locked', full_name: 'Admin Khoa', phone: null },
  customer: { id: 'c0000000-0000-4000-8000-000000000001', role: 'customer', status: 'active', full_name: 'Khach Hang', phone: '0900000002' },
  merchant: { id: 'd0000000-0000-4000-8000-000000000001', role: 'merchant', status: 'active', full_name: 'Tieu Thuong', phone: '0900000003' },
  shopperA: { id: SHOPPER_A_ID, role: 'shopper', status: 'active', full_name: 'Shopper A', phone: '0901000001', market_id: MARKET_1 },
  shopperB: { id: SHOPPER_B_ID, role: 'shopper', status: 'active', full_name: 'Shopper B', phone: '0902000001', market_id: MARKET_2 },
  shopperLocked: { id: SHOPPER_LOCKED_ID, role: 'shopper', status: 'locked', full_name: 'Shopper Khoa', phone: '0901000002', market_id: MARKET_1 },
};

const orders = {
  [ORDER_1]: { id: ORDER_1, market_id: MARKET_1, customer_id: users.customer.id, shopper_id: null, status: 'pending' },
  [ORDER_2]: { id: ORDER_2, market_id: MARKET_2, customer_id: users.customer.id, shopper_id: null, status: 'pending' },
};

const orderHistory = {
  [ORDER_1]: [],
  [ORDER_2]: [],
};

// Tìm người dùng theo id trong tập dữ liệu mô phỏng
function findUserById(id) {
  return Object.values(users).find((user) => user.id === id) || null;
}

// Mô phỏng repository người dùng với đầy đủ thông tin cần thiết cho middleware xác thực
const fakeAuthRepository = {
  findById: findUserById,
  findAuthById: findUserById,
};

// Mô phỏng repository shopper lọc đúng role, status active và market_id theo SQL thật
const fakeShopperRepository = {
  findActiveByMarketId: async (marketId) =>
    Object.values(users)
      .filter((u) => u.role === 'shopper' && u.status === 'active' && u.market_id === marketId)
      .map((u) => ({ id: u.id, full_name: u.full_name, phone: u.phone })),
  findActiveShopperInMarket: async (shopperId, marketId) => {
    const user = findUserById(shopperId);
    if (!user || user.role !== 'shopper' || user.status !== 'active' || user.market_id !== marketId) {
      return null;
    }
    return { id: user.id, full_name: user.full_name, phone: user.phone };
  },
};

// Mô phỏng repository đơn hàng để kiểm tra phân công có khóa dòng và transaction
const fakeOrderRepository = {
  withTransaction: async (callback) => callback({}),
  findOrderForUpdate: async (orderId) => (orders[orderId] ? { ...orders[orderId] } : null),
  assignShopperToOrder: async (orderId, shopperId, adminId) => {
    const order = orders[orderId];
    if (!order || ['completed', 'delivered', 'cancelled'].includes(order.status)) {
      return null;
    }
    order.shopper_id = shopperId;
    order.assigned_by = adminId;
    if (order.status === 'pending') {
      order.status = 'preparing';
    }
    return { ...order };
  },
  createOrderStatusHistory: async ({ orderId, oldStatus, newStatus, changedBy, note }) => {
    const entry = {
      id: `h-${orderHistory[orderId].length + 1}`,
      order_id: orderId,
      old_status: oldStatus,
      new_status: newStatus,
      changed_by: changedBy,
      note,
      created_at: new Date().toISOString(),
    };
    orderHistory[orderId].push(entry);
    return entry;
  },
  findOrderHeaderById: async (orderId) => (orders[orderId] ? { ...orders[orderId] } : null),
  findOrderItemsByOrderId: async () => [],
  findOrderStatusHistoryByOrderId: async (orderId) => [...(orderHistory[orderId] || [])],
};

// Gắn repository mô phỏng trước khi nạp app Express thật
const originalLoad = Module._load;
Module._load = function load(request, parent, isMain) {
  if (request === '../repositories/auth.repository') return fakeAuthRepository;
  if (request === '../repositories/shopper.repository') return fakeShopperRepository;
  if (request === '../repositories/order.repository') return fakeOrderRepository;
  return originalLoad.call(this, request, parent, isMain);
};
const { generateToken } = require('../src/utils/jwt');
let app;

const tokenFor = (key) => generateToken({ id: users[key].id, role: users[key].role });

describe('API GET /api/shoppers và PATCH /api/orders/:id/assign (mock repository)', () => {
  before(async () => {
    app = await t.startApp();
  });

  after(async () => {
    Module._load = originalLoad;
    if (app) await app.close();
  });

  it('admin lấy đúng shopper đang hoạt động thuộc chợ được yêu cầu', async () => {
    const res = await app.call('GET', `/api/shoppers?market_id=${MARKET_1}`, {
      token: tokenFor('admin'),
    });
    assert.equal(res.status, 200);
    assert.equal(res.json.success, true);
    assert.deepEqual(res.json.data, [
      { id: SHOPPER_A_ID, full_name: 'Shopper A', phone: '0901000001' },
    ]);
    assert.equal(JSON.stringify(res.json).includes('password'), false);
  });

  it('trả danh sách rỗng khi chợ không có shopper phù hợp', async () => {
    const res = await app.call('GET', `/api/shoppers?market_id=${MARKET_3}`, {
      token: tokenFor('admin'),
    });
    assert.equal(res.status, 200);
    assert.deepEqual(res.json.data, []);
  });

  it('từ chối thiếu market_id, market_id sai định dạng hoặc xung đột', async () => {
    const missing = await app.call('GET', '/api/shoppers', { token: tokenFor('admin') });
    assert.equal(missing.status, 400);

    const invalid = await app.call('GET', '/api/shoppers?market_id=not-a-uuid', {
      token: tokenFor('admin'),
    });
    assert.equal(invalid.status, 400);

    const conflict = await app.call(
      'GET',
      `/api/shoppers?market_id=${MARKET_1}&marketId=${MARKET_2}`,
      { token: tokenFor('admin') }
    );
    assert.equal(conflict.status, 400);
  });

  it('từ chối khi không có token, không phải admin hoặc admin bị khóa', async () => {
    assert.equal(
      (await app.call('GET', `/api/shoppers?market_id=${MARKET_1}`)).status,
      401
    );
    assert.equal(
      (await app.call('GET', `/api/shoppers?market_id=${MARKET_1}`, { token: tokenFor('customer') })).status,
      403
    );
    assert.equal(
      (await app.call('GET', `/api/shoppers?market_id=${MARKET_1}`, { token: tokenFor('merchant') })).status,
      403
    );
    assert.equal(
      (await app.call('GET', `/api/shoppers?market_id=${MARKET_1}`, { token: tokenFor('shopperA') })).status,
      403
    );
    assert.equal(
      (await app.call('GET', `/api/shoppers?market_id=${MARKET_1}`, { token: tokenFor('lockedAdmin') })).status,
      403
    );
  });

  it('admin phân công thành công shopper cùng chợ cho đơn hàng pending -> preparing và ghi lịch sử 1 lần', async () => {
    orders[ORDER_1].shopper_id = null;
    orders[ORDER_1].assigned_by = null;
    orders[ORDER_1].status = 'pending';
    orderHistory[ORDER_1] = [];
    const res = await app.call('PATCH', `/api/orders/${ORDER_1}/assign`, {
      token: tokenFor('admin'),
      body: { shopperId: SHOPPER_A_ID },
    });
    assert.equal(res.status, 200);
    assert.equal(res.json.data.shopper_id, SHOPPER_A_ID);
    assert.equal(res.json.data.assigned_by, ADMIN_ID);
    assert.equal(res.json.data.status, 'preparing');
    assert.equal(res.json.data.status_history.length, 1);
    assert.equal(res.json.data.status_history[0].old_status, 'pending');
    assert.equal(res.json.data.status_history[0].new_status, 'preparing');
    assert.equal(res.json.data.status_history[0].changed_by, ADMIN_ID);
  });

  it('chặn phân công shopper thuộc chợ khác, shopper bị khóa hoặc sai role', async () => {
    orders[ORDER_1].shopper_id = null;
    orders[ORDER_1].assigned_by = null;
    orders[ORDER_1].status = 'pending';
    orderHistory[ORDER_1] = [];
    const cases = [
      ['shopper khác chợ', SHOPPER_B_ID],
      ['shopper bị khóa', SHOPPER_LOCKED_ID],
      ['customer giả làm shopper', users.customer.id],
    ];
    for (const [, shopperId] of cases) {
      const res = await app.call('PATCH', `/api/orders/${ORDER_1}/assign`, {
        token: tokenFor('admin'),
        body: { shopperId },
      });
      assert.equal(res.status, 409);
      assert.match(res.json.error, /active and belong to the order market/i);
    }
    assert.equal(orders[ORDER_1].shopper_id, null);
    assert.equal(orders[ORDER_1].status, 'pending');
    assert.equal(orderHistory[ORDER_1].length, 0);
  });

  it('chặn phân công khi không phải admin hoặc payload không hợp lệ', async () => {
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/assign`, { body: { shopperId: SHOPPER_A_ID } })).status,
      401
    );
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/assign`, {
        token: tokenFor('shopperA'),
        body: { shopperId: SHOPPER_A_ID },
      })).status,
      403
    );
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/assign`, {
        token: tokenFor('admin'),
        body: { shopperId: 'invalid' },
      })).status,
      400
    );
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/assign`, {
        token: tokenFor('admin'),
        body: { shopperId: SHOPPER_A_ID, assigned_by: ADMIN_ID },
      })).status,
      400
    );
  });
});

describe('Câu SQL parameterized của repository shopper', () => {
  it('findActiveByMarketId lọc đúng role, status, market_id và không lấy password', async () => {
    const realRepository = require('../src/repositories/shopper.repository');
    let captured = null;
    await realRepository.findActiveByMarketId(MARKET_1, {
      query: async (sql, params) => {
        captured = { sql, params };
        return { rows: [] };
      },
    });
    assert.deepEqual(captured.params, [MARKET_1]);
    assert.match(captured.sql, /role = 'shopper'/);
    assert.match(captured.sql, /status = 'active'/);
    assert.match(captured.sql, /market_id = \$1/);
    assert.doesNotMatch(captured.sql, /password/i);
  });

  it('findActiveShopperInMarket đối chiếu id, role, status và market_id bằng tham số', async () => {
    const realRepository = require('../src/repositories/shopper.repository');
    let captured = null;
    await realRepository.findActiveShopperInMarket(SHOPPER_A_ID, MARKET_1, {
      query: async (sql, params) => {
        captured = { sql, params };
        return { rows: [] };
      },
    });
    assert.deepEqual(captured.params, [SHOPPER_A_ID, MARKET_1]);
    assert.match(captured.sql, /id = \$1/);
    assert.match(captured.sql, /market_id = \$2/);
    assert.match(captured.sql, /role = 'shopper'/);
    assert.match(captured.sql, /status = 'active'/);
  });
});
