const path = require('path');
const fs = require('fs');
const dotenv = require('dotenv');
const { getBankTransferConfig } = require('../utils/vietqr');

const envFilePath = path.resolve(__dirname, '../../.env');

if (fs.existsSync(envFilePath)) {
  const result = dotenv.config({ path: envFilePath, quiet: true });

  if (result.error) {
    throw new Error(`Unable to load environment file: ${envFilePath}`);
  }
}

const REQUIRED_APP_VARS = [
  'DATABASE_URL',
  'SUPABASE_URL',
  'SUPABASE_SECRET_KEY',
  'JWT_SECRET',
  'JWT_EXPIRES_IN',
];

const DATABASE_REQUIRED_VARS = ['DATABASE_URL'];
const JWT_REQUIRED_VARS = ['JWT_SECRET', 'JWT_EXPIRES_IN'];
const STORAGE_REQUIRED_VARS = ['SUPABASE_URL', 'SUPABASE_SECRET_KEY'];

// Kiểm tra và chuyển đổi PORT thành số nguyên hợp lệ
function parsePort(rawPort) {
  if (rawPort === undefined || String(rawPort).trim() === '') {
    return 3000;
  }

  const value = String(rawPort).trim();

  if (!/^\d+$/.test(value)) {
    throw new Error('PORT must be an integer between 1 and 65535');
  }

  const port = Number(value);

  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error('PORT must be an integer between 1 and 65535');
  }

  return port;
}

// Kiểm tra chuỗi kết nối có phải PostgreSQL hợp lệ hay không
function isPostgresUrl(value) {
  try {
    const parsed = new URL(value);
    return parsed.protocol === 'postgresql:' || parsed.protocol === 'postgres:';
  } catch (error) {
    return false;
  }
}

// Kiểm tra URL có dùng giao thức http hoặc https hay không
function isHttpUrl(value) {
  try {
    const parsed = new URL(value);
    return parsed.protocol === 'http:' || parsed.protocol === 'https:';
  } catch (error) {
    return false;
  }
}

// Phân tích TRUST_PROXY: số lượng proxy tin cậy (Render dùng 1), hoặc tên/subnet theo Express
// Mặc định: production = 1 proxy, môi trường khác = không tin proxy
function parseTrustProxy(rawValue, nodeEnv) {
  const value = String(rawValue === undefined ? '' : rawValue).trim();

  if (value === '') {
    return nodeEnv === 'production' ? 1 : false;
  }

  if (value.toLowerCase() === 'false') {
    return false;
  }

  if (/^\d+$/.test(value)) {
    return Number(value);
  }

  if (value.toLowerCase() === 'true') {
    throw new Error('TRUST_PROXY=true is unsafe; use the number of trusted proxies (for example 1)');
  }

  return value;
}

// Phân tích số nguyên dương từ biến môi trường, dùng giá trị mặc định khi không khai báo
function parsePositiveInt(rawValue, fallback, name) {
  if (rawValue === undefined || String(rawValue).trim() === '') {
    return fallback;
  }

  const value = String(rawValue).trim();

  if (!/^\d+$/.test(value) || Number(value) < 1) {
    throw new Error(`${name} must be a positive integer`);
  }

  return Number(value);
}

const NODE_ENV = process.env.NODE_ENV || 'development';

const config = {
  NODE_ENV,
  PORT: parsePort(process.env.PORT),
  DATABASE_URL: process.env.DATABASE_URL || '',
  SUPABASE_URL: process.env.SUPABASE_URL || '',
  SUPABASE_SECRET_KEY: process.env.SUPABASE_SECRET_KEY || '',
  STORAGE_BUCKET: process.env.STORAGE_BUCKET || 'product-images',
  JWT_SECRET: process.env.JWT_SECRET || '',
  JWT_EXPIRES_IN: process.env.JWT_EXPIRES_IN || '',
  CORS_ORIGIN: process.env.CORS_ORIGIN || '*',
  TRUST_PROXY: parseTrustProxy(process.env.TRUST_PROXY, NODE_ENV),
  LOGIN_RATE_LIMIT_MAX: parsePositiveInt(process.env.LOGIN_RATE_LIMIT_MAX, 10, 'LOGIN_RATE_LIMIT_MAX'),
  LOGIN_RATE_LIMIT_WINDOW_MINUTES: parsePositiveInt(
    process.env.LOGIN_RATE_LIMIT_WINDOW_MINUTES,
    15,
    'LOGIN_RATE_LIMIT_WINDOW_MINUTES'
  ),
  BANK_QR_BANK_BIN: String(process.env.BANK_QR_BANK_BIN || '').trim(),
  BANK_QR_BANK_CODE: String(process.env.BANK_QR_BANK_CODE || '').trim().toUpperCase(),
  BANK_QR_BANK_NAME: String(process.env.BANK_QR_BANK_NAME || '').trim(),
  BANK_QR_ACCOUNT_NO: String(process.env.BANK_QR_ACCOUNT_NO || '').trim(),
  BANK_QR_ACCOUNT_NAME: String(process.env.BANK_QR_ACCOUNT_NAME || '').trim(),
};

// Liệt kê các biến môi trường bắt buộc chưa được khai báo
function getMissingVariables(names) {
  return names.filter((name) => {
    const value = process.env[name];
    return value === undefined || String(value).trim() === '';
  });
}

// Kiểm tra các biến môi trường bắt buộc trước khi sử dụng
function assertRequiredVariables(names = REQUIRED_APP_VARS) {
  const missing = getMissingVariables(names);

  if (missing.length > 0) {
    throw new Error(`Missing required environment variable(s): ${missing.join(', ')}`);
  }

  if (names.includes('DATABASE_URL') && !isPostgresUrl(config.DATABASE_URL)) {
    throw new Error(
      'DATABASE_URL must be a valid PostgreSQL connection string (postgresql://...). URL-encode special characters in the password.'
    );
  }

  if (names.includes('SUPABASE_URL') && !isHttpUrl(config.SUPABASE_URL)) {
    throw new Error('SUPABASE_URL must be a valid http(s) URL');
  }
}

assertRequiredVariables(DATABASE_REQUIRED_VARS);

module.exports = {
  config,
  envFilePath,
  REQUIRED_APP_VARS,
  DATABASE_REQUIRED_VARS,
  JWT_REQUIRED_VARS,
  STORAGE_REQUIRED_VARS,
  getMissingVariables,
  assertRequiredVariables,
  getBankTransferConfig,
};
