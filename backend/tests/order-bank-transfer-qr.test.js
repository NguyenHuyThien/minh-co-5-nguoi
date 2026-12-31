// order-bank-transfer-qr.test.js
// Kiểm thử đơn vị + tích hợp cô lập cho QR ngân hàng phương án 2 (fixture trong bộ nhớ, không dùng STK thật/DB thật/.env):
// - Tạo chuỗi VietQR EMVCo & kiểm tra CRC-16, ràng buộc BIN/STK/số tiền/mã đối soát duy nhất.
// - POST /api/orders: mặc định 'cash' khi bỏ trống (tương thích ngược), 'bank_transfer' dùng tổng chính thức từ backend
//   + cấu hình tài khoản nhận giả + mã đối soát duy nhất; chặn 'momo', thiếu cấu hình (503), số tiền lẻ (400).
// - PATCH /api/orders/:id/payment/confirm: BQL active đa chợ xác nhận thủ công, hỗ trợ cả 'pending' và 'unpaid',
//   chặn sai role (401/403), chặn xác nhận lặp đồng thời (1x200, 1x409), chặn đơn cash/cancelled/failed/refunded.
// - PATCH /api/orders/:id/assign: BẮT BUỘC chặn phân công đơn QR trước khi paid trong cùng transaction khóa dòng,
//   sau khi paid cho phép phân công và vẫn giữ kiểm tra shopper cùng chợ; đơn tiền mặt giữ nguyên hồi quy.
// - PATCH /api/orders/:id/status: ngăn bypass mọi trạng thái cho đơn QR chưa paid; delivered chỉ tự đánh paid cho cash.
// - PATCH /api/orders/:id/cancel & /status cancelled: khách hủy được đơn QR chưa paid nhưng bị chặn 409 nếu QR đã paid;
//   BQL vẫn hủy thủ công được đơn QR đã paid và hoàn tồn kho.
// - Kiểm tra SQL thực tế của order.repository.js.

const { describe, it, before, beforeEach, after } = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');

const {
  generatePaymentReference,
  buildVietQrPayload,
  verifyVietQrCrc,
  buildBankTransferInfo,
  normalizeBankTransferConfig,
  PAYMENT_REFERENCE_REGEX,
} = require('../src/utils/vietqr');

const MARKET_1 = '11111111-1111-4111-8111-111111111111';
const MARKET_2 = '22222222-2222-4222-8222-222222222222';
const STALL_1 = '31111111-1111-4111-8111-111111111111';
const STALL_2 = '32222222-2222-4222-8222-222222222222';
const PRODUCT_1 = '41111111-1111-4111-8111-111111111111';
const PRODUCT_2 = '42222222-2222-4222-8222-222222222222';
const PRODUCT_FRACTIONAL = '43333333-3333-4333-8333-333333333333';

const ADMIN_ID = 'a0000000-0000-4000-8000-000000000001';
const LOCKED_ADMIN_ID = 'a0000000-0000-4000-8000-000000000002';
const CUSTOMER_ID = 'c0000000-0000-4000-8000-000000000001';
const MERCHANT_ID = 'd0000000-0000-4000-8000-000000000001';
const SHOPPER_M1_ID = 'e0000000-0000-4000-8000-000000000001';
const SHOPPER_M2_ID = 'e0000000-0000-4000-8000-000000000002';

const FAKE_BANK_ENV = {
  BANK_QR_BANK_BIN: '970436',
  BANK_QR_BANK_CODE: 'TESTBANK',
  BANK_QR_BANK_NAME: 'Ngan hang Thu nghiem',
  BANK_QR_ACCOUNT_NO: '000123456789',
  BANK_QR_ACCOUNT_NAME: 'BQL CHO THU NGHIEM',
};

const users = {
  admin: { id: ADMIN_ID, role: 'admin', status: 'active', full_name: 'Admin Da Cho', market_id: MARKET_1 },
  lockedAdmin: { id: LOCKED_ADMIN_ID, role: 'admin', status: 'locked', full_name: 'Admin Khoa' },
  customer: { id: CUSTOMER_ID, role: 'customer', status: 'active', full_name: 'Khach Hang Thu' },
  merchant: { id: MERCHANT_ID, role: 'merchant', status: 'active', full_name: 'Tieu Thuong Thu' },
  shopperM1: { id: SHOPPER_M1_ID, role: 'shopper', status: 'active', full_name: 'Shopper Cho 1', market_id: MARKET_1 },
  shopperM2: { id: SHOPPER_M2_ID, role: 'shopper', status: 'active', full_name: 'Shopper Cho 2', market_id: MARKET_2 },
};

let state;
let txSeq = 0;
let orderSeq = 0;
let lockDelayMs = 0;
let rowLockTail = Promise.resolve();
let savedBankEnv = {};

function clone(v) {
  return JSON.parse(JSON.stringify(v));
}

function setFakeBankEnv(enabled) {
  for (const key of Object.keys(FAKE_BANK_ENV)) {
    if (enabled) {
      process.env[key] = FAKE_BANK_ENV[key];
    } else {
      delete process.env[key];
    }
  }
}

function resetState() {
  txSeq = 0;
  orderSeq = 0;
  lockDelayMs = 0;
  rowLockTail = Promise.resolve();
  setFakeBankEnv(true);

  state = {
    markets: {
      [MARKET_1]: { id: MARKET_1, name: 'Chợ Bến Thành', address: 'Quận 1', status: 'active' },
      [MARKET_2]: { id: MARKET_2, name: 'Chợ Tân Định', address: 'Quận 1', status: 'active' },
    },
    stalls: {
      [STALL_1]: { id: STALL_1, market_id: MARKET_1, area_id: null, stall_code: 'A01', name: 'Sạp Rau A01', status: 'approved' },
      [STALL_2]: { id: STALL_2, market_id: MARKET_2, area_id: null, stall_code: 'B01', name: 'Sạp Thịt B01', status: 'approved' },
    },
    products: {
      [PRODUCT_1]: { id: PRODUCT_1, stall_id: STALL_1, name: 'Rau muống', price: '25000.00', unit: 'bó', stock_quantity: 20, is_in_stock: true, status: 'approved' },
      [PRODUCT_2]: { id: PRODUCT_2, stall_id: STALL_2, name: 'Thịt heo', price: '65000.00', unit: 'kg', stock_quantity: 20, is_in_stock: true, status: 'approved' },
      [PRODUCT_FRACTIONAL]: { id: PRODUCT_FRACTIONAL, stall_id: STALL_1, name: 'Món giá lẻ', price: '10000.50', unit: 'gói', stock_quantity: 10, is_in_stock: true, status: 'approved' },
    },
    orders: {},
    orderItems: {},
    history: {},
    txAudit: [],
  };
}

function findUserById(id) {
  return Object.values(users).find((u) => u.id === id) || null;
}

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
  findActiveShopperInMarket: async (shopperId, marketId) => {
    const user = findUserById(shopperId);
    if (!user || user.role !== 'shopper' || user.status !== 'active' || user.market_id !== marketId) {
      return null;
    }
    return { id: user.id, full_name: user.full_name, phone: null };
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
  lockMarketsForShare: async (ids) => ids.map((id) => state.markets[id]).filter(Boolean),
  lockStallsForShare: async (ids) => ids.map((id) => state.stalls[id]).filter(Boolean),
  lockProductsForUpdate: async (ids) => ids.map((id) => ({ ...state.products[id] })).filter(Boolean),
  deductProductStock: async (productId, qty) => {
    const p = state.products[productId];
    if (!p || p.stock_quantity < qty) return null;
    p.stock_quantity -= qty;
    p.is_in_stock = p.stock_quantity > 0;
    return { id: p.id, stock_quantity: p.stock_quantity, is_in_stock: p.is_in_stock };
  },
  restockProduct: async (productId, qty) => {
    const p = state.products[productId];
    p.stock_quantity += qty;
    p.is_in_stock = p.stock_quantity > 0;
    return { id: p.id, stock_quantity: p.stock_quantity, is_in_stock: p.is_in_stock };
  },
  findOrderItemsForRestock: async (orderId) => {
    const map = new Map();
    for (const item of state.orderItems[orderId] || []) {
      map.set(item.product_id, (map.get(item.product_id) || 0) + item.quantity);
    }
    return [...map.entries()].map(([product_id, quantity]) => ({ product_id, quantity }));
  },
  createOrder: async (orderData, client) => {
    if (
      orderData.paymentReference &&
      Object.values(state.orders).some((o) => o.payment_reference === orderData.paymentReference)
    ) {
      const dupErr = new Error('duplicate key value violates unique constraint "uq_orders_payment_reference"');
      dupErr.code = '23505';
      throw dupErr;
    }
    orderSeq += 1;
    const id = `88888888-8888-4888-8888-${String(orderSeq).padStart(12, '0')}`;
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
      payment_method: orderData.paymentMethod || 'cash',
      payment_reference: orderData.paymentReference || null,
      payment_confirmed_by: null,
      payment_confirmed_by_name: null,
      payment_confirmed_at: null,
      payment_confirmation_note: null,
      payment_status: orderData.paymentStatus,
      status: orderData.status,
      cancellation_reason: null,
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
        stall_code: stall.stall_code,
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
  createOrderStatusHistory: async ({ orderId, oldStatus, newStatus, changedBy, note }, client) => {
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
    state.txAudit.push({ op: 'createOrderStatusHistory', txId: client?.txId, orderId, newStatus });
    return entry;
  },
  findOrderHeaderById: async (orderId) => (state.orders[orderId] ? { ...state.orders[orderId] } : null),
  findOrderItemsByOrderId: async (orderId) => clone(state.orderItems[orderId] || []),
  findOrderStatusHistoryByOrderId: async (orderId) => clone(state.history[orderId] || []),
  findOrderForUpdate: async (orderId, client) => {
    state.txAudit.push({ op: 'findOrderForUpdate', txId: client?.txId, orderId });
    if (lockDelayMs > 0) {
      await new Promise((r) => setTimeout(r, lockDelayMs));
    }
    return state.orders[orderId] ? { ...state.orders[orderId] } : null;
  },
  assignShopperToOrder: async (orderId, shopperId, adminId, client) => {
    state.txAudit.push({ op: 'assignShopperToOrder', txId: client?.txId, orderId, shopperId });
    const order = state.orders[orderId];
    if (!order || ['completed', 'delivered', 'cancelled'].includes(order.status)) return null;
    if ((order.payment_method || 'cash') === 'bank_transfer' && order.payment_status !== 'paid') return null;
    order.shopper_id = shopperId;
    order.assigned_by = adminId;
    if (order.status === 'pending') order.status = 'preparing';
    order.updated_at = new Date().toISOString();
    return { ...order };
  },
  updateOrderStatusRow: async (orderId, newStatus, expectedStatus, client) => {
    state.txAudit.push({ op: 'updateOrderStatusRow', txId: client?.txId, orderId, newStatus });
    const order = state.orders[orderId];
    if (!order || order.status !== expectedStatus) return null;
    if ((order.payment_method || 'cash') === 'bank_transfer' && order.payment_status !== 'paid') return null;
    order.status = newStatus;
    if (
      newStatus === 'delivered' &&
      (order.payment_method || 'cash') === 'cash' &&
      ['pending', 'unpaid'].includes(order.payment_status)
    ) {
      order.payment_status = 'paid';
    }
    order.updated_at = new Date().toISOString();
    return { ...order };
  },
  cancelOrderRow: async (orderId, reason, client) => {
    state.txAudit.push({ op: 'cancelOrderRow', txId: client?.txId, orderId });
    const order = state.orders[orderId];
    if (!order || ['delivered', 'completed', 'cancelled'].includes(order.status)) return null;
    order.status = 'cancelled';
    order.cancellation_reason = reason;
    order.updated_at = new Date().toISOString();
    return { ...order };
  },
  confirmOrderPaymentRow: async (orderId, adminId, note, client) => {
    state.txAudit.push({ op: 'confirmOrderPaymentRow', txId: client?.txId, orderId, adminId });
    const order = state.orders[orderId];
    if (
      !order ||
      order.payment_method !== 'bank_transfer' ||
      !['pending', 'unpaid'].includes(order.payment_status) ||
      order.status === 'cancelled'
    ) {
      return null;
    }
    const admin = findUserById(adminId);
    order.payment_status = 'paid';
    order.payment_confirmed_by = adminId;
    order.payment_confirmed_by_name = admin ? admin.full_name : null;
    order.payment_confirmed_at = new Date().toISOString();
    order.payment_confirmation_note = note || null;
    order.updated_at = order.payment_confirmed_at;
    return { ...order };
  },
};

function createStubExpress() {
  return {
    Router() {
      const routes = [];
      return {
        routes,
        get(routePath, ...handlers) { routes.push({ method: 'GET', path: routePath, handlers }); },
        post(routePath, ...handlers) { routes.push({ method: 'POST', path: routePath, handlers }); },
        patch(routePath, ...handlers) { routes.push({ method: 'PATCH', path: routePath, handlers }); },
      };
    },
  };
}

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
process.env.DATABASE_URL = process.env.DATABASE_URL || 'postgresql://u:p@127.0.0.1:5432/choapp_test';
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

async function callOrderRoute(method, rawUrl, { userKey, body } = {}) {
  const urlObj = new URL(rawUrl, 'http://localhost');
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
  if (!matched) return { status: 404, json: { error: 'Not Found' } };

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
    status(code) { statusCode = code; return this; },
    json(payload) { jsonPayload = payload; this.headersSent = true; return this; },
  };

  let idx = 0;
  async function runNext(err) {
    if (err) { errorMiddleware(err, req, res, () => {}); return; }
    if (idx >= matched.handlers.length || res.headersSent) return;
    const fn = matched.handlers[idx++];
    let nextCalled = false;
    let nextErr;
    const next = (e) => { nextCalled = true; nextErr = e; };
    try { await fn(req, res, next); } catch (caught) { nextCalled = true; nextErr = caught; }
    if (nextCalled) await runNext(nextErr);
  }
  await runNext();
  return { status: statusCode, json: jsonPayload };
}

describe('QR ngân hàng phương án 2 — VietQR, cấu hình, phân quyền, chống lặp & tương thích tiền mặt', () => {
  before(() => {
    for (const key of Object.keys(FAKE_BANK_ENV)) {
      savedBankEnv[key] = process.env[key];
    }
    resetState();
  });

  beforeEach(() => {
    resetState();
  });

  after(() => {
    Module._load = originalLoad;
    for (const key of Object.keys(FAKE_BANK_ENV)) {
      if (savedBankEnv[key] === undefined) {
        delete process.env[key];
      } else {
        process.env[key] = savedBankEnv[key];
      }
    }
  });

  it('tiện ích VietQR tạo mã đối soát duy nhất, chuỗi EMVCo chuẩn có CRC-16 hợp lệ và chặn đầu vào sai', () => {
    const ref1 = generatePaymentReference();
    const ref2 = generatePaymentReference();
    assert.match(ref1, PAYMENT_REFERENCE_REGEX);
    assert.match(ref2, PAYMENT_REFERENCE_REGEX);
    assert.notEqual(ref1, ref2);

    const payload = buildVietQrPayload({
      bankBin: '970436',
      accountNo: '000123456789',
      amountVnd: 96000n,
      reference: ref1,
    });
    assert.equal(verifyVietQrCrc(payload), true);
    assert.equal(verifyVietQrCrc(`${payload.slice(0, -1)}0`), false);
    assert.ok(payload.includes('A000000727'));
    assert.ok(payload.includes('5303704'));
    assert.ok(payload.includes('540596000'));
    assert.ok(payload.includes(ref1));

    assert.throws(() => buildVietQrPayload({ bankBin: '123', accountNo: '000123456789', amountVnd: 10000n, reference: ref1 }));
    assert.throws(() => buildVietQrPayload({ bankBin: '970436', accountNo: '12', amountVnd: 10000n, reference: ref1 }));
    assert.throws(() => buildVietQrPayload({ bankBin: '970436', accountNo: '000123456789', amountVnd: 0n, reference: ref1 }));
    assert.throws(() => buildVietQrPayload({ bankBin: '970436', accountNo: '000123456789', amountVnd: 10000n, reference: 'BAD REF!' }));

    assert.equal(normalizeBankTransferConfig({ bankBin: '970436' }), null);
    const info = buildBankTransferInfo({
      totalAmount: '65000.00',
      paymentReference: ref1,
      bankConfig: FAKE_BANK_ENV,
    });
    assert.equal(info.amount, '65000.00');
    assert.equal(info.amount_vnd, 65000);
    assert.equal(info.transfer_content, ref1);
    assert.equal(verifyVietQrCrc(info.qr_payload), true);
  });

  it('POST /api/orders: bỏ trống paymentMethod mặc định cash ngay cả khi chưa cấu hình QR; bank_transfer sinh mã đối soát & QR theo số tiền backend', async () => {
    // 1. Khi chưa cấu hình BANK_QR_*: đơn cash vẫn tạo bình thường, đơn bank_transfer bị chặn 503 và không trừ tồn kho
    setFakeBankEnv(false);
    const stockBefore = state.products[PRODUCT_1].stock_quantity;
    const qrNoConfig = await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '10 Lê Lợi',
        paymentMethod: 'bank_transfer',
        items: [{ productId: PRODUCT_1, quantity: 2 }],
      },
    });
    assert.equal(qrNoConfig.status, 503);
    assert.equal(state.products[PRODUCT_1].stock_quantity, stockBefore);

    const cashDefault = await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '10 Lê Lợi',
        items: [{ productId: PRODUCT_1, quantity: 2 }],
      },
    });
    assert.equal(cashDefault.status, 201);
    assert.equal(cashDefault.json.data.payment_method, 'cash');
    assert.equal(cashDefault.json.data.payment_reference, null);
    assert.equal(cashDefault.json.data.bank_transfer_info, undefined);

    // 2. Bật cấu hình tài khoản giả -> tạo đơn QR trả đúng tổng tiền server (2*25.000 + 15.000 = 65.000)
    setFakeBankEnv(true);
    const qrRes = await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '20 Lê Lợi',
        paymentMethod: 'bank_transfer',
        items: [{ productId: PRODUCT_1, quantity: 2 }],
      },
    });
    assert.equal(qrRes.status, 201);
    const qrOrder = qrRes.json.data;
    assert.equal(qrOrder.payment_method, 'bank_transfer');
    assert.equal(qrOrder.payment_status, 'pending');
    assert.equal(qrOrder.total_amount, '65000.00');
    assert.match(qrOrder.payment_reference, PAYMENT_REFERENCE_REGEX);
    assert.equal(qrOrder.bank_transfer_info.amount, '65000.00');
    assert.equal(qrOrder.bank_transfer_info.amount_vnd, 65000);
    assert.equal(qrOrder.bank_transfer_info.account_no, FAKE_BANK_ENV.BANK_QR_ACCOUNT_NO);
    assert.equal(qrOrder.bank_transfer_info.transfer_content, qrOrder.payment_reference);
    assert.equal(verifyVietQrCrc(qrOrder.bank_transfer_info.qr_payload), true);

    // 3. Từ chối phương thức không hỗ trợ (momo), xung đột camel/snake, giả mạo trường hệ thống và giá lẻ với QR
    assert.equal((await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: { marketId: MARKET_1, deliveryAddress: '10 Lê Lợi', paymentMethod: 'momo', items: [{ productId: PRODUCT_1, quantity: 1 }] },
    })).status, 400);
    assert.equal((await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: { marketId: MARKET_1, deliveryAddress: '10 Lê Lợi', paymentMethod: 'cash', payment_method: 'bank_transfer', items: [{ productId: PRODUCT_1, quantity: 1 }] },
    })).status, 400);
    assert.equal((await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: { marketId: MARKET_1, deliveryAddress: '10 Lê Lợi', payment_reference: 'DCH000000000001', items: [{ productId: PRODUCT_1, quantity: 1 }] },
    })).status, 400);
    assert.equal((await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: { marketId: MARKET_1, deliveryAddress: '10 Lê Lợi', paymentMethod: 'bank_transfer', items: [{ productId: PRODUCT_FRACTIONAL, quantity: 1 }] },
    })).status, 400);
  });

  it('BẮT BUỘC chặn phân công và chặn bypass trạng thái cho đơn QR chưa paid (cả pending và unpaid)', async () => {
    const qrRes = await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '20 Lê Lợi',
        paymentMethod: 'bank_transfer',
        items: [{ productId: PRODUCT_1, quantity: 1 }],
      },
    });
    const orderId = qrRes.json.data.id;

    // 1. Chặn assign khi pending
    const assignPending = await callOrderRoute('PATCH', `/api/orders/${orderId}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_M1_ID },
    });
    assert.equal(assignPending.status, 409);
    assert.equal(state.orders[orderId].shopper_id, null);
    assert.equal(state.orders[orderId].status, 'pending');

    // 2. Chặn assign cả khi payment_status = 'unpaid' (tương thích migration 003)
    state.orders[orderId].payment_status = 'unpaid';
    const assignUnpaid = await callOrderRoute('PATCH', `/api/orders/${orderId}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_M1_ID },
    });
    assert.equal(assignUnpaid.status, 409);
    assert.equal(state.orders[orderId].shopper_id, null);

    // 3. Chặn bypass chuyển trạng thái qua PATCH /status cho đơn QR chưa trả
    const bypassConfirmed = await callOrderRoute('PATCH', `/api/orders/${orderId}/status`, {
      userKey: 'admin',
      body: { status: 'confirmed' },
    });
    assert.equal(bypassConfirmed.status, 409);
    assert.equal(state.orders[orderId].status, 'pending');
    assert.equal(state.orders[orderId].payment_status, 'unpaid');
  });

  it('BQL active đa chợ xác nhận thủ công (cả pending/unpaid), chống lặp đồng thời (1x200, 1x409), chặn sai role/cash/cancelled và sau đó cho assign đúng chợ', async () => {
    const qrM1 = (await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: { marketId: MARKET_1, deliveryAddress: '10 Q1', paymentMethod: 'bank_transfer', items: [{ productId: PRODUCT_1, quantity: 1 }] },
    })).json.data;
    const qrM2 = (await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: { marketId: MARKET_2, deliveryAddress: '20 Q1', paymentMethod: 'bank_transfer', items: [{ productId: PRODUCT_2, quantity: 1 }] },
    })).json.data;
    const cashOrder = (await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: { marketId: MARKET_1, deliveryAddress: '30 Q1', paymentMethod: 'cash', items: [{ productId: PRODUCT_1, quantity: 1 }] },
    })).json.data;

    // 1. Sai role / chưa đăng nhập / admin khóa -> 401/403
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${qrM1.id}/payment/confirm`)).status, 401);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${qrM1.id}/payment/confirm`, { userKey: 'customer' })).status, 403);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${qrM1.id}/payment/confirm`, { userKey: 'merchant' })).status, 403);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${qrM1.id}/payment/confirm`, { userKey: 'shopperM1' })).status, 403);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${qrM1.id}/payment/confirm`, { userKey: 'lockedAdmin' })).status, 403);

    // 2. Đơn cash không dùng confirm QR -> 409
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${cashOrder.id}/payment/confirm`, { userKey: 'admin' })).status, 409);

    // 3. Double confirm đồng thời trên cùng đơn QR (MARKET_1): CHỈ 1 thành công 200, 1 bị chặn 409
    lockDelayMs = 20;
    const [c1, c2] = await Promise.all([
      callOrderRoute('PATCH', `/api/orders/${qrM1.id}/payment/confirm`, { userKey: 'admin', body: { note: 'Đã đối soát sao kê lần 1' } }),
      callOrderRoute('PATCH', `/api/orders/${qrM1.id}/payment/confirm`, { userKey: 'admin', body: { note: 'Bấm nhầm lần 2' } }),
    ]);
    lockDelayMs = 0;
    assert.deepEqual([c1.status, c2.status].sort(), [200, 409]);
    const okConfirm = c1.status === 200 ? c1.json.data : c2.json.data;
    assert.equal(okConfirm.payment_status, 'paid');
    assert.equal(okConfirm.payment_confirmed_by, ADMIN_ID);
    assert.ok(okConfirm.payment_confirmed_at);
    assert.equal(okConfirm.payment_confirmation_note, 'Đã đối soát sao kê lần 1');

    // 4. Cùng BQL active xác nhận tiếp đơn QR ở MARKET_2 (đa chợ) với payment_status = 'unpaid' -> 200
    state.orders[qrM2.id].payment_status = 'unpaid';
    const m2Confirm = await callOrderRoute('PATCH', `/api/orders/${qrM2.id}/payment/confirm`, { userKey: 'admin' });
    assert.equal(m2Confirm.status, 200);
    assert.equal(m2Confirm.json.data.payment_status, 'paid');

    // 5. Sau khi paid: vẫn chặn shopper khác chợ (409), cho phép shopper cùng chợ (200 -> preparing)
    const wrongMarketAssign = await callOrderRoute('PATCH', `/api/orders/${qrM1.id}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_M2_ID },
    });
    assert.equal(wrongMarketAssign.status, 409);

    const okAssign = await callOrderRoute('PATCH', `/api/orders/${qrM1.id}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_M1_ID },
    });
    assert.equal(okAssign.status, 200);
    assert.equal(okAssign.json.data.status, 'preparing');
    assert.equal(okAssign.json.data.shopper_id, SHOPPER_M1_ID);

    // 6. Đơn đã hủy hoặc đã refunded/failed -> chặn confirm 409
    const qrToCancel = (await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: { marketId: MARKET_1, deliveryAddress: '40 Q1', paymentMethod: 'bank_transfer', items: [{ productId: PRODUCT_1, quantity: 1 }] },
    })).json.data;
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${qrToCancel.id}/cancel`, {
      userKey: 'customer',
      body: { cancelReason: 'Khách đổi ý trước khi chuyển khoản' },
    })).status, 200);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${qrToCancel.id}/payment/confirm`, { userKey: 'admin' })).status, 409);
  });

  it('Khách không tự hủy được đơn QR đã paid (cả /cancel và /status); BQL hủy thủ công được; giao hàng chỉ tự đánh paid cho tiền mặt', async () => {
    // 1. Tạo đơn QR và BQL xác nhận paid
    const stockBefore = state.products[PRODUCT_1].stock_quantity;
    const qrOrder = (await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: { marketId: MARKET_1, deliveryAddress: '50 Q1', paymentMethod: 'bank_transfer', items: [{ productId: PRODUCT_1, quantity: 3 }] },
    })).json.data;
    assert.equal(state.products[PRODUCT_1].stock_quantity, stockBefore - 3);

    assert.equal((await callOrderRoute('PATCH', `/api/orders/${qrOrder.id}/payment/confirm`, { userKey: 'admin' })).status, 200);

    // Khách cố tự hủy qua /cancel và /status -> đều bị chặn 409
    const custCancel1 = await callOrderRoute('PATCH', `/api/orders/${qrOrder.id}/cancel`, {
      userKey: 'customer',
      body: { cancelReason: 'Muốn tự hủy' },
    });
    assert.equal(custCancel1.status, 409);
    assert.equal(state.orders[qrOrder.id].status, 'pending');

    const custCancel2 = await callOrderRoute('PATCH', `/api/orders/${qrOrder.id}/status`, {
      userKey: 'customer',
      body: { status: 'cancelled', cancelReason: 'Thử hủy qua status' },
    });
    assert.equal(custCancel2.status, 409);
    assert.equal(state.orders[qrOrder.id].status, 'pending');

    // BQL hủy thủ công đơn QR đã paid -> 200, hoàn tồn kho, giữ payment_status='paid' để đối soát hoàn thủ công
    const adminCancel = await callOrderRoute('PATCH', `/api/orders/${qrOrder.id}/cancel`, {
      userKey: 'admin',
      body: { cancelReason: 'BQL hủy theo yêu cầu khách và hoàn thủ công' },
    });
    assert.equal(adminCancel.status, 200);
    assert.equal(adminCancel.json.data.status, 'cancelled');
    assert.equal(adminCancel.json.data.payment_status, 'paid');
    assert.equal(state.products[PRODUCT_1].stock_quantity, stockBefore);

    // 2. Hồi quy đơn tiền mặt: gán ngay khi chưa paid -> ready -> shopping -> delivering -> delivered tự đánh paid
    const cashOrder = (await callOrderRoute('POST', '/api/orders', {
      userKey: 'customer',
      body: { marketId: MARKET_1, deliveryAddress: '60 Q1', items: [{ productId: PRODUCT_1, quantity: 1 }] },
    })).json.data;
    assert.equal(cashOrder.payment_method, 'cash');
    assert.equal(cashOrder.payment_status, 'pending');

    assert.equal((await callOrderRoute('PATCH', `/api/orders/${cashOrder.id}/assign`, {
      userKey: 'admin',
      body: { shopperId: SHOPPER_M1_ID },
    })).status, 200);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${cashOrder.id}/status`, {
      userKey: 'admin',
      body: { status: 'ready' },
    })).status, 200);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${cashOrder.id}/status`, {
      userKey: 'shopperM1',
      body: { status: 'shopping' },
    })).status, 200);
    assert.equal((await callOrderRoute('PATCH', `/api/orders/${cashOrder.id}/status`, {
      userKey: 'shopperM1',
      body: { status: 'delivering' },
    })).status, 200);
    const deliveredCash = await callOrderRoute('PATCH', `/api/orders/${cashOrder.id}/status`, {
      userKey: 'shopperM1',
      body: { status: 'delivered' },
    });
    assert.equal(deliveredCash.status, 200);
    assert.equal(deliveredCash.json.data.status, 'delivered');
    assert.equal(deliveredCash.json.data.payment_status, 'paid');
  });

  it('xác minh SQL thực tế trong order.repository.js chặn QR chưa paid và chỉ auto-paid cho cash', async () => {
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
        return { rows: [{ id: '1', status: 'delivered', payment_status: 'paid' }] };
      },
    };

    await realRepo.findOrderForUpdate('o-1', mockDb);
    await realRepo.assignShopperToOrder('o-1', SHOPPER_M1_ID, ADMIN_ID, mockDb);
    await realRepo.updateOrderStatusRow('o-1', 'delivered', 'delivering', mockDb);
    await realRepo.confirmOrderPaymentRow('o-1', ADMIN_ID, 'ok', mockDb);

    assert.match(calls[0].sql, /payment_method/i);
    assert.match(calls[0].sql, /payment_status/i);
    assert.match(calls[0].sql, /FOR UPDATE/i);

    assert.match(calls[1].sql, /payment_method.*bank_transfer.*payment_status\s*=\s*'paid'/is);

    assert.match(calls[2].sql, /COALESCE\(payment_method,\s*'cash'\)\s*=\s*'cash'/i);
    assert.match(calls[2].sql, /payment_method.*bank_transfer.*payment_status\s*=\s*'paid'/is);

    assert.match(calls[3].sql, /payment_status\s*=\s*'paid'/i);
    assert.match(calls[3].sql, /payment_confirmed_by\s*=\s*\$2/i);
    assert.match(calls[3].sql, /payment_confirmed_at\s*=\s*NOW\(\)/i);
    assert.match(calls[3].sql, /payment_method\s*=\s*'bank_transfer'/i);
    assert.match(calls[3].sql, /payment_status\s+IN\s*\('pending',\s*'unpaid'\)/i);
    assert.match(calls[3].sql, /status\s*<>\s*'cancelled'/i);
  });

  it('error.middleware ở NODE_ENV=production chỉ công khai code BANK_TRANSFER_NOT_CONFIGURED cho 503 thiếu cấu hình QR, ẩn stack và không lộ code hệ thống/SQL hay 503 khác', async () => {
    const prevNodeEnv = process.env.NODE_ENV;
    const prevConsoleError = console.error;
    console.error = () => {};
    process.env.NODE_ENV = 'production';
    try {
      // 1. Luồng thật POST /api/orders bank_transfer thiếu BANK_QR_* dưới production -> 503 + code hợp lệ + thông báo chung, không stack, không trừ tồn kho
      setFakeBankEnv(false);
      const stockBefore = state.products[PRODUCT_1].stock_quantity;
      const qrProd503 = await callOrderRoute('POST', '/api/orders', {
        userKey: 'customer',
        body: {
          marketId: MARKET_1,
          deliveryAddress: '10 Lê Lợi',
          paymentMethod: 'bank_transfer',
          items: [{ productId: PRODUCT_1, quantity: 2 }],
        },
      });
      assert.equal(qrProd503.status, 503);
      assert.deepEqual(qrProd503.json, {
        error: 'Internal Server Error',
        code: 'BANK_TRANSFER_NOT_CONFIGURED',
      });
      assert.equal(state.products[PRODUCT_1].stock_quantity, stockBefore);

      const invokeErrorMiddleware = (err) => {
        let statusCode = 200;
        let payload = null;
        const req = { method: 'POST', originalUrl: '/api/orders' };
        const res = {
          headersSent: false,
          status(code) { statusCode = code; return this; },
          json(body) { payload = body; this.headersSent = true; return this; },
        };
        errorMiddleware(err, req, res, () => {});
        return { status: statusCode, json: payload };
      };

      // 2. 503 chung không có code -> giữ thông báo chung, không code, không stack
      const generic503Err = new Error('Upstream gateway timed out');
      generic503Err.status = 503;
      const generic503Res = invokeErrorMiddleware(generic503Err);
      assert.equal(generic503Res.status, 503);
      assert.deepEqual(generic503Res.json, { error: 'Internal Server Error' });

      // 3. 503 mang code hệ thống hoặc mã 503 khác -> không lộ code, không lộ message nội bộ
      const sys503Err = new Error('connect ECONNREFUSED postgres://u:secret@127.0.0.1:5432/choapp');
      sys503Err.status = 503;
      sys503Err.code = 'ECONNREFUSED';
      const sys503Res = invokeErrorMiddleware(sys503Err);
      assert.equal(sys503Res.status, 503);
      assert.deepEqual(sys503Res.json, { error: 'Internal Server Error' });

      const other503Err = new Error('Maintenance window');
      other503Err.status = 503;
      other503Err.code = 'SERVICE_MAINTENANCE';
      const other503Res = invokeErrorMiddleware(other503Err);
      assert.equal(other503Res.status, 503);
      assert.deepEqual(other503Res.json, { error: 'Internal Server Error' });

      // 4. Lỗi hệ thống / SQL 500 -> không lộ code SQL, không stack
      const sql500Err = new Error('duplicate key value violates unique constraint');
      sql500Err.status = 500;
      sql500Err.code = '23505';
      const sql500Res = invokeErrorMiddleware(sql500Err);
      assert.equal(sql500Res.status, 500);
      assert.deepEqual(sql500Res.json, { error: 'Internal Server Error' });

      // 5. Trạng thái khác 503 dù mang code BANK_TRANSFER_NOT_CONFIGURED -> không công khai code
      const wrongStatus500 = new Error('Unexpected failure');
      wrongStatus500.status = 500;
      wrongStatus500.code = 'BANK_TRANSFER_NOT_CONFIGURED';
      const wrongStatus500Res = invokeErrorMiddleware(wrongStatus500);
      assert.equal(wrongStatus500Res.status, 500);
      assert.deepEqual(wrongStatus500Res.json, { error: 'Internal Server Error' });

      const wrongStatus400 = new Error('Invalid request');
      wrongStatus400.status = 400;
      wrongStatus400.code = 'BANK_TRANSFER_NOT_CONFIGURED';
      const wrongStatus400Res = invokeErrorMiddleware(wrongStatus400);
      assert.equal(wrongStatus400Res.status, 400);
      assert.deepEqual(wrongStatus400Res.json, { error: 'Invalid request' });
    } finally {
      console.error = prevConsoleError;
      if (prevNodeEnv === undefined) {
        delete process.env.NODE_ENV;
      } else {
        process.env.NODE_ENV = prevNodeEnv;
      }
    }
  });
});
