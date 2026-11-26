// query.validator.js
// Validation middleware for query parameters: ID, pagination, filters

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * Validate that req.params.id is a valid UUID.
 */
function validateIdParam(req, res, next) {
  const { id } = req.params;
  if (!id || !UUID_REGEX.test(id)) {
    const err = new Error('Invalid ID format');
    err.status = 400;
    return next(err);
  }
  next();
}

/**
 * Validate that req.params.marketId is a valid UUID.
 */
function validateMarketIdParam(req, res, next) {
  const { marketId } = req.params;
  if (!marketId || !UUID_REGEX.test(marketId)) {
    const err = new Error('Invalid market ID format');
    err.status = 400;
    return next(err);
  }
  next();
}

/**
 * Validate optional UUID query parameters.
 * Accepts an array of query param names to check.
 */
function validateUuidQueryParams(paramNames) {
  return function (req, res, next) {
    for (const name of paramNames) {
      const value = req.query[name];
      if (value !== undefined && value !== '' && !UUID_REGEX.test(value)) {
        const err = new Error(`Invalid ${name} format`);
        err.status = 400;
        return next(err);
      }
    }
    next();
  };
}

/**
 * Validate pagination query params (page, limit).
 * Coerces to integers, sets defaults.
 */
function validatePagination(req, res, next) {
  const { page, limit } = req.query;

  if (page !== undefined && page !== '') {
    const p = Number(page);
    if (!Number.isInteger(p) || p < 1) {
      const err = new Error('page must be a positive integer');
      err.status = 400;
      return next(err);
    }
  }

  if (limit !== undefined && limit !== '') {
    const l = Number(limit);
    if (!Number.isInteger(l) || l < 1 || l > 100) {
      const err = new Error('limit must be an integer between 1 and 100');
      err.status = 400;
      return next(err);
    }
  }

  next();
}

module.exports = {
  validateIdParam,
  validateMarketIdParam,
  validateUuidQueryParams,
  validatePagination,
};
