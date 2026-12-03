// auth.service.js
// Tầng service chứa nghiệp vụ xác thực

const authRepository = require('../repositories/auth.repository');
const { generateToken } = require('../utils/jwt');
const { hashPassword, comparePassword } = require('../utils/password'); // hàm tiện ích dùng chung
const { USER_ROLES } = require('../constants/roles');

// Danh sách role được phép đăng ký công khai
const ALLOWED_REGISTRATION_ROLES = [USER_ROLES.CUSTOMER, USER_ROLES.MERCHANT, USER_ROLES.SHOPPER];

// Đăng ký tài khoản người dùng mới
async function register(data) {
  const { email, password, role, full_name, phone } = data;

  // Kiểm tra role đăng ký
  if (!ALLOWED_REGISTRATION_ROLES.includes(role)) {
    throw new Error('Invalid role for registration');
  }

  // full_name is required by the database schema
  if (!full_name || String(full_name).trim() === '') {
    const err = new Error('Full name is required');
    err.status = 400;
    throw err;
  }

  // Kiểm tra email đã tồn tại hay chưa
  const existing = await authRepository.findByEmail(email);
  if (existing) {
    const err = new Error('Email already exists');
    err.code = 'EMAIL_EXISTS';
    throw err;
  }

  // Mã hóa mật khẩu
  const passwordHash = await hashPassword(password);

  // Tài khoản mới luôn có trạng thái active
  // Việc phê duyệt merchant được theo dõi qua bảng stall_applications
  const userPayload = {
    email,
    password_hash: passwordHash,
    role,
    status: 'active',
    full_name: full_name.trim(),
  };

  // Chỉ lưu số điện thoại khi có giá trị
  if (phone && String(phone).trim() !== '') {
    userPayload.phone = String(phone).trim();
  }

  const user = await authRepository.create(userPayload);
  // Loại bỏ trường nhạy cảm trước khi trả về
  const { password_hash, ...safeUser } = user;
  return safeUser;
}

// Xác thực thông tin đăng nhập và cấp JWT
async function login({ email, password }) {
  const user = await authRepository.findByEmail(email);
  if (!user) {
    const err = new Error('Invalid credentials');
    err.code = 'INVALID_CREDENTIALS';
    throw err;
  }

  const match = await comparePassword(password, user.password_hash);
  if (!match) {
    const err = new Error('Invalid credentials');
    err.code = 'INVALID_CREDENTIALS';
    throw err;
  }

  // Kiểm tra trạng thái tài khoản
  if (user.status && user.status !== 'active') {
    const err = new Error('Account not active');
    err.code = 'ACCOUNT_INACTIVE';
    throw err;
  }

  const token = generateToken({ id: user.id, role: user.role });
  const { password_hash, ...safeUser } = user;
  return { token, user: safeUser };
}

// Lấy thông tin người dùng theo ID
async function getUserById(id) {
  const user = await authRepository.findById(id);
  if (!user) {
    const err = new Error('User not found');
    err.code = 'USER_NOT_FOUND';
    throw err;
  }
  const { password_hash, ...safeUser } = user;
  return safeUser;
}

module.exports = { register, login, getUserById };
