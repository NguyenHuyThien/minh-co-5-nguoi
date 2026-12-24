// shopper.validator.js
// Validator kiểm tra tham số truy vấn cho API lấy danh sách shopper theo chợ

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Tạo đối tượng lỗi validation HTTP 400 kèm mã nghiệp vụ
function createValidationError(message) {
  const error = new Error(message);
  error.status = 400;
  error.code = 'VALIDATION_ERROR';
  return error;
}

// Kiểm tra query bắt buộc market_id (hỗ trợ đối chiếu nếu client gửi thêm marketId)
function validateGetShoppersQuery(req, res, next) {
  const query = req.query || {};
  const snakeMarketId = query.market_id;
  const camelMarketId = query.marketId;

  if (
    snakeMarketId !== undefined &&
    camelMarketId !== undefined &&
    snakeMarketId !== camelMarketId
  ) {
    return next(createValidationError('Conflicting market_id and marketId values'));
  }

  const rawMarketId = snakeMarketId !== undefined ? snakeMarketId : camelMarketId;
  if (rawMarketId === undefined || rawMarketId === null || String(rawMarketId).trim() === '') {
    return next(createValidationError('market_id is required'));
  }

  const marketId = String(rawMarketId).trim();
  if (!UUID_REGEX.test(marketId)) {
    return next(createValidationError('Invalid market_id format'));
  }

  req.validatedMarketId = marketId;
  return next();
}

module.exports = {
  validateGetShoppersQuery,
};
