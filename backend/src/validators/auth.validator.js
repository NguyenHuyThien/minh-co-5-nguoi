// auth.validator.js
// Middleware kiểm tra dữ liệu đầu vào cho API xác thực

// Cắt khoảng trắng đầu/cuối email, tuyệt đối không đổi chữ hoa/thường
function trimEmail(body) {
  if (body && typeof body.email === 'string') {
    body.email = body.email.trim();
  }
}

// Kiểm tra định dạng email hợp lệ
function validateEmail(email) {
  const re = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
  return re.test(email);
}

// Kiểm tra dữ liệu đăng ký tài khoản
function validateRegister(req, res, next) {
  trimEmail(req.body);
  const { email, password, role, full_name } = req.body;
  const errors = [];

  if (!full_name || String(full_name).trim() === '') errors.push('Full name is required');

  if (!email) errors.push('Email is required');
  else if (!validateEmail(email)) errors.push('Invalid email format');

  if (!password) errors.push('Password is required');
  else if (password.length < 8) errors.push('Password must be at least 8 characters');

  const allowedRoles = ['customer', 'merchant', 'shopper'];
  if (!role) errors.push('Role is required');
  else if (!allowedRoles.includes(role)) errors.push('Invalid role');

  if (errors.length > 0) {
    const err = new Error(errors.join('; '));
    err.status = 400;
    return next(err);
  }
  next();
}

// Kiểm tra dữ liệu đăng nhập
function validateLogin(req, res, next) {
  trimEmail(req.body);
  const { email, password } = req.body;
  const errors = [];
  if (!email) errors.push('Email is required');
  else if (!validateEmail(email)) errors.push('Invalid email format');
  if (!password) errors.push('Password is required');

  if (errors.length > 0) {
    const err = new Error(errors.join('; '));
    err.status = 400;
    return next(err);
  }
  next();
}

module.exports = { validateRegister, validateLogin };
