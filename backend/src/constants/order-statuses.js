// order-statuses.js
// Khai báo tập trung trạng thái đơn hàng và quy tắc chuyển đổi dùng chung toàn backend

// Danh sách trạng thái hợp lệ (giữ delivered và completed là hai trạng thái riêng biệt)
const ORDER_STATUSES = [
  'pending',
  'confirmed',
  'preparing',
  'ready',
  'shopping',
  'delivering',
  'delivered',
  'completed',
  'cancelled',
];

// Các trạng thái kết thúc hoàn toàn, không được phép quay lại trạng thái đang xử lý
const TERMINAL_ORDER_STATUSES = ['completed', 'cancelled'];

// Các trạng thái không còn được phép phân công lại người đi chợ hộ
const NON_ASSIGNABLE_ORDER_STATUSES = ['delivered', 'completed', 'cancelled'];

// Bảng chuyển đổi trạng thái hợp lệ theo quy trình đã thống nhất
const ALLOWED_ORDER_STATUS_TRANSITIONS = Object.freeze({
  pending: ['confirmed', 'cancelled'],
  confirmed: ['preparing', 'cancelled'],
  preparing: ['ready', 'cancelled'],
  ready: ['shopping', 'delivering', 'cancelled'],
  shopping: ['delivering', 'cancelled'],
  delivering: ['delivered', 'cancelled'],
  delivered: ['completed'],
  completed: [],
  cancelled: [],
});

// Chỉ cho shopper cập nhật các trạng thái thuộc tiến độ đi chợ và giao hàng
const ALLOWED_SHOPPER_ORDER_STATUS_TRANSITIONS = Object.freeze({
  ready: ['shopping'],
  shopping: ['delivering'],
  delivering: ['delivered'],
});

// Kiểm tra việc chuyển đổi từ trạng thái hiện tại sang trạng thái mới có hợp lệ hay không
function canTransitionOrderStatus(fromStatus, toStatus) {
  const allowedNext = ALLOWED_ORDER_STATUS_TRANSITIONS[fromStatus];
  if (!Array.isArray(allowedNext)) {
    return false;
  }
  return allowedNext.includes(toStatus);
}

module.exports = {
  ORDER_STATUSES,
  TERMINAL_ORDER_STATUSES,
  NON_ASSIGNABLE_ORDER_STATUSES,
  ALLOWED_ORDER_STATUS_TRANSITIONS,
  ALLOWED_SHOPPER_ORDER_STATUS_TRANSITIONS,
  canTransitionOrderStatus,
};
