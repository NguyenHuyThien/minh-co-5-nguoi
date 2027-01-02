// order-fee-assign.test.js
// Kiểm thử hợp đồng cô lập (fixture trong bộ nhớ, không cần node_modules, không đọc .env, không kết nối DB/API thật):
// 1) Xác minh app.js mount ./routes/order.routes (không mount orders.routes.js).
// 2) Chạy trực tiếp chuỗi middleware/validator/controller/service thật của order.routes.js:
//    - POST /api/orders: phí cố định 15.000 VND (1500000 cents -> '15000.00'), tổng = tiền hàng + phí.
//    - Đơn cũ (#0344808E phí '0.00'): giữ nguyên phí/tổng khi đọc lại và khi Admin gán shopper.
//    - PATCH /api/orders/:id/assign: pending -> preparing, ghi lịch sử đúng 1 lần trong cùng transaction,
//      chống ghi trùng khi gán đồng thời (FOR UPDATE), đổi người cho đơn đã qua pending không lùi trạng thái,
//      giữ phân quyền/điều kiện 401/403/400/409 và rollback khi ghi lịch sử lỗi.
// 3) Kiểm tra câu SQL parameterized thật trong backend/src/repositories/order.repository.js.

const { describe, it, before, beforeEach, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const Module = require('node:module');

const MARKET_1 = '11111111-1111-4111-8111-111111111111';
const MARKET_2 = '22222222-2222-4222-8222-222222222222';
const STALL_1 = '31111111-1111-4111-8111-111111111111';
const STALL_2 = '32222222-2222-4222-8222-222222222222';
const PRODUCT_1 = '41111111-1111-4111-8111-111111111111';
const PRODUCT_2 = '42222222-2222-4222-8222-222222222222';
const PRODUCT_EXPENSIVE = '43333333-3333-4333-8333-333333333333';

const LEGACY_ORDER_ID = '0344808e-1111-4111-8111-111111111111';
const CONFIRMED_ORDER_ID = '99999999-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const READY_ORDER_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const DELIVERING_ORDER_ID = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const COMPLETED_ORDER_ID = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const DELIVERED_ORDER_ID = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const CANCELLED_ORDER_ID = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';

const ADMIN_ID = 'a0000000-0000-4000-8000-000000000001';
const LOCKED_ADMIN_ID = 'a0000000-0000-4000-8000-000000000002';
const CUSTOMER_ID = 'c0000000-0000-4000-8000-000000000001';
const MERCHANT_ID = 'd0000000-0000-4000-8000-000000000001';
const SHOPPER_1_ID = 'e0000000-0000-4000-8000-000000000001';
const SHOPPER_2_ID = 'e0000000-0000-4000-8000-000000000002';
const SHOPPER_OTHER_MARKET_ID = 'e0000000-0000-4000-8000-000000000003';
const SHOPPER_LOCKED_ID = 'e0000000-0000-4000-8000-000000000004';

const users = {
  admin: { id: ADMIN_ID, role: 'admin', status: 'active', full_name: 'Admin Cho' },
  lockedAdmin: { id: LOCKED_ADMIN_ID, role: 'admin', status: 'locked', full_name: 'Admin Khoa' },
  customer: { id: CUSTOMER_ID, role: 'customer', status: 'active', full_name: 'Khach Hang' },
  merchant: { id: MERCHANT_ID, role: 'merchant', status: 'active', full_name: 'Tieu Thuong' },
  shopper1: { id: SHOPPER_1_ID, role: 'shopper', status: 'active', full_name: 'Shopper 1', market_id: MARKET_1 },
  shopper2: { id: SHOPPER_2_ID, role: 'shopper', status: 'active', full_name: 'Shopper 2', market_id: MARKET_1 },
  shopperOther: { id: SHOPPER_OTHER_MARKET_ID, role: 'shopper', status: 'active', full_name: 'Shopper Cho 2', market_id: MARKET_2 },
  shopperLocked: { id: SHOPPER_LOCKED_ID, role: 'shopper', status: 'locked', full_name: 'Shopper Khoa', market_id: MARKET_1 },
};

let state;
let txSeq = 0;
let orderSeq = 0;
let failHistoryInsert = false;
let assignDelayMs = 0;
let rowLockTail = Promise.resolve();

function clone(value) {
  return JSON.parse(JSON.stringify(value));
}

function makeOrderFixture(overrides) {
  return {
    id: LEGACY_ORDER_ID,
    market_id: MARKET_1,
    market_name: 'Chợ Bến Thành',
    market_address: 'Quận 1',
    customer_id: CUSTOMER_ID,
    shopper_id: null,
    assigned_by: null,
    delivery_address: '42 Lê Lợi',
    delivery_note: null,
    delivery_slot: '2026-12-27T03:00:00.000Z',
    subtotal: '28000.00',
    delivery_fee: '0.00',
    total_amount: '28000.00',
    payment_status: 'pending',
    status: 'pending',
    created_at: '2026-12-27T04:00:00.000Z',
    updated_at: '2026-12-27T04:00:00.000Z',
    ...overrides,
  };
}

function resetState() {
  txSeq = 0;
  orderSeq = 0;
  failHistoryInsert = false;
  assignDelayMs = 0;
  rowLockTail = Promise.resolve();

  state = {
    markets: {
      [MARKET_1]: { id: MARKET_1, name: 'Chợ Bến Thành', address: 'Quận 1', status: 'active' },
      [MARKET_2]: { id: MARKET_2, name: 'Chợ Tân Định', address: 'Quận 1', status: 'active' },
    },
    stalls: {
      [STALL_1]: { id: STALL_1, market_id: MARKET_1, area_id: null, stall_code: 'A01', name: 'Sạp Rau A01', status: 'approved' },
      [STALL_2]: { id: STALL_2, market_id: MARKET_1, area_id: null, stall_code: 'B01', name: 'Sạp Thịt B01', status: 'approved' },
    },
    products: {
      [PRODUCT_1]: { id: PRODUCT_1, stall_id: STALL_1, name: 'Rau muống', price: '15000.00', unit: 'bó', stock_quantity: 10, is_in_stock: true, status: 'approved' },
      [PRODUCT_2]: { id: PRODUCT_2, stall_id: STALL_2, name: 'Thịt heo', price: '150000.50', unit: 'kg', stock_quantity: 10, is_in_stock: true, status: 'approved' },
      [PRODUCT_EXPENSIVE]: { id: PRODUCT_EXPENSIVE, stall_id: STALL_2, name: 'Hàng vượt trần', price: '9999990000.00', unit: 'gói', stock_quantity: 5, is_in_stock: true, status: 'approved' },
    },
    orders: {
      // Đơn cũ tương tự #0344808E với delivery_fee = 0.00
      [LEGACY_ORDER_ID]: makeOrderFixture({ id: LEGACY_ORDER_ID, subtotal: '28000.00', delivery_fee: '0.00', total_amount: '28000.00', status: 'pending' }),
      [CONFIRMED_ORDER_ID]: makeOrderFixture({ id: CONFIRMED_ORDER_ID, shopper_id: SHOPPER_1_ID, assigned_by: ADMIN_ID, subtotal: '40000.00', delivery_fee: '15000.00', total_amount: '55000.00', status: 'confirmed' }),
      [READY_ORDER_ID]: makeOrderFixture({ id: READY_ORDER_ID, shopper_id: SHOPPER_1_ID, assigned_by: ADMIN_ID, subtotal: '50000.00', delivery_fee: '15000.00', total_amount: '65000.00', status: 'ready' }),
      [DELIVERING_ORDER_ID]: makeOrderFixture({ id: DELIVERING_ORDER_ID, shopper_id: SHOPPER_1_ID, assigned_by: ADMIN_ID, subtotal: '80000.00', delivery_fee: '15000.00', total_amount: '95000.00', status: 'delivering' }),
      [COMPLETED_ORDER_ID]: makeOrderFixture({ id: COMPLETED_ORDER_ID, shopper_id: SHOPPER_1_ID, assigned_by: ADMIN_ID, subtotal: '40000.00', delivery_fee: '15000.00', total_amount: '55000.00', payment_status: 'paid', status: 'completed' }),
      [DELIVERED_ORDER_ID]: makeOrderFixture({ id: DELIVERED_ORDER_ID, shopper_id: SHOPPER_1_ID, assigned_by: ADMIN_ID, subtotal: '40000.00', delivery_fee: '15000.00', total_amount: '55000.00', payment_status: 'paid', status: 'delivered' }),
      [CANCELLED_ORDER_ID]: makeOrderFixture({ id: CANCELLED_ORDER_ID, shopper_id: null, assigned_by: null, subtotal: '40000.00', delivery_fee: '0.00', total_amount: '40000.00', status: 'cancelled' }),
    },
    orderItems: {
      [LEGACY_ORDER_ID]: [],
      [CONFIRMED_ORDER_ID]: [],
      [READY_ORDER_ID]: [],
      [DELIVERING_ORDER_ID]: [],
      [COMPLETED_ORDER_ID]: [],
      [DELIVERED_ORDER_ID]: [],
      [CANCELLED_ORDER_ID]: [],
    },
    history: {
      [LEGACY_ORDER_ID]: [
        {
          id: 'h-legacy-1',
          order_id: LEGACY_ORDER_ID,
          old_status: null,
          new_status: 'pending',
          changed_by: CUSTOMER_ID,
          note: 'Đơn hàng được tạo',
          created_at: '2026-12-27T04:00:00.000Z',
        },
      ],
      [CONFIRMED_ORDER_ID]: [],
      [READY_ORDER_ID]: [],
      [DELIVERING_ORDER_ID]: [],
      [COMPLETED_ORDER_ID]: [],
      [DELIVERED_ORDER_ID]: [],
      [CANCELLED_ORDER_ID]: [],
    },
    txAudit: [],
  };
}

function findUserById(id) {
  return Object.values(users).find((u) => u.id === id) || null;
}

// Mô phỏng transaction tuần tự theo khóa dòng (FOR UPDATE) kèm snapshot để rollback khi có lỗi
async function runSerializedTransaction(callback) {
  let releaseLock;
  const previous = rowLockTail;
  rowLockTail = new Promise((resolve) => {
    releaseLock = resolve;
  });
  await previous;

  const snapshot = clone(state);
  const client = { txId: ++txSeq };
  try {
    return await callback(client);
  } catch (error) {
    state = snapshot;
    throw error;
  } finally {
    releaseLock();
  }
}

const fakeAuthRepository = {
  findById: findUserById,
  findAuthById: findUserById,
};

const fakeShopperRepository = {
  findActiveByMarketId: async (marketId) =>
    Object.values(users)
      .filter((u) => u.role === 'shopper' && u.status === 'active' && u.market_id === marketId)
      .map((u) => ({ id: u.id, full_name: u.full_name, phone: u.phone || null })),
  findActiveShopperInMarket: async (shopperId, marketId) => {
    const user = findUserById(shopperId);
    if (!user || user.role !== 'shopper' || user.status !== 'active' || user.market_id !== marketId) {
      return null;
    }
    return { id: user.id, full_name: user.full_name, phone: user.phone || null };
  },
};

const fakeOrderRepository = {
  withTransaction: runSerializedTransaction,
  marketExists: async (marketId) => Boolean(state.markets[marketId]),
  findProductLocationsByIds: async (productIds) =>
    productIds
      .filter((id) => state.products[id])
      .map((id) => {
        const p = state.products[id];
        const s = state.stalls[p.stall_id];
        return { product_id: p.id, stall_id: p.stall_id, market_id: s.market_id };
      }),
  lockMarketsForShare: async (marketIds) => marketIds.map((id) => state.markets[id]).filter(Boolean),
  lockStallsForShare: async (stallIds) => stallIds.map((id) => state.stalls[id]).filter(Boolean),
  lockProductsForUpdate: async (productIds) => productIds.map((id) => ({ ...state.products[id] })).filter(Boolean),
  deductProductStock: async (productId, quantity) => {
    const product = state.products[productId];
    if (!product || product.stock_quantity < quantity) return null;
    product.stock_quantity -= quantity;
    product.is_in_stock = product.stock_quantity > 0;
    return { id: product.id, stock_quantity: product.stock_quantity, is_in_stock: product.is_in_stock };
  },
  createOrder: async (orderData, client) => {
    orderSeq += 1;
    const id = `99999999-9999-4999-8999-${String(orderSeq).padStart(12, '0')}`;
    const market = state.markets[orderData.marketId];
    const nowIso = new Date().toISOString();
    const row = {
      id,
      market_id: orderData.marketId,
      market_name: market.name,
      market_address: market.address,
      customer_id: orderData.customerId,
      shopper_id: null,
      assigned_by: null,
      delivery_address: orderData.deliveryAddress,
      delivery_note: orderData.deliveryNote,
      delivery_slot: orderData.deliverySlot,
      subtotal: orderData.subtotal,
      delivery_fee: orderData.deliveryFee,
      total_amount: orderData.totalAmount,
      payment_status: orderData.paymentStatus,
      status: orderData.status,
      created_at: nowIso,
      updated_at: nowIso,
    };
    state.orders[id] = row;
    state.orderItems[id] = [];
    state.history[id] = [];
    state.txAudit.push({ op: 'createOrder', txId: client?.txId, orderId: id });
    return { ...row };
  },
  createOrderItems: async (items) => {
    for (const item of items) {
      const stall = state.stalls[item.stallId];
      state.orderItems[item.orderId].push({
        id: `oi-${state.orderItems[item.orderId].length + 1}`,
        order_id: item.orderId,
        market_id: item.marketId,
        product_id: item.productId,
        stall_id: item.stallId,
        stall_name: stall.name,
        product_name: item.productName,
        unit: item.unit,
        unit_price: item.unitPrice,
        quantity: item.quantity,
        note: item.note,
        line_total: item.lineTotal,
      });
    }
    return state.orderItems[items[0].orderId];
  },
  createStockDeductionMovement: async ({ orderItemId }) => ({ id: `mv-${orderItemId}` }),
  recordRestoreMovementOnce: async ({ orderItemId }) => ({ id: `restore-${orderItemId}` }),
  markOrderItemRestored: async (orderItemId) => ({ id: orderItemId }),
  findLockedActiveItemsInOrder: async () => [],
  countActiveItemsInOrder: async (orderId) => (state.orderItems[orderId] || []).length,
  createOrderStatusHistory: async ({ orderId, oldStatus, newStatus, changedBy, note }, client) => {
    state.txAudit.push({ op: 'createOrderStatusHistory', txId: client?.txId, orderId, oldStatus, newStatus });
    if (failHistoryInsert) {
      throw new Error('Simulated history insert failure');
    }
    const entry = {
      id: `h-${orderId}-${state.history[orderId].length + 1}`,
      order_id: orderId,
      old_status: oldStatus,
      new_status: newStatus,
      changed_by: changedBy,
      note,
      created_at: new Date().toISOString(),
    };
    state.history[orderId].push(entry);
    return entry;
  },
  findMine: async ({ customerId, status }) => {
    const rows = Object.values(state.orders)
      .filter((o) => o.customer_id === customerId && (!status || o.status === status))
      .map((o) => ({ ...o, item_count: (state.orderItems[o.id] || []).length }));
    return { rows, total: rows.length };
  },
  findOrderHeaderById: async (orderId) => (state.orders[orderId] ? { ...state.orders[orderId] } : null),
  findOrderItemsByOrderId: async (orderId) => clone(state.orderItems[orderId] || []),
  findOrderStatusHistoryByOrderId: async (orderId) => clone(state.history[orderId] || []),
  findOrderForUpdate: async (orderId, client) => {
    state.txAudit.push({ op: 'findOrderForUpdate', txId: client?.txId, orderId });
    if (assignDelayMs > 0) {
      await new Promise((resolve) => setTimeout(resolve, assignDelayMs));
    }
    return state.orders[orderId] ? { ...state.orders[orderId] } : null;
  },
  assignShopperToOrder: async (orderId, shopperId, adminId, client) => {
    state.txAudit.push({ op: 'assignShopperToOrder', txId: client?.txId, orderId, shopperId });
    const order = state.orders[orderId];
    if (!order || ['completed', 'delivered', 'cancelled'].includes(order.status)) {
      return null;
    }
    order.shopper_id = shopperId;
    order.assigned_by = adminId;
    if (order.status === 'pending') {
      order.status = 'preparing';
    }
    order.updated_at = new Date().toISOString();
    return { ...order };
  },
};

// Stub tối thiểu tương thích express.Router() để thực thi chính xác chuỗi middleware của order.routes.js
// mà không cần cài node_modules.
function createStubExpress() {
  return {
    Router() {
      const routes = [];
      return {
        routes,
        get(routePath, ...handlers) {
          routes.push({ method: 'GET', path: routePath, handlers });
        },
        post(routePath, ...handlers) {
          routes.push({ method: 'POST', path: routePath, handlers });
        },
        patch(routePath, ...handlers) {
          routes.push({ method: 'PATCH', path: routePath, handlers });
        },
      };
    },
  };
}

// Mô phỏng authMiddleware giống hợp đồng thật (thiếu token -> 401, tài khoản khóa -> 403)
function fakeAuthMiddleware(req, res, next) {
  const header = req.headers.authorization || '';
  const match = /^Bearer\s+(.+)$/i.exec(header);
  if (!match) {
    const err = new Error('Missing or invalid authorization token');
    err.status = 401;
    return next(err);
  }
  const user = users[match[1]];
  if (!user) {
    const err = new Error('Invalid token');
    err.status = 401;
    return next(err);
  }
  if (user.status !== 'active') {
    const err = new Error('Account is locked');
    err.status = 403;
    return next(err);
  }
  req.user = { id: user.id, role: user.role };
  return next();
}

function matchRoutePath(pattern, actualPath) {
  const pParts = pattern.split('/').filter(Boolean);
  const aParts = actualPath.split('/').filter(Boolean);
  if (pParts.length !== aParts.length) return null;
  const params = {};
  for (let i = 0; i < pParts.length; i += 1) {
    if (pParts[i].startsWith(':')) {
      params[pParts[i].slice(1)] = decodeURIComponent(aParts[i]);
    } else if (pParts[i] !== aParts[i]) {
      return null;
    }
  }
  return params;
}

const originalLoad = Module._load;
Module._load = function load(request, parent, isMain) {
  if (request === 'express') return createStubExpress();
  if (request === '../middleware/auth.middleware') return fakeAuthMiddleware;
  if (request === '../repositories/auth.repository') return fakeAuthRepository;
  if (request === '../repositories/shopper.repository') return fakeShopperRepository;
  if (request === '../repositories/order.repository') return fakeOrderRepository;
  if (request === '../config/database') return { pool: {} };
  return originalLoad.call(this, request, parent, isMain);
};

const orderRoutes = require('../src/routes/order.routes');
const errorMiddleware = require('../src/middleware/error.middleware');
const orderService = require('../src/services/order.service');

// Gọi trực tiếp chuỗi middleware/controller/errorMiddleware của order.routes.js
async function callOrderRoute(method, rawUrl, { userKey, body } = {}) {
  const urlObj = new URL(rawUrl, 'http://localhost');
  assert.ok(urlObj.pathname.startsWith('/api/orders'), `Đường dẫn phải bắt đầu bằng /api/orders: ${rawUrl}`);
  const subPath = urlObj.pathname.slice('/api/orders'.length) || '/';

  let matched = null;
  let params = {};
  for (const route of orderRoutes.routes) {
    if (route.method !== method) continue;
    const m = matchRoutePath(route.path, subPath);
    if (m) {
      matched = route;
      params = m;
      break;
    }
  }
  if (!matched) {
    return { status: 404, json: { error: 'Not Found' } };
  }

  const req = {
    method,
    originalUrl: rawUrl,
    params,
    query: Object.fromEntries(urlObj.searchParams.entries()),
    headers: userKey ? { authorization: `Bearer ${userKey}` } : {},
    body,
  };

  let statusCode = 200;
  let jsonPayload = null;
  const res = {
    headersSent: false,
    status(code) {
      statusCode = code;
      return this;
    },
    json(payload) {
      jsonPayload = payload;
      this.headersSent = true;
      return this;
    },
  };

  let idx = 0;
  async function runNext(err) {
    if (err) {
      errorMiddleware(err, req, res, () => {});
      return;
    }
    if (idx >= matched.handlers.length || res.headersSent) {
      return;
    }
    const fn = matched.handlers[idx++];
    let nextCalled = false;
    let nextErr;
    const next = (e) => {
      nextCalled = true;
      nextErr = e;
    };
    try {
      await fn(req, res, next);
    } catch (caught) {
      nextCalled = true;
      nextErr = caught;
    }
    if (nextCalled) {
      await runNext(nextErr);
    }
  }

  await runNext();
  return { status: statusCode, json: jsonPayload };
}

describe('Hợp đồng phí 15.000đ đơn mới và gán shopper pending -> preparing (fixture cô lập)', () => {
  before(() => {
    resetState();
  });

  beforeEach(() => {
    resetState();
  });

  after(() => {
    Module._load = originalLoad;
  });

  it('xác minh app.js mount ./routes/order.routes (không mount orders.routes.js) và router có đủ 12 endpoint sau hợp nhất + thanh toán/hoàn tiền', () => {
    const appSource = fs.readFileSync(path.join(__dirname, '../src/app.js'), 'utf8');
    assert.match(appSource, /require\(['"]\.\/routes\/order\.routes['"]\)/);
    assert.match(appSource, /app\.use\(['"]\/api\/orders['"],\s*orderRoutes\)/);
    assert.doesNotMatch(appSource, /routes\/orders\.routes/);

    const registered = orderRoutes.routes.map((r) => `${r.method} ${r.path}`);
    assert.deepEqual(registered, [
      'POST /',
      'GET /mine',
      'GET /mine/:id',
      'GET /assigned',
      'GET /:id',
      'PATCH /:id/assign',
      'PATCH /:id/status',
      'PATCH /:id/cancel',
      'PATCH /:id/payment/confirm',
      'POST /:id/refunds',
      'PATCH /:id/refunds/:refundId/complete',
      'PATCH /:id/items/:itemId/remove-locked',
    ]);
  });

  it('POST /api/orders tính phí cố định 15.000 VND (1500000 cents -> 15000.00), tổng = tiền hàng + phí', async () => {
    assert.equal(orderService.FIXED_DELIVERY_FEE_VND, 15000n);
    assert.equal(orderService.FIXED_DELIVERY_FEE_CENTS, 1500000n);
    assert.equal(orderService.formatCentsToDecimal(orderService.FIXED_DELIVERY_FEE_CENTS), '15000.00');
    assert.equal(orderService.ASSIGN_SHOPPER_NEXT_STATUS, 'preparing');

    const res = await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '123 Nguyễn Trãi, Q1',
        deliveryNote: 'Gọi trước khi giao',
        deliverySlot: '2026-12-27T03:00:00.000Z',
        items: [
          { productId: PRODUCT_2, quantity: 2, note: 'Cắt mỏng' }, // 300001.00
          { productId: PRODUCT_1, quantity: 2, note: 'Lấy non' },  // 30000.00
        ],
      },
    });

    assert.equal(res.status, 201);
    const created = res.json.data;
    assert.equal(created.status, 'pending');
    assert.equal(created.subtotal, '330001.00');
    assert.equal(created.delivery_fee, '15000.00');
    assert.equal(created.total_amount, '345001.00');
    assert.equal(created.status_history.length, 1);
    assert.equal(created.status_history[0].old_status, null);
    assert.equal(created.status_history[0].new_status, 'pending');
  });

  it('vẫn chặn 400 nếu client gửi delivery_fee/total_amount hoặc tổng cộng phí vượt giới hạn NUMERIC(12,2)', async () => {
    const spoofFee = await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '123 Lê Lợi',
        delivery_fee: 0,
        items: [{ productId: PRODUCT_1, quantity: 1 }],
      },
    });
    assert.equal(spoofFee.status, 400);

    const overflow = await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '123 Lê Lợi',
        items: [{ productId: PRODUCT_EXPENSIVE, quantity: 1 }],
      },
    });
    assert.equal(overflow.status, 400);
    assert.match(overflow.json.error, /exceeds maximum/i);
  });

  it('đơn cũ (#0344808E phí 0.00): đọc lại và gán shopper vẫn giữ nguyên phí 0.00 và tổng cũ 28000.00', async () => {
    const beforeDetail = await callOrderRoute('GET', `/api/orders/mine/${LEGACY_ORDER_ID}`, {
      userKey: 'customer',
    });
    assert.equal(beforeDetail.status, 200);
    assert.equal(beforeDetail.json.data.delivery_fee, '0.00');
    assert.equal(beforeDetail.json.data.total_amount, '28000.00');
    assert.equal(beforeDetail.json.data.status, 'pending');

    const assignRes = await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_1_ID },
    });
    assert.equal(assignRes.status, 200);
    const updated = assignRes.json.data;
    assert.equal(updated.status, 'preparing');
    assert.equal(updated.shopper_id, SHOPPER_1_ID);
    assert.equal(updated.assigned_by, ADMIN_ID);
    assert.equal(updated.subtotal, '28000.00');
    assert.equal(updated.delivery_fee, '0.00');
    assert.equal(updated.total_amount, '28000.00');
    assert.equal(updated.status_history.length, 2);
    assert.equal(updated.status_history[1].old_status, 'pending');
    assert.equal(updated.status_history[1].new_status, 'preparing');
    assert.equal(updated.status_history[1].changed_by, ADMIN_ID);

    // Xác minh findOrderForUpdate, assignShopperToOrder và createOrderStatusHistory chạy trong CÙNG 1 transaction
    const assignOps = state.txAudit.filter((entry) => entry.orderId === LEGACY_ORDER_ID);
    assert.deepEqual(
      assignOps.map((e) => e.op),
      ['findOrderForUpdate', 'assignShopperToOrder', 'createOrderStatusHistory']
    );
    assert.equal(new Set(assignOps.map((e) => e.txId)).size, 1);

    // Khách đọc lại đơn cũ thấy trạng thái preparing và vẫn giữ phí 0.00
    const afterDetail = await callOrderRoute('GET', `/api/orders/mine/${LEGACY_ORDER_ID}`, {
      userKey: 'customer',
    });
    assert.equal(afterDetail.status, 200);
    assert.equal(afterDetail.json.data.status, 'preparing');
    assert.equal(afterDetail.json.data.delivery_fee, '0.00');
    assert.equal(afterDetail.json.data.total_amount, '28000.00');
  });

  it('hai yêu cầu gán shopper đồng thời vào cùng đơn pending: chuyển preparing và ghi lịch sử ĐÚNG 1 lần', async () => {
    assignDelayMs = 25;
    const [r1, r2] = await Promise.all([
      callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, {
        userKey: 'admin',
        body: { shopperId: SHOPPER_1_ID },
      }),
      callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, {
        userKey: 'admin',
        body: { shopperId: SHOPPER_2_ID },
      }),
    ]);

    assert.equal(r1.status, 200);
    assert.equal(r2.status, 200);
    assert.equal(state.orders[LEGACY_ORDER_ID].status, 'preparing');
    assert.equal(state.orders[LEGACY_ORDER_ID].shopper_id, SHOPPER_2_ID);

    const transitions = state.history[LEGACY_ORDER_ID].filter(
      (h) => h.old_status === 'pending' && h.new_status === 'preparing'
    );
    assert.equal(transitions.length, 1);
    assert.equal(state.history[LEGACY_ORDER_ID].length, 2);
  });

  it('đổi shopper cho đơn đã qua pending (confirmed/preparing/ready/delivering) không lùi trạng thái và không ghi thêm lịch sử', async () => {
    // 1. Đổi người trên đơn đã ở preparing
    await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_1_ID },
    });
    const reassignPreparing = await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_2_ID },
    });
    assert.equal(reassignPreparing.status, 200);
    assert.equal(reassignPreparing.json.data.status, 'preparing');
    assert.equal(reassignPreparing.json.data.shopper_id, SHOPPER_2_ID);
    assert.equal(reassignPreparing.json.data.status_history.length, 2);

    // 2. Đổi người trên đơn ở confirmed -> giữ nguyên confirmed
    const reassignConfirmed = await callOrderRoute('PATCH', `/api/orders/${CONFIRMED_ORDER_ID}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_2_ID },
    });
    assert.equal(reassignConfirmed.status, 200);
    assert.equal(reassignConfirmed.json.data.status, 'confirmed');
    assert.equal(reassignConfirmed.json.data.shopper_id, SHOPPER_2_ID);
    assert.equal(reassignConfirmed.json.data.status_history.length, 0);

    // 3. Đổi người trên đơn ở ready -> giữ nguyên ready, không lùi về preparing
    const reassignReady = await callOrderRoute('PATCH', `/api/orders/${READY_ORDER_ID}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_2_ID },
    });
    assert.equal(reassignReady.status, 200);
    assert.equal(reassignReady.json.data.status, 'ready');
    assert.equal(reassignReady.json.data.shopper_id, SHOPPER_2_ID);
    assert.equal(reassignReady.json.data.status_history.length, 0);

    // 4. Đổi người trên đơn ở delivering -> giữ nguyên delivering, không lùi về preparing
    const reassignDelivering = await callOrderRoute('PATCH', `/api/orders/${DELIVERING_ORDER_ID}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_2_ID },
    });
    assert.equal(reassignDelivering.status, 200);
    assert.equal(reassignDelivering.json.data.status, 'delivering');
    assert.equal(reassignDelivering.json.data.shopper_id, SHOPPER_2_ID);
    assert.equal(reassignDelivering.json.data.status_history.length, 0);
  });

  it('giữ nguyên phân quyền (401/403), validate (400), chặn đơn kết thúc/sai chợ/shopper khóa (409) và rollback nếu ghi lịch sử lỗi', async () => {
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, { body: { shopperId: SHOPPER_1_ID } })).status, 401);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, { userKey: 'customer', body: { shopperId: SHOPPER_1_ID } })).status, 403);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, { userKey: 'merchant', body: { shopperId: SHOPPER_1_ID } })).status, 403);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, { userKey: 'shopper1', body: { shopperId: SHOPPER_1_ID } })).status, 403);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, { userKey: 'lockedAdmin', body: { shopperId: SHOPPER_1_ID } })).status, 403);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, { userKey: 'admin', body: { shopperId: 'invalid' } })).status, 400);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, { userKey: 'admin', body: { shopperId: SHOPPER_1_ID, status: 'preparing' } })).status, 400);

    for (const endedId of [COMPLETED_ORDER_ID, DELIVERED_ORDER_ID, CANCELLED_ORDER_ID]) {
      const res = await callOrderRoute('PATCH', `/api/orders/${endedId}/assign`, {
        userKey: 'admin',
        body: { shopperId: SHOPPER_2_ID },
      });
      assert.equal(res.status, 409);
    }

    for (const badShopper of [SHOPPER_OTHER_MARKET_ID, SHOPPER_LOCKED_ID, CUSTOMER_ID]) {
      const res = await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, {
        userKey: 'admin',
        body: { shopperId: badShopper },
      });
      assert.equal(res.status, 409);
    }
    assert.equal(state.orders[LEGACY_ORDER_ID].status, 'pending');
    assert.equal(state.orders[LEGACY_ORDER_ID].shopper_id, null);
    assert.equal(state.history[LEGACY_ORDER_ID].length, 1);

    // Lỗi khi ghi order_status_history -> rollback toàn bộ transaction (không cập nhật shopper/status dở dang)
    failHistoryInsert = true;
    const failedTx = await callOrderRoute('PATCH', `/api/orders/${LEGACY_ORDER_ID}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_1_ID },
    });
    assert.equal(failedTx.status, 500);
    assert.equal(state.orders[LEGACY_ORDER_ID].status, 'pending');
    assert.equal(state.orders[LEGACY_ORDER_ID].shopper_id, null);
    assert.equal(state.history[LEGACY_ORDER_ID].length, 1);
  });
});

describe('Câu SQL thực tế của order.repository.js cho gán shopper và khóa đồng thời', () => {
  it('findOrderForUpdate dùng FOR UPDATE; assignShopperToOrder chỉ chuyển pending -> preparing và không đụng cột tiền', async () => {
    const repoPath = require.resolve('../src/repositories/order.repository');
    delete require.cache[repoPath];

    const savedLoad = Module._load;
    Module._load = function loadRealRepo(request, parent, isMain) {
      if (request === '../config/database') return { pool: {} };
      return originalLoad.call(this, request, parent, isMain);
    };

    let realRepo;
    try {
      realRepo = require(repoPath);
    } finally {
      Module._load = savedLoad;
    }

    const calls = [];
    const mockDb = {
      query: async (sql, params) => {
        calls.push({ sql, params });
        return { rows: [{ id: LEGACY_ORDER_ID, status: 'preparing' }] };
      },
    };

    await realRepo.findOrderForUpdate(LEGACY_ORDER_ID, mockDb);
    await realRepo.assignShopperToOrder(LEGACY_ORDER_ID, SHOPPER_1_ID, ADMIN_ID, mockDb);

    assert.equal(calls.length, 2);
    assert.match(calls[0].sql, /FOR UPDATE/i);
    assert.deepEqual(calls[0].params, [LEGACY_ORDER_ID]);

    assert.match(calls[1].sql, /CASE\s+WHEN\s+status\s*=\s*'pending'\s+THEN\s+'preparing'\s+ELSE\s+status\s+END/i);
    assert.match(calls[1].sql, /status\s+NOT\s+IN\s*\('completed',\s*'delivered',\s*'cancelled'\)/i);
    assert.doesNotMatch(calls[1].sql, /delivery_fee|total_amount|subtotal/i);
    assert.deepEqual(calls[1].params, [LEGACY_ORDER_ID, SHOPPER_1_ID, ADMIN_ID]);
  });
});
