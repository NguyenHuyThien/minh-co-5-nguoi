// stall-statuses.js
// Khai báo tập trung trạng thái sạp, trạng thái yêu cầu mở khóa và trạng thái dòng đơn hàng

const STALL_STATUSES = Object.freeze({
  PENDING: 'pending',
  APPROVED: 'approved',
  LOCKED: 'locked',
  REJECTED: 'rejected',
});

const STALL_STATUS_TRANSITIONS = Object.freeze({
  approved: 'locked',
  locked: 'approved',
});

const STALL_UNLOCK_REQUEST_STATUSES = Object.freeze([
  'pending',
  'approved',
  'rejected',
]);

const ORDER_ITEM_STATUSES = Object.freeze({
  ACTIVE: 'active',
  REMOVED_STALL_LOCKED: 'removed_stall_locked',
});

const STOCK_MOVEMENT_TYPES = Object.freeze({
  DEDUCT_ORDER: 'deduct_order',
  RESTORE_ORDER_CANCELLED: 'restore_order_cancelled',
  RESTORE_ITEM_REMOVED_STALL_LOCKED: 'restore_item_removed_stall_locked',
});

// Các trạng thái đơn trước khi đi chợ cho phép tự động hủy (nếu chỉ còn sạp bị khóa) hoặc loại món (nếu là đơn hỗn hợp)
const AUTO_ADJUSTABLE_ORDER_STATUSES = Object.freeze([
  'pending',
  'confirmed',
  'preparing',
  'ready',
]);

// Các trạng thái đơn đang đi chợ / đang giao cần chuyển rà soát thủ công, không tự loại/hủy/hoàn tồn
const MANUAL_REVIEW_ORDER_STATUSES = Object.freeze(['shopping', 'delivering']);

module.exports = {
  STALL_STATUSES,
  STALL_STATUS_TRANSITIONS,
  STALL_UNLOCK_REQUEST_STATUSES,
  ORDER_ITEM_STATUSES,
  STOCK_MOVEMENT_TYPES,
  AUTO_ADJUSTABLE_ORDER_STATUSES,
  MANUAL_REVIEW_ORDER_STATUSES,
};
