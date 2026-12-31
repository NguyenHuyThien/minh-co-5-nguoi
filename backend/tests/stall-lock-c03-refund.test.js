// stall-lock-c03-refund.test.js
// Kiểm thử toàn diện C03 khóa sạp (3 ca) và ghi nhận hoàn tiền thủ công đơn QR (fixture trong bộ nhớ, không dùng .env/DB thật):
// - Ca 1: giỏ/yêu cầu chứa món sạp khóa bị chặn 409 STALL_NOT_APPROVED, không đổi tồn; bỏ món đặt lại thành công.
// - Ca 2: đơn chưa đi chợ (pending/confirmed/preparing/ready) chỉ còn món sạp khóa -> hủy, hoàn tồn 1 lần, QR paid tạo chờ hoàn đủ tổng gồm phí 15.000đ.
// - Ca 3: đơn chưa đi chợ trộn sạp khóa + sạp hoạt động -> loại riêng dòng sạp khóa giữ snapshot, hoàn tồn 1 lần, tiếp tục giao giữ nguyên phí 15.000đ, QR paid chỉ chờ hoàn tiền món bị loại; đơn cash giảm tổng cần thu, 0 khoản hoàn.
// - Đơn shopping / delivering: chỉ gắn cờ manual_review_required cho BQL rà thủ công, không tự loại/hủy/hoàn tồn/đổi tổng.
// - Mở lại sạp (locked -> approved): không hồi sinh món đã loại hay đơn đã hủy.
// - Khóa nối tiếp Sạp A rồi Sạp B: không hoàn tồn Sạp A lần 2, tổng hoàn không vượt số tiền đã thu.
// - BQL đa chợ hoàn tiền thủ công & chống xác nhận hoàn lặp đồng thời (1x200, 1x409), cập nhật payment_status='refunded' khi đơn hủy hoàn đủ 100%.
// - QR chưa xác nhận nhưng khách đã chuyển theo mã cũ:
//     * Đơn còn giao (Ca 3 giảm tổng): PATCH /payment/confirm kèm receivedAmount -> chỉ ghi nhận phần chuyển dư chờ hoàn.
//     * Đơn đã hủy (Ca 2): POST /refunds ghi nhận số thực nhận -> tạo khoản phải hoàn -> complete -> refunded.
// - Đồng thời: lockStall song song createOrder, lockStall lặp (1x200, 1x409), BQL hủy thủ công đơn QR paid.
// - Kiểm tra SQL thực tế của order.repository.js và stall.repository.js.

const { describe, it, before, beforeEach, after } = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');

const MARKET_1 = '11111111-1111-4111-8111-111111111111';
const MARKET_2 = '22222222-2222-4222-8222-222222222222';
const STALL_A = '31111111-1111-4111-8111-111111111111';
const STALL_B = '32222222-2222-4222-8222-222222222222';
const STALL_M2 = '33333333-3333-4333-8333-333333333333';
const PROD_A = '41111111-1111-4111-8111-111111111111';
const PROD_B = '42222222-2222-4222-8222-222222222222';
const PROD_M2 = '43333333-3333-4333-8333-333333333333';

const ADMIN_M1_ID = 'a0000000-0000-4000-8000-000000000001';
const ADMIN_M2_ID = 'a0000000-0000-4000-8000-000000000002';
const CUSTOMER_ID = 'c0000000-0000-4000-8000-000000000001';
const SHOPPER_M1_ID = 'e0000000-0000-4000-8000-000000000001';

const FAKE_BANK_ENV = {
  BANK_QR_BANK_BIN: '970436',
  BANK_QR_BANK_CODE: 'TESTBANK',
  BANK_QR_BANK_NAME: 'Ngan hang Thu nghiem C03',
  BANK_QR_ACCOUNT_NO: '000123456789',
  BANK_QR_ACCOUNT_NAME: 'BQL CHO THU NGHIEM',
};

const users = {
  adminM1: { id: ADMIN_M1_ID, role: 'admin', status: 'active', full_name: 'Admin Cho 1', market_id: MARKET_1 },
  adminM2: { id: ADMIN_M2_ID, role: 'admin', status: 'active', full_name: 'Admin Cho 2 (Da Cho)', market_id: MARKET_2 },
  customer: { id: CUSTOMER_ID, role: 'customer', status: 'active', full_name: 'Khach Hang C03' },
  shopperM1: { id: SHOPPER_M1_ID, role: 'shopper', status: 'active', full_name: 'Shopper Cho 1', market_id: MARKET_1 },
};

let state;
let txSeq = 0;
let orderSeq = 0;
let refundSeq = 0;
let lockDelayMs = 0;
let txQueueTail = Promise.resolve();
const savedBankEnv = {};

function clone(v) {
  return JSON.parse(JSON.stringify(v));
}

function findUserById(id) {
  return Object.values(users).find((u) => u.id === id) || null;
}

function resetState() {
  txSeq = 0;
  orderSeq = 0;
  refundSeq = 0;
  lockDelayMs = 0;
  txQueueTail = Promise.resolve();
  for (const [k, v] of Object.entries(FAKE_BANK_ENV)) {
    process.env[k] = v;
  }

  state = {
    markets: {
      [MARKET_1]: { id: MARKET_1, name: 'Chợ Thử Nghiệm C03', address: 'Quận 1', status: 'active' },
      [MARKET_2]: { id: MARKET_2, name: 'Chợ Thử Nghiệm C03 - 2', address: 'Quận 3', status: 'active' },
    },
    stalls: {
      [STALL_A]: { id: STALL_A, market_id: MARKET_1, area_id: null, stall_code: 'A01', name: 'Sạp Rau A01', owner_id: null, status: 'approved', rejection_reason: null, updated_at: new Date().toISOString() },
      [STALL_B]: { id: STALL_B, market_id: MARKET_1, area_id: null, stall_code: 'B01', name: 'Sạp Thịt B01', owner_id: null, status: 'approved', rejection_reason: null, updated_at: new Date().toISOString() },
      [STALL_M2]: { id: STALL_M2, market_id: MARKET_2, area_id: null, stall_code: 'C01', name: 'Sạp Cá C01', owner_id: null, status: 'approved', rejection_reason: null, updated_at: new Date().toISOString() },
    },
    products: {
      [PROD_A]: { id: PROD_A, stall_id: STALL_A, name: 'Rau muống', price: '20000.00', unit: 'bó', stock_quantity: 10, is_in_stock: true, status: 'approved' },
      [PROD_B]: { id: PROD_B, stall_id: STALL_B, name: 'Thịt heo', price: '60000.00', unit: 'kg', stock_quantity: 10, is_in_stock: true, status: 'approved' },
      [PROD_M2]: { id: PROD_M2, stall_id: STALL_M2, name: 'Cá thu', price: '80000.00', unit: 'kg', stock_quantity: 10, is_in_stock: true, status: 'approved' },
    },
    orders: {},
    orderItems: {},
    history: {},
    refunds: {},
  };
}

async function runSerializedTransaction(callback) {
  let release;
  const prev = txQueueTail;
  txQueueTail = new Promise((resolve) => { release = resolve; });
  await prev;

  const snapshot = clone(state);
  const client = { txId: ++txSeq };
  try {
    return await callback(client);
  } catch (err) {
    state = snapshot;
    throw err;
  } finally {
    release();
  }
}

const fakeAuthRepository = { findById: findUserById, findAuthById: findUserById };

const fakeShopperRepository = {
  findActiveShopperInMarket: async (shopperId, marketId) => {
    const u = findUserById(shopperId);
    if (!u || u.role !== 'shopper' || u.status !== 'active' || u.market_id !== marketId) return null;
    return { id: u.id, full_name: u.full_name, phone: null };
  },
};

const fakeStallRepository = {
  findAll: async () => Object.values(state.stalls).map((s) => ({ ...s })),
  findById: async (id) => (state.stalls[id] ? { ...state.stalls[id] } : null),
  lockStallForUpdate: async (id) => {
    if (lockDelayMs > 0) await new Promise((r) => setTimeout(r, lockDelayMs));
    return state.stalls[id] ? { ...state.stalls[id] } : null;
  },
  updateStatusIfCurrent: async (id, currentStatus, newStatus, options = {}) => {
    const s = state.stalls[id];
    if (!s || s.status !== currentStatus) return null;
    s.status = newStatus;
    if (newStatus === 'locked') {
      s.rejection_reason = options && options.reason ? String(options.reason).trim() : null;
    }
    s.updated_at = new Date().toISOString();
    return { ...s };
  },
};

const fakeOrderRepository = {
  withTransaction: runSerializedTransaction,
  marketExists: async (id) => Boolean(state.markets[id]),
  findProductLocationsByIds: async (ids) =>
    ids.filter((id) => state.products[id]).map((id) => {
      const p = state.products[id];
      const s = state.stalls[p.stall_id];
      return { product_id: p.id, stall_id: p.stall_id, market_id: s.market_id };
    }),
  lockMarketsForShare: async (ids) => ids.map((id) => state.markets[id]).filter(Boolean),
  lockStallsForShare: async (ids) => {
    if (lockDelayMs > 0) await new Promise((r) => setTimeout(r, lockDelayMs));
    return ids.map((id) => state.stalls[id]).filter(Boolean).map((s) => ({ ...s }));
  },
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
  createOrder: async (orderData) => {
    orderSeq += 1;
    const id = `77777777-7777-4777-8777-${String(orderSeq).padStart(12, '0')}`;
    const m = state.markets[orderData.marketId];
    const now = new Date().toISOString();
    const row = {
      id,
      market_id: orderData.marketId,
      market_name: m.name,
      market_address: m.address,
      customer_id: orderData.customerId,
      shopper_id: null,
      assigned_by: null,
      delivery_address: orderData.deliveryAddress,
      delivery_note: orderData.deliveryNote,
      delivery_slot: orderData.deliverySlot,
      subtotal: orderData.subtotal,
      delivery_fee: orderData.deliveryFee,
      total_amount: orderData.totalAmount,
      original_subtotal: null,
      original_total_amount: null,
      paid_amount: null,
      manual_review_required: false,
      manual_review_reason: null,
      manual_review_at: null,
      payment_method: orderData.paymentMethod || 'cash',
      payment_reference: orderData.paymentReference || null,
      payment_confirmed_by: null,
      payment_confirmed_by_name: null,
      payment_confirmed_at: null,
      payment_confirmation_note: null,
      payment_status: orderData.paymentStatus,
      status: orderData.status,
      cancellation_reason: null,
      created_at: now,
      updated_at: now,
    };
    state.orders[id] = row;
    state.orderItems[id] = [];
    state.history[id] = [];
    state.refunds[id] = [];
    return { ...row };
  },
  createOrderItems: async (items) => {
    for (const item of items) {
      const s = state.stalls[item.stallId];
      state.orderItems[item.orderId].push({
        id: `oi-${item.orderId.slice(-4)}-${state.orderItems[item.orderId].length + 1}`,
        order_id: item.orderId,
        market_id: item.marketId,
        product_id: item.productId,
        stall_id: item.stallId,
        stall_name: s.name,
        stall_code: s.stall_code,
        stall_status: s.status,
        product_name: item.productName,
        unit: item.unit,
        unit_price: item.unitPrice,
        quantity: item.quantity,
        note: item.note,
        line_total: item.lineTotal,
        item_status: 'active',
        excluded_at: null,
        excluded_by: null,
        excluded_reason: null,
      });
    }
    return clone(state.orderItems[items[0].orderId]);
  },
  createOrderStatusHistory: async ({ orderId, oldStatus, newStatus, changedBy, note }) => {
    const entry = {
      id: `h-${orderId.slice(-4)}-${state.history[orderId].length + 1}`,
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
  findOrderHeaderById: async (orderId) => (state.orders[orderId] ? { ...state.orders[orderId] } : null),
  findOrderItemsByOrderId: async (orderId) =>
    (state.orderItems[orderId] || []).map((i) => ({ ...i, stall_status: state.stalls[i.stall_id].status })),
  findOrderItemsForRestock: async (orderId) => {
    const map = new Map();
    for (const item of state.orderItems[orderId] || []) {
      if ((item.item_status || 'active') !== 'active') continue;
      map.set(item.product_id, (map.get(item.product_id) || 0) + item.quantity);
    }
    return [...map.entries()].sort((a, b) => a[0].localeCompare(b[0])).map(([product_id, quantity]) => ({ product_id, quantity }));
  },
  findOrderStatusHistoryByOrderId: async (orderId) => clone(state.history[orderId] || []),
  findOrderForUpdate: async (orderId) => {
    if (lockDelayMs > 0) await new Promise((r) => setTimeout(r, lockDelayMs));
    return state.orders[orderId] ? { ...state.orders[orderId] } : null;
  },
  findOpenOrdersAffectedByStallForUpdate: async (stallId, statuses) =>
    Object.values(state.orders)
      .filter((o) =>
        statuses.includes(o.status) &&
        (state.orderItems[o.id] || []).some((i) => i.stall_id === stallId && (i.item_status || 'active') === 'active')
      )
      .sort((a, b) => a.id.localeCompare(b.id))
      .map((o) => ({ ...o })),
  findActiveOrderItemsByOrderId: async (orderId) =>
    (state.orderItems[orderId] || []).filter((i) => (i.item_status || 'active') === 'active').map((i) => ({ ...i })),
  excludeOrderItemsForLockedStall: async (orderId, stallId, adminId, reason) => {
    const now = new Date().toISOString();
    const out = [];
    for (const item of state.orderItems[orderId] || []) {
      if (item.stall_id === stallId && (item.item_status || 'active') === 'active') {
        item.item_status = 'excluded_stall_locked';
        item.excluded_at = now;
        item.excluded_by = adminId;
        item.excluded_reason = reason;
        out.push({ ...item });
      }
    }
    return out;
  },
  updateOrderTotalsAfterStallLock: async (orderId, { subtotal, totalAmount, originalSubtotal, originalTotalAmount }) => {
    const o = state.orders[orderId];
    if (!o) return null;
    if (o.original_subtotal === null) o.original_subtotal = originalSubtotal;
    if (o.original_total_amount === null) o.original_total_amount = originalTotalAmount;
    o.subtotal = subtotal;
    o.total_amount = totalAmount;
    o.updated_at = new Date().toISOString();
    return { ...o };
  },
  freezeOrderOriginalAmounts: async (orderId, originalSubtotal, originalTotalAmount) => {
    const o = state.orders[orderId];
    if (!o) return null;
    if (o.original_subtotal === null) o.original_subtotal = originalSubtotal;
    if (o.original_total_amount === null) o.original_total_amount = originalTotalAmount;
    return { id: o.id };
  },
  markOrderManualReviewRequired: async (orderId, reason) => {
    const o = state.orders[orderId];
    if (!o) return null;
    o.manual_review_required = true;
    o.manual_review_reason = o.manual_review_reason ? `${o.manual_review_reason}\n${reason}` : reason;
    o.manual_review_at = o.manual_review_at || new Date().toISOString();
    o.updated_at = new Date().toISOString();
    return { ...o };
  },
  clearOrderManualReviewRequired: async (orderId) => {
    const o = state.orders[orderId];
    if (!o) return null;
    o.manual_review_required = false;
    o.updated_at = new Date().toISOString();
    return { ...o };
  },
  assignShopperToOrder: async (orderId, shopperId, adminId) => {
    const o = state.orders[orderId];
    if (!o || ['completed', 'delivered', 'cancelled'].includes(o.status)) return null;
    if ((o.payment_method || 'cash') === 'bank_transfer' && o.payment_status !== 'paid') return null;
    o.shopper_id = shopperId;
    o.assigned_by = adminId;
    if (o.status === 'pending') o.status = 'preparing';
    o.updated_at = new Date().toISOString();
    return { ...o };
  },
  updateOrderStatusRow: async (orderId, newStatus, expectedStatus) => {
    const o = state.orders[orderId];
    if (!o || o.status !== expectedStatus) return null;
    if ((o.payment_method || 'cash') === 'bank_transfer' && o.payment_status !== 'paid') return null;
    o.status = newStatus;
    if (newStatus === 'delivered' && (o.payment_method || 'cash') === 'cash' && ['pending', 'unpaid'].includes(o.payment_status)) {
      o.payment_status = 'paid';
    }
    o.updated_at = new Date().toISOString();
    return { ...o };
  },
  cancelOrderRow: async (orderId, reason) => {
    const o = state.orders[orderId];
    if (!o || ['delivered', 'completed', 'cancelled'].includes(o.status)) return null;
    o.status = 'cancelled';
    o.cancellation_reason = reason;
    o.updated_at = new Date().toISOString();
    return { ...o };
  },
  confirmOrderPaymentRow: async (orderId, adminId, note, _client, paidAmount = null) => {
    const o = state.orders[orderId];
    if (!o || o.payment_method !== 'bank_transfer' || !['pending', 'unpaid'].includes(o.payment_status) || o.status === 'cancelled') {
      return null;
    }
    const admin = findUserById(adminId);
    o.payment_status = 'paid';
    o.paid_amount = paidAmount || o.total_amount;
    o.payment_confirmed_by = adminId;
    o.payment_confirmed_by_name = admin ? admin.full_name : null;
    o.payment_confirmed_at = new Date().toISOString();
    o.payment_confirmation_note = note || null;
    o.updated_at = o.payment_confirmed_at;
    return { ...o };
  },
  recordCancelledUnconfirmedQrReceipt: async (orderId, adminId, paidAmount, note) => {
    const o = state.orders[orderId];
    if (!o || o.payment_method !== 'bank_transfer' || o.status !== 'cancelled' || !['pending', 'unpaid'].includes(o.payment_status)) {
      return null;
    }
    const admin = findUserById(adminId);
    o.payment_status = 'paid';
    o.paid_amount = paidAmount;
    o.payment_confirmed_by = adminId;
    o.payment_confirmed_by_name = admin ? admin.full_name : null;
    o.payment_confirmed_at = new Date().toISOString();
    o.payment_confirmation_note = note || o.payment_confirmation_note;
    o.updated_at = o.payment_confirmed_at;
    return { ...o };
  },
  markOrderPaymentRefunded: async (orderId) => {
    const o = state.orders[orderId];
    if (!o || o.payment_method !== 'bank_transfer' || o.status !== 'cancelled' || o.payment_status !== 'paid') return null;
    o.payment_status = 'refunded';
    o.updated_at = new Date().toISOString();
    return { ...o };
  },
  findOrderRefundsByOrderId: async (orderId) => clone(state.refunds[orderId] || []),
  findOrderRefundForUpdate: async (orderId, refundId) => {
    if (lockDelayMs > 0) await new Promise((r) => setTimeout(r, lockDelayMs));
    const found = (state.refunds[orderId] || []).find((r) => r.id === refundId);
    return found ? { ...found } : null;
  },
  createOrderRefund: async ({ orderId, marketId, refundType, triggerSource, triggerStallId, amount, idempotencyKey, reason, createdBy }) => {
    for (const list of Object.values(state.refunds)) {
      if (list.some((r) => r.idempotency_key === idempotencyKey)) {
        return null;
      }
    }
    refundSeq += 1;
    const creator = findUserById(createdBy);
    const row = {
      id: `99999999-9999-4999-8999-${String(refundSeq).padStart(12, '0')}`,
      order_id: orderId,
      market_id: marketId,
      refund_type: refundType,
      trigger_source: triggerSource,
      trigger_stall_id: triggerStallId || null,
      amount,
      status: 'pending_manual',
      idempotency_key: idempotencyKey,
      reason,
      created_by: createdBy || null,
      created_by_name: creator ? creator.full_name : null,
      created_at: new Date().toISOString(),
      completed_by: null,
      completed_by_name: null,
      completed_at: null,
      external_reference: null,
      completion_note: null,
    };
    state.refunds[orderId].push(row);
    return { ...row };
  },
  completeOrderRefundRow: async (orderId, refundId, adminId, { externalReference = null, completionNote = null } = {}) => {
    const found = (state.refunds[orderId] || []).find((r) => r.id === refundId && r.status === 'pending_manual');
    if (!found) return null;
    const completer = findUserById(adminId);
    found.status = 'completed';
    found.completed_by = adminId;
    found.completed_by_name = completer ? completer.full_name : null;
    found.completed_at = new Date().toISOString();
    found.external_reference = externalReference;
    found.completion_note = completionNote;
    return { ...found };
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
  if (!match || !users[match[1]]) {
    const err = new Error('Invalid token');
    err.status = 401;
    return next(err);
  }
  const u = users[match[1]];
  req.user = { id: u.id, role: u.role };
  return next();
}

function matchRoutePath(pattern, actualPath) {
  const p = pattern.split('/').filter(Boolean);
  const a = actualPath.split('/').filter(Boolean);
  if (p.length !== a.length) return null;
  const params = {};
  for (let i = 0; i < p.length; i += 1) {
    if (p[i].startsWith(':')) params[p[i].slice(1)] = decodeURIComponent(a[i]);
    else if (p[i] !== a[i]) return null;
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
  if (request === '../repositories/stall.repository') return fakeStallRepository;
  if (request === '../config/database') return { pool: {} };
  return originalLoad.call(this, request, parent, isMain);
};

const orderRoutes = require('../src/routes/order.routes');
const stallRoutes = require('../src/routes/stall.routes');
const errorMiddleware = require('../src/middleware/error.middleware');

async function callApi(method, rawUrl, { userKey, body } = {}) {
  const urlObj = new URL(rawUrl, 'http://localhost');
  let router;
  let subPath;
  if (urlObj.pathname.startsWith('/api/orders')) {
    router = orderRoutes;
    subPath = urlObj.pathname.slice('/api/orders'.length) || '/';
  } else if (urlObj.pathname.startsWith('/api/stalls')) {
    router = stallRoutes;
    subPath = urlObj.pathname.slice('/api/stalls'.length) || '/';
  } else {
    return { status: 404, json: { error: 'Not Found' } };
  }

  let matched = null;
  let params = {};
  for (const route of router.routes) {
    if (route.method !== method) continue;
    const m = matchRoutePath(route.path, subPath);
    if (m) { matched = route; params = m; break; }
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
    status(c) { statusCode = c; return this; },
    json(p) { jsonPayload = p; this.headersSent = true; return this; },
  };
  let idx = 0;
  async function runNext(err) {
    if (err) { errorMiddleware(err, req, res, () => {}); return; }
    if (idx >= matched.handlers.length || res.headersSent) return;
    const fn = matched.handlers[idx++];
    let called = false;
    let nextErr;
    const next = (e) => { called = true; nextErr = e; };
    try { await fn(req, res, next); } catch (e) { called = true; nextErr = e; }
    if (called) await runNext(nextErr);
  }
  await runNext();
  return { status: statusCode, json: jsonPayload };
}

describe('C03 Khóa sạp (3 ca) & Ghi nhận hoàn tiền thủ công đơn QR', () => {
  before(() => {
    for (const k of Object.keys(FAKE_BANK_ENV)) savedBankEnv[k] = process.env[k];
    resetState();
  });

  beforeEach(() => resetState());

  after(() => {
    Module._load = originalLoad;
    for (const k of Object.keys(FAKE_BANK_ENV)) {
      if (savedBankEnv[k] === undefined) delete process.env[k];
      else process.env[k] = savedBankEnv[k];
    }
  });

  it('Ca 1: khóa sạp xong -> đặt đơn chứa món sạp khóa bị chặn 409 không đổi tồn; bỏ món đặt lại sạp hoạt động thành công', async () => {
    const lockRes = await callApi('PATCH', `/api/stalls/${STALL_A}/status`, {
      userKey: 'adminM1',
      body: { status: 'locked', reason: 'Vi phạm niêm yết giá' },
    });
    assert.equal(lockRes.status, 200);
    assert.equal(lockRes.json.data.status, 'locked');
    assert.equal(state.stalls[STALL_A].rejection_reason, 'Vi phạm niêm yết giá');

    const blockedOrder = await callApi('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '10 Lê Lợi',
        paymentMethod: 'bank_transfer',
        items: [
          { productId: PROD_A, quantity: 2 },
          { productId: PROD_B, quantity: 1 },
        ],
      },
    });
    assert.equal(blockedOrder.status, 409);
    assert.equal(state.products[PROD_A].stock_quantity, 10);
    assert.equal(state.products[PROD_B].stock_quantity, 10);

    // Bỏ món thuộc Sạp A, đặt lại Sạp B -> 201 (60k + 15k = 75k)
    const okOrder = await callApi('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '10 Lê Lợi',
        paymentMethod: 'bank_transfer',
        items: [{ productId: PROD_B, quantity: 1 }],
      },
    });
    assert.equal(okOrder.status, 201);
    assert.equal(okOrder.json.data.total_amount, '75000.00');
    assert.equal(state.products[PROD_B].stock_quantity, 9);
  });

  it('Ca 2: đơn QR đã paid chỉ gồm sạp A -> khóa sạp hủy đơn, hoàn tồn 1 lần, chờ hoàn đủ 55.000đ (gồm phí); BQL đa chợ xác nhận hoàn + chống hoàn lặp; mở lại sạp không hồi sinh', async () => {
    const created = (await callApi('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '20 Lê Lợi',
        paymentMethod: 'bank_transfer',
        items: [{ productId: PROD_A, quantity: 2 }],
      },
    })).json.data;
    assert.equal(created.total_amount, '55000.00');
    assert.equal(state.products[PROD_A].stock_quantity, 8);

    assert.equal((await callApi('PATCH', `/api/orders/${created.id}/payment/confirm`, { userKey: 'adminM1' })).status, 200);
    assert.equal((await callApi('PATCH', `/api/orders/${created.id}/assign`, {
      userKey: 'adminM1',
      body: { shopperId: SHOPPER_M1_ID },
    })).status, 200);

    const lockRes = await callApi('PATCH', `/api/stalls/${STALL_A}/status`, {
      userKey: 'adminM1',
      body: { status: 'locked', reason: 'Sạp tạm dừng vệ sinh' },
    });
    assert.equal(lockRes.status, 200);
    assert.equal(lockRes.json.affected_orders_summary.auto_cancelled_count, 1);
    assert.equal(lockRes.json.affected_orders_summary.refunds_created_count, 1);

    // Tồn kho hoàn đúng 1 lần (8 -> 10), đơn hủy, khoản chờ hoàn đủ 55.000đ (gồm phí 15.000đ)
    assert.equal(state.products[PROD_A].stock_quantity, 10);
    const detailAfterLock = (await callApi('GET', `/api/orders/${created.id}`, { userKey: 'adminM2' })).json.data;
    assert.equal(detailAfterLock.status, 'cancelled');
    assert.equal(detailAfterLock.payment_status, 'paid');
    assert.equal(detailAfterLock.items[0].item_status, 'excluded_stall_locked');
    assert.equal(detailAfterLock.refunds.length, 1);
    assert.equal(detailAfterLock.refunds[0].refund_type, 'full');
    assert.equal(detailAfterLock.refunds[0].amount, '55000.00');
    assert.equal(detailAfterLock.refunds[0].status, 'pending_manual');

    // BQL thuộc chợ 2 (đa chợ) xác nhận hoàn thủ công đồng thời 2 lần -> chỉ 1x200, 1x409
    const refundId = detailAfterLock.refunds[0].id;
    lockDelayMs = 15;
    const [r1, r2] = await Promise.all([
      callApi('PATCH', `/api/orders/${created.id}/refunds/${refundId}/complete`, {
        userKey: 'adminM2',
        body: { externalReference: 'REF-TEST-C02-01', note: 'Đã chuyển hoàn ngoài hệ thống' },
      }),
      callApi('PATCH', `/api/orders/${created.id}/refunds/${refundId}/complete`, {
        userKey: 'adminM2',
        body: { externalReference: 'REF-TEST-C02-02', note: 'Bấm lặp' },
      }),
    ]);
    lockDelayMs = 0;
    assert.deepEqual([r1.status, r2.status].sort(), [200, 409]);

    const afterComplete = (await callApi('GET', `/api/orders/mine/${created.id}`, { userKey: 'customer' })).json.data;
    assert.equal(afterComplete.payment_status, 'refunded');
    assert.equal(afterComplete.refunds[0].status, 'completed');
    assert.equal(afterComplete.refunds[0].external_reference, 'REF-TEST-C02-01');
    assert.equal(afterComplete.refund_summary.completed_amount, '55000.00');

    // Mở lại sạp A -> KHÔNG hồi sinh đơn đã hủy hay món đã loại, không đổi tồn kho
    const unlockRes = await callApi('PATCH', `/api/stalls/${STALL_A}/status`, {
      userKey: 'adminM1',
      body: { status: 'approved' },
    });
    assert.equal(unlockRes.status, 200);
    const afterUnlock = (await callApi('GET', `/api/orders/${created.id}`, { userKey: 'adminM1' })).json.data;
    assert.equal(afterUnlock.status, 'cancelled');
    assert.equal(afterUnlock.items[0].item_status, 'excluded_stall_locked');
    assert.equal(state.products[PROD_A].stock_quantity, 10);
  });

  it('Ca 3 (QR paid + Cash): loại riêng món sạp A giữ snapshot & phí 15.000đ, mở sạp không hồi sinh, khóa tiếp sạp B không hoàn tồn lặp', async () => {
    // Đơn 1: QR paid gồm A (40k) + B (60k) + phí 15k = 115k
    const qrOrder = (await callApi('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '30 Lê Lợi',
        paymentMethod: 'bank_transfer',
        items: [
          { productId: PROD_A, quantity: 2 },
          { productId: PROD_B, quantity: 1 },
        ],
      },
    })).json.data;
    assert.equal(qrOrder.total_amount, '115000.00');
    assert.equal((await callApi('PATCH', `/api/orders/${qrOrder.id}/payment/confirm`, { userKey: 'adminM1' })).status, 200);
    assert.equal((await callApi('PATCH', `/api/orders/${qrOrder.id}/assign`, {
      userKey: 'adminM1',
      body: { shopperId: SHOPPER_M1_ID },
    })).status, 200);

    // Đơn 2: Cash gồm A (20k) + B (60k) + phí 15k = 95k
    const cashOrder = (await callApi('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '31 Lê Lợi',
        items: [
          { productId: PROD_A, quantity: 1 },
          { productId: PROD_B, quantity: 1 },
        ],
      },
    })).json.data;
    assert.equal(cashOrder.total_amount, '95000.00');
    assert.equal(state.products[PROD_A].stock_quantity, 7);
    assert.equal(state.products[PROD_B].stock_quantity, 8);

    // BQL khóa Sạp A -> cả 2 đơn đều xử lý Ca 3
    const lockA = await callApi('PATCH', `/api/stalls/${STALL_A}/status`, {
      userKey: 'adminM1',
      body: { status: 'locked', reason: 'Khóa Sạp A Ca 3' },
    });
    assert.equal(lockA.status, 200);
    assert.equal(lockA.json.affected_orders_summary.auto_adjusted_count, 2);
    assert.equal(lockA.json.affected_orders_summary.refunds_created_count, 1);

    // Tồn A hoàn đúng 2+1=3 (7 -> 10), tồn B giữ nguyên 8
    assert.equal(state.products[PROD_A].stock_quantity, 10);
    assert.equal(state.products[PROD_B].stock_quantity, 8);

    const qrDetail = (await callApi('GET', `/api/orders/${qrOrder.id}`, { userKey: 'adminM1' })).json.data;
    assert.equal(qrDetail.status, 'preparing');
    assert.equal(qrDetail.subtotal, '60000.00');
    assert.equal(qrDetail.delivery_fee, '15000.00');
    assert.equal(qrDetail.total_amount, '75000.00');
    assert.equal(qrDetail.original_total_amount, '115000.00');
    assert.equal(qrDetail.items.length, 2); // Giữ nguyên snapshot cả 2 dòng!
    assert.equal(qrDetail.items.find((i) => i.stall_id === STALL_A).item_status, 'excluded_stall_locked');
    assert.equal(qrDetail.items.find((i) => i.stall_id === STALL_B).item_status, 'active');
    assert.equal(qrDetail.refunds.length, 1);
    assert.equal(qrDetail.refunds[0].refund_type, 'partial');
    assert.equal(qrDetail.refunds[0].amount, '40000.00'); // Chỉ tiền món Sạp A, giữ nguyên phí 15k!

    const cashDetail = (await callApi('GET', `/api/orders/${cashOrder.id}`, { userKey: 'adminM1' })).json.data;
    assert.equal(cashDetail.status, 'pending');
    assert.equal(cashDetail.subtotal, '60000.00');
    assert.equal(cashDetail.delivery_fee, '15000.00');
    assert.equal(cashDetail.total_amount, '75000.00');
    assert.equal(cashDetail.refunds.length, 0);

    // Mở khóa Sạp A -> KHÔNG hồi sinh dòng đã loại
    assert.equal((await callApi('PATCH', `/api/stalls/${STALL_A}/status`, { userKey: 'adminM1', body: { status: 'approved' } })).status, 200);
    const qrAfterUnlock = (await callApi('GET', `/api/orders/${qrOrder.id}`, { userKey: 'adminM1' })).json.data;
    assert.equal(qrAfterUnlock.items.find((i) => i.stall_id === STALL_A).item_status, 'excluded_stall_locked');
    assert.equal(qrAfterUnlock.total_amount, '75000.00');

    // Khóa tiếp Sạp B khi chưa đi chợ -> đơn QR chuyển Ca 2 hủy, hoàn nốt 75k (tổng 40k + 75k = 115k), tồn A KHÔNG hoàn lần 2!
    const lockB = await callApi('PATCH', `/api/stalls/${STALL_B}/status`, {
      userKey: 'adminM1',
      body: { status: 'locked', reason: 'Khóa Sạp B' },
    });
    assert.equal(lockB.status, 200);
    assert.equal(state.products[PROD_A].stock_quantity, 10); // Không hoàn lặp!
    assert.equal(state.products[PROD_B].stock_quantity, 10); // Hoàn đúng 2 (1+1)

    const qrFinal = (await callApi('GET', `/api/orders/${qrOrder.id}`, { userKey: 'adminM1' })).json.data;
    assert.equal(qrFinal.status, 'cancelled');
    assert.equal(qrFinal.refunds.length, 2);
    assert.equal(qrFinal.refund_summary.pending_amount, '115000.00');
  });

  it('Đơn đã bắt đầu đi chợ (shopping) hoặc đang giao (delivering): chỉ gắn cờ BQL rà thủ công, KHÔNG tự loại/hủy/hoàn tồn/đổi tổng', async () => {
    const order = (await callApi('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '40 Lê Lợi',
        paymentMethod: 'bank_transfer',
        items: [
          { productId: PROD_A, quantity: 2 },
          { productId: PROD_B, quantity: 1 },
        ],
      },
    })).json.data;
    assert.equal((await callApi('PATCH', `/api/orders/${order.id}/payment/confirm`, { userKey: 'adminM1' })).status, 200);
    assert.equal((await callApi('PATCH', `/api/orders/${order.id}/assign`, { userKey: 'adminM1', body: { shopperId: SHOPPER_M1_ID } })).status, 200);
    assert.equal((await callApi('PATCH', `/api/orders/${order.id}/status`, { userKey: 'adminM1', body: { status: 'ready' } })).status, 200);
    assert.equal((await callApi('PATCH', `/api/orders/${order.id}/status`, { userKey: 'shopperM1', body: { status: 'shopping' } })).status, 200);

    const stockABeforeLock = state.products[PROD_A].stock_quantity;
    const lockRes = await callApi('PATCH', `/api/stalls/${STALL_A}/status`, {
      userKey: 'adminM1',
      body: { status: 'locked', reason: 'Khóa giữa lúc đang đi chợ' },
    });
    assert.equal(lockRes.status, 200);
    assert.equal(lockRes.json.affected_orders_summary.manual_review_count, 1);
    assert.equal(lockRes.json.affected_orders_summary.auto_cancelled_count, 0);
    assert.equal(lockRes.json.affected_orders_summary.auto_adjusted_count, 0);

    const detail = (await callApi('GET', `/api/orders/${order.id}`, { userKey: 'adminM1' })).json.data;
    assert.equal(detail.status, 'shopping');
    assert.equal(detail.total_amount, '115000.00');
    assert.equal(detail.manual_review_required, true);
    assert.equal(detail.items.every((i) => i.item_status === 'active'), true);
    assert.equal(detail.refunds.length, 0);
    assert.equal(state.products[PROD_A].stock_quantity, stockABeforeLock); // Không hoàn tồn!

    // Shopper vẫn giao được phần hàng đã mua -> delivering -> delivered
    assert.equal((await callApi('PATCH', `/api/orders/${order.id}/status`, { userKey: 'shopperM1', body: { status: 'delivering' } })).status, 200);
    assert.equal((await callApi('PATCH', `/api/orders/${order.id}/status`, { userKey: 'shopperM1', body: { status: 'delivered' } })).status, 200);
  });

  it('QR chưa xác nhận nhưng khách đã chuyển theo mã cũ: (a) Ca 3 còn giao -> ghi phần chuyển dư; (b) Ca 2 đã hủy -> ghi số thực nhận chờ hoàn', async () => {
    // (a) Ca 3: đơn QR pending 115k (A 40k + B 60k + 15k) -> khóa A -> còn 75k -> BQL đối soát sao kê thấy khách đã chuyển 115k
    const orderPartial = (await callApi('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '50 Lê Lợi',
        paymentMethod: 'bank_transfer',
        items: [
          { productId: PROD_A, quantity: 2 },
          { productId: PROD_B, quantity: 1 },
        ],
      },
    })).json.data;

    // (b) Ca 2: đơn QR pending 55k (chỉ A 40k + 15k) -> khóa A -> hủy đơn khi chưa paid
    const orderCancelled = (await callApi('POST', '/api/orders', {
      userKey: 'customer',
      body: {
        marketId: MARKET_1,
        deliveryAddress: '51 Lê Lợi',
        paymentMethod: 'bank_transfer',
        items: [{ productId: PROD_A, quantity: 2 }],
      },
    })).json.data;

    assert.equal((await callApi('PATCH', `/api/stalls/${STALL_A}/status`, {
      userKey: 'adminM1',
      body: { status: 'locked', reason: 'Khóa A khi QR chưa xác nhận' },
    })).status, 200);

    // Xử lý (a): BQL xác nhận đã nhận thực tế 115.000đ trên đơn còn giao 75.000đ -> tự ghi chờ hoàn đúng phần dư 40.000đ
    const underpaid = await callApi('PATCH', `/api/orders/${orderPartial.id}/payment/confirm`, {
      userKey: 'adminM1',
      body: { receivedAmount: 70000, note: 'Thiếu tiền' },
    });
    assert.equal(underpaid.status, 400);

    const confirmOverpay = await callApi('PATCH', `/api/orders/${orderPartial.id}/payment/confirm`, {
      userKey: 'adminM1',
      body: { receivedAmount: 115000, note: 'Khách đã chuyển theo QR cũ 115k' },
    });
    assert.equal(confirmOverpay.status, 200);
    assert.equal(confirmOverpay.json.data.payment_status, 'paid');
    assert.equal(confirmOverpay.json.data.paid_amount, '115000.00');
    assert.equal(confirmOverpay.json.data.refunds.length, 1);
    assert.equal(confirmOverpay.json.data.refunds[0].trigger_source, 'qr_overpayment_after_adjustment');
    assert.equal(confirmOverpay.json.data.refunds[0].amount, '40000.00');

    // Xử lý (b): Đơn hủy chưa paid nhưng khách đã chuyển 55k -> BQL ghi nhận số thực nhận 55k chờ hoàn -> hoàn thành -> refunded
    const recordUnconfirmed = await callApi('POST', `/api/orders/${orderCancelled.id}/refunds`, {
      userKey: 'adminM2',
      body: { amount: 55000, reason: 'Đối soát sao kê thấy khách chuyển 55k trước khi hủy' },
    });
    assert.equal(recordUnconfirmed.status, 201);
    assert.equal(recordUnconfirmed.json.data.paid_amount, '55000.00');
    assert.equal(recordUnconfirmed.json.refund.trigger_source, 'cancelled_qr_unconfirmed_transfer');
    assert.equal(recordUnconfirmed.json.refund.amount, '55000.00');

    // Ghi lặp lần 2 -> bị chặn 409 vượt số đã thu
    const dupRecord = await callApi('POST', `/api/orders/${orderCancelled.id}/refunds`, {
      userKey: 'adminM2',
      body: { amount: 55000, reason: 'Ghi nhầm lần 2' },
    });
    assert.equal(dupRecord.status, 409);

    const completeUnconfirmed = await callApi('PATCH', `/api/orders/${orderCancelled.id}/refunds/${recordUnconfirmed.json.refund.id}/complete`, {
      userKey: 'adminM2',
      body: { externalReference: 'REF-OLD-QR-55K' },
    });
    assert.equal(completeUnconfirmed.status, 200);
    assert.equal(completeUnconfirmed.json.data.payment_status, 'refunded');
  });

  it('Đồng thời lockStall vs createOrder và lockStall lặp + kiểm tra SQL thực tế chống hoàn tồn lặp', async () => {
    lockDelayMs = 15;
    const [lock1, lock2, createRace] = await Promise.all([
      callApi('PATCH', `/api/stalls/${STALL_A}/status`, { userKey: 'adminM1', body: { status: 'locked', reason: 'Lock race 1' } }),
      callApi('PATCH', `/api/stalls/${STALL_A}/status`, { userKey: 'adminM1', body: { status: 'locked', reason: 'Lock race 2' } }),
      callApi('POST', '/api/orders', {
        userKey: 'customer',
        body: {
          marketId: MARKET_1,
          deliveryAddress: '60 Lê Lợi',
          paymentMethod: 'bank_transfer',
          items: [{ productId: PROD_A, quantity: 2 }],
        },
      }),
    ]);
    lockDelayMs = 0;

    assert.deepEqual([lock1.status, lock2.status].sort(), [200, 409]);
    // Đơn tạo song song hoặc bị chặn 409 hoặc tạo trước rồi bị Ca 2 hủy sạch -> tồn kho luôn nhất quán về 10
    assert.ok([201, 409].includes(createRace.status));
    assert.equal(state.products[PROD_A].stock_quantity, 10);

    // Kiểm tra SQL thực tế trong order.repository.js và stall.repository.js
    const orderRepoPath = require.resolve('../src/repositories/order.repository');
    const stallRepoPath = require.resolve('../src/repositories/stall.repository');
    delete require.cache[orderRepoPath];
    delete require.cache[stallRepoPath];
    const savedLoad = Module._load;
    Module._load = function loadReal(req, parent, isMain) {
      if (req === '../config/database') return { pool: {} };
      return originalLoad.call(this, req, parent, isMain);
    };
    let realOrderRepo;
    let realStallRepo;
    try {
      realOrderRepo = require(orderRepoPath);
      realStallRepo = require(stallRepoPath);
    } finally {
      Module._load = savedLoad;
    }

    const sqlCalls = [];
    const mockDb = {
      query: async (sql, params) => {
        sqlCalls.push({ sql, params });
        return { rows: [{ id: '1' }] };
      },
    };
    await realStallRepo.lockStallForUpdate(STALL_A, mockDb);
    await realStallRepo.updateStatusIfCurrent(STALL_A, 'approved', 'locked', { reason: 'Lý do' }, mockDb);
    await realOrderRepo.findOrderItemsForRestock('o-1', mockDb);
    await realOrderRepo.excludeOrderItemsForLockedStall('o-1', STALL_A, ADMIN_M1_ID, 'Lý do', mockDb);
    await realOrderRepo.createOrderRefund({
      orderId: 'o-1', marketId: MARKET_1, refundType: 'partial', triggerSource: 'stall_locked_partial',
      amount: '40000.00', idempotencyKey: 'k1', reason: 'r1', createdBy: ADMIN_M1_ID,
    }, mockDb);
    await realOrderRepo.completeOrderRefundRow('o-1', 'r-1', ADMIN_M1_ID, { externalReference: 'REF-1' }, mockDb);

    assert.match(sqlCalls[0].sql, /FROM stalls[\s\S]*FOR UPDATE/i);
    assert.match(sqlCalls[1].sql, /rejection_reason = CASE/i);
    assert.match(sqlCalls[2].sql, /COALESCE\(item_status,\s*'active'\)\s*=\s*'active'/i);
    assert.match(sqlCalls[3].sql, /item_status = 'excluded_stall_locked'/i);
    assert.match(sqlCalls[4].sql, /ON CONFLICT \(idempotency_key\) DO NOTHING/i);
    assert.match(sqlCalls[5].sql, /status = 'pending_manual'/i);
  });
});
