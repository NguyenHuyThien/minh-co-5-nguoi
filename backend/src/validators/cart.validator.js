// cart.validator.js
// Validator kiểm tra dữ liệu đầu vào cho API kiểm tra tính khả dụng của giỏ hàng

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const MAX_CART_ITEMS = 200;
const MAX_QUANTITY = 2147483647;

// Tạo lỗi validation HTTP 400 kèm mã lỗi nghiệp vụ
function createValidationError(errors) {
  const error = new Error(errors.join('; '));
  error.status = 400;
  error.code = 'VALIDATION_ERROR';
  return error;
}

// Kiểm tra và chuẩn hóa số lượng sản phẩm trong giỏ hàng
function parseCartQuantity(rawQuantity) {
  if (
    rawQuantity === undefined ||
    rawQuantity === null ||
    rawQuantity === '' ||
    typeof rawQuantity === 'boolean' ||
    typeof rawQuantity === 'object'
  ) {
    return null;
  }
  const value = Number(rawQuantity);
  if (!Number.isInteger(value) || value <= 0 || value > MAX_QUANTITY) {
    return null;
  }
  return value;
}

// Kiểm tra payload POST /api/cart/validate (nhận danh sách productId và quantity)
function validateCartCheckRequest(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedTopKeys = new Set(['items']);
  for (const key of Object.keys(body)) {
    if (!allowedTopKeys.has(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }

  if (!Array.isArray(body.items) || body.items.length === 0) {
    errors.push('items must be a non-empty array');
    return next(createValidationError(errors));
  }

  if (body.items.length > MAX_CART_ITEMS) {
    errors.push(`items must contain at most ${MAX_CART_ITEMS} entries`);
    return next(createValidationError(errors));
  }

  const normalizedItems = [];
  body.items.forEach((item, index) => {
    if (!item || typeof item !== 'object' || Array.isArray(item)) {
      errors.push(`items[${index}] must be a JSON object`);
      return;
    }

    const allowedItemKeys = new Set(['productId', 'product_id', 'quantity']);
    for (const key of Object.keys(item)) {
      if (!allowedItemKeys.has(key)) {
        errors.push(`Unknown field in items[${index}]: ${key}`);
      }
    }

    if (
      item.productId !== undefined &&
      item.product_id !== undefined &&
      item.productId !== item.product_id
    ) {
      errors.push(`Conflicting productId and product_id in items[${index}]`);
    }

    const productId = item.productId !== undefined ? item.productId : item.product_id;
    if (!UUID_REGEX.test(String(productId || ''))) {
      errors.push(`Invalid items[${index}].productId format`);
    }

    const quantity = parseCartQuantity(item.quantity);
    if (quantity === null) {
      errors.push(`items[${index}].quantity must be a positive integer`);
    }

    if (UUID_REGEX.test(String(productId || '')) && quantity !== null) {
      normalizedItems.push({
        productId: String(productId).trim(),
        quantity,
      });
    }
  });

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedCartItems = normalizedItems;
  return next();
}

module.exports = { validateCartCheckRequest };
