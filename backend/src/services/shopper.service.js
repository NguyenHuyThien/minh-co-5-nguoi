// shopper.service.js
// Tầng service xử lý nghiệp vụ lấy danh sách shopper theo chợ dành cho admin

const authRepository = require('../repositories/auth.repository');
const shopperRepository = require('../repositories/shopper.repository');
const { USER_ROLES } = require('../constants/roles');

// Tạo đối tượng lỗi HTTP kèm mã trạng thái và mã nghiệp vụ
function createError(message, status, code) {
  const error = new Error(message);
  error.status = status;
  error.code = code;
  return error;
}

// Kiểm tra tài khoản admin còn tồn tại, đang hoạt động và đúng role admin
async function requireActiveAdmin(userId) {
  const user = await authRepository.findById(userId);
  if (!user || user.status !== 'active' || user.role !== USER_ROLES.ADMIN) {
    throw createError('Admin access required', 403, 'FORBIDDEN');
  }
  return user;
}

// Lấy danh sách shopper đang hoạt động thuộc chợ được yêu cầu
async function listActiveShoppersByMarket(adminId, marketId) {
  await requireActiveAdmin(adminId);
  return shopperRepository.findActiveByMarketId(marketId);
}

module.exports = {
  listActiveShoppersByMarket,
};
