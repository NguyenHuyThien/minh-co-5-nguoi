// vietqr.js
// Tiện ích thuần Node.js tạo mã đối soát chuyển khoản duy nhất và chuỗi chuẩn VietQR EMVCo (NAPAS 247)
// Không gọi dịch vụ ngoài, không giữ thông tin tài khoản cứng trong mã nguồn.

const crypto = require('node:crypto');

const PAYMENT_METHODS = Object.freeze({
  CASH: 'cash',
  BANK_TRANSFER: 'bank_transfer',
});

const ALLOWED_PAYMENT_METHODS = Object.freeze([
  PAYMENT_METHODS.CASH,
  PAYMENT_METHODS.BANK_TRANSFER,
]);

const BANK_BIN_REGEX = /^\d{6}$/;
const BANK_CODE_REGEX = /^[A-Z0-9_-]{2,20}$/;
const BANK_ACCOUNT_NO_REGEX = /^[A-Za-z0-9]{6,30}$/;
const PAYMENT_REFERENCE_REGEX = /^[A-Z0-9]{6,25}$/;
const MAX_QR_AMOUNT_VND = 999999999999n;

// Tạo mã đối soát duy nhất dạng DCH + 12 ký tự hex viết hoa (15 ký tự ASCII, tương thích mọi ứng dụng ngân hàng VN)
function generatePaymentReference() {
  return `DCH${crypto.randomBytes(6).toString('hex').toUpperCase()}`;
}

// Đóng gói một trường TLV theo chuẩn EMVCo QR (2 chữ số tag + 2 chữ số độ dài + giá trị)
function encodeTlv(tag, value) {
  const str = String(value);
  const length = Buffer.byteLength(str, 'utf8');
  if (length > 99) {
    throw new Error(`EMVCo TLV field ${tag} exceeds maximum length 99`);
  }
  return `${tag}${String(length).padStart(2, '0')}${str}`;
}

// Tính mã kiểm tra CRC-16/CCITT-FALSE (đa thức 0x1021, giá trị khởi tạo 0xFFFF)
function computeCrc16CcittFalse(input) {
  let crc = 0xffff;
  const bytes = Buffer.from(String(input), 'utf8');
  for (const byte of bytes) {
    crc ^= byte << 8;
    for (let bit = 0; bit < 8; bit += 1) {
      if ((crc & 0x8000) !== 0) {
        crc = ((crc << 1) ^ 0x1021) & 0xffff;
      } else {
        crc = (crc << 1) & 0xffff;
      }
    }
  }
  return crc.toString(16).toUpperCase().padStart(4, '0');
}

// Xác minh mã kiểm tra CRC-16 của chuỗi VietQR EMVCo
function verifyVietQrCrc(payload) {
  if (typeof payload !== 'string' || payload.length < 12) {
    return false;
  }
  const crcTagIndex = payload.length - 8;
  if (payload.slice(crcTagIndex, crcTagIndex + 4) !== '6304') {
    return false;
  }
  const bodyWithTag = payload.slice(0, payload.length - 4);
  const actualCrc = payload.slice(payload.length - 4);
  return computeCrc16CcittFalse(bodyWithTag) === actualCrc;
}

// Chuẩn hóa và kiểm tra cấu hình tài khoản nhận chuyển khoản lấy từ môi trường
function normalizeBankTransferConfig(rawConfig) {
  if (!rawConfig || typeof rawConfig !== 'object') {
    return null;
  }
  const bankBin = String(rawConfig.bankBin ?? rawConfig.BANK_QR_BANK_BIN ?? '').trim();
  const rawBankCode = String(rawConfig.bankCode ?? rawConfig.BANK_QR_BANK_CODE ?? '').trim().toUpperCase();
  const bankName = String(rawConfig.bankName ?? rawConfig.BANK_QR_BANK_NAME ?? '').trim();
  const accountNo = String(rawConfig.accountNo ?? rawConfig.BANK_QR_ACCOUNT_NO ?? '').trim();
  const accountName = String(rawConfig.accountName ?? rawConfig.BANK_QR_ACCOUNT_NAME ?? '').trim();

  if (
    !BANK_BIN_REGEX.test(bankBin) ||
    !BANK_ACCOUNT_NO_REGEX.test(accountNo) ||
    bankName.length === 0 ||
    bankName.length > 120 ||
    accountName.length === 0 ||
    accountName.length > 120
  ) {
    return null;
  }

  if (rawBankCode !== '' && !BANK_CODE_REGEX.test(rawBankCode)) {
    return null;
  }

  return {
    bankBin,
    bankCode: rawBankCode || bankBin,
    bankName,
    accountNo,
    accountName,
  };
}

// Đọc và kiểm tra cấu hình tài khoản nhận chuyển khoản QR trực tiếp từ biến môi trường (không phụ thuộc dotenv)
function getBankTransferConfig(envSource = process.env) {
  if (!envSource || typeof envSource !== 'object') {
    return null;
  }
  return normalizeBankTransferConfig({
    bankBin: envSource.BANK_QR_BANK_BIN,
    bankCode: envSource.BANK_QR_BANK_CODE,
    bankName: envSource.BANK_QR_BANK_NAME,
    accountNo: envSource.BANK_QR_ACCOUNT_NO,
    accountName: envSource.BANK_QR_ACCOUNT_NAME,
  });
}

// Chuyển đổi chuỗi số tiền NUMERIC(12,2) sang số VND nguyên dương (BigInt) phục vụ VietQR
function parseWholeVndAmount(rawDecimalAmount) {
  const str = String(rawDecimalAmount ?? '').trim();
  const match = /^(\d+)(?:\.(\d{1,2}))?$/.exec(str);
  if (!match) {
    return null;
  }
  const whole = BigInt(match[1]);
  const frac = (match[2] || '').padEnd(2, '0');
  if (frac !== '00') {
    return null;
  }
  if (whole <= 0n || whole > MAX_QR_AMOUNT_VND) {
    return null;
  }
  return whole;
}

// Xây dựng chuỗi chuẩn EMVCo VietQR (NAPAS 247 chuyển khoản nhanh tới số tài khoản) kèm CRC-16
function buildVietQrPayload({ bankBin, accountNo, amountVnd, reference }) {
  const cleanBin = String(bankBin || '').trim();
  const cleanAccount = String(accountNo || '').trim();
  const cleanRef = String(reference || '').trim().toUpperCase();

  if (!BANK_BIN_REGEX.test(cleanBin)) {
    throw new Error('Invalid VietQR bank BIN');
  }
  if (!BANK_ACCOUNT_NO_REGEX.test(cleanAccount)) {
    throw new Error('Invalid VietQR account number');
  }
  if (!PAYMENT_REFERENCE_REGEX.test(cleanRef)) {
    throw new Error('Invalid VietQR payment reference');
  }

  let amountBig;
  try {
    amountBig = typeof amountVnd === 'bigint' ? amountVnd : BigInt(String(amountVnd));
  } catch (_) {
    throw new Error('Invalid VietQR amount');
  }
  if (amountBig <= 0n || amountBig > MAX_QR_AMOUNT_VND) {
    throw new Error('VietQR amount must be a positive integer within allowed limit');
  }

  const beneficiaryInfo = encodeTlv('00', cleanBin) + encodeTlv('01', cleanAccount);
  const merchantAccountInfo =
    encodeTlv('00', 'A000000727') +
    encodeTlv('01', beneficiaryInfo) +
    encodeTlv('02', 'QRIBFTTA');

  const additionalData = encodeTlv('08', cleanRef);

  const payloadWithoutCrc =
    encodeTlv('00', '01') +
    encodeTlv('01', '12') +
    encodeTlv('38', merchantAccountInfo) +
    encodeTlv('53', '704') +
    encodeTlv('54', amountBig.toString()) +
    encodeTlv('58', 'VN') +
    encodeTlv('62', additionalData) +
    '6304';

  return `${payloadWithoutCrc}${computeCrc16CcittFalse(payloadWithoutCrc)}`;
}

// Dựng thông tin chuyển khoản chính thức gắn theo đơn hàng từ số tiền máy chủ tính và cấu hình tài khoản nhận
function buildBankTransferInfo({ totalAmount, paymentReference, bankConfig }) {
  const normalizedConfig = normalizeBankTransferConfig(bankConfig);
  const cleanRef = String(paymentReference || '').trim().toUpperCase();
  const amountVnd = parseWholeVndAmount(totalAmount);

  if (!normalizedConfig || !PAYMENT_REFERENCE_REGEX.test(cleanRef) || amountVnd === null) {
    return null;
  }

  const qrPayload = buildVietQrPayload({
    bankBin: normalizedConfig.bankBin,
    accountNo: normalizedConfig.accountNo,
    amountVnd,
    reference: cleanRef,
  });

  return {
    bank_bin: normalizedConfig.bankBin,
    bank_code: normalizedConfig.bankCode,
    bank_name: normalizedConfig.bankName,
    account_no: normalizedConfig.accountNo,
    account_name: normalizedConfig.accountName,
    amount: `${amountVnd.toString()}.00`,
    amount_vnd: Number(amountVnd),
    transfer_content: cleanRef,
    qr_payload: qrPayload,
  };
}

module.exports = {
  PAYMENT_METHODS,
  ALLOWED_PAYMENT_METHODS,
  BANK_BIN_REGEX,
  BANK_CODE_REGEX,
  BANK_ACCOUNT_NO_REGEX,
  PAYMENT_REFERENCE_REGEX,
  generatePaymentReference,
  computeCrc16CcittFalse,
  verifyVietQrCrc,
  normalizeBankTransferConfig,
  getBankTransferConfig,
  parseWholeVndAmount,
  buildVietQrPayload,
  buildBankTransferInfo,
};
