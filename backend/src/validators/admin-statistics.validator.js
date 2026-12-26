// admin-statistics.validator.js
// Validator kiểm tra tham số truy vấn cho các API thống kê dành cho admin

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DATE_REGEX = /^(\d{4})-(\d{2})-(\d{2})$/;
const MONTH_REGEX = /^(\d{4})-(\d{2})$/;
const YEAR_REGEX = /^\d{4}$/;

const DEFAULT_TIMEZONE = 'Asia/Ho_Chi_Minh';
const DEFAULT_TIMEZONE_OFFSET = '+07:00';
const ALLOWED_PERIODS = ['day', 'month', 'year', 'range'];
const ALLOWED_GROUP_BY = ['day', 'month', 'year'];

// Tạo đối tượng lỗi validation HTTP 400 kèm mã nghiệp vụ
function createValidationError(message) {
  const error = new Error(message);
  error.status = 400;
  error.code = 'VALIDATION_ERROR';
  return error;
}

// Kiểm tra và lấy giá trị market_id hợp lệ (tùy chọn, hỗ trợ đối chiếu marketId)
function parseOptionalMarketId(query) {
  const snakeValue = query.market_id;
  const camelValue = query.marketId;

  if (snakeValue !== undefined && camelValue !== undefined && snakeValue !== camelValue) {
    throw createValidationError('Conflicting market_id and marketId values');
  }

  const rawValue = snakeValue !== undefined ? snakeValue : camelValue;
  if (rawValue === undefined || rawValue === null || String(rawValue).trim() === '') {
    return null;
  }

  const marketId = String(rawValue).trim();
  if (!UUID_REGEX.test(marketId)) {
    throw createValidationError('Invalid market_id format');
  }

  return marketId;
}

// Kiểm tra chuỗi ngày YYYY-MM-DD có tồn tại trên lịch thực tế hay không
function parseCalendarDate(value, fieldName) {
  if (typeof value !== 'string') {
    throw createValidationError(`${fieldName} must be in YYYY-MM-DD format`);
  }
  const trimmed = value.trim();
  const match = DATE_REGEX.exec(trimmed);
  if (!match) {
    throw createValidationError(`${fieldName} must be in YYYY-MM-DD format`);
  }

  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const dateObj = new Date(Date.UTC(year, month - 1, day));

  if (
    dateObj.getUTCFullYear() !== year ||
    dateObj.getUTCMonth() + 1 !== month ||
    dateObj.getUTCDate() !== day
  ) {
    throw createValidationError(`Invalid calendar date for ${fieldName}`);
  }

  return { value: trimmed, year, month, day };
}

// Cộng thêm số ngày vào chuỗi YYYY-MM-DD để tính mốc kết thúc loại trừ
function addDays(dateString, days) {
  const match = DATE_REGEX.exec(dateString);
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const next = new Date(Date.UTC(year, month - 1, day + days));
  const y = String(next.getUTCFullYear()).padStart(4, '0');
  const m = String(next.getUTCMonth() + 1).padStart(2, '0');
  const d = String(next.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

// Chuyển ngày địa phương YYYY-MM-DD thành chuỗi ISO 00:00:00 theo múi giờ Việt Nam
function toStartOfDayIso(dateString) {
  return `${dateString}T00:00:00${DEFAULT_TIMEZONE_OFFSET}`;
}

// Kiểm tra và chuẩn hóa năm theo định dạng YYYY
function parseYear(rawValue) {
  const trimmed = String(rawValue).trim();
  if (!YEAR_REGEX.test(trimmed)) {
    throw createValidationError('year must be a 4-digit integer (YYYY)');
  }
  const year = Number(trimmed);
  if (!Number.isInteger(year) || year < 1970 || year > 2100) {
    throw createValidationError('year must be between 1970 and 2100');
  }
  return year;
}

// Kiểm tra và chuẩn hóa tháng (hỗ trợ YYYY-MM hoặc số 1-12 kèm năm)
function parseMonth(rawMonth, rawYear) {
  const trimmedMonth = String(rawMonth).trim();
  const fullMatch = MONTH_REGEX.exec(trimmedMonth);

  if (fullMatch) {
    const year = Number(fullMatch[1]);
    const month = Number(fullMatch[2]);
    if (year < 1970 || year > 2100 || month < 1 || month > 12) {
      throw createValidationError('month must be a valid YYYY-MM value');
    }
    if (rawYear !== undefined && rawYear !== null && String(rawYear).trim() !== '') {
      const parsedYear = parseYear(rawYear);
      if (parsedYear !== year) {
        throw createValidationError('Conflicting year and month values');
      }
    }
    return {
      year,
      month,
      value: `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}`,
    };
  }

  if (!/^\d{1,2}$/.test(trimmedMonth)) {
    throw createValidationError('month must be in YYYY-MM format or an integer from 1 to 12');
  }

  const month = Number(trimmedMonth);
  if (!Number.isInteger(month) || month < 1 || month > 12) {
    throw createValidationError('month must be between 1 and 12');
  }

  if (rawYear === undefined || rawYear === null || String(rawYear).trim() === '') {
    throw createValidationError('year is required when month is provided as a number (1-12)');
  }

  const year = parseYear(rawYear);
  return {
    year,
    month,
    value: `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}`,
  };
}

// Chuẩn hóa bộ lọc thời gian và quy đổi sang khoảng nửa mở [start, end) theo UTC+7
function parseTimeFilter(query) {
  const hasValue = (val) => val !== undefined && val !== null && String(val).trim() !== '';

  const hasPeriod = hasValue(query.period);
  const hasDate = hasValue(query.date);
  const hasMonth = hasValue(query.month);
  const hasYear = hasValue(query.year);
  const hasFrom = hasValue(query.from);
  const hasTo = hasValue(query.to);

  let period = hasPeriod ? String(query.period).trim().toLowerCase() : null;
  if (period && !ALLOWED_PERIODS.includes(period)) {
    throw createValidationError('period must be one of: day, month, year, range');
  }

  // Tự xác định loại bộ lọc khi client không truyền tham số period
  if (!period) {
    const providedKinds = [
      hasDate ? 'day' : null,
      hasMonth ? 'month' : null,
      hasYear && !hasMonth ? 'year' : null,
      hasFrom || hasTo ? 'range' : null,
    ].filter(Boolean);

    if (providedKinds.length > 1) {
      throw createValidationError('Conflicting time filter parameters provided');
    }

    period = providedKinds[0] || 'all';
  }

  const base = {
    period,
    timezone: DEFAULT_TIMEZONE,
    offset: DEFAULT_TIMEZONE_OFFSET,
    date: null,
    month: null,
    year: null,
    from: null,
    to: null,
    start: null,
    end: null,
  };

  if (period === 'all') {
    return base;
  }

  if (period === 'day') {
    if (hasMonth || hasYear || hasFrom || hasTo) {
      throw createValidationError('period=day only accepts the date parameter');
    }
    if (!hasDate) {
      throw createValidationError('date is required when period=day');
    }
    const parsed = parseCalendarDate(String(query.date), 'date');
    return {
      ...base,
      date: parsed.value,
      start: toStartOfDayIso(parsed.value),
      end: toStartOfDayIso(addDays(parsed.value, 1)),
    };
  }

  if (period === 'month') {
    if (hasDate || hasFrom || hasTo) {
      throw createValidationError('period=month only accepts month (and optional year) parameters');
    }
    if (!hasMonth) {
      throw createValidationError('month is required when period=month');
    }
    const parsed = parseMonth(query.month, query.year);
    const startDate = `${parsed.value}-01`;
    const nextYear = parsed.month === 12 ? parsed.year + 1 : parsed.year;
    const nextMonth = parsed.month === 12 ? 1 : parsed.month + 1;
    const endDate = `${String(nextYear).padStart(4, '0')}-${String(nextMonth).padStart(2, '0')}-01`;
    return {
      ...base,
      month: parsed.value,
      year: parsed.year,
      start: toStartOfDayIso(startDate),
      end: toStartOfDayIso(endDate),
    };
  }

  if (period === 'year') {
    if (hasDate || hasMonth || hasFrom || hasTo) {
      throw createValidationError('period=year only accepts the year parameter');
    }
    if (!hasYear) {
      throw createValidationError('year is required when period=year');
    }
    const year = parseYear(query.year);
    return {
      ...base,
      year,
      start: toStartOfDayIso(`${String(year).padStart(4, '0')}-01-01`),
      end: toStartOfDayIso(`${String(year + 1).padStart(4, '0')}-01-01`),
    };
  }

  // Trường hợp lọc theo khoảng thời gian from / to (bao gồm cả hai ngày biên)
  if (hasDate || hasMonth || hasYear) {
    throw createValidationError('period=range only accepts from and to parameters');
  }
  if (!hasFrom && !hasTo) {
    throw createValidationError('At least one of from or to is required when period=range');
  }

  const fromDate = hasFrom ? parseCalendarDate(String(query.from), 'from').value : null;
  const toDate = hasTo ? parseCalendarDate(String(query.to), 'to').value : null;

  if (fromDate && toDate && fromDate > toDate) {
    throw createValidationError('from date must not be later than to date');
  }

  return {
    ...base,
    from: fromDate,
    to: toDate,
    start: fromDate ? toStartOfDayIso(fromDate) : null,
    end: toDate ? toStartOfDayIso(addDays(toDate, 1)) : null,
  };
}

// Kiểm tra và chọn đơn vị gom nhóm doanh thu theo thời gian (day, month, year)
function parseGroupBy(query, period) {
  const snakeValue = query.group_by;
  const camelValue = query.groupBy;

  if (snakeValue !== undefined && camelValue !== undefined && snakeValue !== camelValue) {
    throw createValidationError('Conflicting group_by and groupBy values');
  }

  const rawValue = snakeValue !== undefined ? snakeValue : camelValue;
  if (rawValue === undefined || rawValue === null || String(rawValue).trim() === '') {
    return period === 'year' || period === 'all' ? 'month' : 'day';
  }

  const groupBy = String(rawValue).trim().toLowerCase();
  if (!ALLOWED_GROUP_BY.includes(groupBy)) {
    throw createValidationError('group_by must be one of: day, month, year');
  }

  return groupBy;
}

// Middleware kiểm tra tham số thống kê có lọc thời gian và chợ
function validateTimeStatisticsQuery(req, res, next) {
  try {
    const query = req.query || {};
    const marketId = parseOptionalMarketId(query);
    const timeFilter = parseTimeFilter(query);
    req.statisticsFilter = {
      marketId,
      ...timeFilter,
    };
    return next();
  } catch (error) {
    return next(error);
  }
}

// Middleware kiểm tra tham số thống kê doanh thu (bao gồm group_by)
function validateRevenueStatisticsQuery(req, res, next) {
  try {
    const query = req.query || {};
    const marketId = parseOptionalMarketId(query);
    const timeFilter = parseTimeFilter(query);
    const groupBy = parseGroupBy(query, timeFilter.period);
    req.statisticsFilter = {
      marketId,
      ...timeFilter,
      groupBy,
    };
    return next();
  } catch (error) {
    return next(error);
  }
}

// Middleware kiểm tra tham số thống kê sạp hoạt động (chỉ nhận market_id tùy chọn)
function validateActiveStallsQuery(req, res, next) {
  try {
    const query = req.query || {};
    const marketId = parseOptionalMarketId(query);
    req.statisticsFilter = { marketId };
    return next();
  } catch (error) {
    return next(error);
  }
}

module.exports = {
  DEFAULT_TIMEZONE,
  DEFAULT_TIMEZONE_OFFSET,
  ALLOWED_PERIODS,
  ALLOWED_GROUP_BY,
  parseOptionalMarketId,
  parseCalendarDate,
  addDays,
  parseTimeFilter,
  parseGroupBy,
  validateTimeStatisticsQuery,
  validateRevenueStatisticsQuery,
  validateActiveStallsQuery,
};
