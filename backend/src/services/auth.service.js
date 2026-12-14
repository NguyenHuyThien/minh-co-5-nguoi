// auth.service.js
// Tầng service chứa nghiệp vụ xác thực

const authRepository = require('../repositories/auth.repository');
const { generateToken } = require('../utils/jwt');
const { hashPassword, comparePassword } = require('../utils/password'); // hàm tiện ích dùng chung
const { USER_ROLES } = require('../constants/roles');

// Tạo lỗi HTTP kèm mã trạng thái và mã nghiệp vụ
function createError(message, status, code) {
  const err = new Error(message);
  err.status = status;
  err.code = code;
  return err;
}

// Danh sách role được phép đăng ký công khai
const ALLOWED_REGISTRATION_ROLES = [USER_ROLES.CUSTOMER, USER_ROLES.MERCHANT, USER_ROLES.SHOPPER];

// Đăng ký tài khoản người dùng mới
async function register(data) {
  const { email, password, role, full_name, phone } = data;

  // Kiểm tra role đăng ký
  if (!ALLOWED_REGISTRATION_ROLES.includes(role)) {
    throw createError('Invalid role for registration', 400, 'INVALID_ROLE');
  }

  // full_name is required by the database schema
  if (!full_name || String(full_name).trim() === '') {
    throw createError('Full name is required', 400, 'VALIDATION_ERROR');
  }

  // Kiểm tra email đã tồn tại hay chưa
  const existing = await authRepository.findByEmail(email);
  if (existing) {
    throw createError('Email already exists', 409, 'EMAIL_EXISTS');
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

  let user;
  try {
    user = await authRepository.create(userPayload);
  } catch (dbError) {
    // Trùng email/số điện thoại khi hai request đồng thời hoặc khác hoa thường
    if (dbError.code === '23505') {
      const isPhone = String(dbError.constraint || '').includes('phone');
      throw isPhone
        ? createError('Phone number already exists', 409, 'PHONE_EXISTS')
        : createError('Email already exists', 409, 'EMAIL_EXISTS');
    }
    throw dbError;
  }
  // Loại bỏ trường nhạy cảm trước khi trả về
  const { password_hash, ...safeUser } = user;
  return safeUser;
}

// Xác thực thông tin đăng nhập và cấp JWT
async function login({ email, password }) {
  const user = await authRepository.findByEmail(email);
  if (!user) {
    throw createError('Invalid credentials', 401, 'INVALID_CREDENTIALS');
  }

  const match = await comparePassword(password, user.password_hash);
  if (!match) {
    throw createError('Invalid credentials', 401, 'INVALID_CREDENTIALS');
  }

  // Kiểm tra trạng thái tài khoản
  if (user.status && user.status !== 'active') {
    throw createError('Account not active', 403, 'ACCOUNT_INACTIVE');
  }

  const token = generateToken({ id: user.id, role: user.role });
  const { password_hash, ...safeUser } = user;
  return { token, user: safeUser };
}

// Lấy thông tin người dùng theo ID
async function getUserById(id) {
  const user = await authRepository.findById(id);
  if (!user) {
    throw createError('User not found', 404, 'USER_NOT_FOUND');
  }
  const { password_hash, ...safeUser } = user;
  return safeUser;
}

module.exports = { register, login, getUserById };
