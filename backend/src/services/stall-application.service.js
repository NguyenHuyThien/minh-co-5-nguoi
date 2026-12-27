// stall-application.service.js
// Service xử lý nghiệp vụ đăng ký mở sạp, xét duyệt và từ chối đơn

const { randomUUID } = require('crypto');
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
// Sinh mã sạp ngẫu nhiên, duy nhất trong chợ
async function generateUniqueStallCode(marketId, db) {
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const stallCode = `S-${randomUUID().slice(0, 8).toUpperCase()}`;
    const exists = await applicationRepository.stallCodeExists(marketId, stallCode, db);
    if (!exists) {
      return stallCode;
    }
  }
  throw createError('Unable to generate a unique stall code', 500, 'STALL_CODE_GENERATION_FAILED');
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
// Admin duyệt đơn: cập nhật vị trí trống nếu có stall_id, ngược lại tạo sạp mới (tự cấp owner_slot 1 hoặc 2)
async function approveApplication(reviewerId, applicationId) {
  await requireActiveUser(reviewerId, USER_ROLES.ADMIN);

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

      // Khóa dòng người nộp đơn để tuần tự hóa đếm sạp và gán owner_slot (1 hoặc 2) khi có nhiều duyệt đồng thời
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

      if (application.stall_id) {
        const position = await applicationRepository.findStallByIdForUpdate(application.stall_id, client);
        if (
          !position ||
          position.market_id !== application.market_id ||
          position.area_id !== application.area_id ||
          position.owner_id !== null ||
          position.status !== 'pending'
        ) {
          throw createError(
            'The requested stall position is not available',
            409,
            'STALL_POSITION_UNAVAILABLE'
          );
        }

        // Cập nhật đơn sang approved trước để trigger trg_apply_position không xử lý trùng lặp khi cập nhật sạp
        await applicationRepository.updateDecision(
          applicationId,
          { status: 'approved', adminNote: null, reviewedAt: new Date() },
          client
        );

        const assigned = await applicationRepository.assignVacantStall(
          application.stall_id,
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
      } else {
        const stallCode = await generateUniqueStallCode(application.market_id, client);
        await applicationRepository.createStall(
          {
            marketId: application.market_id,
            areaId: application.area_id,
            stallCode,
            name: application.requested_stall_name,
            description: application.business_description,
            ownerId: application.applicant_id,
            contactPhone: application.contact_phone,
            status: 'approved',
          },
          client
        );

        await applicationRepository.updateDecision(
          applicationId,
          { status: 'approved', adminNote: null, reviewedAt: new Date() },
          client
        );
      }

      return application.id;
    });
  } catch (dbError) {
    // Chuyển lỗi unique index / trigger (uq_owner_slot, CHECK) thành lỗi HTTP 409/400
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
