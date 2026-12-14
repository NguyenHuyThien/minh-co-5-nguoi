// stall-application.service.js
// Service xử lý nghiệp vụ đăng ký mở sạp, xét duyệt và từ chối đơn

const { randomUUID } = require('crypto');
const authRepository = require('../repositories/auth.repository');
const applicationRepository = require('../repositories/stall-application.repository');
const { USER_ROLES } = require('../constants/roles');

const DEFAULT_PAGE = 1;
const DEFAULT_LIMIT = 20;
const ALLOWED_STATUSES = ['pending', 'approved', 'rejected'];
// Tạo lỗi HTTP kèm mã trạng thái và mã nghiệp vụ
function createError(message, status, code) {
  const error = new Error(message);
  error.status = status;
  error.code = code;
  return error;
}
// Chuyển lỗi ràng buộc database (trùng sạp/đơn trong cùng chợ) thành lỗi 409
function mapOwnershipConflict(error) {
  if (error && (error.code === '23505' || error.code === '23514')) {
    return createError(
      'Merchant already has a stall or an active application in this market',
      409,
      'MARKET_OWNERSHIP_CONFLICT'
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
// Merchant gửi đơn đăng ký mở sạp
async function submitApplication(userId, data) {
  await requireActiveUser(userId, USER_ROLES.MERCHANT);

  const { marketId, areaId, requestedStallName, businessDescription, contactPhone } = data;

  const marketExists = await applicationRepository.marketExists(marketId);
  if (!marketExists) {
    throw createError('Market not found', 404, 'MARKET_NOT_FOUND');
  }

  const areaExists = await applicationRepository.marketAreaExists(marketId, areaId);
  if (!areaExists) {
    throw createError('Market area not found', 404, 'AREA_NOT_FOUND');
  }

  // Mỗi tiểu thương chỉ có tối đa một đơn đang xử lý/đã duyệt và một sạp trong mỗi chợ
  const duplicate = await applicationRepository.findActiveByApplicant(userId, marketId);
  if (duplicate) {
    throw createError('An active application already exists for this market', 409, 'APPLICATION_EXISTS');
  }

  const existingStall = await applicationRepository.findActiveStallForOwner(userId, marketId);
  if (existingStall) {
    throw createError('You already own a stall in this market', 409, 'STALL_EXISTS');
  }

  let created;
  try {
    created = await applicationRepository.create({
      marketId,
      areaId,
      applicantId: userId,
      requestedStallName: requestedStallName.trim(),
      businessDescription: businessDescription ? businessDescription.trim() : null,
      contactPhone: contactPhone ? contactPhone.trim() : null,
      status: 'pending',
    });
  } catch (dbError) {
    // Hai request đồng thời cùng vượt qua bước kiểm tra: database là chốt chặn cuối
    throw mapOwnershipConflict(dbError);
  }

  return applicationRepository.findById(created.id);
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
// Admin duyệt đơn và tạo sạp tương ứng
async function approveApplication(reviewerId, applicationId) {
  await requireActiveUser(reviewerId, USER_ROLES.ADMIN);

  const applicationIdValue = await applicationRepository.withTransaction(async (client) => {
    const application = await applicationRepository.findByIdForUpdate(applicationId, client);
    if (!application) {
      throw createError('Application not found', 404, 'APPLICATION_NOT_FOUND');
    }
    if (application.status !== 'pending') {
      throw createError('Application has already been processed', 409, 'APPLICATION_PROCESSED');
    }

    const existingStall = await applicationRepository.findActiveStallForOwner(
      application.applicant_id,
      application.market_id,
      client
    );
    if (existingStall) {
      throw createError('The applicant already owns a stall in this market', 409, 'STALL_EXISTS');
    }

    const stallCode = await generateUniqueStallCode(application.market_id, client);
    try {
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
    } catch (dbError) {
      // Vi phạm unique index sở hữu sạp theo chợ khi có request đồng thời
      throw mapOwnershipConflict(dbError);
    }

    await applicationRepository.updateDecision(
      applicationId,
      { status: 'approved', adminNote: null, reviewedAt: new Date() },
      client
    );

    return application.id;
  });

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
