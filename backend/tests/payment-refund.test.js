// payment-refund.test.js
// Kiểm thử toàn diện tích hợp thanh toán QR VietQR, xác nhận thanh toán, hoàn tiền thủ công,
// khóa sạp đơn nhiều sạp, chính sách shopping/delivering, hoàn tồn kho chống trùng và rollback transaction.

const { describe, it, before, beforeEach, after } = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');
const fs = require('node:fs');
const path = require('node:path');
const t = require('./helpers/test-env');

t.setupEnv();

const {
  PAYMENT_REFERENCE_REGEX,
  generatePaymentReference,
  buildVietQrPayload,
  verifyVietQrCrc,
  normalizeBankTransferConfig,
  buildBankTransferInfo,
} = require('../src/utils/vietqr');
const { generateToken } = require('../src/utils/jwt');

const MARKET_1 = '11111111-1111-4111-8111-111111111111';
const STALL_A = '21000000-0000-4000-8000-00000000000a';
const STALL_B = '21000000-0000-4000-8000-00000000000b';
const PROD_A = '31000000-0000-4000-8000-00000000000a';
const PROD_B = '31000000-0000-4000-8000-00000000000b';

const FAKE_BANK_ENV = {
  BANK_QR_BANK_BIN: '970436',
  BANK_QR_BANK_CODE: 'TESTBANK',
  BANK_QR_BANK_NAME: 'Ngan hang Thu nghiem',
  BANK_QR_ACCOUNT_NO: '000123456789',
  BANK_QR_ACCOUNT_NAME: 'BQL CHO THU NGHIEM',
};

const users = {
  admin1: { id: 'a1000000-0000-4000-8000-000000000001', role: 'admin', status: 'active', full_name: 'Admin 1', phone: '0900000001' },
  admin2: { id: 'a1000000-0000-4000-8000-000000000002', role: 'admin', status: 'active', full_name: 'Admin 2', phone: '0900000002' },
  lockedAdmin: { id: 'a1000000-0000-4000-8000-000000000003', role: 'admin', status: 'locked', full_name: 'Admin Khoa', phone: '0900000003' },
  customer: { id: 'c1000000-0000-4000-8000-000000000001', role: 'customer', status: 'active', full_name: 'Khach Hang', phone: '0901000001' },
  otherCustomer: { id: 'c1000000-0000-4000-8000-000000000002', role: 'customer', status: 'active', full_name: 'Khach Khac', phone: '0901000002' },
  merchantA: { id: 'd1000000-0000-4000-8000-000000000001', role: 'merchant', status: 'active', full_name: 'Chu Sap A', phone: '0902000001' },
  merchantB: { id: 'd1000000-0000-4000-8000-000000000002', role: 'merchant', status: 'active', full_name: 'Chu Sap B', phone: '0902000002' },
  shopper: { id: 'e1000000-0000-4000-8000-000000000001', role: 'shopper', status: 'active', full_name: 'Shopper 1', phone: '0903000001', market_id: MARKET_1 },
  otherShopper: { id: 'e1000000-0000-4000-8000-000000000002', role: 'shopper', status: 'active', full_name: 'Shopper 2', phone: '0903000002', market_id: MARKET_1 },
};

let state;
let seq;
let failOnNextRefundInsert;
let failOnNextLockHistory;
let failOnNextRestock;
let failOnNextRestoreMark;

// Sinh UUID giả hợp lệ tăng dần cho các bản ghi trong bộ test
function nextUuid(prefix = '81000000') {
  seq += 1;
  return `${prefix}-0000-4000-8000-${String(seq).padStart(12, '0')}`;
}

// Thiết lập biến môi trường tài khoản nhận chuyển khoản QR giả lập
function setFakeBankEnv(enabled) {
  for (const [k, v] of Object.entries(FAKE_BANK_ENV)) {
    if (enabled) {
      process.env[k] = v;
    } else {
      delete process.env[k];
    }
  }
}

// Tạo JWT cho tài khoản giả lập trong bộ test
function tokenFor(key) {
  return generateToken({ id: users[key].id, role: users[key].role });
}

// Tìm user giả lập theo ID
function findUser(id) {
  return Object.values(users).find((u) => u.id === id) || null;
}

// Khởi tạo lại trạng thái dữ liệu mô phỏng trước mỗi test
function resetState() {
  seq = 0;
  failOnNextRefundInsert = false;
  failOnNextLockHistory = false;
  failOnNextRestock = false;
  failOnNextRestoreMark = false;
  setFakeBankEnv(true);
  state = {
    markets: {
      [MARKET_1]: { id: MARKET_1, name: 'Chợ Bến Thành', address: 'Q1, TP.HCM', status: 'active' },
    },
    stalls: {
      [STALL_A]: {
        id: STALL_A,
        market_id: MARKET_1,
        area_id: 'f1000000-0000-4000-8000-000000000001',
        area_name: 'Khu A',
        stall_code: 'A01',
        name: 'Sạp Thịt A01',
        owner_id: users.merchantA.id,
        status: 'approved',
        rejection_reason: null,
        updated_at: '2026-12-30T00:00:00.000Z',
      },
      [STALL_B]: {
        id: STALL_B,
        market_id: MARKET_1,
        area_id: 'f1000000-0000-4000-8000-000000000002',
        area_name: 'Khu B',
        stall_code: 'B02',
        name: 'Sạp Rau B02',
        owner_id: users.merchantB.id,
        status: 'approved',
        rejection_reason: null,
        updated_at: '2026-12-30T00:00:00.000Z',
      },
    },
    products: {
      [PROD_A]: {
        id: PROD_A,
        stall_id: STALL_A,
        market_id: MARKET_1,
        name: 'Thịt ba rọi',
        unit: 'kg',
        price: '100000.00',
        image_url: null,
        stock_quantity: 20,
        is_in_stock: true,
        status: 'approved',
      },
      [PROD_B]: {
        id: PROD_B,
        stall_id: STALL_B,
        market_id: MARKET_1,
        name: 'Rau muống',
        unit: 'bó',
        price: '25000.00',
        image_url: null,
        stock_quantity: 30,
        is_in_stock: true,
        status: 'approved',
      },
    },
    orders: {},
    orderItems: [],
    orderStatusHistory: [],
    orderRefunds: [],
    stockMovements: [],
    merchantViolations: [],
    stallStatusHistory: [],
    notifications: [],
  };
}

// Mô phỏng transaction bằng snapshot JSON để kiểm chứng rollback thật khi lỗi DB
async function runWithSnapshot(callback) {
  const snapshot = JSON.parse(JSON.stringify(state));
  const fakeClient = {
    query: async () => ({ rows: [] }),
  };
  try {
    return await callback(fakeClient);
  } catch (err) {
    state = snapshot;
    throw err;
  }
}

// Tính lại tổng đơn từ danh sách dòng active (mô phỏng SQL recalculateOrderTotalsFromActiveItems)
function recomputeActiveTotals(order) {
  let subtotalCents = 0n;
  for (const item of state.orderItems) {
    if (item.order_id === order.id && item.item_status === 'active') {
      subtotalCents += BigInt(Math.round(Number(item.line_total) * 100));
    }
  }
  const feeCents = BigInt(Math.round(Number(order.delivery_fee) * 100));
  order.subtotal = `${(subtotalCents / 100n).toString()}.${String(subtotalCents % 100n).padStart(2, '0')}`;
  order.total_amount = `${((subtotalCents + feeCents) / 100n).toString()}.${String((subtotalCents + feeCents) % 100n).padStart(2, '0')}`;
}

const fakeAuthRepository = {
  findById: async (id) => findUser(id),
  findAuthById: async (id) => findUser(id),
};

const fakeShopperRepository = {
  findActiveShopperInMarket: async (shopperId, marketId) => {
    const u = findUser(shopperId);
    if (!u || u.role !== 'shopper' || u.status !== 'active' || u.market_id !== marketId) return null;
    return { ...u };
  },
};

const fakeNotificationRepository = {
  createNotification: async (entry) => {
    const row = {
      id: nextUuid('92000000'),
      user_id: entry.userId,
      type: entry.type,
      title: entry.title,
      message: entry.message,
      entity_type: entry.entityType ?? null,
      entity_id: entry.entityId ?? null,
      metadata: entry.metadata ?? null,
      is_read: false,
      read_at: null,
      created_at: new Date().toISOString(),
    };
    state.notifications.push(row);
    return row;
  },
  createNotifications: async (entries) => {
    const created = [];
    for (const entry of entries) {
      created.push(await fakeNotificationRepository.createNotification(entry));
    }
    return created;
  },
  findActiveAdminIds: async () =>
    Object.values(users).filter((u) => u.role === 'admin' && u.status === 'active').map((u) => u.id),
  findByUserId: async ({ userId }) => {
    const rows = state.notifications.filter((n) => n.user_id === userId);
    return { rows, total: rows.length, unreadCount: rows.filter((n) => !n.is_read).length };
  },
  findById: async (id) => state.notifications.find((n) => n.id === id) || null,
  markAsRead: async (id, userId) => {
    const row = state.notifications.find((n) => n.id === id && n.user_id === userId);
    if (!row) return null;
    row.is_read = true;
    row.read_at = new Date().toISOString();
    return { ...row };
  },
};

const fakeOrderRepository = {
  withTransaction: runWithSnapshot,
  marketExists: async (marketId) => Boolean(state.markets[marketId]),
  findProductLocationsByIds: async (productIds) =>
    productIds
      .filter((id) => state.products[id])
      .map((id) => ({
        product_id: id,
        stall_id: state.products[id].stall_id,
        market_id: state.products[id].market_id,
      })),
  lockMarketsForShare: async (marketIds) =>
    marketIds.map((id) => state.markets[id]).filter(Boolean).map((m) => ({ ...m })),
  lockStallsForShare: async (stallIds) =>
    stallIds.map((id) => state.stalls[id]).filter(Boolean).map((s) => ({ ...s })),
  lockProductsForUpdate: async (productIds) =>
    productIds.map((id) => state.products[id]).filter(Boolean).map((p) => ({ ...p })),
  deductProductStock: async (productId, qty) => {
    const p = state.products[productId];
    if (!p || p.stock_quantity < qty) return null;
    p.stock_quantity -= qty;
    p.is_in_stock = p.stock_quantity > 0;
    return { id: p.id, stock_quantity: p.stock_quantity, is_in_stock: p.is_in_stock };
  },
  restockProduct: async (productId, qty) => {
    if (failOnNextRestock) { failOnNextRestock = false; throw new Error('Simulated restock failure'); }
    const p = state.products[productId];
    if (!p) return null;
    p.stock_quantity += qty;
    p.is_in_stock = p.stock_quantity > 0;
    return { id: p.id, stock_quantity: p.stock_quantity, is_in_stock: p.is_in_stock };
  },
  createStockDeductionMovement: async ({ orderId, orderItemId, productId, quantity, performedBy, reason }) => {
    const mv = { id: nextUuid('72000000'), order_id: orderId, order_item_id: orderItemId, product_id: productId, movement_type: 'deduct_order', quantity_delta: -Math.abs(quantity), reason, performed_by: performedBy };
    state.stockMovements.push(mv);
    return mv;
  },
  recordRestoreMovementOnce: async ({ orderId, orderItemId, productId, quantity, movementType, reason, performedBy }) => {
    const dup = state.stockMovements.find(
      (m) => m.order_item_id === orderItemId && ['restore_order_cancelled', 'restore_item_removed_stall_locked'].includes(m.movement_type)
    );
    if (dup) return null;
    const mv = { id: nextUuid('72000000'), order_id: orderId, order_item_id: orderItemId, product_id: productId, movement_type: movementType, quantity_delta: Math.abs(quantity), reason, performed_by: performedBy };
    state.stockMovements.push(mv);
    return { id: mv.id };
  },
  markOrderItemRestored: async (orderItemId, quantity) => {
    if (failOnNextRestoreMark) { failOnNextRestoreMark = false; throw new Error('Simulated restored marker failure'); }
    const item = state.orderItems.find((i) => i.id === orderItemId);
    if (!item || item.stock_restored_at) return null;
    item.stock_restored_at = new Date().toISOString();
    item.restored_quantity = quantity;
    return { id: item.id };
  },
  lockOrderItemForStockRestore: async (orderItemId) => {
    const item = state.orderItems.find((i) => i.id === orderItemId);
    return item ? { ...item } : null;
  },
  findRestoreMovement: async (orderItemId) => {
    const movement = state.stockMovements.find((m) => m.order_item_id === orderItemId && ['restore_order_cancelled', 'restore_item_removed_stall_locked'].includes(m.movement_type));
    return movement ? { id: movement.id } : null;
  },
  findLockedActiveItemsInOrder: async (orderId) =>
    state.orderItems.filter((i) => i.order_id === orderId && i.item_status === 'active' && state.stalls[i.stall_id]?.status === 'locked'),
  countActiveItemsInOrder: async (orderId) =>
    state.orderItems.filter((i) => i.order_id === orderId && i.item_status === 'active').length,
  createOrder: async (data) => {
    const id = nextUuid('41000000');
    const order = {
      id,
      market_id: data.marketId,
      customer_id: data.customerId,
      shopper_id: null,
      assigned_by: null,
      delivery_address: data.deliveryAddress,
      delivery_note: data.deliveryNote,
      delivery_slot: data.deliverySlot,
      subtotal: data.subtotal,
      delivery_fee: data.deliveryFee,
      total_amount: data.totalAmount,
      payment_method: data.paymentMethod || 'cash',
      payment_reference: data.paymentReference || null,
      payment_confirmed_by: null,
      payment_confirmed_at: null,
      payment_confirmation_note: null,
      payment_status: data.paymentStatus,
      status: data.status,
      original_subtotal: null,
      original_total_amount: null,
      paid_amount: null,
      manual_review_required: false,
      manual_review_reason: null,
      manual_review_at: null,
      cancellation_reason: null,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.orders[id] = order;
    return { ...order };
  },
  createOrderItems: async (items) => {
    const created = [];
    for (const i of items) {
      const row = {
        id: nextUuid('51000000'),
        order_id: i.orderId,
        market_id: i.marketId,
        product_id: i.productId,
        stall_id: i.stallId,
        product_name: i.productName,
        unit: i.unit,
        unit_price: i.unitPrice,
        quantity: i.quantity,
        note: i.note,
        line_total: i.lineTotal,
        item_status: 'active',
        removal_reason: null,
        removed_at: null,
        removed_by: null,
        stock_deducted: true,
        stock_restored_at: null,
        restored_quantity: null,
      };
      state.orderItems.push(row);
      created.push({ ...row });
    }
    return created;
  },
  createOrderStatusHistory: async ({ orderId, oldStatus, newStatus, changedBy, note }) => {
    const row = { id: nextUuid('61000000'), order_id: orderId, old_status: oldStatus, new_status: newStatus, changed_by: changedBy, note, created_at: new Date().toISOString() };
    state.orderStatusHistory.push(row);
    return row;
  },
  findMine: async ({ customerId }) => {
    const rows = Object.values(state.orders).filter((o) => o.customer_id === customerId).map((o) => ({ ...o }));
    return { rows, total: rows.length };
  },
  findAssignedToShopper: async ({ shopperId }) => {
    const rows = Object.values(state.orders).filter((o) => o.shopper_id === shopperId).map((o) => ({ ...o }));
    return { rows, total: rows.length };
  },
  findOrderHeaderById: async (orderId) => {
    const o = state.orders[orderId];
    if (!o) return null;
    const market = state.markets[o.market_id];
    const items = state.orderItems.filter((i) => i.order_id === orderId);
    const computedOriginalSubtotal = items.reduce((s, i) => s + Number(i.line_total), 0).toFixed(2);
    const pc = o.payment_confirmed_by ? findUser(o.payment_confirmed_by) : null;
    return {
      ...o,
      market_name: market?.name || null,
      payment_confirmed_by_name: pc?.full_name || null,
      active_item_count: items.filter((i) => i.item_status === 'active').length,
      removed_item_count: items.filter((i) => i.item_status === 'removed_stall_locked').length,
      original_subtotal: o.original_subtotal ?? computedOriginalSubtotal,
      complaint_count: 0,
    };
  },
  findOrderItemsByOrderId: async (orderId) =>
    state.orderItems
      .filter((i) => i.order_id === orderId)
      .map((i) => ({
        ...i,
        stall_name: state.stalls[i.stall_id]?.name || null,
        stall_code: state.stalls[i.stall_id]?.stall_code || null,
        stall_status: state.stalls[i.stall_id]?.status || null,
        stall_lock_reason: state.stalls[i.stall_id]?.rejection_reason || null,
        is_deliverable: i.item_status === 'active' && state.stalls[i.stall_id]?.status !== 'locked',
      })),
  findOrderItemsForRestock: async (orderId) =>
    state.orderItems
      .filter((i) => i.order_id === orderId && i.item_status === 'active' && i.stock_deducted && !i.stock_restored_at)
      .map((i) => ({ ...i })),
  findOrderStatusHistoryByOrderId: async (orderId) =>
    state.orderStatusHistory.filter((h) => h.order_id === orderId).map((h) => ({ ...h })),
  findOrderForUpdate: async (orderId) => (state.orders[orderId] ? { ...state.orders[orderId] } : null),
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
  updateOrderStatusRow: async (orderId, newStatus, expectedStatus, _db, { allowManualReview = false } = {}) => {
    const o = state.orders[orderId];
    if (!o || o.status !== expectedStatus) return null;
    if ((o.payment_method || 'cash') === 'bank_transfer' && o.payment_status !== 'paid') return null;
    if (!allowManualReview && Boolean(o.manual_review_required)) return null;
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
  freezeOrderOriginalAmounts: async (orderId, origSub, origTotal) => {
    const o = state.orders[orderId];
    if (!o) return null;
    if (o.original_subtotal === null) o.original_subtotal = origSub;
    if (o.original_total_amount === null) o.original_total_amount = origTotal;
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
  confirmOrderPaymentRow: async (orderId, adminId, note, _db, paidAmount = null) => {
    const o = state.orders[orderId];
    if (!o || o.payment_method !== 'bank_transfer' || !['pending', 'unpaid'].includes(o.payment_status) || o.status === 'cancelled') return null;
    o.payment_status = 'paid';
    o.paid_amount = paidAmount ?? o.total_amount;
    o.payment_confirmed_by = adminId;
    o.payment_confirmed_at = new Date().toISOString();
    o.payment_confirmation_note = note || null;
    o.updated_at = new Date().toISOString();
    return { ...o };
  },
  recordCancelledUnconfirmedQrReceipt: async (orderId, adminId, paidAmount, note) => {
    const o = state.orders[orderId];
    if (!o || o.payment_method !== 'bank_transfer' || o.status !== 'cancelled' || !['pending', 'unpaid'].includes(o.payment_status)) return null;
    o.payment_status = 'paid';
    o.paid_amount = paidAmount;
    o.payment_confirmed_by = adminId;
    o.payment_confirmed_at = new Date().toISOString();
    o.payment_confirmation_note = note || o.payment_confirmation_note;
    o.updated_at = new Date().toISOString();
    return { ...o };
  },
  markOrderPaymentRefunded: async (orderId) => {
    const o = state.orders[orderId];
    if (!o || o.payment_method !== 'bank_transfer' || o.status !== 'cancelled' || o.payment_status !== 'paid') return null;
    o.payment_status = 'refunded';
    o.updated_at = new Date().toISOString();
    return { ...o };
  },
  findOrderRefundsByOrderId: async (orderId) =>
    state.orderRefunds.filter((r) => r.order_id === orderId).map((r) => ({ ...r })),
  findOrderRefundForUpdate: async (orderId, refundId) => {
    const r = state.orderRefunds.find((x) => x.id === refundId && x.order_id === orderId);
    return r ? { ...r } : null;
  },
  createOrderRefund: async ({ orderId, marketId, refundType, triggerSource, triggerStallId = null, amount, idempotencyKey, reason, createdBy = null }) => {
    if (failOnNextRefundInsert) {
      failOnNextRefundInsert = false;
      throw new Error('DB insert order_refunds failed');
    }
    if (state.orderRefunds.some((r) => r.idempotency_key === idempotencyKey)) {
      return null;
    }
    const row = {
      id: nextUuid('88000000'),
      order_id: orderId,
      market_id: marketId,
      refund_type: refundType,
      trigger_source: triggerSource,
      trigger_stall_id: triggerStallId,
      amount,
      status: 'pending_manual',
      idempotency_key: idempotencyKey,
      reason,
      created_by: createdBy,
      created_at: new Date().toISOString(),
      completed_by: null,
      completed_at: null,
      external_reference: null,
      completion_note: null,
      updated_at: new Date().toISOString(),
    };
    state.orderRefunds.push(row);
    return { ...row };
  },
  completeOrderRefundRow: async (orderId, refundId, adminId, { externalReference = null, completionNote = null } = {}) => {
    const r = state.orderRefunds.find((x) => x.id === refundId && x.order_id === orderId && x.status === 'pending_manual');
    if (!r) return null;
    r.status = 'completed';
    r.completed_by = adminId;
    r.completed_at = new Date().toISOString();
    r.external_reference = externalReference;
    r.completion_note = completionNote;
    r.updated_at = new Date().toISOString();
    return { ...r };
  },
};

const fakeStallRepository = {
  withTransaction: runWithSnapshot,
  findAll: async () => Object.values(state.stalls).map((s) => ({ ...s })),
  findById: async (id) => (state.stalls[id] ? { ...state.stalls[id] } : null),
  findMarketIdByStallId: async (id) => (state.stalls[id] ? state.stalls[id].market_id : null),
  lockMarketForShare: async (id) => (state.markets[id] ? { ...state.markets[id] } : null),
  findByIdForUpdate: async (id) => (state.stalls[id] ? { ...state.stalls[id] } : null),
  lockStallRow: async (id, reason) => {
    const s = state.stalls[id];
    if (!s || s.status !== 'approved') return null;
    s.status = 'locked';
    s.rejection_reason = reason;
    s.updated_at = new Date().toISOString();
    state.merchantViolations.push({ id: nextUuid('66000000'), stall_id: s.id, reason });
    return { ...s };
  },
  unlockStallRow: async (id) => {
    const s = state.stalls[id];
    if (!s || s.status !== 'locked') return null;
    s.status = 'approved';
    s.rejection_reason = null;
    s.updated_at = new Date().toISOString();
    return { ...s };
  },
  insertStallStatusHistory: async (entry) => {
    if (failOnNextLockHistory) {
      failOnNextLockHistory = false;
      throw new Error('DB insert stall_status_history failed');
    }
    const row = { id: nextUuid('77000000'), ...entry, created_at: new Date().toISOString() };
    state.stallStatusHistory.push(row);
    return row;
  },
  findMyStalls: async () => [],
  findAffectedOrderIdsByStall: async (stallId) => {
    const ids = new Set();
    for (const item of state.orderItems) {
      const o = state.orders[item.order_id];
      if (item.stall_id === stallId && item.item_status === 'active' && o && !['delivered', 'completed', 'cancelled'].includes(o.status)) {
        ids.add(o.id);
      }
    }
    return [...ids].sort();
  },
  lockOrdersByIds: async (ids) => ids.map((id) => ({ ...state.orders[id] })).sort((a, b) => a.id.localeCompare(b.id)),
  lockOrderItemsByOrderIds: async (ids) =>
    state.orderItems.filter((i) => ids.includes(i.order_id)).map((i) => ({ ...i })),
  markOrderItemRemovedStallLocked: async (orderItemId, reason, performedBy) => {
    const item = state.orderItems.find((i) => i.id === orderItemId && i.item_status === 'active');
    if (!item) return null;
    item.item_status = 'removed_stall_locked';
    item.removal_reason = reason;
    item.removed_at = new Date().toISOString();
    item.removed_by = performedBy;
    return { ...item };
  },
  recalculateOrderTotalsFromActiveItems: async (orderId) => {
    const o = state.orders[orderId];
    if (!o) return null;
    if (o.original_subtotal === null) o.original_subtotal = o.subtotal;
    if (o.original_total_amount === null) o.original_total_amount = o.total_amount;
    recomputeActiveTotals(o);
    return { id: o.id, subtotal: o.subtotal, delivery_fee: o.delivery_fee, total_amount: o.total_amount, original_subtotal: o.original_subtotal, original_total_amount: o.original_total_amount };
  },
};

const originalLoad = Module._load;
Module._load = function patchedLoad(request, parent, isMain) {
  if (request.endsWith('/repositories/auth.repository') || request === '../repositories/auth.repository') return fakeAuthRepository;
  if (request.endsWith('/repositories/order.repository') || request === '../repositories/order.repository') return fakeOrderRepository;
  if (request.endsWith('/repositories/shopper.repository') || request === '../repositories/shopper.repository') return fakeShopperRepository;
  if (request.endsWith('/repositories/stall.repository') || request === '../repositories/stall.repository') return fakeStallRepository;
  if (request.endsWith('/repositories/notification.repository') || request === '../repositories/notification.repository') return fakeNotificationRepository;
  return originalLoad.call(this, request, parent, isMain);
};

// Xóa cache để app dùng repository giả lập
for (const key of Object.keys(require.cache)) {
  if (key.includes(`${path.sep}backend${path.sep}src${path.sep}`)) {
    delete require.cache[key];
  }
}

describe('Tích hợp thanh toán QR VietQR, xác nhận thanh toán, hoàn tiền & khóa sạp nhiều sạp', () => {
  let app;
  let orderService;

  before(async () => {
    app = await t.startApp();
    orderService = require('../src/services/order.service');
  });

  beforeEach(() => {
    resetState();
  });

  it('hoàn tồn kho rollback khi lỗi ở bước restock hoặc đánh dấu; tự sửa movement cũ và không hoàn lặp', async () => {
    const item = {
      id: '99000000-0000-4000-8000-000000000001', order_id: '99000000-0000-4000-8000-000000000002',
      product_id: PROD_A, quantity: 2, stock_deducted: true, stock_restored_at: null,
    };
    state.orderItems.push(item);
    const originalStock = state.products[PROD_A].stock_quantity;

    failOnNextRestock = true;
    await assert.rejects(runWithSnapshot((client) => orderService.restoreOrderItemStockOnce(item, 'restore_order_cancelled', 'test', users.admin1.id, client)), /restock failure/);
    assert.equal(state.stockMovements.length, 0);
    assert.equal(state.products[PROD_A].stock_quantity, originalStock);
    assert.equal(state.orderItems.at(-1).stock_restored_at, null);

    failOnNextRestoreMark = true;
    await assert.rejects(runWithSnapshot((client) => orderService.restoreOrderItemStockOnce(item, 'restore_order_cancelled', 'test', users.admin1.id, client)), /marker failure/);
    assert.equal(state.stockMovements.length, 0);
    assert.equal(state.products[PROD_A].stock_quantity, originalStock);

    state.stockMovements.push({ id: '99000000-0000-4000-8000-000000000003', order_item_id: item.id, movement_type: 'restore_order_cancelled' });
    assert.equal(await orderService.restoreOrderItemStockOnce(item, 'restore_order_cancelled', 'repair', users.admin1.id, {}), true);
    assert.equal(state.products[PROD_A].stock_quantity, originalStock + item.quantity);
    assert.ok(state.orderItems.at(-1).stock_restored_at);
    assert.equal(await orderService.restoreOrderItemStockOnce(item, 'restore_order_cancelled', 'repeat', users.admin1.id, {}), false);
    assert.equal(state.products[PROD_A].stock_quantity, originalStock + item.quantity);
    assert.equal(state.stockMovements.length, 1);
  });

  after(async () => {
    setFakeBankEnv(false);
    Module._load = originalLoad;
    if (app) await app.close();
  });

  // Hỗ trợ tạo đơn hàng nhanh qua HTTP
  async function placeOrder(items, paymentMethod = 'bank_transfer') {
    const body = {
      marketId: MARKET_1,
      deliveryAddress: '123 Lê Lợi, Q1',
      items,
    };
    if (paymentMethod !== null) {
      body.paymentMethod = paymentMethod;
    }
    return app.call('POST', '/api/orders', { token: tokenFor('customer'), body });
  }

  it('1. Tiện ích VietQR sinh mã đối soát duy nhất, CRC-16 hợp lệ và chặn đầu vào sai', () => {
    const ref1 = generatePaymentReference();
    const ref2 = generatePaymentReference();
    assert.match(ref1, PAYMENT_REFERENCE_REGEX);
    assert.match(ref2, PAYMENT_REFERENCE_REGEX);
    assert.notEqual(ref1, ref2);

    const payload = buildVietQrPayload({ bankBin: '970436', accountNo: '000123456789', amountVnd: 115000n, reference: ref1 });
    assert.equal(verifyVietQrCrc(payload), true);
    assert.equal(verifyVietQrCrc(`${payload.slice(0, -1)}0`), false);
    assert.ok(payload.includes('A000000727'));
    assert.ok(payload.includes('5303704'));
    assert.ok(payload.includes('5406115000'));
    assert.ok(payload.includes(ref1));
    assert.equal(normalizeBankTransferConfig({ bankBin: '970436' }), null);

    const infoPaid = buildBankTransferInfo({ totalAmount: '115000.00', paymentReference: ref1, bankConfig: FAKE_BANK_ENV, includeQrPayload: false });
    assert.equal(infoPaid.qr_payload, null);
    assert.equal(infoPaid.transfer_content, ref1);
    assert.throws(() => buildVietQrPayload({ bankBin: '12', accountNo: '000123456789', amountVnd: 10000n, reference: ref1 }));
  });

  it('2-3. Không cấu hình ngân hàng trả 503 BANK_TRANSFER_NOT_CONFIGURED không trừ tồn; cash vẫn hoạt động', async () => {
    setFakeBankEnv(false);
    const stockBefore = state.products[PROD_A].stock_quantity;

    const qrFail = await placeOrder([{ productId: PROD_A, quantity: 2 }], 'bank_transfer');
    assert.equal(qrFail.status, 503);
    assert.equal(qrFail.json.code, 'BANK_TRANSFER_NOT_CONFIGURED');
    assert.equal(state.products[PROD_A].stock_quantity, stockBefore);
    assert.equal(state.stockMovements.length, 0);

    const cashOk = await placeOrder([{ productId: PROD_A, quantity: 1 }], null);
    assert.equal(cashOk.status, 201);
    assert.equal(cashOk.json.data.payment_method, 'cash');
    assert.equal(cashOk.json.data.payment_reference, null);
    assert.equal(cashOk.json.data.bank_transfer_info, undefined);
    assert.equal(state.products[PROD_A].stock_quantity, stockBefore - 1);

    // Chặn khách tự gửi trường hệ thống thanh toán
    const hack = await app.call('POST', '/api/orders', {
      token: tokenFor('customer'),
      body: { marketId: MARKET_1, deliveryAddress: '123', payment_reference: 'HACK1234', items: [{ productId: PROD_A, quantity: 1 }] },
    });
    assert.equal(hack.status, 400);
  });

  it('4-5. Xác nhận thanh toán QR đúng quyền, chặn assign/status khi chưa paid, ngăn xác nhận trùng đồng thời', async () => {
    const created = await placeOrder([{ productId: PROD_A, quantity: 1 }], 'bank_transfer');
    assert.equal(created.status, 201);
    const order = created.json.data;
    assert.equal(order.payment_method, 'bank_transfer');
    assert.equal(order.payment_status, 'pending');
    assert.equal(verifyVietQrCrc(order.bank_transfer_info.qr_payload), true);

    // Chặn assign & đổi trạng thái khi chưa xác nhận paid
    assert.equal((await app.call('PATCH', `/api/orders/${order.id}/assign`, { token: tokenFor('admin1'), body: { shopperId: users.shopper.id } })).status, 409);
    assert.equal((await app.call('PATCH', `/api/orders/${order.id}/status`, { token: tokenFor('admin1'), body: { status: 'confirmed' } })).status, 409);

    // Kiểm tra quyền
    assert.equal((await app.call('PATCH', `/api/orders/${order.id}/payment/confirm`)).status, 401);
    assert.equal((await app.call('PATCH', `/api/orders/${order.id}/payment/confirm`, { token: tokenFor('customer') })).status, 403);
    assert.equal((await app.call('PATCH', `/api/orders/${order.id}/payment/confirm`, { token: tokenFor('merchantA') })).status, 403);
    assert.equal((await app.call('PATCH', `/api/orders/${order.id}/payment/confirm`, { token: tokenFor('shopper') })).status, 403);
    assert.equal((await app.call('PATCH', `/api/orders/${order.id}/payment/confirm`, { token: tokenFor('lockedAdmin') })).status, 403);

    // Đồng thời 2 admin xác nhận -> 1x200, 1x409
    const [c1, c2] = await Promise.all([
      app.call('PATCH', `/api/orders/${order.id}/payment/confirm`, { token: tokenFor('admin1'), body: { note: 'Khớp sao kê' } }),
      app.call('PATCH', `/api/orders/${order.id}/payment/confirm`, { token: tokenFor('admin2'), body: { note: 'Bấm đúp' } }),
    ]);
    assert.deepEqual([c1.status, c2.status].sort(), [200, 409]);
    const okOrder = (c1.status === 200 ? c1 : c2).json.data;
    assert.equal(okOrder.payment_status, 'paid');
    assert.equal(okOrder.paid_amount, '115000.00');
    // Đơn đã paid không sinh lại qr_payload đang hoạt động
    assert.equal(okOrder.bank_transfer_info.qr_payload, null);
    assert.ok(state.notifications.some((n) => n.user_id === users.customer.id && n.type === 'order_payment_confirmed'));

    // Sau khi paid -> cho phép assign shopper
    const assigned = await app.call('PATCH', `/api/orders/${order.id}/assign`, { token: tokenFor('admin1'), body: { shopperId: users.shopper.id } });
    assert.equal(assigned.status, 200);
    assert.equal(assigned.json.data.status, 'preparing');

    // Khách không được tự hủy đơn QR đã paid
    assert.equal((await app.call('PATCH', `/api/orders/${order.id}/cancel`, { token: tokenFor('customer'), body: { reason: 'Đổi ý' } })).status, 409);
  });

  it('6-8. Tạo hoàn tiền toàn phần, một phần, chặn vượt số thực nhận và hoàn tiền đơn QR hủy chưa xác nhận', async () => {
    // Đơn A: admin hủy sau khi paid -> tự tạo refund full
    const resA = await placeOrder([{ productId: PROD_A, quantity: 1 }], 'bank_transfer');
    const orderA = resA.json.data;
    await app.call('PATCH', `/api/orders/${orderA.id}/payment/confirm`, { token: tokenFor('admin1'), body: {} });

    const cancelA = await app.call('PATCH', `/api/orders/${orderA.id}/cancel`, { token: tokenFor('admin1'), body: { reason: 'Khách liên hệ hủy' } });
    assert.equal(cancelA.status, 200);
    assert.equal(cancelA.json.data.refunds.length, 1);
    assert.equal(cancelA.json.data.refunds[0].refund_type, 'full');
    assert.equal(cancelA.json.data.refunds[0].amount, '115000.00');
    assert.equal(cancelA.json.data.refund_summary.pending_amount, '115000.00');

    // Hoàn tất đồng thời -> 1x200, 1x409 và chuyển payment_status = refunded
    const refundAId = cancelA.json.data.refunds[0].id;
    const [d1, d2] = await Promise.all([
      app.call('PATCH', `/api/orders/${orderA.id}/refunds/${refundAId}/complete`, { token: tokenFor('admin1'), body: { externalReference: 'FT123456' } }),
      app.call('PATCH', `/api/orders/${orderA.id}/refunds/${refundAId}/complete`, { token: tokenFor('admin2'), body: { externalReference: 'FT123457' } }),
    ]);
    assert.deepEqual([d1.status, d2.status].sort(), [200, 409]);
    assert.equal(state.orders[orderA.id].payment_status, 'refunded');
    assert.ok(state.notifications.some((n) => n.user_id === users.customer.id && n.type === 'order_refund_completed'));

    // Đơn B: hoàn tiền một phần, chặn vượt paid_amount, chống trùng theo idempotencyKey
    const resB = await placeOrder([{ productId: PROD_A, quantity: 1 }], 'bank_transfer');
    const orderB = resB.json.data;
    await app.call('PATCH', `/api/orders/${orderB.id}/payment/confirm`, { token: tokenFor('admin1'), body: {} });

    const partial1 = await app.call('POST', `/api/orders/${orderB.id}/refunds`, {
      token: tokenFor('admin1'),
      body: { amount: 50000, reason: 'Bù chênh lệch khối lượng', idempotencyKey: 'adj-b-1' },
    });
    assert.equal(partial1.status, 201);
    assert.equal(partial1.json.refund.refund_type, 'partial');
    assert.equal(partial1.json.refund.amount, '50000.00');

    // Trùng key -> 409
    const dupKey = await app.call('POST', `/api/orders/${orderB.id}/refunds`, {
      token: tokenFor('admin1'),
      body: { amount: 10000, reason: 'Thử lại', idempotencyKey: 'adj-b-1' },
    });
    assert.equal(dupKey.status, 409);

    // Vượt paid_amount (50000 + 70000 > 115000) -> 409
    const overRefund = await app.call('POST', `/api/orders/${orderB.id}/refunds`, {
      token: tokenFor('admin1'),
      body: { amount: 70000, reason: 'Vượt quá' },
    });
    assert.equal(overRefund.status, 409);

    // Đơn C: hủy khi chưa xác nhận nhưng khách đã chuyển -> ghi nhận thực nhận + chờ hoàn full
    const resC = await placeOrder([{ productId: PROD_B, quantity: 2 }], 'bank_transfer');
    const orderC = resC.json.data;
    await app.call('PATCH', `/api/orders/${orderC.id}/cancel`, { token: tokenFor('customer'), body: { reason: 'Hủy nhầm' } });
    const unconfRefund = await app.call('POST', `/api/orders/${orderC.id}/refunds`, {
      token: tokenFor('admin1'),
      body: { amount: 65000, reason: 'Khách đã chuyển khoản theo QR cũ' },
    });
    assert.equal(unconfRefund.status, 201);
    assert.equal(unconfRefund.json.data.payment_status, 'paid');
    assert.equal(unconfRefund.json.data.paid_amount, '65000.00');
    assert.equal(unconfRefund.json.refund.trigger_source, 'cancelled_qr_unconfirmed_transfer');
  });

  it('9-11 & 13. Khóa sạp với đơn QR paid, chưa paid, khóa lần lượt nhiều sạp A rồi B và chống hoàn tiền/tồn kho trùng', async () => {
    // Đơn 1: QR đã paid gồm sạp A (100k) + sạp B (25k) + phí 15k = 140k
    const paidMixed = await placeOrder([{ productId: PROD_A, quantity: 1 }, { productId: PROD_B, quantity: 1 }], 'bank_transfer');
    const orderPaidMixed = paidMixed.json.data;
    await app.call('PATCH', `/api/orders/${orderPaidMixed.id}/payment/confirm`, { token: tokenFor('admin1'), body: {} });

    // Đơn 2: QR chưa xác nhận gồm sạp A (100k) + sạp B (25k) + phí 15k = 140k
    const unpaidMixed = await placeOrder([{ productId: PROD_A, quantity: 1 }, { productId: PROD_B, quantity: 1 }], 'bank_transfer');
    const orderUnpaidMixed = unpaidMixed.json.data;

    // Đơn 3: QR đã paid chỉ có sạp A (100k + phí 15k = 115k)
    const paidOnlyA = await placeOrder([{ productId: PROD_A, quantity: 1 }], 'bank_transfer');
    const orderPaidOnlyA = paidOnlyA.json.data;
    await app.call('PATCH', `/api/orders/${orderPaidOnlyA.id}/payment/confirm`, { token: tokenFor('admin1'), body: {} });

    const stockAAfterOrder = state.products[PROD_A].stock_quantity;
    const stockBAfterOrder = state.products[PROD_B].stock_quantity;

    // Khóa sạp A
    const lockA = await app.call('PATCH', `/api/stalls/${STALL_A}/status`, { token: tokenFor('admin1'), body: { status: 'locked', reason: 'Kiểm tra ATVSTP' } });
    assert.equal(lockA.status, 200);

    // Tồn kho A hoàn đúng +3 (1+1+1), B chưa đổi
    assert.equal(state.products[PROD_A].stock_quantity, stockAAfterOrder + 3);
    assert.equal(state.products[PROD_B].stock_quantity, stockBAfterOrder);

    // Đơn paidOnlyA: hủy, tạo refund full 115.000
    assert.equal(state.orders[orderPaidOnlyA.id].status, 'cancelled');
    const onlyARefunds = state.orderRefunds.filter((r) => r.order_id === orderPaidOnlyA.id);
    assert.equal(onlyARefunds.length, 1);
    assert.equal(onlyARefunds[0].refund_type, 'full');
    assert.equal(onlyARefunds[0].amount, '115000.00');

    // Đơn unpaidMixed: KHÔNG tạo refund tự động, giảm tổng còn 40.000 (25k + 15k phí)
    assert.equal(state.orderRefunds.filter((r) => r.order_id === orderUnpaidMixed.id).length, 0);
    assert.equal(state.orders[orderUnpaidMixed.id].original_total_amount, '140000.00');
    assert.equal(state.orders[orderUnpaidMixed.id].total_amount, '40000.00');

    // Xác nhận đơn unpaidMixed bị giảm tổng nhưng không nhập receivedAmount -> chặn 400
    const missingRecv = await app.call('PATCH', `/api/orders/${orderUnpaidMixed.id}/payment/confirm`, { token: tokenFor('admin1'), body: {} });
    assert.equal(missingRecv.status, 400);

    // Xác nhận với số tiền khách đã chuyển theo QR cũ (140k) -> tự tạo hoàn phần chuyển dư 100k
    const overpaidConfirm = await app.call('PATCH', `/api/orders/${orderUnpaidMixed.id}/payment/confirm`, {
      token: tokenFor('admin1'),
      body: { receivedAmount: 140000, note: 'Khách đã chuyển theo QR cũ' },
    });
    assert.equal(overpaidConfirm.status, 200);
    const overpayRefunds = state.orderRefunds.filter((r) => r.order_id === orderUnpaidMixed.id);
    assert.equal(overpayRefunds.length, 1);
    assert.equal(overpayRefunds[0].trigger_source, 'qr_overpayment_after_adjustment');
    assert.equal(overpayRefunds[0].amount, '100000.00');

    // Đơn paidMixed: loại dòng A bằng removed_stall_locked, tạo refund partial 100k, giữ B và phí 15k
    const itemA = state.orderItems.find((i) => i.order_id === orderPaidMixed.id && i.stall_id === STALL_A);
    assert.equal(itemA.item_status, 'removed_stall_locked');
    assert.ok(itemA.removed_at);
    assert.equal(itemA.removed_by, users.admin1.id);
    assert.equal(state.orders[orderPaidMixed.id].total_amount, '40000.00');
    assert.equal(state.orderRefunds.filter((r) => r.order_id === orderPaidMixed.id).length, 1);
    assert.equal(state.orderRefunds.find((r) => r.order_id === orderPaidMixed.id).amount, '100000.00');

    // Khóa tiếp sạp B -> đơn paidMixed bị hủy, CHỈ hoàn phần còn lại (25k + 15k = 40k), tổng = 140k, KHÔNG hoàn trùng A
    const lockB = await app.call('PATCH', `/api/stalls/${STALL_B}/status`, { token: tokenFor('admin1'), body: { status: 'locked', reason: 'Sạp B tạm nghỉ' } });
    assert.equal(lockB.status, 200);
    assert.equal(state.orders[orderPaidMixed.id].status, 'cancelled');
    assert.equal(state.products[PROD_A].stock_quantity, stockAAfterOrder + 3);
    assert.equal(state.products[PROD_B].stock_quantity, stockBAfterOrder + 2);

    const mixedRefunds = state.orderRefunds.filter((r) => r.order_id === orderPaidMixed.id);
    assert.equal(mixedRefunds.length, 2);
    const totalRefundedVnd = mixedRefunds.reduce((sum, r) => sum + Number(r.amount), 0);
    assert.equal(totalRefundedVnd, 140000);

    // Hoàn tất cả 2 khoản hoàn -> đơn paidMixed chuyển sang refunded
    for (const r of mixedRefunds) {
      const done = await app.call('PATCH', `/api/orders/${orderPaidMixed.id}/refunds/${r.id}/complete`, { token: tokenFor('admin1'), body: { externalReference: `REF-${r.id.slice(-4)}` } });
      assert.equal(done.status, 200);
    }
    assert.equal(state.orders[orderPaidMixed.id].payment_status, 'refunded');
  });

  it('12 & 14. Đơn shopping/delivering chuyển manual_review_required; rollback toàn bộ khi lỗi DB tạo hoàn tiền', async () => {
    const resShopping = await placeOrder([{ productId: PROD_A, quantity: 1 }], 'bank_transfer');
    const orderShopping = resShopping.json.data;
    await app.call('PATCH', `/api/orders/${orderShopping.id}/payment/confirm`, { token: tokenFor('admin1'), body: {} });
    state.orders[orderShopping.id].shopper_id = users.shopper.id;
    state.orders[orderShopping.id].status = 'shopping';

    const resDelivering = await placeOrder([{ productId: PROD_A, quantity: 1 }], 'bank_transfer');
    const orderDelivering = resDelivering.json.data;
    await app.call('PATCH', `/api/orders/${orderDelivering.id}/payment/confirm`, { token: tokenFor('admin1'), body: {} });
    state.orders[orderDelivering.id].shopper_id = users.shopper.id;
    state.orders[orderDelivering.id].status = 'delivering';

    const resPending = await placeOrder([{ productId: PROD_A, quantity: 1 }], 'bank_transfer');
    const orderPending = resPending.json.data;
    await app.call('PATCH', `/api/orders/${orderPending.id}/payment/confirm`, { token: tokenFor('admin1'), body: {} });

    const stockBeforeLock = state.products[PROD_A].stock_quantity;

    // Giả lập lỗi DB khi insert order_refunds -> toàn bộ transaction khóa sạp rollback sạch
    failOnNextRefundInsert = true;
    const failRes = await app.call('PATCH', `/api/stalls/${STALL_A}/status`, { token: tokenFor('admin1'), body: { status: 'locked', reason: 'Lỗi thử nghiệm' } });
    assert.equal(failRes.status, 500);
    assert.equal(state.stalls[STALL_A].status, 'approved');
    assert.equal(state.orders[orderPending.id].status, 'pending');
    assert.equal(state.orders[orderShopping.id].manual_review_required, false);
    assert.equal(state.products[PROD_A].stock_quantity, stockBeforeLock);
    assert.equal(state.orderRefunds.length, 0);

    // Khóa lại thành công
    const okLock = await app.call('PATCH', `/api/stalls/${STALL_A}/status`, { token: tokenFor('admin1'), body: { status: 'locked', reason: 'Khóa thật' } });
    assert.equal(okLock.status, 200);
    assert.equal(state.orders[orderShopping.id].status, 'shopping');
    assert.equal(state.orders[orderShopping.id].manual_review_required, true);
    assert.equal(state.orders[orderDelivering.id].status, 'delivering');
    assert.equal(state.orders[orderDelivering.id].manual_review_required, true);
    assert.equal(state.orderRefunds.filter((r) => r.order_id === orderShopping.id).length, 0);
    assert.equal(state.orderRefunds.filter((r) => r.order_id === orderDelivering.id).length, 0);
    // Chỉ hoàn tồn đơn pending (+1), không hoàn tồn shopping/delivering
    assert.equal(state.products[PROD_A].stock_quantity, stockBeforeLock + 1);

    // BQL rà soát xong đơn shopping và tạo hoàn tiền kèm clearManualReview: true
    const resolved = await app.call('POST', `/api/orders/${orderShopping.id}/refunds`, {
      token: tokenFor('admin1'),
      body: { amount: 100000, reason: 'Shopper chưa kịp lấy thịt', clearManualReview: true },
    });
    assert.equal(resolved.status, 201);
    assert.equal(resolved.json.data.manual_review_required, false);
  });

  it('Admin loại món sạp khóa trong đơn shopping/delivering, chỉ hoàn QR đã paid và bảo vệ quyền/trạng thái', async () => {
    const paidRes = await placeOrder([
      { productId: PROD_A, quantity: 1 },
      { productId: PROD_B, quantity: 1 },
    ]);
    const paidOrder = paidRes.json.data;
    state.stalls[STALL_A].status = 'locked';
    await app.call('PATCH', `/api/orders/${paidOrder.id}/payment/confirm`, {
      token: tokenFor('admin1'), body: {},
    });
    state.orders[paidOrder.id].status = 'shopping';
    state.orders[paidOrder.id].shopper_id = users.shopper.id;
    state.orders[paidOrder.id].manual_review_required = true;
    const lockedPaidItem = state.orderItems.find((item) => item.order_id === paidOrder.id && item.product_id === PROD_A);
    const stockBefore = state.products[PROD_A].stock_quantity;

    const paidRemoval = await app.call('PATCH', `/api/orders/${paidOrder.id}/items/${lockedPaidItem.id}/remove-locked`, {
      token: tokenFor('admin1'), body: { reason: 'Sạp bị khóa, không lấy được hàng' },
    });
    assert.equal(paidRemoval.status, 200);
    assert.equal(paidRemoval.json.removed_item.item_status, 'removed_stall_locked');
    assert.equal(paidRemoval.json.stock_restored, true);
    assert.equal(paidRemoval.json.manual_review_cleared, true);
    assert.equal(paidRemoval.json.data.subtotal, '25000.00');
    assert.equal(paidRemoval.json.data.total_amount, '40000.00');
    assert.equal(state.products[PROD_A].stock_quantity, stockBefore + 1);
    assert.equal(state.orderItems.find((item) => item.id === lockedPaidItem.id).removed_by, users.admin1.id);
    assert.equal(state.orderRefunds.filter((refund) => refund.order_id === paidOrder.id).length, 1);
    assert.equal(state.orderRefunds.find((refund) => refund.order_id === paidOrder.id).amount, '100000.00');
    assert.equal(state.stockMovements.filter((movement) => movement.order_item_id === lockedPaidItem.id && movement.movement_type === 'restore_item_removed_stall_locked').length, 1);

    const duplicateRemoval = await app.call('PATCH', `/api/orders/${paidOrder.id}/items/${lockedPaidItem.id}/remove-locked`, {
      token: tokenFor('admin1'), body: { reason: 'Gọi lặp' },
    });
    assert.equal(duplicateRemoval.status, 409);
    assert.equal(state.products[PROD_A].stock_quantity, stockBefore + 1);
    assert.equal(state.orderRefunds.filter((refund) => refund.order_id === paidOrder.id).length, 1);

    const continueDelivery = await app.call('PATCH', `/api/orders/${paidOrder.id}/status`, {
      token: tokenFor('shopper'), body: { status: 'delivering' },
    });
    assert.equal(continueDelivery.status, 200);
    assert.equal(continueDelivery.json.data.payment_status, 'paid');

    state.stalls[STALL_A].status = 'approved';
    const cashRes = await placeOrder([
      { productId: PROD_A, quantity: 1 },
      { productId: PROD_B, quantity: 1 },
    ], 'cash');
    const cashOrder = cashRes.json.data;
    state.stalls[STALL_A].status = 'locked';
    state.orders[cashOrder.id].status = 'delivering';
    state.orders[cashOrder.id].shopper_id = users.shopper.id;
    state.orders[cashOrder.id].manual_review_required = true;
    const lockedCashItem = state.orderItems.find((item) => item.order_id === cashOrder.id && item.product_id === PROD_A);
    const cashRemoval = await app.call('PATCH', `/api/orders/${cashOrder.id}/items/${lockedCashItem.id}/remove-locked`, {
      token: tokenFor('admin1'), body: { reason: 'Không thể lấy hàng' },
    });
    assert.equal(cashRemoval.status, 200);
    assert.equal(cashRemoval.json.refund, null);
    assert.equal(cashRemoval.json.manual_review_cleared, true);
    assert.equal(state.orderRefunds.filter((refund) => refund.order_id === cashOrder.id).length, 0);

    state.stalls[STALL_A].status = 'approved';
    const unpaidQrRes = await placeOrder([
      { productId: PROD_A, quantity: 1 },
      { productId: PROD_B, quantity: 1 },
    ]);
    state.stalls[STALL_A].status = 'locked';
    const unpaidQrOrder = unpaidQrRes.json.data;
    state.orders[unpaidQrOrder.id].status = 'shopping';
    state.orders[unpaidQrOrder.id].manual_review_required = true;
    const unpaidQrItem = state.orderItems.find((item) => item.order_id === unpaidQrOrder.id && item.product_id === PROD_A);
    const unpaidQrRemoval = await app.call('PATCH', `/api/orders/${unpaidQrOrder.id}/items/${unpaidQrItem.id}/remove-locked`, {
      token: tokenFor('admin1'), body: { reason: 'QR chưa thanh toán' },
    });
    assert.equal(unpaidQrRemoval.status, 200);
    assert.equal(unpaidQrRemoval.json.refund, null);
    assert.equal(state.orderRefunds.filter((refund) => refund.order_id === unpaidQrOrder.id).length, 0);

    state.stalls[STALL_A].status = 'approved';
    const stillLockedRes = await placeOrder([
      { productId: PROD_A, quantity: 1 },
      { productId: PROD_B, quantity: 1 },
    ], 'cash');
    state.stalls[STALL_A].status = 'locked';
    state.stalls[STALL_B].status = 'locked';
    state.orders[stillLockedRes.json.data.id].status = 'shopping';
    state.orders[stillLockedRes.json.data.id].manual_review_required = true;
    const stillLockedItem = state.orderItems.find((item) => item.order_id === stillLockedRes.json.data.id && item.product_id === PROD_A);
    const oneOfTwoLocked = await app.call('PATCH', `/api/orders/${stillLockedRes.json.data.id}/items/${stillLockedItem.id}/remove-locked`, {
      token: tokenFor('admin1'), body: { reason: 'Chỉ xử lý sạp A trước' },
    });
    assert.equal(oneOfTwoLocked.status, 200);
    assert.equal(oneOfTwoLocked.json.manual_review_cleared, false);
    assert.equal(state.orders[stillLockedRes.json.data.id].manual_review_required, true);
    const foreignItemRemoval = await app.call('PATCH', `/api/orders/${stillLockedRes.json.data.id}/items/${lockedCashItem.id}/remove-locked`, {
      token: tokenFor('admin1'), body: { reason: 'Dòng thuộc đơn khác' },
    });
    assert.equal(foreignItemRemoval.status, 404);
    assert.equal(foreignItemRemoval.json.code, 'ORDER_ITEM_NOT_FOUND');
    state.stalls[STALL_B].status = 'approved';

    const noPermission = await app.call('PATCH', `/api/orders/${cashOrder.id}/items/${lockedCashItem.id}/remove-locked`, {
      token: tokenFor('shopper'), body: { reason: 'Không phải admin' },
    });
    assert.equal(noPermission.status, 403);
    const invalidBody = await app.call('PATCH', `/api/orders/${cashOrder.id}/items/${lockedCashItem.id}/remove-locked`, {
      token: tokenFor('admin1'), body: { reason: 'Sai dữ liệu', restoreStock: true },
    });
    assert.equal(invalidBody.status, 400);

    state.stalls[STALL_A].status = 'approved';
    const lastItemRes = await placeOrder([{ productId: PROD_A, quantity: 1 }], 'cash');
    state.stalls[STALL_A].status = 'locked';
    state.orders[lastItemRes.json.data.id].status = 'shopping';
    const lastItem = state.orderItems.find((item) => item.order_id === lastItemRes.json.data.id);
    const lastRemoval = await app.call('PATCH', `/api/orders/${lastItemRes.json.data.id}/items/${lastItem.id}/remove-locked`, {
      token: tokenFor('admin1'), body: { reason: 'Cuối cùng' },
    });
    assert.equal(lastRemoval.status, 409);
    assert.equal(lastRemoval.json.code, 'LAST_ACTIVE_ITEM_USE_CANCEL');
    assert.equal(lastItem.item_status, 'active');

    state.stalls[STALL_A].status = 'approved';
    const wrongStallRes = await placeOrder([
      { productId: PROD_A, quantity: 1 },
      { productId: PROD_B, quantity: 1 },
    ], 'cash');
    state.stalls[STALL_A].status = 'locked';
    state.orders[wrongStallRes.json.data.id].status = 'shopping';
    const activeStallItem = state.orderItems.find((item) => item.order_id === wrongStallRes.json.data.id && item.product_id === PROD_B);
    const activeStallRemoval = await app.call('PATCH', `/api/orders/${wrongStallRes.json.data.id}/items/${activeStallItem.id}/remove-locked`, {
      token: tokenFor('admin1'), body: { reason: 'Sạp đang mở' },
    });
    assert.equal(activeStallRemoval.status, 409);
    assert.equal(activeStallRemoval.json.code, 'STALL_NOT_LOCKED');
    assert.equal(activeStallItem.item_status, 'active');
  });

  it('Kiểm soát manual_review_required: chặn shopper/otherShopper/admin chưa gỡ cờ chuyển trạng thái và chỉ cho Admin xử lý kèm lịch sử', async () => {
    // Tạo 2 đơn tiền mặt đang shopping và delivering rồi khóa sạp A để bật cờ manual_review_required
    const resShop = await placeOrder([{ productId: PROD_A, quantity: 1 }], 'cash');
    const orderShopping = resShop.json.data;
    state.orders[orderShopping.id].shopper_id = users.shopper.id;
    state.orders[orderShopping.id].status = 'shopping';

    const resDeliv = await placeOrder([{ productId: PROD_A, quantity: 1 }], 'cash');
    const orderDelivering = resDeliv.json.data;
    state.orders[orderDelivering.id].shopper_id = users.shopper.id;
    state.orders[orderDelivering.id].status = 'delivering';

    // Tạo sẵn đơn hỗn hợp QR đã paid (sạp A + sạp B) trước khi khóa sạp A
    const mixedRes = await placeOrder(
      [{ productId: PROD_A, quantity: 1 }, { productId: PROD_B, quantity: 1 }],
      'bank_transfer'
    );
    assert.equal(mixedRes.status, 201);
    const orderMixed = mixedRes.json.data;
    await app.call('PATCH', `/api/orders/${orderMixed.id}/payment/confirm`, { token: tokenFor('admin1'), body: {} });
    state.orders[orderMixed.id].shopper_id = users.shopper.id;
    state.orders[orderMixed.id].status = 'shopping';

    const lockRes = await app.call('PATCH', `/api/stalls/${STALL_A}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'locked', reason: 'Kiểm tra chất lượng' },
    });
    assert.equal(lockRes.status, 200);
    assert.equal(state.orders[orderShopping.id].manual_review_required, true);
    assert.equal(state.orders[orderDelivering.id].manual_review_required, true);
    assert.equal(state.orders[orderMixed.id].manual_review_required, true);

    // 1. Đơn shopping bị đánh dấu rà soát không thể chuyển sang delivering (shopper lẫn admin chưa gỡ cờ)
    const shopToDelivByShopper = await app.call('PATCH', `/api/orders/${orderShopping.id}/status`, {
      token: tokenFor('shopper'),
      body: { status: 'delivering' },
    });
    assert.equal(shopToDelivByShopper.status, 409);
    assert.equal(state.orders[orderShopping.id].status, 'shopping');
    assert.equal(state.orders[orderShopping.id].manual_review_required, true);

    const shopToDelivByAdminNoClear = await app.call('PATCH', `/api/orders/${orderShopping.id}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'delivering', note: 'Thử bỏ qua cờ' },
    });
    assert.equal(shopToDelivByAdminNoClear.status, 409);
    assert.equal(state.orders[orderShopping.id].status, 'shopping');
    assert.equal(state.orders[orderShopping.id].manual_review_required, true);

    // 2. Đơn delivering bị đánh dấu rà soát không thể chuyển sang delivered (và không auto-paid tiền mặt)
    const delivToDoneByShopper = await app.call('PATCH', `/api/orders/${orderDelivering.id}/status`, {
      token: tokenFor('shopper'),
      body: { status: 'delivered' },
    });
    assert.equal(delivToDoneByShopper.status, 409);
    assert.equal(state.orders[orderDelivering.id].status, 'delivering');
    assert.equal(state.orders[orderDelivering.id].payment_status, 'pending');
    assert.equal(state.orders[orderDelivering.id].manual_review_required, true);

    const delivToDoneByAdminNoClear = await app.call('PATCH', `/api/orders/${orderDelivering.id}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'delivered' },
    });
    assert.equal(delivToDoneByAdminNoClear.status, 409);
    assert.equal(state.orders[orderDelivering.id].manual_review_required, true);

    // Shopper được giao tự gửi clearManualReview cũng bị chặn 403
    const shopperTryClear = await app.call('PATCH', `/api/orders/${orderDelivering.id}/status`, {
      token: tokenFor('shopper'),
      body: { status: 'delivered', clearManualReview: true, note: 'Tự gỡ cờ' },
    });
    assert.equal(shopperTryClear.status, 403);
    assert.equal(state.orders[orderDelivering.id].manual_review_required, true);

    // 3. Shopper khác không thể xử lý đơn (kể cả có hay không clearManualReview)
    const otherShopperTry = await app.call('PATCH', `/api/orders/${orderShopping.id}/status`, {
      token: tokenFor('otherShopper'),
      body: { status: 'delivering' },
    });
    assert.equal(otherShopperTry.status, 403);

    const otherShopperClear = await app.call('PATCH', `/api/orders/${orderDelivering.id}/status`, {
      token: tokenFor('otherShopper'),
      body: { status: 'delivered', clearManualReview: true, note: 'Không phải shopper được giao' },
    });
    assert.equal(otherShopperClear.status, 403);

    // 4. Admin gỡ cờ nhưng thiếu note quyết định -> 400 (cờ không bị xóa)
    const adminClearNoNote = await app.call('PATCH', `/api/orders/${orderShopping.id}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'delivering', clearManualReview: true },
    });
    assert.equal(adminClearNoNote.status, 400);
    assert.equal(state.orders[orderShopping.id].manual_review_required, true);

    // 5. Admin gỡ cờ kèm note nhưng VẪN CÒN sản phẩm active thuộc sạp khóa -> bị chặn 409 (không tự loại/hoàn tồn/xóa cờ)
    const stockABeforeBlocked = state.products[PROD_A].stock_quantity;
    const movementsBeforeBlocked = state.stockMovements.length;
    const adminClearShopStillLocked = await app.call('PATCH', `/api/orders/${orderShopping.id}/status`, {
      token: tokenFor('admin1'),
      body: {
        status: 'delivering',
        clearManualReview: true,
        note: 'Thử chuyển tiếp khi chưa loại món sạp khóa',
      },
    });
    assert.equal(adminClearShopStillLocked.status, 409);
    assert.equal(state.orders[orderShopping.id].status, 'shopping');
    assert.equal(state.orders[orderShopping.id].manual_review_required, true);
    assert.equal(state.products[PROD_A].stock_quantity, stockABeforeBlocked);
    assert.equal(state.stockMovements.length, movementsBeforeBlocked);

    const adminClearDelivStillLocked = await app.call('PATCH', `/api/orders/${orderDelivering.id}/status`, {
      token: tokenFor('admin1'),
      body: {
        status: 'delivered',
        clearManualReview: true,
        note: 'Thử đánh dấu delivered khi còn món sạp khóa',
      },
    });
    assert.equal(adminClearDelivStillLocked.status, 409);
    assert.equal(state.orders[orderDelivering.id].status, 'delivering');
    assert.equal(state.orders[orderDelivering.id].payment_status, 'pending');
    assert.equal(state.orders[orderDelivering.id].manual_review_required, true);
    assert.equal(state.products[PROD_A].stock_quantity, stockABeforeBlocked);

    // 6. Đơn hỗn hợp QR đã paid đang shopping (sạp A khóa + sạp B còn approved):
    //    Sau khi loại món sạp A đúng quy trình hiện có (removed_stall_locked + stock_movements + refund partial),
    //    Admin mới được gỡ cờ và tiếp tục giao phần B; không hoàn tồn kho hai lần và không tạo refund trùng.
    const stockABeforeRemoval = state.products[PROD_A].stock_quantity;
    const stockBBeforeRemoval = state.products[PROD_B].stock_quantity;
    const lockedItemA = state.orderItems.find((i) => i.order_id === orderMixed.id && i.stall_id === STALL_A);

    // Admin chưa loại dòng PROD_A -> vẫn bị chặn 409
    const mixedBlocked = await app.call('PATCH', `/api/orders/${orderMixed.id}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'delivering', clearManualReview: true, note: 'Chưa xử lý dòng sạp A' },
    });
    assert.equal(mixedBlocked.status, 409);
    assert.equal(state.orders[orderMixed.id].manual_review_required, true);

    // Loại hợp lệ dòng PROD_A bằng quy trình hiện có: removed_stall_locked + stock_movements chống trùng + tính lại tổng + refund partial
    await fakeStallRepository.markOrderItemRemovedStallLocked(
      lockedItemA.id,
      'Loại sau rà soát thủ công do sạp A bị khóa',
      users.admin1.id
    );
    const mv1 = await fakeOrderRepository.recordRestoreMovementOnce({
      orderId: orderMixed.id,
      orderItemId: lockedItemA.id,
      productId: PROD_A,
      quantity: lockedItemA.quantity,
      movementType: 'restore_item_removed_stall_locked',
      reason: 'Loại món sạp A sau rà soát thủ công',
      performedBy: users.admin1.id,
    });
    assert.ok(mv1);
    const marked1 = await fakeOrderRepository.markOrderItemRestored(lockedItemA.id, lockedItemA.quantity);
    assert.ok(marked1);
    await fakeOrderRepository.restockProduct(PROD_A, lockedItemA.quantity);
    await fakeStallRepository.recalculateOrderTotalsFromActiveItems(orderMixed.id);

    const refundKey = `stall_lock_partial:${orderMixed.id}:${STALL_A}`;
    const createdPartialRefund = await fakeOrderRepository.createOrderRefund({
      orderId: orderMixed.id,
      marketId: MARKET_1,
      refundType: 'partial',
      triggerSource: 'stall_locked_partial',
      triggerStallId: STALL_A,
      amount: '100000.00',
      idempotencyKey: refundKey,
      reason: 'Hoàn phần thịt sạp A sau khi rà soát thủ công',
      createdBy: users.admin1.id,
    });
    assert.ok(createdPartialRefund);

    // Chống hoàn tồn kho trùng & chống tạo refund trùng
    const mvDup = await fakeOrderRepository.recordRestoreMovementOnce({
      orderId: orderMixed.id,
      orderItemId: lockedItemA.id,
      productId: PROD_A,
      quantity: lockedItemA.quantity,
      movementType: 'restore_item_removed_stall_locked',
      reason: 'Thử hoàn trùng',
      performedBy: users.admin1.id,
    });
    assert.equal(mvDup, null);
    assert.equal(await fakeOrderRepository.markOrderItemRestored(lockedItemA.id, lockedItemA.quantity), null);
    assert.equal(state.products[PROD_A].stock_quantity, stockABeforeRemoval + 1);
    assert.equal(state.products[PROD_B].stock_quantity, stockBBeforeRemoval);

    const dupRefundRepo = await fakeOrderRepository.createOrderRefund({
      orderId: orderMixed.id,
      marketId: MARKET_1,
      refundType: 'partial',
      triggerSource: 'stall_locked_partial',
      triggerStallId: STALL_A,
      amount: '100000.00',
      idempotencyKey: refundKey,
      reason: 'Thử tạo refund trùng',
      createdBy: users.admin1.id,
    });
    assert.equal(dupRefundRepo, null);
    assert.equal(state.orderRefunds.filter((r) => r.order_id === orderMixed.id).length, 1);

    // Thử tạo refund trùng qua API cùng idempotencyKey -> 409
    const dupRefundApi = await app.call('POST', `/api/orders/${orderMixed.id}/refunds`, {
      token: tokenFor('admin1'),
      body: { amount: 10000, reason: 'Trùng key qua API', idempotencyKey: refundKey },
    });
    assert.equal(dupRefundApi.status, 409);

    // Admin gỡ cờ sau khi đã loại xong dòng sạp A (vẫn còn dòng sạp B active) -> 200, ghi lịch sử và thông báo
    const adminResolveMixed = await app.call('PATCH', `/api/orders/${orderMixed.id}/status`, {
      token: tokenFor('admin1'),
      body: {
        status: 'delivering',
        clearManualReview: true,
        note: 'Đã loại món sạp A, tiếp tục giao phần rau sạp B',
      },
    });
    assert.equal(adminResolveMixed.status, 200);
    assert.equal(adminResolveMixed.json.data.status, 'delivering');
    assert.equal(adminResolveMixed.json.data.manual_review_required, false);
    assert.equal(adminResolveMixed.json.data.total_amount, '40000.00');
    const resolveHist = state.orderStatusHistory.filter((h) => h.order_id === orderMixed.id).at(-1);
    assert.equal(resolveHist.changed_by, users.admin1.id);
    assert.equal(resolveHist.new_status, 'delivering');
    assert.match(resolveHist.note, /gỡ cờ rà soát/);
    assert.ok(state.notifications.some((n) => n.user_id === users.customer.id && n.type === 'order_manual_review_resolved'));
    assert.ok(state.notifications.some((n) => n.user_id === users.shopper.id && n.type === 'order_manual_review_resolved'));

    // Shopper hoàn tất giao phần sạp B còn lại -> 200, payment_status vẫn là paid (có 1 refund partial)
    const deliveredMixed = await app.call('PATCH', `/api/orders/${orderMixed.id}/status`, {
      token: tokenFor('shopper'),
      body: { status: 'delivered' },
    });
    assert.equal(deliveredMixed.status, 200);
    assert.equal(deliveredMixed.json.data.status, 'delivered');
    assert.equal(deliveredMixed.json.data.payment_status, 'paid');
    assert.equal(state.products[PROD_A].stock_quantity, stockABeforeRemoval + 1);
    assert.equal(
      state.stockMovements.filter((m) => m.order_item_id === lockedItemA.id && m.movement_type === 'restore_item_removed_stall_locked').length,
      1
    );

    // 7. Admin hủy đơn đang rà soát KHÔNG kèm clearManualReview -> không tự xóa cờ
    const adminCancelKeepFlag = await app.call('PATCH', `/api/orders/${orderDelivering.id}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'cancelled', reason: 'Hàng không còn giao được' },
    });
    assert.equal(adminCancelKeepFlag.status, 200);
    assert.equal(adminCancelKeepFlag.json.data.status, 'cancelled');
    assert.equal(adminCancelKeepFlag.json.data.manual_review_required, true);
  });

  it('Kiểm tra error.middleware ở production chỉ công khai code BANK_TRANSFER_NOT_CONFIGURED và SQL parameterized', () => {
    const errorMiddleware = require('../src/middleware/error.middleware');
    const prevEnv = process.env.NODE_ENV;
    process.env.NODE_ENV = 'production';
    try {
      const send = (err) => {
        let out;
        errorMiddleware(err, { method: 'POST', originalUrl: '/api/orders' }, {
          headersSent: false,
          status(s) {
            this.s = s;
            return this;
          },
          json(body) {
            out = { status: this.s, body };
          },
        }, () => {});
        return out;
      };
      const e503Ok = Object.assign(new Error('Chưa cấu hình QR'), { status: 503, code: 'BANK_TRANSFER_NOT_CONFIGURED' });
      const e503Other = Object.assign(new Error('DB down'), { status: 503, code: 'ECONNREFUSED' });
      assert.equal(send(e503Ok).body.code, 'BANK_TRANSFER_NOT_CONFIGURED');
      assert.equal(send(e503Other).body.code, undefined);
      assert.equal(send(e503Other).body.stack, undefined);
    } finally {
      process.env.NODE_ENV = prevEnv;
    }

    const orderRepoSrc = fs.readFileSync(path.join(__dirname, '../src/repositories/order.repository.js'), 'utf8');
    assert.doesNotMatch(orderRepoSrc, /excluded_stall_locked|excluded_at|excluded_by|excluded_reason/);
    assert.match(orderRepoSrc, /removed_stall_locked/);
    assert.match(orderRepoSrc, /stock_movements/);
  });
});
