// complaint-statuses.js
// Khai báo tập trung trạng thái khiếu nại và quy tắc chuyển đổi dùng chung toàn backend

// Danh sách trạng thái hợp lệ theo ràng buộc bảng complaints trong database/schema.sql
const COMPLAINT_STATUSES = [
  'pending',
  'processing',
  'resolved',
  'rejected',
];

// Các trạng thái đã đóng, không được phép chỉnh sửa nội dung xử lý hay thay đổi trạng thái
const CLOSED_COMPLAINT_STATUSES = ['resolved', 'rejected'];

// Bảng chuyển đổi trạng thái khiếu nại hợp lệ cho Admin/BQL
const ALLOWED_COMPLAINT_STATUS_TRANSITIONS = Object.freeze({
  pending: ['processing', 'rejected'],
  processing: ['resolved', 'rejected'],
  resolved: [],
  rejected: [],
});

// Kiểm tra việc chuyển đổi từ trạng thái hiện tại sang trạng thái mới có hợp lệ hay không
function canTransitionComplaintStatus(fromStatus, toStatus) {
  const allowedNext = ALLOWED_COMPLAINT_STATUS_TRANSITIONS[fromStatus];
  if (!Array.isArray(allowedNext)) {
    return false;
  }
  return allowedNext.includes(toStatus);
}

module.exports = {
  COMPLAINT_STATUSES,
  CLOSED_COMPLAINT_STATUSES,
  ALLOWED_COMPLAINT_STATUS_TRANSITIONS,
  canTransitionComplaintStatus,
};
