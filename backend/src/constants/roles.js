// Khai báo các role người dùng của ứng dụng

const USER_ROLES = {
  CUSTOMER: 'customer',
  MERCHANT: 'merchant',
  SHOPPER: 'shopper',
  // Role admin chỉ dành cho Ban quản lý, không được đăng ký công khai
  ADMIN: 'admin',
};

module.exports = {
  USER_ROLES,
};
