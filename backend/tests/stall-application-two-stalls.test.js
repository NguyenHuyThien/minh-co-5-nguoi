// stall-application-two-stalls.test.js
// Kiểm thử nghiệp vụ tối đa 2 sạp/tiểu thương/chợ bằng repository mô phỏng (không cần database)

const { describe, it, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');

// Trạng thái dữ liệu mô phỏng dùng chung cho các test trong file này
const state = {
  users: {},
  applications: [],
  stalls: [],
  positions: [],
  nextId: 1,
  errorOnce: null,
};

// Tạo bản ghi giả có ID tăng dần để mô phỏng PostgreSQL trả về bản ghi mới
function makeId(prefix) {
  state.nextId += 1;
  return `${prefix}-${state.nextId}`;
}

// Mô phỏng repository đơn đăng ký sạp với cùng hợp đồng hàm như repository thật
const fakeApplicationRepository = {
  withTransaction: async (callback) => callback({}),
  lockUserForUpdate: async (userId) => state.users[userId] || null,
  marketExists: async (marketId) => marketId !== 'missing-market',
  marketAreaExists: async (marketId, areaId) => areaId !== 'missing-area',
  countActiveStallsForOwner: async (ownerId, marketId) =>
    state.stalls.filter(
      (s) => s.owner_id === ownerId && s.market_id === marketId && s.status !== 'rejected'
    ).length,
  findPendingByApplicant: async (applicantId, marketId) =>
    state.applications.find(
      (a) => a.applicant_id === applicantId && a.market_id === marketId && a.status === 'pending'
    ) || null,
  findStallByIdForUpdate: async (stallId) =>
    state.positions.find((p) => p.id === stallId) || null,
  findPendingByStallId: async (stallId) =>
    state.applications.find((a) => a.stall_id === stallId && a.status === 'pending') || null,
  stallCodeExists: async () => false,
  create: async (data) => {
    if (state.errorOnce) {
      const error = state.errorOnce;
      state.errorOnce = null;
      throw error;
    }
    // Ánh xạ sang tên cột snake_case như bản ghi PostgreSQL trả về
    const record = {
      id: makeId('app'),
      market_id: data.marketId,
      area_id: data.areaId,
      stall_id: data.stallId || null,
      applicant_id: data.applicantId,
      requested_stall_name: data.requestedStallName,
      business_description: data.businessDescription || null,
      contact_phone: data.contactPhone || null,
      status: data.status,
    };
    state.applications.push(record);
    return record;
  },
  findById: async (id) => state.applications.find((a) => a.id === id) || null,
  findByIdForUpdate: async (id) => state.applications.find((a) => a.id === id) || null,
  updateDecision: async (id, { status, adminNote, reviewedAt, stallId }) => {
    const record = state.applications.find((a) => a.id === id);
    if (!record) return null;
    record.status = status;
    record.admin_note = adminNote || null;
    record.reviewed_at = reviewedAt;
    if (stallId) {
      record.stall_id = stallId;
    }
    return record;
  },
  createStall: async (data) => {
    const record = {
      id: makeId('stall'),
      market_id: data.marketId,
      area_id: data.areaId,
      stall_code: data.stallCode,
      name: data.name,
      owner_id: data.ownerId,
      contact_phone: data.contactPhone || null,
      status: data.status,
    };
    state.stalls.push(record);
    return record;
  },
  assignVacantStall: async (stallId, data) => {
    const position = state.positions.find((p) => p.id === stallId);
    if (!position || position.owner_id !== null || position.status !== 'pending') return null;
    position.owner_id = data.ownerId;
    position.name = data.name;
    position.status = 'approved';
    state.stalls.push(position);
    return position;
  },
};

// Mô phỏng repository người dùng dùng để kiểm tra quyền và trạng thái tài khoản
const fakeAuthRepository = {
  findById: async (userId) => state.users[userId] || null,
};

// Chặn nạp repository thật trước khi nạp service cần kiểm thử
const originalLoad = Module._load;
Module._load = function load(request, parent, isMain) {
  if (request === '../repositories/stall-application.repository') return fakeApplicationRepository;
  if (request === '../repositories/auth.repository') return fakeAuthRepository;
  return originalLoad.call(this, request, parent, isMain);
};
const applicationService = require('../src/services/stall-application.service');
Module._load = originalLoad;

// Đặt lại dữ liệu mô phỏng trước mỗi test để các test độc lập nhau
beforeEach(() => {
  state.users = {
    merchant: { id: 'merchant', role: 'merchant', status: 'active' },
    admin: { id: 'admin', role: 'admin', status: 'active' },
    customer: { id: 'customer', role: 'customer', status: 'active' },
  };
  state.applications = [];
  state.stalls = [];
  state.positions = [];
  state.nextId = 1;
  state.errorOnce = null;
});

// Tạo dữ liệu nền gồm chợ, khu vực và yêu cầu mẫu
function samplePayload(overrides = {}) {
  return {
    marketId: 'market-1',
    areaId: 'area-1',
    requestedStallName: 'Sạp rau tươi',
    ...overrides,
  };
}

describe('Quy tắc tối đa 2 sạp/tiểu thương/chợ', () => {
  it('đăng ký sạp thứ nhất thành công với trạng thái pending', async () => {
    const created = await applicationService.submitApplication('merchant', samplePayload());
    assert.equal(created.status, 'pending');
    assert.equal(created.applicant_id, 'merchant');
    assert.equal(created.stall_id, null);
  });

  it('đã có 1 sạp vẫn đăng ký sạp thứ hai thành công', async () => {
    state.stalls.push({
      id: 'stall-1',
      market_id: 'market-1',
      owner_id: 'merchant',
      status: 'approved',
    });
    const created = await applicationService.submitApplication('merchant', samplePayload());
    assert.equal(created.status, 'pending');
  });

  it('đã có 2 sạp thì đăng ký sạp thứ ba bị từ chối 409 STALL_LIMIT_REACHED', async () => {
    state.stalls.push(
      { id: 'stall-1', market_id: 'market-1', owner_id: 'merchant', status: 'approved' },
      { id: 'stall-2', market_id: 'market-1', owner_id: 'merchant', status: 'locked' }
    );
    await assert.rejects(
      () => applicationService.submitApplication('merchant', samplePayload()),
      (error) => error.status === 409 && error.code === 'STALL_LIMIT_REACHED'
    );
    assert.equal(state.applications.length, 0);
  });

  it('sạp rejected không tính vào giới hạn 2 sạp', async () => {
    state.stalls.push(
      { id: 'stall-1', market_id: 'market-1', owner_id: 'merchant', status: 'approved' },
      { id: 'stall-2', market_id: 'market-1', owner_id: 'merchant', status: 'rejected' }
    );
    const created = await applicationService.submitApplication('merchant', samplePayload());
    assert.equal(created.status, 'pending');
  });

  it('đã có 2 sạp ở chợ khác vẫn đăng ký được ở chợ mới', async () => {
    state.stalls.push(
      { id: 'stall-1', market_id: 'market-2', owner_id: 'merchant', status: 'approved' },
      { id: 'stall-2', market_id: 'market-2', owner_id: 'merchant', status: 'approved' }
    );
    const created = await applicationService.submitApplication('merchant', samplePayload());
    assert.equal(created.status, 'pending');
    assert.equal(created.market_id, 'market-1');
  });

  it('yêu cầu đang chờ duyệt giữ một lượt và chặn yêu cầu mới trong cùng chợ', async () => {
    await applicationService.submitApplication('merchant', samplePayload());
    await assert.rejects(
      () => applicationService.submitApplication('merchant', samplePayload({ areaId: 'area-2' })),
      (error) => error.status === 409 && error.code === 'APPLICATION_EXISTS'
    );
    assert.equal(state.applications.length, 1);
  });

  it('yêu cầu bị từ chối thì giải phóng lượt đăng ký mà không đổi sạp hiện có', async () => {
    state.stalls.push({
      id: 'stall-1',
      market_id: 'market-1',
      owner_id: 'merchant',
      status: 'approved',
    });
    const first = await applicationService.submitApplication('merchant', samplePayload());
    await applicationService.rejectApplication('admin', first.id, 'Không đủ điều kiện');
    assert.equal(state.stalls.length, 1);
    const second = await applicationService.submitApplication('merchant', samplePayload());
    assert.equal(second.status, 'pending');
  });

  it('duyệt yêu cầu gắn vị trí trống thì gán đúng sạp, không tạo sạp trùng', async () => {
    state.positions.push({
      id: 'position-1',
      market_id: 'market-1',
      area_id: 'area-1',
      stall_code: 'A-01',
      owner_id: null,
      status: 'pending',
    });
    const created = await applicationService.submitApplication(
      'merchant',
      samplePayload({ stallId: 'position-1' })
    );
    const approved = await applicationService.approveApplication('admin', created.id);
    assert.equal(approved.status, 'approved');
    assert.equal(state.stalls.length, 1);
    assert.equal(state.stalls[0].id, 'position-1');
    assert.equal(state.stalls[0].owner_id, 'merchant');
  });

  it('duyệt yêu cầu khi tiểu thương đã giữ đủ 2 sạp bị từ chối và không gán vị trí', async () => {
    state.stalls.push({ id: 'stall-1', market_id: 'market-1', owner_id: 'merchant', status: 'approved' });
    state.positions.push({
      id: 'position-3',
      market_id: 'market-1',
      area_id: 'area-1',
      stall_code: 'A-03',
      owner_id: null,
      status: 'pending',
    });
    const created = await applicationService.submitApplication(
      'merchant',
      samplePayload({ stallId: 'position-3' })
    );
    // Mô phỏng một duyệt khác vừa hoàn tất trước khi duyệt đơn này (kiểm tra chốt chặn lúc approve)
    state.stalls.push({ id: 'stall-2', market_id: 'market-1', owner_id: 'merchant', status: 'approved' });
    await assert.rejects(
      () => applicationService.approveApplication('admin', created.id),
      (error) => error.status === 409 && error.code === 'STALL_LIMIT_REACHED'
    );
    assert.equal(state.positions[0].owner_id, null);
    assert.equal(state.applications[0].status, 'pending');
  });

  it('từ chối một yêu cầu không làm thay đổi các sạp đã duyệt', async () => {
    state.stalls.push({
      id: 'stall-1',
      market_id: 'market-1',
      owner_id: 'merchant',
      status: 'approved',
    });
    const created = await applicationService.submitApplication('merchant', samplePayload());
    await applicationService.rejectApplication('admin', created.id, 'Vị trí không phù hợp');
    assert.equal(state.stalls.length, 1);
    assert.equal(state.stalls[0].status, 'approved');
  });

  it('chặn đăng ký vào vị trí sạp không thuộc đúng chợ/khu vực hoặc đã có chủ', async () => {
    state.positions.push({
      id: 'position-1',
      market_id: 'market-2',
      area_id: 'area-2',
      stall_code: 'B-01',
      owner_id: null,
      status: 'pending',
    });
    await assert.rejects(
      () => applicationService.submitApplication('merchant', samplePayload({ stallId: 'position-1' })),
      (error) => error.status === 400 && error.code === 'STALL_LOCATION_MISMATCH'
    );
    state.positions[0].market_id = 'market-1';
    state.positions[0].area_id = 'area-1';
    state.positions[0].owner_id = 'other-merchant';
    await assert.rejects(
      () => applicationService.submitApplication('merchant', samplePayload({ stallId: 'position-1' })),
      (error) => error.status === 409 && error.code === 'STALL_POSITION_UNAVAILABLE'
    );
  });
});

describe('Ánh xạ lỗi ràng buộc cơ sở dữ liệu mới', () => {
  it('lỗi trigger "Đã giữ đủ hai sạp" thành 409 STALL_LIMIT_REACHED', async () => {
    state.errorOnce = Object.assign(new Error('Đã giữ đủ hai sạp'), { code: '23514' });
    await assert.rejects(
      () => applicationService.submitApplication('merchant', samplePayload()),
      (error) => error.status === 409 && error.code === 'STALL_LIMIT_REACHED'
    );
  });

  it('lỗi chỉ mục uq_owner_slot thành 409 STALL_LIMIT_REACHED', async () => {
    state.errorOnce = Object.assign(new Error('duplicate key'), {
      code: '23505',
      constraint: 'uq_owner_slot',
    });
    await assert.rejects(
      () => applicationService.submitApplication('merchant', samplePayload()),
      (error) => error.status === 409 && error.code === 'STALL_LIMIT_REACHED'
    );
  });

  it('lỗi trigger "Vị trí không trống" thành 409 STALL_POSITION_UNAVAILABLE', async () => {
    state.errorOnce = Object.assign(new Error('Vị trí không trống'), { code: '23514' });
    await assert.rejects(
      () => applicationService.submitApplication('merchant', samplePayload()),
      (error) => error.status === 409 && error.code === 'STALL_POSITION_UNAVAILABLE'
    );
  });
});
