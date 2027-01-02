// stall-lock-unlock.test.js
// Kiểm thử HTTP và nghiệp vụ khóa/mở khóa sạp, yêu cầu mở khóa, giỏ hàng, đơn hàng hỗn hợp C03+B02, tồn kho và thông báo (mock DB có rollback)

const { describe, it, before, beforeEach, after } = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');
const fs = require('node:fs');
const path = require('node:path');
const t = require('./helpers/test-env');

t.setupEnv();

const MARKET_1 = '11111111-1111-4111-8111-111111111111';
const STALL_C03 = '20000000-0000-4000-8000-000000000c03';
const STALL_B02 = '20000000-0000-4000-8000-000000000b02';
const STALL_PENDING = '20000000-0000-4000-8000-000000000099';
const PROD_C03 = '30000000-0000-4000-8000-000000000c03';
const PROD_C03_HIDDEN = '30000000-0000-4000-8000-000000000c04';
const PROD_B02 = '30000000-0000-4000-8000-000000000b02';
const ORDER_ONLY_C03_PENDING = '40000000-0000-4000-8000-000000000001';
const ORDER_ONLY_C03_ASSIGNED = '40000000-0000-4000-8000-000000000002';
const ORDER_MIXED_PENDING = '40000000-0000-4000-8000-000000000003';
const ORDER_MIXED_SHOPPING = '40000000-0000-4000-8000-000000000004';
const ORDER_MIXED_DELIVERING = '40000000-0000-4000-8000-000000000005';
const ORDER_COMPLETED = '40000000-0000-4000-8000-000000000006';
const ORDER_UNDEDUCTED = '40000000-0000-4000-8000-000000000007';

const users = {
  admin1: { id: 'a0000000-0000-4000-8000-000000000001', role: 'admin', status: 'active', full_name: 'Admin 1', phone: '0900000001' },
  admin2: { id: 'a0000000-0000-4000-8000-000000000002', role: 'admin', status: 'active', full_name: 'Admin 2', phone: '0900000002' },
  merchantC03: { id: 'd0000000-0000-4000-8000-000000000003', role: 'merchant', status: 'active', full_name: 'Chủ sạp C03', phone: '0902000003' },
  merchantB02: { id: 'd0000000-0000-4000-8000-000000000002', role: 'merchant', status: 'active', full_name: 'Chủ sạp B02', phone: '0902000002' },
  customer: { id: 'c0000000-0000-4000-8000-000000000001', role: 'customer', status: 'active', full_name: 'Khách hàng 1', phone: '0901000001' },
  shopper: { id: 'e0000000-0000-4000-8000-000000000001', role: 'shopper', status: 'active', full_name: 'Shopper 1', phone: '0903000001', market_id: MARKET_1 },
};

// Dữ liệu mô phỏng trong bộ nhớ cho toàn bộ test suite
let state;
let failOnNextLockHistory;
let uploadedObjects;
let removedObjects;
let seq;

// Sinh UUID giả hợp lệ tăng dần cho các bản ghi mới trong test
function nextUuid(prefix = '90000000') {
  seq += 1;
  return `${prefix}-0000-4000-8000-${String(seq).padStart(12, '0')}`;
}

// Khởi tạo lại trạng thái dữ liệu mô phỏng trước mỗi test
function resetState() {
  seq = 0;
  failOnNextLockHistory = false;
  uploadedObjects = [];
  removedObjects = [];
  state = {
    markets: {
      [MARKET_1]: { id: MARKET_1, name: 'Chợ Bến Thành', status: 'active' },
    },
    stalls: {
      [STALL_C03]: {
        id: STALL_C03,
        market_id: MARKET_1,
        market_name: 'Chợ Bến Thành',
        market_status: 'active',
        area_name: 'Khu C',
        stall_code: 'C03',
        name: 'Sạp Hải Sản C03',
        owner_id: users.merchantC03.id,
        owner_name: users.merchantC03.full_name,
        status: 'approved',
        rejection_reason: null,
        updated_at: '2026-12-30T00:00:00.000Z',
      },
      [STALL_B02]: {
        id: STALL_B02,
        market_id: MARKET_1,
        market_name: 'Chợ Bến Thành',
        market_status: 'active',
        area_name: 'Khu B',
        stall_code: 'B02',
        name: 'Sạp Rau Củ B02',
        owner_id: users.merchantB02.id,
        owner_name: users.merchantB02.full_name,
        status: 'approved',
        rejection_reason: null,
        updated_at: '2026-12-30T00:00:00.000Z',
      },
      [STALL_PENDING]: {
        id: STALL_PENDING,
        market_id: MARKET_1,
        market_name: 'Chợ Bến Thành',
        market_status: 'active',
        area_name: 'Khu A',
        stall_code: 'A99',
        name: 'Sạp Trống A99',
        owner_id: null,
        owner_name: null,
        status: 'pending',
        rejection_reason: null,
        updated_at: '2026-12-30T00:00:00.000Z',
      },
    },
    products: {
      [PROD_C03]: {
        id: PROD_C03,
        stall_id: STALL_C03,
        stall_code: 'C03',
        stall_name: 'Sạp Hải Sản C03',
        market_id: MARKET_1,
        market_name: 'Chợ Bến Thành',
        name: 'Tôm sú tươi',
        unit: 'kg',
        price: '200000.00',
        image_url: null,
        stock_quantity: 10,
        is_in_stock: true,
        status: 'approved',
      },
      [PROD_C03_HIDDEN]: {
        id: PROD_C03_HIDDEN,
        stall_id: STALL_C03,
        stall_code: 'C03',
        stall_name: 'Sạp Hải Sản C03',
        market_id: MARKET_1,
        market_name: 'Chợ Bến Thành',
        name: 'Cua biển đang ẩn',
        unit: 'kg',
        price: '350000.00',
        image_url: null,
        stock_quantity: 5,
        is_in_stock: true,
        status: 'hidden',
      },
      [PROD_B02]: {
        id: PROD_B02,
        stall_id: STALL_B02,
        stall_code: 'B02',
        stall_name: 'Sạp Rau Củ B02',
        market_id: MARKET_1,
        market_name: 'Chợ Bến Thành',
        name: 'Cải xanh',
        unit: 'bó',
        price: '20000.00',
        image_url: null,
        stock_quantity: 20,
        is_in_stock: true,
        status: 'approved',
      },
    },
    orders: {
      [ORDER_ONLY_C03_PENDING]: {
        id: ORDER_ONLY_C03_PENDING, market_id: MARKET_1, customer_id: users.customer.id, shopper_id: null,
        status: 'pending', subtotal: '400000.00', delivery_fee: '15000.00', total_amount: '415000.00',
        payment_status: 'unpaid', cancellation_reason: null,
      },
      [ORDER_ONLY_C03_ASSIGNED]: {
        id: ORDER_ONLY_C03_ASSIGNED, market_id: MARKET_1, customer_id: users.customer.id, shopper_id: users.shopper.id,
        status: 'ready', subtotal: '200000.00', delivery_fee: '15000.00', total_amount: '215000.00',
        payment_status: 'unpaid', cancellation_reason: null,
      },
      [ORDER_MIXED_PENDING]: {
        id: ORDER_MIXED_PENDING, market_id: MARKET_1, customer_id: users.customer.id, shopper_id: null,
        status: 'pending', subtotal: '240000.00', delivery_fee: '15000.00', total_amount: '255000.00',
        payment_status: 'unpaid', cancellation_reason: null,
      },
      [ORDER_MIXED_SHOPPING]: {
        id: ORDER_MIXED_SHOPPING, market_id: MARKET_1, customer_id: users.customer.id, shopper_id: users.shopper.id,
        status: 'shopping', subtotal: '220000.00', delivery_fee: '15000.00', total_amount: '235000.00',
        payment_status: 'unpaid', cancellation_reason: null,
      },
      [ORDER_MIXED_DELIVERING]: {
        id: ORDER_MIXED_DELIVERING, market_id: MARKET_1, customer_id: users.customer.id, shopper_id: users.shopper.id,
        status: 'delivering', subtotal: '220000.00', delivery_fee: '15000.00', total_amount: '235000.00',
        payment_status: 'unpaid', cancellation_reason: null,
      },
      [ORDER_COMPLETED]: {
        id: ORDER_COMPLETED, market_id: MARKET_1, customer_id: users.customer.id, shopper_id: users.shopper.id,
        status: 'completed', subtotal: '200000.00', delivery_fee: '15000.00', total_amount: '215000.00',
        payment_status: 'paid', cancellation_reason: null,
      },
      [ORDER_UNDEDUCTED]: {
        id: ORDER_UNDEDUCTED, market_id: MARKET_1, customer_id: users.customer.id, shopper_id: null,
        status: 'pending', subtotal: '200000.00', delivery_fee: '15000.00', total_amount: '215000.00',
        payment_status: 'unpaid', cancellation_reason: null,
      },
    },
    orderItems: [
      { id: '50000000-0000-4000-8000-000000000001', order_id: ORDER_ONLY_C03_PENDING, product_id: PROD_C03, stall_id: STALL_C03, product_name: 'Tôm sú tươi', unit: 'kg', quantity: 2, line_total: '400000.00', item_status: 'active', stock_deducted: true, stock_restored_at: null, restored_quantity: null },
      { id: '50000000-0000-4000-8000-000000000002', order_id: ORDER_ONLY_C03_ASSIGNED, product_id: PROD_C03, stall_id: STALL_C03, product_name: 'Tôm sú tươi', unit: 'kg', quantity: 1, line_total: '200000.00', item_status: 'active', stock_deducted: true, stock_restored_at: null, restored_quantity: null },
      { id: '50000000-0000-4000-8000-000000000003', order_id: ORDER_MIXED_PENDING, product_id: PROD_C03, stall_id: STALL_C03, product_name: 'Tôm sú tươi', unit: 'kg', quantity: 1, line_total: '200000.00', item_status: 'active', stock_deducted: true, stock_restored_at: null, restored_quantity: null },
      { id: '50000000-0000-4000-8000-000000000004', order_id: ORDER_MIXED_PENDING, product_id: PROD_B02, stall_id: STALL_B02, product_name: 'Cải xanh', unit: 'bó', quantity: 2, line_total: '40000.00', item_status: 'active', stock_deducted: true, stock_restored_at: null, restored_quantity: null },
      { id: '50000000-0000-4000-8000-000000000005', order_id: ORDER_MIXED_SHOPPING, product_id: PROD_C03, stall_id: STALL_C03, product_name: 'Tôm sú tươi', unit: 'kg', quantity: 1, line_total: '200000.00', item_status: 'active', stock_deducted: true, stock_restored_at: null, restored_quantity: null },
      { id: '50000000-0000-4000-8000-000000000006', order_id: ORDER_MIXED_SHOPPING, product_id: PROD_B02, stall_id: STALL_B02, product_name: 'Cải xanh', unit: 'bó', quantity: 1, line_total: '20000.00', item_status: 'active', stock_deducted: true, stock_restored_at: null, restored_quantity: null },
      { id: '50000000-0000-4000-8000-000000000007', order_id: ORDER_MIXED_DELIVERING, product_id: PROD_C03, stall_id: STALL_C03, product_name: 'Tôm sú tươi', unit: 'kg', quantity: 1, line_total: '200000.00', item_status: 'active', stock_deducted: true, stock_restored_at: null, restored_quantity: null },
      { id: '50000000-0000-4000-8000-000000000008', order_id: ORDER_MIXED_DELIVERING, product_id: PROD_B02, stall_id: STALL_B02, product_name: 'Cải xanh', unit: 'bó', quantity: 1, line_total: '20000.00', item_status: 'active', stock_deducted: true, stock_restored_at: null, restored_quantity: null },
      { id: '50000000-0000-4000-8000-000000000009', order_id: ORDER_COMPLETED, product_id: PROD_C03, stall_id: STALL_C03, product_name: 'Tôm sú tươi', unit: 'kg', quantity: 1, line_total: '200000.00', item_status: 'active', stock_deducted: true, stock_restored_at: null, restored_quantity: null },
      { id: '50000000-0000-4000-8000-000000000010', order_id: ORDER_UNDEDUCTED, product_id: PROD_C03, stall_id: STALL_C03, product_name: 'Tôm sú tươi', unit: 'kg', quantity: 3, line_total: '600000.00', item_status: 'active', stock_deducted: false, stock_restored_at: null, restored_quantity: null },
    ],
    merchantViolations: [],
    stallStatusHistory: [],
    stallUnlockRequests: [],
    orderStatusHistory: [],
    stockMovements: [],
    notifications: [],
  };
}

// Tìm user theo ID trong danh sách giả lập
function findUserById(id) {
  return Object.values(users).find((u) => u.id === id) || null;
}

// Chạy callback mô phỏng transaction với snapshot để rollback thật khi ném lỗi
async function runWithSnapshot(callback) {
  const snapshot = JSON.parse(JSON.stringify(state));
  try {
    return await callback({});
  } catch (err) {
    state = snapshot;
    throw err;
  }
}

// Mô phỏng auth repository
const fakeAuthRepository = {
  findById: async (id) => findUserById(id),
  findAuthById: async (id) => findUserById(id),
};

// Mô phỏng Supabase Storage
const fakeStorage = {
  uploadObject: async (objectPath, buffer, mimeType) => {
    uploadedObjects.push({ objectPath, size: buffer.length, mimeType });
    return `https://mock.supabase.co/storage/v1/object/public/product-images/${objectPath}`;
  },
  removeObject: async (objectPath) => {
    removedObjects.push(objectPath);
  },
};

// Mô phỏng stall repository (kèm mô phỏng trigger trg_record_lock)
const fakeStallRepository = {
  withTransaction: runWithSnapshot,
  findAll: async ({ marketId, areaId, status } = {}) =>
    Object.values(state.stalls).filter((s) => {
      if (marketId && s.market_id !== marketId) return false;
      if (areaId && s.area_id !== areaId) return false;
      if (status && status !== 'all' && s.status !== status) return false;
      return true;
    }),
  findById: async (id) => (state.stalls[id] ? { ...state.stalls[id] } : null),
  findMarketIdByStallId: async (stallId) => (state.stalls[stallId] ? state.stalls[stallId].market_id : null),
  lockMarketForShare: async (marketId) => (state.markets[marketId] ? { ...state.markets[marketId] } : null),
  findByIdForUpdate: async (stallId) => (state.stalls[stallId] ? { ...state.stalls[stallId] } : null),
  lockStallRow: async (id, reason) => {
    const s = state.stalls[id];
    if (!s || s.status !== 'approved') return null;
    const prev = s.status;
    s.status = 'locked';
    s.rejection_reason = reason;
    s.updated_at = new Date().toISOString();
    // Mô phỏng trigger trg_record_lock: chỉ chèn 1 bản ghi khi approved -> locked và có owner_id
    if (prev === 'approved' && s.owner_id) {
      state.merchantViolations.push({
        id: nextUuid('60000000'),
        merchant_id: s.owner_id,
        market_id: s.market_id,
        stall_id: s.id,
        reason,
      });
    }
    return { ...s };
  },
  unlockStallRow: async (id) => {
    const s = state.stalls[id];
    if (!s || s.status !== 'locked') return null;
    s.status = 'approved';
    s.rejection_reason = null;
    s.updated_at = new Date().toISOString();
    // Không xóa merchantViolations
    return { ...s };
  },
  insertStallStatusHistory: async (entry) => {
    if (failOnNextLockHistory) {
      failOnNextLockHistory = false;
      throw new Error('DB insert stall_status_history failed');
    }
    const row = { id: nextUuid('70000000'), ...entry, created_at: new Date().toISOString() };
    state.stallStatusHistory.push(row);
    return row;
  },
  findMyStalls: async (ownerId) =>
    Object.values(state.stalls)
      .filter((s) => s.owner_id === ownerId)
      .map((s) => {
        const reqs = state.stallUnlockRequests
          .filter((r) => r.stall_id === s.id)
          .sort((a, b) => b.created_at.localeCompare(a.created_at));
        return {
          ...s,
          latest_unlock_request: reqs[0] || null,
        };
      }),
  findAffectedOrderIdsByStall: async (stallId) => {
    const ids = new Set();
    for (const item of state.orderItems) {
      const order = state.orders[item.order_id];
      if (
        item.stall_id === stallId &&
        item.item_status === 'active' &&
        order &&
        !['delivered', 'completed', 'cancelled'].includes(order.status)
      ) {
        ids.add(order.id);
      }
    }
    return [...ids].sort();
  },
  lockOrdersByIds: async (orderIds) =>
    orderIds.map((id) => state.orders[id]).filter(Boolean).map((o) => ({ ...o })),
  lockOrderItemsByOrderIds: async (orderIds) =>
    state.orderItems.filter((item) => orderIds.includes(item.order_id)).map((item) => ({ ...item })),
  markOrderItemRemovedStallLocked: async (orderItemId, reason, performedBy) => {
    const item = state.orderItems.find((i) => i.id === orderItemId);
    if (!item || item.item_status !== 'active') return null;
    item.item_status = 'removed_stall_locked';
    item.removal_reason = reason;
    item.removed_at = new Date().toISOString();
    item.removed_by = performedBy;
    return { ...item };
  },
  recalculateOrderTotalsFromActiveItems: async (orderId) => {
    const order = state.orders[orderId];
    const activeSumCents = state.orderItems
      .filter((i) => i.order_id === orderId && i.item_status === 'active')
      .reduce((sum, i) => sum + Math.round(Number(i.line_total) * 100), 0);
    const feeCents = Math.round(Number(order.delivery_fee) * 100);
    order.subtotal = (activeSumCents / 100).toFixed(2);
    order.total_amount = ((activeSumCents + feeCents) / 100).toFixed(2);
    return { id: order.id, subtotal: order.subtotal, delivery_fee: order.delivery_fee, total_amount: order.total_amount };
  },
};

// Mô phỏng stall unlock repository
const fakeStallUnlockRepository = {
  findPendingByStallId: async (stallId) =>
    state.stallUnlockRequests.find((r) => r.stall_id === stallId && r.status === 'pending') || null,
  createUnlockRequest: async (data) => {
    const exists = state.stallUnlockRequests.some(
      (r) => r.stall_id === data.stallId && r.status === 'pending'
    );
    if (exists) {
      const err = new Error('duplicate key value violates unique constraint');
      err.code = '23505';
      err.constraint = 'uq_stall_unlock_one_pending';
      throw err;
    }
    const row = {
      id: nextUuid('80000000'),
      stall_id: data.stallId,
      market_id: data.marketId,
      merchant_id: data.merchantId,
      lock_reason_snapshot: data.lockReasonSnapshot,
      explanation: data.explanation,
      evidence_image_url: data.evidenceImageUrl,
      status: 'pending',
      admin_note: null,
      reviewed_by: null,
      reviewed_at: null,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    state.stallUnlockRequests.push(row);
    return { ...row };
  },
  findAll: async ({ merchantId, stallId, marketId, status, page = 1, limit = 20 } = {}) => {
    const filtered = state.stallUnlockRequests.filter((r) => {
      if (merchantId && r.merchant_id !== merchantId) return false;
      if (stallId && r.stall_id !== stallId) return false;
      if (marketId && r.market_id !== marketId) return false;
      if (status && status !== 'all' && r.status !== status) return false;
      return true;
    });
    const offset = (page - 1) * limit;
    return { rows: filtered.slice(offset, offset + limit).map((r) => ({ ...r })), total: filtered.length };
  },
  findDetailById: async (requestId) => {
    const row = state.stallUnlockRequests.find((r) => r.id === requestId);
    if (!row) return null;
    const stall = state.stalls[row.stall_id];
    return {
      ...row,
      stall_code: stall.stall_code,
      stall_name: stall.name,
      stall_status: stall.status,
      current_stall_lock_reason: stall.rejection_reason,
    };
  },
  findByIdForUpdate: async (requestId) => {
    const row = state.stallUnlockRequests.find((r) => r.id === requestId);
    return row ? { ...row } : null;
  },
  updateDecision: async (requestId, { status, adminNote, reviewedBy }) => {
    const row = state.stallUnlockRequests.find((r) => r.id === requestId && r.status === 'pending');
    if (!row) return null;
    row.status = status;
    row.admin_note = adminNote;
    row.reviewed_by = reviewedBy;
    row.reviewed_at = new Date().toISOString();
    row.updated_at = row.reviewed_at;
    return { ...row };
  },
};

// Mô phỏng order repository (tôn trọng ràng buộc unique chống hoàn tồn kho trùng)
const fakeOrderRepository = {
  withTransaction: runWithSnapshot,
  findOrderForUpdate: async (orderId) => (state.orders[orderId] ? { ...state.orders[orderId] } : null),
  findOrderHeaderById: async (orderId) => {
    const o = state.orders[orderId];
    if (!o) return null;
    const items = state.orderItems.filter((i) => i.order_id === orderId);
    return {
      ...o,
      active_item_count: items.filter((i) => i.item_status === 'active').length,
      removed_item_count: items.filter((i) => i.item_status === 'removed_stall_locked').length,
    };
  },
  findOrderItemsByOrderId: async (orderId) =>
    state.orderItems
      .filter((i) => i.order_id === orderId)
      .map((i) => ({
        ...i,
        stall_status: state.stalls[i.stall_id].status,
        is_deliverable: i.item_status === 'active' && state.stalls[i.stall_id].status !== 'locked',
      })),
  findOrderStatusHistoryByOrderId: async (orderId) =>
    state.orderStatusHistory.filter((h) => h.order_id === orderId),
  findOrderItemsForRestock: async (orderId) =>
    state.orderItems
      .filter(
        (i) =>
          i.order_id === orderId &&
          i.item_status === 'active' &&
          i.stock_deducted === true &&
          i.stock_restored_at === null
      )
      .map((i) => ({ ...i })),
  lockProductsForUpdate: async (productIds) =>
    productIds.map((id) => ({ ...state.products[id] })).filter(Boolean),
  recordRestoreMovementOnce: async (mv) => {
    const duplicate = state.stockMovements.some(
      (m) =>
        m.order_item_id === mv.orderItemId &&
        ['restore_order_cancelled', 'restore_item_removed_stall_locked'].includes(m.movement_type)
    );
    if (duplicate) return null;
    const row = { id: nextUuid('55000000'), order_item_id: mv.orderItemId, movement_type: mv.movementType, quantity_delta: mv.quantity, product_id: mv.productId, order_id: mv.orderId };
    state.stockMovements.push(row);
    return row;
  },
  markOrderItemRestored: async (orderItemId, quantity) => {
    const item = state.orderItems.find((i) => i.id === orderItemId && i.stock_restored_at === null);
    if (!item) return null;
    item.stock_restored_at = new Date().toISOString();
    item.restored_quantity = quantity;
    return { id: item.id };
  },
  restockProduct: async (productId, quantity) => {
    const p = state.products[productId];
    p.stock_quantity += quantity;
    p.is_in_stock = p.stock_quantity > 0;
    return { ...p };
  },
  cancelOrderRow: async (orderId, reason) => {
    const o = state.orders[orderId];
    if (!o || ['delivered', 'completed', 'cancelled'].includes(o.status)) return null;
    o.status = 'cancelled';
    o.cancellation_reason = reason;
    return { ...o };
  },
  createOrderStatusHistory: async (entry) => {
    const row = { id: nextUuid('75000000'), ...entry, created_at: new Date().toISOString() };
    state.orderStatusHistory.push(row);
    return row;
  },
  countActiveItemsInOrder: async (orderId) =>
    state.orderItems.filter((i) => i.order_id === orderId && i.item_status === 'active').length,
  findLockedActiveItemsInOrder: async (orderId) =>
    state.orderItems.filter(
      (i) => i.order_id === orderId && i.item_status === 'active' && state.stalls[i.stall_id].status === 'locked'
    ),
  updateOrderStatusRow: async (orderId, newStatus, expectedStatus) => {
    const o = state.orders[orderId];
    if (!o || o.status !== expectedStatus) return null;
    o.status = newStatus;
    return { ...o };
  },
};

// Mô phỏng product repository
const fakeProductRepository = {
  findAll: async ({ stallId } = {}) => {
    const rows = Object.values(state.products).filter((p) => {
      const stall = state.stalls[p.stall_id];
      const market = state.markets[stall.market_id];
      if (p.status !== 'approved' || stall.status !== 'approved' || market.status !== 'active') {
        return false;
      }
      if (stallId && p.stall_id !== stallId) return false;
      return true;
    });
    return { rows, total: rows.length };
  },
  findById: async (id) => {
    const p = state.products[id];
    if (!p) return null;
    const stall = state.stalls[p.stall_id];
    if (p.status !== 'approved' || stall.status !== 'approved') return null;
    return { ...p };
  },
  findAvailabilityByIds: async (ids) =>
    ids
      .map((id) => state.products[id])
      .filter(Boolean)
      .map((p) => {
        const s = state.stalls[p.stall_id];
        const m = state.markets[s.market_id];
        return {
          ...p,
          stall_status: s.status,
          stall_rejection_reason: s.rejection_reason,
          market_status: m.status,
        };
      }),
};

// Mô phỏng notification repository
const fakeNotificationRepository = {
  createNotification: async (n) => {
    const row = { id: nextUuid('99000000'), user_id: n.userId, type: n.type, title: n.title, message: n.message, entity_type: n.entityType, entity_id: n.entityId, metadata: n.metadata, is_read: false, read_at: null, created_at: new Date().toISOString() };
    state.notifications.push(row);
    return row;
  },
  createNotifications: async (list) => {
    const out = [];
    for (const n of list) {
      out.push(await fakeNotificationRepository.createNotification(n));
    }
    return out;
  },
  findActiveAdminIds: async () => [users.admin1.id, users.admin2.id],
  findByUserId: async ({ userId, isRead, page = 1, limit = 20 }) => {
    const own = state.notifications.filter((n) => n.user_id === userId);
    const filtered = own.filter((n) => (typeof isRead === 'boolean' ? n.is_read === isRead : true));
    return {
      rows: filtered.slice((page - 1) * limit, page * limit),
      total: filtered.length,
      unreadCount: own.filter((n) => !n.is_read).length,
    };
  },
  findById: async (id) => state.notifications.find((n) => n.id === id) || null,
  markAsRead: async (id, userId) => {
    const n = state.notifications.find((x) => x.id === id && x.user_id === userId);
    if (!n) return null;
    n.is_read = true;
    n.read_at = new Date().toISOString();
    return { ...n };
  },
};

const originalLoad = Module._load;
Module._load = function load(request, parent, isMain) {
  if (request === '../repositories/auth.repository') return fakeAuthRepository;
  if (request === '../repositories/stall.repository') return fakeStallRepository;
  if (request === '../repositories/stall-unlock.repository') return fakeStallUnlockRepository;
  if (request === '../repositories/order.repository') return fakeOrderRepository;
  if (request === '../repositories/product.repository') return fakeProductRepository;
  if (request === '../repositories/notification.repository') return fakeNotificationRepository;
  if (request === '../utils/supabase-storage') return fakeStorage;
  return originalLoad.call(this, request, parent, isMain);
};

const { generateToken } = require('../src/utils/jwt');
const tokenFor = (key) => generateToken({ id: users[key].id, role: users[key].role });

// Tạo payload multipart/form-data tối giản kèm ảnh PNG hợp lệ (tùy chọn)
function buildMultipartPayload(explanation, includePng = true) {
  const boundary = '----TestBoundary12345';
  const parts = [
    Buffer.from(
      `--${boundary}\r\nContent-Disposition: form-data; name="explanation"\r\n\r\n${explanation}\r\n`
    ),
  ];
  if (includePng) {
    const pngBytes = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13]);
    parts.push(
      Buffer.from(
        `--${boundary}\r\nContent-Disposition: form-data; name="evidence"; filename="proof.png"\r\nContent-Type: image/png\r\n\r\n`
      ),
      pngBytes,
      Buffer.from('\r\n')
    );
  }
  parts.push(Buffer.from(`--${boundary}--\r\n`));
  return {
    contentType: `multipart/form-data; boundary=${boundary}`,
    body: Buffer.concat(parts),
  };
}

// Gửi request multipart thô tới server kiểm thử
async function sendRawMultipart(baseUrl, pathName, token, multipart) {
  const res = await fetch(`${baseUrl}${pathName}`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': multipart.contentType,
    },
    body: multipart.body,
  });
  const json = await res.json().catch(() => null);
  return { status: res.status, json };
}

describe('Nghiệp vụ khóa/mở khóa sạp, yêu cầu mở khóa, giỏ hàng, đơn hàng C03+B02 và tồn kho', () => {
  let app;

  before(async () => {
    app = await t.startApp();
  });

  beforeEach(() => {
    resetState();
  });

  after(async () => {
    Module._load = originalLoad;
    if (app) await app.close();
  });

  it('Nhóm A: Admin khóa sạp bắt buộc lý do, lưu rejection_reason, ghi vi phạm 1 lần, rollback khi lỗi DB', async () => {
    // Thiếu lý do / toàn khoảng trắng / sai quyền -> 400 / 403
    assert.equal((await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, { token: tokenFor('admin1'), body: { status: 'locked' } })).status, 400);
    assert.equal((await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, { token: tokenFor('admin1'), body: { status: 'locked', reason: '   ' } })).status, 400);
    assert.equal((await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, { token: tokenFor('merchantC03'), body: { status: 'locked', reason: 'Hack' } })).status, 403);
    assert.equal((await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, { token: tokenFor('admin1'), body: { status: 'approved' } })).status, 409);

    // Lỗi DB giữa chừng -> rollback toàn bộ (sạp vẫn approved, không có violation, không đổi đơn)
    failOnNextLockHistory = true;
    const failRes = await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'locked', reason: 'Sạp vi phạm vệ sinh' },
    });
    assert.equal(failRes.status, 500);
    assert.equal(state.stalls[STALL_C03].status, 'approved');
    assert.equal(state.stalls[STALL_C03].rejection_reason, null);
    assert.equal(state.merchantViolations.length, 0);
    assert.equal(state.products[PROD_C03].stock_quantity, 10);

    // Khóa hợp lệ đồng thời 2 request -> đúng 1 thành công, 1 trả 409, ghi vi phạm đúng 1 lần
    const [r1, r2] = await Promise.all([
      app.call('PATCH', `/api/stalls/${STALL_C03}/status`, {
        token: tokenFor('admin1'),
        body: { status: 'locked', reason: '  Sạp vi phạm vệ sinh  ' },
      }),
      app.call('PATCH', `/api/stalls/${STALL_C03}/status`, {
        token: tokenFor('admin2'),
        body: { status: 'locked', reason: 'Trùng yêu cầu khóa' },
      }),
    ]);
    assert.deepEqual([r1.status, r2.status].sort(), [200, 409]);
    assert.equal(state.stalls[STALL_C03].status, 'locked');
    assert.equal(state.stalls[STALL_C03].rejection_reason, 'Sạp vi phạm vệ sinh');
    assert.equal(state.merchantViolations.length, 1);
    assert.equal(state.merchantViolations[0].reason, 'Sạp vi phạm vệ sinh');

    // Khóa lại sạp đang locked -> 409
    assert.equal((await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, { token: tokenFor('admin1'), body: { status: 'locked', reason: 'Khóa nữa' } })).status, 409);

    // Mở khóa -> về approved, xóa rejection_reason nhưng giữ nguyên merchant_violations
    const unlockRes = await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'approved' },
    });
    assert.equal(unlockRes.status, 200);
    assert.equal(state.stalls[STALL_C03].status, 'approved');
    assert.equal(state.stalls[STALL_C03].rejection_reason, null);
    assert.equal(state.merchantViolations.length, 1);
    // Sản phẩm hidden không tự động được duyệt lại
    assert.equal(state.products[PROD_C03_HIDDEN].status, 'hidden');
  });

  it('Nhóm B: Luồng tiểu thương gửi yêu cầu mở khóa (có/không ảnh) và Admin xét duyệt/từ chối chống trùng đồng thời', async () => {
    // Khóa sạp C03 trước
    await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'locked', reason: 'Thiếu giấy kiểm dịch' },
    });

    // Tiểu thương xem sạp của mình thấy lý do khóa
    const myStalls = await app.call('GET', '/api/stalls/mine', { token: tokenFor('merchantC03') });
    assert.equal(myStalls.status, 200);
    assert.equal(myStalls.json.data.length, 1);
    assert.equal(myStalls.json.data[0].rejection_reason, 'Thiếu giấy kiểm dịch');

    // Người không sở hữu / sạp chưa khóa / giải trình rỗng bị chặn
    assert.equal((await app.call('POST', `/api/stalls/${STALL_C03}/unlock-requests`, { token: tokenFor('merchantB02'), body: { explanation: 'Không phải sạp tôi' } })).status, 403);
    assert.equal((await app.call('POST', `/api/stalls/${STALL_B02}/unlock-requests`, { token: tokenFor('merchantB02'), body: { explanation: 'Chưa khóa' } })).status, 409);
    assert.equal((await app.call('POST', `/api/stalls/${STALL_C03}/unlock-requests`, { token: tokenFor('merchantC03'), body: { explanation: '   ' } })).status, 400);

    // Gửi yêu cầu kèm ảnh PNG hợp lệ (multipart)
    const mp = buildMultipartPayload('Đã bổ sung đầy đủ giấy kiểm dịch', true);
    const created1 = await sendRawMultipart(app.base, `/api/stalls/${STALL_C03}/unlock-requests`, tokenFor('merchantC03'), mp);
    assert.equal(created1.status, 201);
    assert.ok(created1.json.data.evidence_image_url);
    assert.equal(uploadedObjects.length, 1);

    // Gửi trùng yêu cầu pending -> 409 và không upload thêm file rác
    const dup = await app.call('POST', `/api/stalls/${STALL_C03}/unlock-requests`, {
      token: tokenFor('merchantC03'),
      body: { explanation: 'Gửi lần 2 khi còn pending' },
    });
    assert.equal(dup.status, 409);

    // Tiểu thương khác không được xem chi tiết yêu cầu của merchantC03
    assert.equal((await app.call('GET', `/api/stalls/my-unlock-requests/${created1.json.data.id}`, { token: tokenFor('merchantB02') })).status, 403);

    // Admin từ chối thiếu lý do -> 400; từ chối hợp lệ -> sạp vẫn locked, giữ lý do khóa ban đầu
    assert.equal((await app.call('PATCH', `/api/admin/stall-unlock-requests/${created1.json.data.id}/reject`, { token: tokenFor('admin1'), body: { reason: '  ' } })).status, 400);
    const rejectRes = await app.call('PATCH', `/api/admin/stall-unlock-requests/${created1.json.data.id}/reject`, {
      token: tokenFor('admin1'),
      body: { reason: 'Ảnh mờ, vui lòng chụp lại' },
    });
    assert.equal(rejectRes.status, 200);
    assert.equal(rejectRes.json.data.status, 'rejected');
    assert.equal(state.stalls[STALL_C03].status, 'locked');
    assert.equal(state.stalls[STALL_C03].rejection_reason, 'Thiếu giấy kiểm dịch');

    // Tiểu thương gửi yêu cầu mới không ảnh -> được phép; giữ nguyên lịch sử cũ
    const created2 = await app.call('POST', `/api/stalls/${STALL_C03}/unlock-requests`, {
      token: tokenFor('merchantC03'),
      body: { explanation: 'Đã nộp lại bản gốc tại BQL chợ' },
    });
    assert.equal(created2.status, 201);
    assert.equal(created2.json.data.evidence_image_url, null);

    // Hai Admin cùng duyệt một yêu cầu -> đúng 1 thành công (200), 1 thất bại (409)
    const [a1, a2] = await Promise.all([
      app.call('PATCH', `/api/admin/stall-unlock-requests/${created2.json.data.id}/approve`, { token: tokenFor('admin1'), body: {} }),
      app.call('PATCH', `/api/admin/stall-unlock-requests/${created2.json.data.id}/approve`, { token: tokenFor('admin2'), body: {} }),
    ]);
    assert.deepEqual([a1.status, a2.status].sort(), [200, 409]);
    assert.equal(state.stalls[STALL_C03].status, 'approved');
    assert.equal(state.stalls[STALL_C03].rejection_reason, null);
    assert.equal(state.merchantViolations.length, 1);

    // Admin lọc danh sách yêu cầu theo status
    const rejectedList = await app.call('GET', '/api/admin/stall-unlock-requests?status=rejected', { token: tokenFor('admin1') });
    assert.equal(rejectedList.status, 200);
    assert.equal(rejectedList.json.pagination.total, 1);
    const myHistory = await app.call('GET', '/api/stalls/my-unlock-requests', { token: tokenFor('merchantC03') });
    assert.equal(myHistory.json.pagination.total, 2);
  });

  it('Nhóm C: Ẩn sản phẩm của sạp bị khóa, kiểm tra giỏ hàng POST /api/cart/validate và hiện lại khi mở khóa', async () => {
    await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'locked', reason: 'Tạm ngưng kiểm tra' },
    });

    // Public list không còn PROD_C03 nhưng vẫn có PROD_B02
    const listRes = await app.call('GET', '/api/products');
    assert.equal(listRes.status, 200);
    const ids = listRes.json.data.map((p) => p.id);
    assert.ok(!ids.includes(PROD_C03));
    assert.ok(ids.includes(PROD_B02));

    // Giỏ hàng phát hiện sản phẩm sạp khóa và chặn tăng số lượng
    const cartRes = await app.call('POST', '/api/cart/validate', {
      body: {
        items: [
          { productId: PROD_C03, quantity: 1 },
          { productId: PROD_B02, quantity: 2 },
        ],
      },
    });
    assert.equal(cartRes.status, 200);
    assert.equal(cartRes.json.data.can_checkout, false);
    assert.equal(cartRes.json.data.unavailable_count, 1);
    const c03Item = cartRes.json.data.items.find((i) => i.product_id === PROD_C03);
    assert.equal(c03Item.available, false);
    assert.equal(c03Item.can_increase_quantity, false);
    assert.equal(c03Item.reason_code, 'STALL_LOCKED');
    assert.ok(c03Item.reason.includes('Tạm ngưng kiểm tra'));

    // Mở khóa -> PROD_C03 hiển thị lại, PROD_C03_HIDDEN vẫn ẩn
    await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'approved' },
    });
    const afterUnlock = await app.call('GET', '/api/products');
    const afterIds = afterUnlock.json.data.map((p) => p.id);
    assert.ok(afterIds.includes(PROD_C03));
    assert.ok(!afterIds.includes(PROD_C03_HIDDEN));
  });

  it('Nhóm D & E: Khóa C03 xử lý đúng đơn chỉ C03, đơn hỗn hợp C03+B02, đơn delivering, completed và chống hoàn tồn kho trùng', async () => {
    const initialC03Stock = state.products[PROD_C03].stock_quantity; // 10
    const initialB02Stock = state.products[PROD_B02].stock_quantity; // 20

    const lockRes = await app.call('PATCH', `/api/stalls/${STALL_C03}/status`, {
      token: tokenFor('admin1'),
      body: { status: 'locked', reason: 'Vi phạm ATVSTP' },
    });
    assert.equal(lockRes.status, 200);
    const impact = lockRes.json.data.affected_orders;

    // 1. Đơn chỉ C03 (pending, ready, và đơn chưa trừ tồn) bị hủy
    assert.equal(state.orders[ORDER_ONLY_C03_PENDING].status, 'cancelled');
    assert.equal(state.orders[ORDER_ONLY_C03_ASSIGNED].status, 'cancelled');
    assert.equal(state.orders[ORDER_UNDEDUCTED].status, 'cancelled');
    assert.ok(state.orders[ORDER_ONLY_C03_PENDING].cancellation_reason.includes('C03'));

    // 2. Đơn hỗn hợp C03+B02 (pending): KHÔNG hủy, chỉ loại C03, giữ B02 & giữ delivery_fee
    assert.equal(state.orders[ORDER_MIXED_PENDING].status, 'pending');
    assert.equal(state.orders[ORDER_MIXED_PENDING].delivery_fee, '15000.00');
    assert.equal(state.orders[ORDER_MIXED_PENDING].subtotal, '40000.00');
    assert.equal(state.orders[ORDER_MIXED_PENDING].total_amount, '55000.00');

    // Bản ghi order_items C03 vẫn tồn tại (không xóa), đánh dấu removed_stall_locked
    const mixedC03Row = state.orderItems.find((i) => i.id === '50000000-0000-4000-8000-000000000003');
    assert.equal(mixedC03Row.item_status, 'removed_stall_locked');
    assert.ok(mixedC03Row.removal_reason.includes('Vi phạm ATVSTP'));

    // 3. Đơn đang shopping và delivering không tự hủy/loại/hoàn tồn mà vào requires_manual_review
    assert.equal(state.orders[ORDER_MIXED_SHOPPING].status, 'shopping');
    assert.equal(state.orders[ORDER_MIXED_SHOPPING].subtotal, '220000.00');
    assert.equal(state.orders[ORDER_MIXED_SHOPPING].total_amount, '235000.00');
    const shoppingC03Row = state.orderItems.find((i) => i.id === '50000000-0000-4000-8000-000000000005');
    assert.equal(shoppingC03Row.item_status, 'active');

    assert.equal(state.orders[ORDER_MIXED_DELIVERING].status, 'delivering');
    assert.equal(impact.requires_manual_review.length, 2);
    assert.deepEqual(
      impact.requires_manual_review.map((r) => r.order_id).sort(),
      [ORDER_MIXED_SHOPPING, ORDER_MIXED_DELIVERING].sort()
    );

    // 4. Đơn đã completed không bị động chạm
    assert.equal(state.orders[ORDER_COMPLETED].status, 'completed');

    // 5. Tồn kho C03 được hoàn CHÍNH XÁC:
    // ONLY_C03_PENDING (+2) + ONLY_C03_ASSIGNED (+1) + MIXED_PENDING (+1) = +4
    // ORDER_UNDEDUCTED (stock_deducted=false), SHOPPING, DELIVERING, COMPLETED -> KHÔNG cộng!
    assert.equal(state.products[PROD_C03].stock_quantity, initialC03Stock + 4);
    // Tồn kho B02 không đổi!
    assert.equal(state.products[PROD_B02].stock_quantity, initialB02Stock);

    // 6. Hủy tiếp đơn hỗn hợp ORDER_MIXED_PENDING -> CHỈ hoàn B02 (+2), TUYỆT ĐỐI KHÔNG hoàn trùng C03!
    const cancelMixed = await app.call('PATCH', `/api/orders/${ORDER_MIXED_PENDING}/cancel`, {
      token: tokenFor('customer'),
      body: { reason: 'Khách không muốn mua phần còn lại' },
    });
    assert.equal(cancelMixed.status, 200);
    assert.equal(state.products[PROD_C03].stock_quantity, initialC03Stock + 4);
    assert.equal(state.products[PROD_B02].stock_quantity, initialB02Stock + 2);

    // 7. Thông báo nội bộ được tạo cho khách hàng, shopper và merchant
    const custNotifs = await app.call('GET', '/api/notifications', { token: tokenFor('customer') });
    assert.equal(custNotifs.status, 200);
    assert.ok(custNotifs.json.unread_count >= 4);
    assert.equal(custNotifs.json.push_notification_enabled, false);
    const shopperNotifs = await app.call('GET', '/api/notifications', { token: tokenFor('shopper') });
    assert.ok(shopperNotifs.json.unread_count >= 3);
    const firstNotifId = custNotifs.json.data[0].id;
    assert.equal((await app.call('PATCH', `/api/notifications/${firstNotifId}/read`, { token: tokenFor('merchantB02') })).status, 403);
    assert.equal((await app.call('PATCH', `/api/notifications/${firstNotifId}/read`, { token: tokenFor('customer') })).status, 200);
  });

  it('Kiểm tra SQL parameterized trong các repository mới và cập nhật', () => {
    const repoFiles = [
      path.join(__dirname, '../src/repositories/stall.repository.js'),
      path.join(__dirname, '../src/repositories/stall-unlock.repository.js'),
      path.join(__dirname, '../src/repositories/notification.repository.js'),
    ];
    for (const file of repoFiles) {
      const src = fs.readFileSync(file, 'utf8');
      assert.ok(
        !/\$\{(?!params\.length|whereClause|limitPlaceholder|offsetPlaceholder|UNLOCK_REQUEST_SELECT|conditions\.join\(' AND '\))/.test(src),
        `Unsafe SQL interpolation detected in ${file}`
      );
    }
  });
});
