// password.js
// Hàm tiện ích mã hóa và so sánh mật khẩu bằng bcryptjs
const bcrypt = require('bcryptjs');

const SALT_ROUNDS = 10;

// Mã hóa mật khẩu bằng bcryptjs
async function hashPassword(plain) {
  return await bcrypt.hash(plain, SALT_ROUNDS);
}

// So sánh mật khẩu với mật khẩu đã mã hóa
async function comparePassword(plain, hash) {
  return await bcrypt.compare(plain, hash);
}

module.exports = { hashPassword, comparePassword };