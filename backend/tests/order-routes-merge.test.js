// order-routes-merge.test.js
// Kiểm thử HTTP và SQL parameterized cho các chức năng hợp nhất từ orders.routes.js vào order.routes.js (không cần DB)

const { describe, it, before, beforeEach, after } = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');
const t = require('./helpers/test-env');

t.setupEnv();

const MARKET_1 = '11111111-1111-4111-8111-111111111111';
const ORDER_1 = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const ORDER_2 = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const PRODUCT_1 = '22222222-2222-4222-8222-222222222222';
const PRODUCT_2 = '33333333-3333-4333-8333-333333333333';

const users = {
  admin: { id: 'a0000000-0000-4000-8000-000000000001', role: 'admin', status: 'active', full_name: 'Admin Cho', phone: '0900000001' },
  customer1: { id: 'c0000000-0000-4000-8000-000000000001', role: 'customer', status: 'active', full_name: 'Khach 1', phone: '0900000002' },
  customer2: { id: 'c0000000-0000-4000-8000-000000000002', role: 'customer', status: 'active', full_name: 'Khach 2', phone: '0900000003' },
  shopper1: { id: 'e0000000-0000-4000-8000-000000000001', role: 'shopper', status: 'active', full_name: 'Shopper 1', phone: '0901000001', market_id: MARKET_1 },
  shopper2: { id: 'e0000000-0000-4000-8000-000000000002', role: 'shopper', status: 'active', full_name: 'Shopper 2', phone: '0901000002', market_id: MARKET_1 },
  merchant: { id: 'd0000000-0000-4000-8000-000000000001', role: 'merchant', status: 'active', full_name: 'Tieu Thuong', phone: '0902000001' },
};

let orders;
let orderItems;
let orderHistory;
let products;
let lockedOrderIds;
let lastAssignedQuery;

// Đặt lại dữ liệu mô phỏng trước mỗi test case
function resetFixtures() {
  orders = {
    [ORDER_1]: {
      id: ORDER_1,
      market_id: MARKET_1,
      market_name: 'Chợ Bến Thành',
      market_address: 'Quận 1',
      customer_id: users.customer1.id,
      customer_name: users.customer1.full_name,
      customer_phone: users.customer1.phone,
      shopper_id: users.shopper1.id,
      shopper_name: users.shopper1.full_name,
      shopper_phone: users.shopper1.phone,
      assigned_by: users.admin.id,
      delivery_address: '123 Lê Lợi',
      subtotal: '50000.00',
      delivery_fee: '15000.00',
      total_amount: '65000.00',
      payment_status: 'pending',
      status: 'pending',
      cancellation_reason: null,
      complaint_count: 1,
      created_at: '2026-12-25T03:00:00.000Z',
      updated_at: '2026-12-25T03:00:00.000Z',
    },
    [ORDER_2]: {
      id: ORDER_2,
      market_id: MARKET_1,
      market_name: 'Chợ Bến Thành',
      market_address: 'Quận 1',
      customer_id: users.customer2.id,
      customer_name: users.customer2.full_name,
      customer_phone: users.customer2.phone,
      shopper_id: null,
      shopper_name: null,
      shopper_phone: null,
      assigned_by: null,
      delivery_address: '456 Nguyễn Trãi',
      subtotal: '30000.00',
      delivery_fee: '15000.00',
      total_amount: '45000.00',
      payment_status: 'pending',
      status: 'ready',
      cancellation_reason: null,
      complaint_count: 0,
      created_at: '2026-12-25T05:00:00.000Z',
      updated_at: '2026-12-25T05:00:00.000Z',
    },
  };
  orderItems = {
    [ORDER_1]: [
      { id: 'i-1', order_id: ORDER_1, product_id: PRODUCT_1, product_name: 'Rau muống', quantity: 2, unit_price: '15000.00', line_total: '30000.00' },
      { id: 'i-2', order_id: ORDER_1, product_id: PRODUCT_2, product_name: 'Cà chua', quantity: 1, unit_price: '20000.00', line_total: '20000.00' },
    ],
    [ORDER_2]: [
      { id: 'i-3', order_id: ORDER_2, product_id: PRODUCT_1, product_name: 'Rau muống', quantity: 2, unit_price: '15000.00', line_total: '30000.00' },
    ],
  };
  orderHistory = {
    [ORDER_1]: [],
    [ORDER_2]: [],
  };
  products = {
    [PRODUCT_1]: { id: PRODUCT_1, stock_quantity: 8, is_in_stock: true },
    [PRODUCT_2]: { id: PRODUCT_2, stock_quantity: 0, is_in_stock: false },
  };
  lockedOrderIds = [];
  lastAssignedQuery = null;
}

// Tìm người dùng theo ID trong dữ liệu mô phỏng
function findUserById(id) {
  return Object.values(users).find((user) => user.id === id) || null;
}

// Mô phỏng auth repository để middleware kiểm tra tài khoản active và role từ DB
const fakeAuthRepository = {
  findById: findUserById,
  findAuthById: findUserById,
};

// Mô phỏng pool.query cho route adminList('orders', ...) để kiểm tra hồi quy GET /api/orders
const fakeDatabase = {
  pool: {
    query: async (sql, params = []) => {
      if (sql.includes('SELECT role, status FROM users')) {
        const user = findUserById(params[0]);
        return { rows: user ? [{ role: user.role, status: user.status }] : [] };
      }
      if (sql.includes('SELECT COUNT(*) AS total FROM orders')) {
        return { rows: [{ total: Object.keys(orders).length }] };
      }
      if (sql.includes('SELECT * FROM orders')) {
        return { rows: Object.values(orders) };
      }
      throw new Error(`Unexpected pool.query: ${sql}`);
    },
    connect: async () => {
      throw new Error('Unexpected pool.connect in mock test');
    },
  },
};

// Mô phỏng order repository để kiểm tra toàn bộ nghiệp vụ hợp nhất trong order.service.js
const fakeOrderRepository = {
  withTransaction: async (callback) => callback({}),
  findOrderForUpdate: async (orderId) => (orders[orderId] ? { ...orders[orderId] } : null),
  findOrderHeaderById: async (orderId) => (orders[orderId] ? { ...orders[orderId] } : null),
  findOrderItemsByOrderId: async (orderId) => [...(orderItems[orderId] || [])],
  findOrderStatusHistoryByOrderId: async (orderId) => [...(orderHistory[orderId] || [])],
  findAssignedToShopper: async (filters) => {
    lastAssignedQuery = filters;
    const rows = Object.values(orders).filter((o) => {
      if (o.shopper_id !== filters.shopperId) return false;
      if (filters.marketId && o.market_id !== filters.marketId) return false;
      if (filters.status && filters.status !== 'all' && o.status !== filters.status) return false;
      return true;
    });
    return { rows, total: rows.length };
  },
  findOrderItemsForRestock: async (orderId) => {
    return (orderItems[orderId] || [])
      .filter((item) => item.item_status !== 'removed_stall_locked' && item.stock_deducted !== false && !item.stock_restored_at)
      .map((item) => ({
        id: item.id,
        order_id: orderId,
        product_id: item.product_id,
        quantity: item.quantity,
      }));
  },
  recordRestoreMovementOnce: async ({ orderItemId }) => ({ id: `mv-${orderItemId}` }),
  markOrderItemRestored: async (orderItemId, quantity) => {
    for (const list of Object.values(orderItems)) {
      const found = list.find((item) => item.id === orderItemId);
      if (found) {
        if (found.stock_restored_at) return null;
        found.stock_restored_at = new Date().toISOString();
        found.restored_quantity = quantity;
        return { id: found.id };
      }
    }
    return null;
  },
  createStockDeductionMovement: async ({ orderItemId }) => ({ id: `deduct-${orderItemId}` }),
  findLockedActiveItemsInOrder: async () => [],
  countActiveItemsInOrder: async (orderId) =>
    (orderItems[orderId] || []).filter((item) => item.item_status !== 'removed_stall_locked').length,
  lockProductsForUpdate: async (productIds) => {
    lockedOrderIds.push([...productIds]);
    return productIds.map((id) => ({ ...products[id] }));
  },
  restockProduct: async (productId, quantity) => {
    products[productId].stock_quantity += quantity;
    products[productId].is_in_stock = products[productId].stock_quantity > 0;
    return { ...products[productId] };
  },
  updateOrderStatusRow: async (orderId, newStatus, expectedStatus) => {
    const order = orders[orderId];
    if (!order || order.status !== expectedStatus) return null;
    order.status = newStatus;
    if (newStatus === 'delivered' && ['pending', 'unpaid'].includes(order.payment_status)) {
      order.payment_status = 'paid';
    }
    order.updated_at = new Date().toISOString();
    return { ...order };
  },
  cancelOrderRow: async (orderId, reason) => {
    const order = orders[orderId];
    if (!order || ['delivered', 'completed', 'cancelled'].includes(order.status)) return null;
    order.status = 'cancelled';
    order.cancellation_reason = reason;
    order.updated_at = new Date().toISOString();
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
};

const originalLoad = Module._load;
Module._load = function load(request, parent, isMain) {
  if (request === '../repositories/auth.repository') return fakeAuthRepository;
  if (request === '../repositories/order.repository') return fakeOrderRepository;
  if (request === '../config/database') return fakeDatabase;
  return originalLoad.call(this, request, parent, isMain);
};

const { generateToken } = require('../src/utils/jwt');
const tokenFor = (key) => generateToken({ id: users[key].id, role: users[key].role });

describe('Hợp nhất order.routes.js (mock repository, không cần DB)', () => {
  let app;

  before(async () => {
    app = await t.startApp();
  });

  beforeEach(() => {
    resetFixtures();
  });

  after(async () => {
    Module._load = originalLoad;
    if (app) await app.close();
  });

  it('giữ nguyên GET /api/orders cho admin và chặn customer/shopper -> 403', async () => {
    const adminRes = await app.call('GET', '/api/orders', { token: tokenFor('admin') });
    assert.equal(adminRes.status, 200);
    assert.equal(adminRes.json.pagination.total, 2);

    assert.equal((await app.call('GET', '/api/orders', { token: tokenFor('customer1') })).status, 403);
    assert.equal((await app.call('GET', '/api/orders', { token: tokenFor('shopper1') })).status, 403);
  });

  it('GET /api/orders/assigned không xung đột /:id, chỉ cho shopper và validate bộ lọc date/status/keyword', async () => {
    assert.equal((await app.call('GET', '/api/orders/assigned')).status, 401);
    assert.equal((await app.call('GET', '/api/orders/assigned', { token: tokenFor('customer1') })).status, 403);
    assert.equal((await app.call('GET', '/api/orders/assigned', { token: tokenFor('admin') })).status, 403);

    const ok = await app.call(
      'GET',
      `/api/orders/assigned?market_id=${MARKET_1}&date=2026-12-25&status=all&keyword=rau`,
      { token: tokenFor('shopper1') }
    );
    assert.equal(ok.status, 200);
    assert.equal(ok.json.pagination.total, 1);
    assert.equal(ok.json.data[0].id, ORDER_1);
    assert.equal(lastAssignedQuery.date, '2026-12-25');
    assert.equal(lastAssignedQuery.keyword, 'rau');

    const badDate = await app.call('GET', '/api/orders/assigned?date=2026-02-30', {
      token: tokenFor('shopper1'),
    });
    assert.equal(badDate.status, 400);

    const conflictMarket = await app.call(
      'GET',
      `/api/orders/assigned?market_id=${MARKET_1}&marketId=${ORDER_1}`,
      { token: tokenFor('shopper1') }
    );
    assert.equal(conflictMarket.status, 400);
  });

  it('GET /api/orders/:id phân quyền đúng admin, customer sở hữu và shopper được giao', async () => {
    assert.equal((await app.call('GET', `/api/orders/${ORDER_1}`)).status, 401);
    assert.equal((await app.call('GET', '/api/orders/not-a-uuid', { token: tokenFor('admin') })).status, 400);
    assert.equal((await app.call('GET', `/api/orders/${ORDER_1}`, { token: tokenFor('admin') })).status, 200);
    assert.equal((await app.call('GET', `/api/orders/${ORDER_1}`, { token: tokenFor('customer1') })).status, 200);
    assert.equal((await app.call('GET', `/api/orders/${ORDER_1}`, { token: tokenFor('shopper1') })).status, 200);

    const detail = await app.call('GET', `/api/orders/${ORDER_1}`, { token: tokenFor('admin') });
    assert.equal(detail.json.data.complaint_count, 1);
    assert.equal(detail.json.data.items.length, 2);
    assert.equal(JSON.stringify(detail.json).includes('password'), false);

    assert.equal((await app.call('GET', `/api/orders/${ORDER_1}`, { token: tokenFor('customer2') })).status, 403);
    assert.equal((await app.call('GET', `/api/orders/${ORDER_1}`, { token: tokenFor('shopper2') })).status, 403);
    assert.equal((await app.call('GET', `/api/orders/${ORDER_1}`, { token: tokenFor('merchant') })).status, 403);
    assert.equal((await app.call('GET', `/api/orders/${PRODUCT_1}`, { token: tokenFor('admin') })).status, 404);
  });

  it('PATCH /api/orders/:id/status đi đúng 9 trạng thái, giữ riêng delivered và completed, thu tiền khi delivered', async () => {
    // Khách không được tự đổi trạng thái xử lý
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
        token: tokenFor('customer1'),
        body: { status: 'confirmed' },
      })).status,
      403
    );

    // Shopper khác không được sửa đơn
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
        token: tokenFor('shopper2'),
        body: { status: 'confirmed' },
      })).status,
      403
    );

    // Shopper không được cập nhật các trạng thái thuộc Admin
    for (const status of ['confirmed', 'preparing', 'ready']) {
      const res = await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
        token: tokenFor('shopper1'),
        body: { status },
      });
      assert.equal(res.status, 409);
      assert.match(res.json.error, /Shopper can only move/i);
    }

    // Chưa phân công shopper thì không thể vào trạng thái shopping
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_2}/status`, {
        token: tokenFor('admin'),
        body: { status: 'shopping' },
      })).status,
      409
    );

    for (const nextStatus of ['confirmed', 'preparing', 'ready']) {
      const res = await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
        token: tokenFor('admin'),
        body: { status: nextStatus },
      });
      assert.equal(res.status, 200);
      assert.equal(res.json.data.status, nextStatus);
      assert.equal(res.json.data.payment_status, 'pending');
    }

    // Shopper phải theo đúng thứ tự công việc, không thể bỏ qua shopping
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
        token: tokenFor('shopper1'),
        body: { status: 'delivering' },
      })).status,
      409
    );
    for (const nextStatus of ['shopping', 'delivering']) {
      const res = await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
        token: tokenFor('shopper1'),
        body: { status: nextStatus },
      });
      assert.equal(res.status, 200);
      assert.equal(res.json.data.status, nextStatus);
      assert.equal(res.json.data.payment_status, 'pending');
    }

    // Chặn nhảy từ delivering thẳng sang completed
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
        token: tokenFor('shopper1'),
        body: { status: 'completed' },
      })).status,
      409
    );

    // delivering -> delivered giữ riêng status='delivered' và đặt payment_status='paid'
    const delivered = await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
      token: tokenFor('shopper1'),
      body: { status: 'delivered' },
    });
    assert.equal(delivered.status, 200);
    assert.equal(delivered.json.data.status, 'delivered');
    assert.equal(delivered.json.data.payment_status, 'paid');

    const customerTracking = await app.call('GET', `/api/orders/mine/${ORDER_1}`, {
      token: tokenFor('customer1'),
    });
    assert.equal(customerTracking.status, 200);
    assert.equal(customerTracking.json.data.status, 'delivered');
    assert.deepEqual(
      customerTracking.json.data.status_history.slice(-3).map((entry) => entry.new_status),
      ['shopping', 'delivering', 'delivered']
    );

    // Không được hủy sau khi đã delivered
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/cancel`, {
        token: tokenFor('customer1'),
        body: { cancelReason: 'Đổi lịch' },
      })).status,
      409
    );

    // delivered -> completed ghi nhận lịch sử completed riêng để thống kê doanh thu
    const completed = await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
      token: tokenFor('admin'),
      body: { status: 'completed' },
    });
    assert.equal(completed.status, 200);
    assert.equal(completed.json.data.status, 'completed');
    assert.equal(orderHistory[ORDER_1].at(-1).new_status, 'completed');

    // Không thể chuyển ngược từ completed
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
        token: tokenFor('admin'),
        body: { status: 'delivered' },
      })).status,
      409
    );
  });

  it('PATCH /api/orders/:id/cancel và /status=cancelled hoàn tồn kho theo thứ tự khóa và kiểm tra quyền', async () => {
    // Shopper không được hủy đơn
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/cancel`, {
        token: tokenFor('shopper1'),
        body: { cancelReason: 'Hết hàng' },
      })).status,
      403
    );
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
        token: tokenFor('shopper1'),
        body: { status: 'cancelled', cancelReason: 'Hết hàng' },
      })).status,
      403
    );

    // Khách khác không được hủy đơn của customer1
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/cancel`, {
        token: tokenFor('customer2'),
        body: { cancelReason: 'Hủy nhầm' },
      })).status,
      403
    );

    // Thiếu lý do hủy -> 400
    assert.equal(
      (await app.call('PATCH', `/api/orders/${ORDER_1}/cancel`, {
        token: tokenFor('customer1'),
        body: {},
      })).status,
      400
    );

    // Khách sở hữu hủy đơn -> 200, hoàn tồn kho và đồng bộ is_in_stock
    const cancelled = await app.call('PATCH', `/api/orders/${ORDER_1}/cancel`, {
      token: tokenFor('customer1'),
      body: { cancelReason: 'Đổi lịch nhận' },
    });
    assert.equal(cancelled.status, 200);
    assert.equal(cancelled.json.data.status, 'cancelled');
    assert.equal(cancelled.json.data.cancellation_reason, 'Đổi lịch nhận');
    assert.equal(products[PRODUCT_1].stock_quantity, 10);
    assert.equal(products[PRODUCT_2].stock_quantity, 1);
    assert.equal(products[PRODUCT_2].is_in_stock, true);
    assert.deepEqual(lockedOrderIds[0], [PRODUCT_1, PRODUCT_2]);
    assert.equal(orderHistory[ORDER_1].at(-1).new_status, 'cancelled');

    // Hủy lại đơn đã cancelled -> 409, không hoàn tồn kho lần 2
    const retry = await app.call('PATCH', `/api/orders/${ORDER_1}/status`, {
      token: tokenFor('admin'),
      body: { status: 'cancelled', cancelReason: 'Thử lại' },
    });
    assert.equal(retry.status, 409);
    assert.equal(products[PRODUCT_1].stock_quantity, 10);
  });
});

describe('Câu SQL parameterized của các hàm order.repository.js mới', () => {
  it('findAssignedToShopper dùng tham số, lọc UTC+7 và không chứa nối chuỗi input', async () => {
    const realRepo = require('../src/repositories/order.repository');
    const queries = [];
    await realRepo.findAssignedToShopper(
      {
        shopperId: users.shopper1.id,
        marketId: MARKET_1,
        status: 'ready',
        date: '2026-12-25',
        keyword: "rau' OR 1=1--",
        page: 1,
        limit: 10,
      },
      {
        query: async (sql, params) => {
          queries.push({ sql, params });
          return { rows: queries.length === 1 ? [{ total: 0 }] : [] };
        },
      }
    );
    assert.equal(queries.length, 2);
    assert.doesNotMatch(queries[1].sql, /OR 1=1/);
    assert.match(queries[1].sql, /o\.shopper_id = \$1/);
    assert.match(queries[1].sql, /INTERVAL '24 hours'/);
    assert.equal(queries[0].params.includes('2026-12-25T00:00:00+07:00'), true);
    assert.equal(queries[0].params.includes("rau' OR 1=1--"), true);
  });

  it('updateOrderStatusRow và cancelOrderRow chỉ ghi đúng cột cần thiết và chỉ auto-paid cho tiền mặt', async () => {
    const realRepo = require('../src/repositories/order.repository');
    const captured = [];
    const mockDb = {
      query: async (sql, params) => {
        captured.push({ sql, params });
        return { rows: [{}] };
      },
    };
    await realRepo.updateOrderStatusRow(ORDER_1, 'delivered', 'delivering', mockDb);
    await realRepo.cancelOrderRow(ORDER_1, 'Đổi ý', mockDb);
    assert.match(captured[0].sql, /payment_status = CASE/);
    assert.match(captured[0].sql, /COALESCE\(payment_method, 'cash'\) = 'cash'/);
    assert.match(captured[0].sql, /COALESCE\(manual_review_required, FALSE\) = FALSE/);
    assert.doesNotMatch(captured[0].sql, /delivered_at|cancelled_at|stock_reserved/);
    assert.match(captured[1].sql, /cancellation_reason = \$2/);
    assert.doesNotMatch(captured[1].sql, /delivered_at|cancelled_at|stock_reserved/);
  });
});
