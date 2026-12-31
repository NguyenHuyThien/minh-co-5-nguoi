// stall-application.service.js
// Service xử lý nghiệp vụ đăng ký mở sạp, xét duyệt và từ chối đơn

const authRepository = require('../repositories/auth.repository');
const applicationRepository = require('../repositories/stall-application.repository');
const { USER_ROLES } = require('../constants/roles');

const DEFAULT_PAGE = 1;
const DEFAULT_LIMIT = 20;
const MAX_STALLS_PER_MARKET = 2;
const ALLOWED_STATUSES = ['pending', 'approved', 'rejected'];
// Tạo lỗi HTTP kèm mã trạng thái và mã nghiệp vụ
function createError(message, status, code) {
  const error = new Error(message);
  error.status = status;
  error.code = code;
  return error;
}
// Chuyển lỗi ràng buộc database (owner_slot, giới hạn 2 sạp, đơn chờ, vị trí sạp) thành lỗi HTTP rõ nghĩa
function mapOwnershipConflict(error) {
  if (!error) {
    return error;
  }

  const constraint = String(error.constraint || '');
  const message = String(error.message || '');

  if (error.code === '23505') {
    if (constraint.includes('uq_one_pending_application')) {
      return createError(
        'An active pending application already exists for this market',
        409,
        'APPLICATION_EXISTS'
      );
    }
    if (constraint.includes('uq_pending_position')) {
      return createError(
        'This stall position already has a pending application',
        409,
        'STALL_POSITION_TAKEN'
      );
    }
    if (constraint.includes('uq_owner_slot')) {
      return createError(
        'Merchant already holds the maximum of 2 stalls in this market',
        409,
        'STALL_LIMIT_REACHED'
      );
    }
    return createError(
      'Merchant already has conflicting stalls or applications in this market',
      409,
      'MARKET_OWNERSHIP_CONFLICT'
    );
  }

  if (error.code === '23514') {
    if (message.includes('hai sạp')) {
      return createError(
        'Merchant already holds the maximum of 2 stalls in this market',
        409,
        'STALL_LIMIT_REACHED'
      );
    }
    if (message.includes('không trống')) {
      return createError(
        'The requested stall position is not available',
        409,
        'STALL_POSITION_UNAVAILABLE'
      );
    }
    return createError(
      'Application or stall violates market ownership constraints',
      409,
      'MARKET_OWNERSHIP_CONFLICT'
    );
  }

  if (error.code === '23503' && constraint.includes('fk_requested_position')) {
    return createError(
      'The requested stall position does not belong to the specified market and area',
      400,
      'STALL_LOCATION_MISMATCH'
    );
  }

  return error;
}
// Kiểm tra người dùng còn hoạt động và đúng role yêu cầu
async function requireActiveUser(userId, expectedRole) {
  const user = await authRepository.findById(userId);
  if (!user || user.status !== 'active' || user.role !== expectedRole) {
    throw createError('User is not authorized for this action', 403, 'FORBIDDEN');
  }
  return user;
}
// Chuẩn hóa tham số phân trang cho repository
function normalizePagination({ page, limit } = {}) {
  return {
    page: Number(page) || DEFAULT_PAGE,
    limit: Number(limit) || DEFAULT_LIMIT,
  };
}
// Merchant gửi đơn đăng ký mở sạp (tối đa 2 sạp không bị từ chối trong cùng 1 chợ, tối đa 1 đơn chờ duyệt đồng thời)
async function submitApplication(userId, data) {
  await requireActiveUser(userId, USER_ROLES.MERCHANT);

  const { marketId, areaId, requestedStallName, businessDescription, contactPhone } = data;
  const rawStallId = data.stallId !== undefined ? data.stallId : data.stall_id;
  const stallId =
    rawStallId !== undefined && rawStallId !== null && String(rawStallId).trim() !== ''
      ? String(rawStallId).trim()
      : null;

  let createdId;
  try {
    createdId = await applicationRepository.withTransaction(async (client) => {
      // Khóa dòng user để tránh 2 yêu cầu đồng thời của cùng tiểu thương vượt quá giới hạn
      await applicationRepository.lockUserForUpdate(userId, client);

      const marketExists = await applicationRepository.marketExists(marketId, client);
      if (!marketExists) {
        throw createError('Market not found', 404, 'MARKET_NOT_FOUND');
      }

      const areaExists = await applicationRepository.marketAreaExists(marketId, areaId, client);
      if (!areaExists) {
        throw createError('Market area not found', 404, 'AREA_NOT_FOUND');
      }

      if (stallId) {
        const position = await applicationRepository.findStallByIdForUpdate(stallId, client);
        if (!position) {
          throw createError('Stall position not found', 404, 'STALL_NOT_FOUND');
        }
        if (position.market_id !== marketId || position.area_id !== areaId) {
          throw createError(
            'The requested stall position does not belong to the specified market and area',
            400,
            'STALL_LOCATION_MISMATCH'
          );
        }
        if (position.owner_id !== null || position.status !== 'pending') {
          throw createError('The requested stall position is not available', 409, 'STALL_POSITION_UNAVAILABLE');
        }
        const pendingPositionApp = await applicationRepository.findPendingByStallId(stallId, client);
        if (pendingPositionApp) {
          throw createError(
            'This stall position already has a pending application',
            409,
            'STALL_POSITION_TAKEN'
          );
        }
      }

      // Đếm sạp pending/approved/locked trong chợ (không tính rejected và không tính trùng đơn pending)
      const activeStallCount = await applicationRepository.countActiveStallsForOwner(userId, marketId, client);
      if (activeStallCount >= MAX_STALLS_PER_MARKET) {
        throw createError(
          'You already hold the maximum of 2 stalls in this market',
          409,
          'STALL_LIMIT_REACHED'
        );
      }

      // Khớp chỉ mục uq_one_pending_application: tối đa 1 đơn đang chờ duyệt trong mỗi chợ tại một thời điểm
      const pendingApp = await applicationRepository.findPendingByApplicant(userId, marketId, client);
      if (pendingApp) {
        throw createError('An active pending application already exists for this market', 409, 'APPLICATION_EXISTS');
      }

      const created = await applicationRepository.create(
        {
          marketId,
          areaId,
          stallId,
          applicantId: userId,
          requestedStallName: requestedStallName.trim(),
          businessDescription: businessDescription ? businessDescription.trim() : null,
          contactPhone: contactPhone ? contactPhone.trim() : null,
          status: 'pending',
        },
        client
      );

      return created.id;
    });
  } catch (dbError) {
    // Database (unique index và trigger) là chốt chặn cuối khi có request đồng thời
    throw mapOwnershipConflict(dbError);
  }

  return applicationRepository.findById(createdId);
}
// Merchant lấy danh sách đơn của chính mình
async function listMyApplications(userId, filters) {
  await requireActiveUser(userId, USER_ROLES.MERCHANT);
  const pagination = normalizePagination(filters);
  const query = { ...filters, ...pagination, applicantId: userId };
  const [items, total] = await Promise.all([
    applicationRepository.findAll(query),
    applicationRepository.countAll(query),
  ]);

  return {
    items,
    pagination: {
      page: pagination.page,
      limit: pagination.limit,
      total,
      totalPages: Math.ceil(total / pagination.limit),
    },
  };
}
// Merchant xem chi tiết đơn của chính mình
async function getMyApplicationById(userId, applicationId) {
  await requireActiveUser(userId, USER_ROLES.MERCHANT);
  const application = await applicationRepository.findById(applicationId);
  if (!application || application.applicant_id !== userId) {
    throw createError('Application not found', 404, 'APPLICATION_NOT_FOUND');
  }
  return application;
}
// Admin lấy danh sách đơn đăng ký
async function listApplications(reviewerId, filters) {
  await requireActiveUser(reviewerId, USER_ROLES.ADMIN);
  const pagination = normalizePagination(filters);
  const query = { ...filters, ...pagination };
  const [items, total] = await Promise.all([
    applicationRepository.findAll(query),
    applicationRepository.countAll(query),
  ]);

  return {
    items,
    pagination: {
      page: pagination.page,
      limit: pagination.limit,
      total,
      totalPages: Math.ceil(total / pagination.limit),
    },
  };
}
// Admin xem chi tiết đơn đăng ký
async function getApplicationById(reviewerId, applicationId) {
  await requireActiveUser(reviewerId, USER_ROLES.ADMIN);
  const application = await applicationRepository.findById(applicationId);
  if (!application) {
    throw createError('Application not found', 404, 'APPLICATION_NOT_FOUND');
  }
  return application;
}
// Admin duyệt đơn: gán đúng ô sạp trống có sẵn (từ stallId Admin chọn hoặc stall_id có sẵn ở hồ sơ cũ),
// không tự tạo mới sạp hay tự chọn ô khi hồ sơ chưa có vị trí.
async function approveApplication(reviewerId, applicationId, options = {}) {
  await requireActiveUser(reviewerId, USER_ROLES.ADMIN);

  const rawRequestedStallId =
    typeof options === 'string'
      ? options
      : options && (options.stallId !== undefined ? options.stallId : options.stall_id);
  const requestedStallId =
    rawRequestedStallId !== undefined &&
    rawRequestedStallId !== null &&
    String(rawRequestedStallId).trim() !== ''
      ? String(rawRequestedStallId).trim()
      : null;

  let applicationIdValue;
  try {
    applicationIdValue = await applicationRepository.withTransaction(async (client) => {
      const application = await applicationRepository.findByIdForUpdate(applicationId, client);
      if (!application) {
        throw createError('Application not found', 404, 'APPLICATION_NOT_FOUND');
      }
      if (application.status !== 'pending') {
        throw createError('Application has already been processed', 409, 'APPLICATION_PROCESSED');
      }

      // Hồ sơ cũ đã gắn sẵn stall_id: giữ tương thích khi Admin không truyền stallId mới;
      // hồ sơ mới chưa gắn stall_id: bắt buộc Admin chọn rõ một ô sạp trống có sẵn.
      const targetStallId = requestedStallId || application.stall_id || null;
      if (!targetStallId) {
        throw createError(
          'A vacant stallId in the application market and area is required to approve this application',
          400,
          'STALL_POSITION_REQUIRED'
        );
      }

      // Khóa dòng người nộp đơn trước khi khóa sạp (khớp thứ tự khóa với submitApplication)
      await applicationRepository.lockUserForUpdate(application.applicant_id, client);

      const activeStallCount = await applicationRepository.countActiveStallsForOwner(
        application.applicant_id,
        application.market_id,
        client
      );
      if (activeStallCount >= MAX_STALLS_PER_MARKET) {
        throw createError(
          'The applicant already holds the maximum of 2 stalls in this market',
          409,
          'STALL_LIMIT_REACHED'
        );
      }

      // Khóa dòng vị trí sạp đích (FOR UPDATE) để hai lượt duyệt tranh cùng một ô chỉ có một lượt thành công
      const position = await applicationRepository.findStallByIdForUpdate(targetStallId, client);
      if (!position) {
        throw createError('Stall position not found', 404, 'STALL_NOT_FOUND');
      }
      if (position.market_id !== application.market_id || position.area_id !== application.area_id) {
        throw createError(
          'The selected stall position does not belong to the application market and area',
          400,
          'STALL_LOCATION_MISMATCH'
        );
      }
      if (position.owner_id !== null || position.status !== 'pending') {
        throw createError(
          'The requested stall position is not available',
          409,
          'STALL_POSITION_UNAVAILABLE'
        );
      }

      // Tránh ghi đè ô đã gắn với một hồ sơ chờ duyệt khác (và tránh trigger trg_apply_position tự duyệt nhầm)
      const pendingPositionApp = await applicationRepository.findPendingByStallId(
        targetStallId,
        client
      );
      if (pendingPositionApp && pendingPositionApp.id !== application.id) {
        throw createError(
          'This stall position already has a pending application',
          409,
          'STALL_POSITION_TAKEN'
        );
      }

      // Cập nhật hồ sơ sang approved và gắn stall_id trước khi cập nhật sạp
      await applicationRepository.updateDecision(
        applicationId,
        {
          status: 'approved',
          stallId: targetStallId,
          adminNote: null,
          reviewedAt: new Date(),
        },
        client
      );

      const assigned = await applicationRepository.assignVacantStall(
        targetStallId,
        {
          ownerId: application.applicant_id,
          name: application.requested_stall_name,
          description: application.business_description,
          contactPhone: application.contact_phone,
        },
        client
      );
      if (!assigned) {
        throw createError(
          'The requested stall position is not available',
          409,
          'STALL_POSITION_UNAVAILABLE'
        );
      }

      return application.id;
    });
  } catch (dbError) {
    // Chuyển lỗi unique index / trigger (uq_owner_slot, fk_requested_position, CHECK) thành lỗi HTTP 409/400
    throw mapOwnershipConflict(dbError);
  }

  return applicationRepository.findById(applicationIdValue);
}
// Admin từ chối đơn kèm lý do
async function rejectApplication(reviewerId, applicationId, reason) {
  await requireActiveUser(reviewerId, USER_ROLES.ADMIN);

  const applicationIdValue = await applicationRepository.withTransaction(async (client) => {
    const application = await applicationRepository.findByIdForUpdate(applicationId, client);
    if (!application) {
      throw createError('Application not found', 404, 'APPLICATION_NOT_FOUND');
    }
    if (application.status !== 'pending') {
      throw createError('Application has already been processed', 409, 'APPLICATION_PROCESSED');
    }

    await applicationRepository.updateDecision(
      applicationId,
      { status: 'rejected', adminNote: reason.trim(), reviewedAt: new Date() },
      client
    );

    return application.id;
  });

  return applicationRepository.findById(applicationIdValue);
}

module.exports = {
  ALLOWED_STATUSES,
  submitApplication,
  listMyApplications,
  getMyApplicationById,
  listApplications,
  getApplicationById,
  approveApplication,
  rejectApplication,
};
