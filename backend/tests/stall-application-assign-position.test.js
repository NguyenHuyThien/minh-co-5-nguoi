// stall-application-assign-position.test.js
// Kiểm thử hợp đồng cô lập (fixture trong bộ nhớ, không cần node_modules, không đọc .env, không nối DB thật):
// Luồng Tiểu thương gửi hồ sơ chưa gán sạp -> BQL chọn ô sạp trống đúng chợ/khu -> duyệt -> Tiểu thương đọc lại đúng vị trí;
// đồng thời kiểm thử hồi quy sai chợ/khu, thiếu stallId (không tự tạo/tự chọn sạp), ô hết trống, tranh chấp đồng thời,
// tương thích hồ sơ cũ đã có stall_id và từ chối kèm lý do.

const { describe, it, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const Module = require('node:module');

const MARKET_1 = '11111111-1111-4111-8111-111111111111';
const MARKET_2 = '22222222-2222-4222-8222-222222222222';
const AREA_1A = '21111111-1111-4111-8111-111111111111';
const AREA_1B = '21111111-1111-4111-8111-111111111112';
const AREA_2A = '22222222-2222-4222-8222-222222222221';

const STALL_VACANT_1 = '31111111-1111-4111-8111-111111111101';
const STALL_VACANT_2 = '31111111-1111-4111-8111-111111111102';
const STALL_OTHER_AREA = '31111111-1111-4111-8111-111111111103';
const STALL_OTHER_MARKET = '32222222-2222-4222-8222-222222222201';
const STALL_OCCUPIED = '31111111-1111-4111-8111-111111111104';
const STALL_LOCKED = '31111111-1111-4111-8111-111111111105';
const STALL_MISSING = '39999999-9999-4999-8999-999999999999';

const ADMIN_ID = 'a0000000-0000-4000-8000-000000000001';
const MERCHANT_1 = 'd0000000-0000-4000-8000-000000000001';
const MERCHANT_2 = 'd0000000-0000-4000-8000-000000000002';
const CUSTOMER_1 = 'c0000000-0000-4000-8000-000000000001';

let state;
let appSeq = 0;
let createStallCalls = 0;
let stallLockDelayMs = 0;
const rowLockTails = new Map();

function clone(value) {
  return JSON.parse(JSON.stringify(value));
}

function nextAppUuid() {
  appSeq += 1;
  return `50000000-0000-4000-8000-${String(appSeq).padStart(12, '0')}`;
}

// Mô phỏng hàng đợi khóa dòng FOR UPDATE theo khóa tài nguyên (stalls:<id>)
function acquireRowLock(lockKey) {
  const previous = rowLockTails.get(lockKey) || Promise.resolve();
  let release;
  const current = new Promise((resolve) => {
    release = resolve;
  });
  rowLockTails.set(lockKey, previous.then(() => current));
  return previous.then(() => release);
}

function decorateApplication(app) {
  if (!app) return null;
  const stall = app.stall_id ? state.stalls[app.stall_id] || null : null;
  const market = state.markets[app.market_id] || null;
  const area = state.areas[app.area_id] || null;
  const user = state.users[app.applicant_id] || null;
  return {
    ...clone(app),
    market_name: market ? market.name : null,
    area_name: area ? area.name : null,
    applicant_name: user ? user.full_name : null,
    applicant_role: user ? user.role : null,
    stall_code: stall ? stall.stall_code : null,
    stall_status: stall ? stall.status : null,
  };
}

function resetState() {
  appSeq = 0;
  createStallCalls = 0;
  stallLockDelayMs = 0;
  rowLockTails.clear();
  state = {
    markets: {
      [MARKET_1]: { id: MARKET_1, name: 'Chợ Bến Thành', status: 'active' },
      [MARKET_2]: { id: MARKET_2, name: 'Chợ Tân Định', status: 'active' },
    },
    areas: {
      [AREA_1A]: { id: AREA_1A, market_id: MARKET_1, name: 'Rau củ' },
      [AREA_1B]: { id: AREA_1B, market_id: MARKET_1, name: 'Thịt cá' },
      [AREA_2A]: { id: AREA_2A, market_id: MARKET_2, name: 'Rau củ' },
    },
    users: {
      [ADMIN_ID]: { id: ADMIN_ID, role: 'admin', status: 'active', full_name: 'Admin BQL' },
      [MERCHANT_1]: { id: MERCHANT_1, role: 'merchant', status: 'active', full_name: 'Nguyễn Thị Hoa' },
      [MERCHANT_2]: { id: MERCHANT_2, role: 'merchant', status: 'active', full_name: 'Trần Văn Nam' },
      [CUSTOMER_1]: { id: CUSTOMER_1, role: 'customer', status: 'active', full_name: 'Khách hàng' },
    },
    stalls: {
      [STALL_VACANT_1]: {
        id: STALL_VACANT_1,
        market_id: MARKET_1,
        area_id: AREA_1A,
        stall_code: 'A04',
        name: 'Vị trí A04',
        description: null,
        owner_id: null,
        contact_phone: null,
        status: 'pending',
        map_x: 68,
        map_y: 17,
      },
      [STALL_VACANT_2]: {
        id: STALL_VACANT_2,
        market_id: MARKET_1,
        area_id: AREA_1A,
        stall_code: 'A05',
        name: 'Vị trí A05',
        description: null,
        owner_id: null,
        contact_phone: null,
        status: 'pending',
        map_x: 86,
        map_y: 17,
      },
      [STALL_OTHER_AREA]: {
        id: STALL_OTHER_AREA,
        market_id: MARKET_1,
        area_id: AREA_1B,
        stall_code: 'B04',
        name: 'Vị trí B04',
        description: null,
        owner_id: null,
        contact_phone: null,
        status: 'pending',
        map_x: 68,
        map_y: 39,
      },
      [STALL_OTHER_MARKET]: {
        id: STALL_OTHER_MARKET,
        market_id: MARKET_2,
        area_id: AREA_2A,
        stall_code: 'A04',
        name: 'Vị trí A04 Tân Định',
        description: null,
        owner_id: null,
        contact_phone: null,
        status: 'pending',
        map_x: 68,
        map_y: 17,
      },
      [STALL_OCCUPIED]: {
        id: STALL_OCCUPIED,
        market_id: MARKET_1,
        area_id: AREA_1A,
        stall_code: 'A01',
        name: 'Rau sạch Lan A01',
        description: null,
        owner_id: 'd9999999-9999-4999-8999-999999999901',
        contact_phone: '0909000001',
        status: 'approved',
        map_x: 14,
        map_y: 17,
      },
      [STALL_LOCKED]: {
        id: STALL_LOCKED,
        market_id: MARKET_1,
        area_id: AREA_1A,
        stall_code: 'A06',
        name: 'Rau sạch Tạm Khóa A06',
        description: null,
        owner_id: 'd9999999-9999-4999-8999-999999999902',
        contact_phone: '0909000002',
        status: 'locked',
        map_x: 86,
        map_y: 39,
      },
    },
    applications: [],
  };
}

// Repository mô phỏng có transaction rollback thật và khóa FOR UPDATE từng dòng sạp
const fakeApplicationRepository = {
  withTransaction: async (callback) => {
    const releases = [];
    const undoLog = [];
    const txClient = {
      lock: async (key) => {
        const release = await acquireRowLock(key);
        releases.push(release);
      },
      recordUndo: (fn) => undoLog.push(fn),
    };
    try {
      return await callback(txClient);
    } catch (error) {
      while (undoLog.length > 0) {
        const undo = undoLog.pop();
        undo();
      }
      throw error;
    } finally {
      while (releases.length > 0) {
        const release = releases.pop();
        release();
      }
    }
  },
  marketExists: async (marketId) => Boolean(state.markets[marketId]),
  marketAreaExists: async (marketId, areaId) =>
    Boolean(state.areas[areaId] && state.areas[areaId].market_id === marketId),
  lockUserForUpdate: async (userId, txClient) => {
    if (txClient && txClient.lock) {
      await txClient.lock(`user:${userId}`);
    }
    return state.users[userId] || null;
  },
  findPendingByApplicant: async (applicantId, marketId) =>
    state.applications.find(
      (a) => a.applicant_id === applicantId && a.market_id === marketId && a.status === 'pending'
    ) || null,
  countActiveStallsForOwner: async (ownerId, marketId) =>
    Object.values(state.stalls).filter(
      (s) => s.owner_id === ownerId && s.market_id === marketId && s.status !== 'rejected'
    ).length,
  findStallByIdForUpdate: async (stallId, txClient) => {
    if (txClient && txClient.lock) {
      await txClient.lock(`stall:${stallId}`);
    }
    if (stallLockDelayMs > 0) {
      await new Promise((r) => setTimeout(r, stallLockDelayMs));
    }
    return state.stalls[stallId] ? clone(state.stalls[stallId]) : null;
  },
  findPendingByStallId: async (stallId) =>
    state.applications.find((a) => a.stall_id === stallId && a.status === 'pending') || null,
  create: async (data, txClient) => {
    const record = {
      id: nextAppUuid(),
      market_id: data.marketId,
      area_id: data.areaId,
      stall_id: data.stallId || null,
      applicant_id: data.applicantId,
      requested_stall_name: data.requestedStallName,
      business_description: data.businessDescription || null,
      contact_phone: data.contactPhone || null,
      status: data.status,
      admin_note: null,
      reviewed_at: null,
      created_at: new Date().toISOString(),
    };
    state.applications.push(record);
    if (txClient && txClient.recordUndo) {
      txClient.recordUndo(() => {
        const idx = state.applications.indexOf(record);
        if (idx >= 0) state.applications.splice(idx, 1);
      });
    }
    return clone(record);
  },
  findAll: async ({ status, marketId, areaId, applicantId, page = 1, limit = 20 } = {}) => {
    const filtered = state.applications.filter((a) => {
      if (status && a.status !== status) return false;
      if (marketId && a.market_id !== marketId) return false;
      if (areaId && a.area_id !== areaId) return false;
      if (applicantId && a.applicant_id !== applicantId) return false;
      return true;
    });
    const offset = (page - 1) * limit;
    return filtered.slice(offset, offset + limit).map(decorateApplication);
  },
  countAll: async ({ status, marketId, areaId, applicantId } = {}) =>
    state.applications.filter((a) => {
      if (status && a.status !== status) return false;
      if (marketId && a.market_id !== marketId) return false;
      if (areaId && a.area_id !== areaId) return false;
      if (applicantId && a.applicant_id !== applicantId) return false;
      return true;
    }).length,
  findById: async (id) => {
    const found = state.applications.find((a) => a.id === id);
    return decorateApplication(found);
  },
  findByIdForUpdate: async (id, txClient) => {
    if (txClient && txClient.lock) {
      await txClient.lock(`app:${id}`);
    }
    const found = state.applications.find((a) => a.id === id);
    return decorateApplication(found);
  },
  updateDecision: async (id, { status, adminNote, reviewedAt, stallId }, txClient) => {
    const record = state.applications.find((a) => a.id === id);
    if (!record) return null;
    const prev = clone(record);
    record.status = status;
    record.admin_note = adminNote !== undefined && adminNote !== null ? adminNote : record.admin_note;
    record.reviewed_at = reviewedAt ? new Date(reviewedAt).toISOString() : null;
    if (stallId) {
      record.stall_id = stallId;
    }
    if (txClient && txClient.recordUndo) {
      txClient.recordUndo(() => Object.assign(record, prev));
    }
    return clone(record);
  },
  createStall: async () => {
    createStallCalls += 1;
    throw new Error('createStall must not be called during approveApplication');
  },
  assignVacantStall: async (stallId, data, txClient) => {
    const stall = state.stalls[stallId];
    if (!stall || stall.owner_id !== null || stall.status !== 'pending') {
      return null;
    }
    const prev = clone(stall);
    stall.owner_id = data.ownerId;
    stall.name = data.name;
    if (data.description) stall.description = data.description;
    stall.contact_phone = data.contactPhone || null;
    stall.status = 'approved';
    stall.rejection_reason = null;
    if (txClient && txClient.recordUndo) {
      txClient.recordUndo(() => Object.assign(stall, prev));
    }
    return clone(stall);
  },
};

const fakeAuthRepository = {
  findById: async (userId) => state.users[userId] || null,
};

// Nạp bộ validator + controller + service + errorMiddleware thật của backend với repository mô phỏng
const originalLoad = Module._load;
Module._load = function load(request, parent, isMain) {
  if (request === '../repositories/stall-application.repository') return fakeApplicationRepository;
  if (request === '../repositories/auth.repository') return fakeAuthRepository;
  return originalLoad.call(this, request, parent, isMain);
};
const validator = require('../src/validators/stall-application.validator');
const queryValidator = require('../src/validators/query.validator');
const roleMiddleware = require('../src/middleware/role.middleware');
const controller = require('../src/controllers/stall-application.controller');
const errorMiddleware = require('../src/middleware/error.middleware');
Module._load = originalLoad;

// Chạy tuần tự chuỗi middleware Express thật của route trên req/res giả
async function runChain(middlewares, { user, params = {}, query = {}, body } = {}) {
  const req = { user, params, query, body };
  const res = {
    statusCode: 200,
    jsonBody: null,
    errorCode: null,
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(payload) {
      this.jsonBody = payload;
      return this;
    },
  };

  let idx = 0;
  let capturedError = null;
  const invokeNext = async (err) => {
    if (err) {
      capturedError = err;
      return;
    }
    const fn = middlewares[idx++];
    if (!fn) return;
    let nextCalled = false;
    await fn(req, res, (nextErr) => {
      nextCalled = true;
      if (nextErr) capturedError = nextErr;
    });
    if (nextCalled && !capturedError) {
      await invokeNext();
    }
  };

  await invokeNext();
  if (capturedError) {
    res.errorCode = capturedError.code || null;
    errorMiddleware(capturedError, req, res, () => {});
  }
  return res;
}

const submitEndpoint = (user, body) =>
  runChain(
    [roleMiddleware(['merchant']), validator.validateCreateApplication, controller.submitApplication],
    { user, body }
  );

const listMineEndpoint = (user, query = {}) =>
  runChain(
    [roleMiddleware(['merchant']), validator.validateApplicationStatus, controller.listMine],
    { user, query }
  );

const getMineByIdEndpoint = (user, id) =>
  runChain([roleMiddleware(['merchant']), queryValidator.validateIdParam, controller.getMineById], {
    user,
    params: { id },
  });

const approveEndpoint = (user, id, body) =>
  runChain(
    [
      roleMiddleware(['admin']),
      queryValidator.validateIdParam,
      validator.validateApproveBody,
      controller.approveApplication,
    ],
    { user, params: { id }, body }
  );

const rejectEndpoint = (user, id, body) =>
  runChain(
    [
      roleMiddleware(['admin']),
      queryValidator.validateIdParam,
      validator.validateRejectBody,
      controller.rejectApplication,
    ],
    { user, params: { id }, body }
  );

beforeEach(() => resetState());

describe('Đợt 2: Luồng hồ sơ tiểu thương chưa gán sạp -> BQL chọn ô trống -> duyệt', () => {
  it('tiểu thương gửi chưa gán sạp -> BQL duyệt gán đúng ô trống -> tiểu thương đọc lại thấy duyệt và mã sạp', async () => {
    const initialStallCount = Object.keys(state.stalls).length;
    const created = await submitEndpoint(state.users[MERCHANT_1], {
      marketId: MARKET_1,
      areaId: AREA_1A,
      requestedStallName: 'Sạp Rau Sạch Minh Tâm',
      businessDescription: 'Rau củ Đà Lạt mỗi sáng',
      contactPhone: '0901234567',
    });
    assert.equal(created.statusCode, 201);
    assert.equal(created.jsonBody.data.status, 'pending');
    assert.equal(created.jsonBody.data.stall_id, null);
    assert.equal(created.jsonBody.data.stall_code, null);

    const appId = created.jsonBody.data.id;
    const approved = await approveEndpoint(state.users[ADMIN_ID], appId, {
      stallId: STALL_VACANT_1,
    });
    assert.equal(approved.statusCode, 200);
    assert.equal(approved.jsonBody.data.status, 'approved');
    assert.equal(approved.jsonBody.data.stall_id, STALL_VACANT_1);
    assert.equal(approved.jsonBody.data.stall_code, 'A04');
    assert.equal(approved.jsonBody.data.stall_status, 'approved');
    assert.equal(createStallCalls, 0);
    assert.equal(Object.keys(state.stalls).length, initialStallCount);

    // Tiểu thương xem lại danh sách và chi tiết thấy đúng vị trí đã duyệt
    const mine = await listMineEndpoint(state.users[MERCHANT_1]);
    assert.equal(mine.statusCode, 200);
    assert.equal(mine.jsonBody.data.length, 1);
    assert.equal(mine.jsonBody.data[0].status, 'approved');
    assert.equal(mine.jsonBody.data[0].stall_id, STALL_VACANT_1);
    assert.equal(mine.jsonBody.data[0].stall_code, 'A04');

    const detail = await getMineByIdEndpoint(state.users[MERCHANT_1], appId);
    assert.equal(detail.statusCode, 200);
    assert.equal(detail.jsonBody.data.status, 'approved');
    assert.equal(detail.jsonBody.data.stall_code, 'A04');
    assert.equal(state.stalls[STALL_VACANT_1].owner_id, MERCHANT_1);
    assert.equal(state.stalls[STALL_VACANT_1].name, 'Sạp Rau Sạch Minh Tâm');
    assert.equal(state.stalls[STALL_VACANT_1].status, 'approved');
  });

  it('hồ sơ chưa có ô mà Admin không gửi stallId -> 400 STALL_POSITION_REQUIRED, không tự tạo hay tự chọn sạp', async () => {
    const created = await submitEndpoint(state.users[MERCHANT_1], {
      marketId: MARKET_1,
      areaId: AREA_1A,
      requestedStallName: 'Sạp Rau Quê',
    });
    const appId = created.jsonBody.data.id;

    for (const emptyBody of [undefined, {}, { stallId: '' }, { stall_id: null }]) {
      const res = await approveEndpoint(state.users[ADMIN_ID], appId, emptyBody);
      assert.equal(res.statusCode, 400);
      assert.equal(res.errorCode, 'STALL_POSITION_REQUIRED');
      assert.match(res.jsonBody.error, /vacant stallId/i);
    }
    assert.equal(createStallCalls, 0);
    assert.equal(state.applications[0].status, 'pending');
    assert.equal(state.applications[0].stall_id, null);
    assert.equal(state.stalls[STALL_VACANT_1].owner_id, null);
  });

  it('validator chặn stallId sai định dạng UUID, khóa lạ hoặc xung đột stallId/stall_id', async () => {
    const created = await submitEndpoint(state.users[MERCHANT_1], {
      marketId: MARKET_1,
      areaId: AREA_1A,
      requestedStallName: 'Sạp Kiểm Thử',
    });
    const appId = created.jsonBody.data.id;

    const badUuid = await approveEndpoint(state.users[ADMIN_ID], appId, { stallId: 'not-a-uuid' });
    assert.equal(badUuid.statusCode, 400);
    assert.equal(badUuid.errorCode, 'VALIDATION_ERROR');
    assert.match(badUuid.jsonBody.error, /Invalid stallId format/i);

    const conflictPair = await approveEndpoint(state.users[ADMIN_ID], appId, {
      stallId: STALL_VACANT_1,
      stall_id: STALL_VACANT_2,
    });
    assert.equal(conflictPair.statusCode, 400);

    const unknownField = await approveEndpoint(state.users[ADMIN_ID], appId, {
      stallId: STALL_VACANT_1,
      extra: true,
    });
    assert.equal(unknownField.statusCode, 400);
  });

  it('chặn duyệt khi ô sạp chọn sai khu vực, sai chợ hoặc không tồn tại', async () => {
    const created = await submitEndpoint(state.users[MERCHANT_1], {
      marketId: MARKET_1,
      areaId: AREA_1A,
      requestedStallName: 'Sạp Rau Củ',
    });
    const appId = created.jsonBody.data.id;

    const wrongArea = await approveEndpoint(state.users[ADMIN_ID], appId, {
      stallId: STALL_OTHER_AREA,
    });
    assert.equal(wrongArea.statusCode, 400);
    assert.equal(wrongArea.errorCode, 'STALL_LOCATION_MISMATCH');
    assert.match(wrongArea.jsonBody.error, /does not belong/i);

    const wrongMarket = await approveEndpoint(state.users[ADMIN_ID], appId, {
      stallId: STALL_OTHER_MARKET,
    });
    assert.equal(wrongMarket.statusCode, 400);
    assert.equal(wrongMarket.errorCode, 'STALL_LOCATION_MISMATCH');

    const missing = await approveEndpoint(state.users[ADMIN_ID], appId, {
      stallId: STALL_MISSING,
    });
    assert.equal(missing.statusCode, 404);
    assert.equal(missing.errorCode, 'STALL_NOT_FOUND');

    assert.equal(state.applications[0].status, 'pending');
    assert.equal(state.applications[0].stall_id, null);
  });

  it('chặn duyệt khi ô đã có chủ, đang khóa hoặc đang bị giữ bởi hồ sơ chờ duyệt khác', async () => {
    const app1 = await submitEndpoint(state.users[MERCHANT_1], {
      marketId: MARKET_1,
      areaId: AREA_1A,
      requestedStallName: 'Sạp Hoa',
    });
    const appId1 = app1.jsonBody.data.id;

    const occupied = await approveEndpoint(state.users[ADMIN_ID], appId1, {
      stallId: STALL_OCCUPIED,
    });
    assert.equal(occupied.statusCode, 409);
    assert.equal(occupied.errorCode, 'STALL_POSITION_UNAVAILABLE');
    assert.match(occupied.jsonBody.error, /not available/i);

    const locked = await approveEndpoint(state.users[ADMIN_ID], appId1, {
      stallId: STALL_LOCKED,
    });
    assert.equal(locked.statusCode, 409);
    assert.equal(locked.errorCode, 'STALL_POSITION_UNAVAILABLE');

    // Hồ sơ cũ của merchant 2 đã gắn sẵn STALL_VACANT_2 ở trạng thái pending
    await submitEndpoint(state.users[MERCHANT_2], {
      marketId: MARKET_1,
      areaId: AREA_1A,
      stallId: STALL_VACANT_2,
      requestedStallName: 'Sạp Nam',
    });

    const takenByPending = await approveEndpoint(state.users[ADMIN_ID], appId1, {
      stallId: STALL_VACANT_2,
    });
    assert.equal(takenByPending.statusCode, 409);
    assert.equal(takenByPending.errorCode, 'STALL_POSITION_TAKEN');
    assert.match(takenByPending.jsonBody.error, /pending application/i);
    assert.equal(state.applications[0].status, 'pending');
  });

  it('tranh chấp đồng thời: hai hồ sơ cùng duyệt vào một ô trống -> đúng một thành công (200), một bị từ chối (409)', async () => {
    const app1 = await submitEndpoint(state.users[MERCHANT_1], {
      marketId: MARKET_1,
      areaId: AREA_1A,
      requestedStallName: 'Sạp Hoa A04',
    });
    const app2 = await submitEndpoint(state.users[MERCHANT_2], {
      marketId: MARKET_1,
      areaId: AREA_1A,
      requestedStallName: 'Sạp Nam A04',
    });

    stallLockDelayMs = 15;
    const [res1, res2] = await Promise.all([
      approveEndpoint(state.users[ADMIN_ID], app1.jsonBody.data.id, { stallId: STALL_VACANT_1 }),
      approveEndpoint(state.users[ADMIN_ID], app2.jsonBody.data.id, { stallId: STALL_VACANT_1 }),
    ]);

    const codes = [res1.statusCode, res2.statusCode].sort((a, b) => a - b);
    assert.deepEqual(codes, [200, 409]);

    const winner = res1.statusCode === 200 ? res1 : res2;
    const loser = res1.statusCode === 200 ? res2 : res1;
    assert.equal(loser.errorCode, 'STALL_POSITION_UNAVAILABLE');
    assert.match(loser.jsonBody.error, /not available/i);
    assert.equal(winner.jsonBody.data.stall_id, STALL_VACANT_1);
    assert.equal(winner.jsonBody.data.stall_code, 'A04');

    const approvedApps = state.applications.filter((a) => a.status === 'approved');
    const pendingApps = state.applications.filter((a) => a.status === 'pending');
    assert.equal(approvedApps.length, 1);
    assert.equal(pendingApps.length, 1);
    assert.equal(pendingApps[0].stall_id, null);
    assert.equal(state.stalls[STALL_VACANT_1].owner_id, approvedApps[0].applicant_id);
  });

  it('tương thích hồ sơ cũ đã có stall_id: duyệt không truyền body vẫn gán đúng ô sẵn có', async () => {
    const legacyApp = await submitEndpoint(state.users[MERCHANT_1], {
      marketId: MARKET_1,
      areaId: AREA_1A,
      stallId: STALL_VACANT_1,
      requestedStallName: 'Sạp Hồ Sơ Cũ',
    });
    assert.equal(legacyApp.statusCode, 201);
    assert.equal(legacyApp.jsonBody.data.stall_id, STALL_VACANT_1);

    const approved = await approveEndpoint(state.users[ADMIN_ID], legacyApp.jsonBody.data.id, {});
    assert.equal(approved.statusCode, 200);
    assert.equal(approved.jsonBody.data.status, 'approved');
    assert.equal(approved.jsonBody.data.stall_id, STALL_VACANT_1);
    assert.equal(approved.jsonBody.data.stall_code, 'A04');
    assert.equal(state.stalls[STALL_VACANT_1].owner_id, MERCHANT_1);
    assert.equal(createStallCalls, 0);
  });

  it('từ chối hồ sơ kèm lý do và phân quyền: tiểu thương thấy đúng lý do, ô trống giữ nguyên', async () => {
    const created = await submitEndpoint(state.users[MERCHANT_1], {
      marketId: MARKET_1,
      areaId: AREA_1A,
      requestedStallName: 'Sạp Bị Từ Chối',
    });
    const appId = created.jsonBody.data.id;

    // Merchant không được duyệt/từ chối
    const forbidden = await approveEndpoint(state.users[MERCHANT_1], appId, {
      stallId: STALL_VACANT_1,
    });
    assert.equal(forbidden.statusCode, 403);

    // Từ chối thiếu lý do -> 400
    const missingReason = await rejectEndpoint(state.users[ADMIN_ID], appId, { reason: '   ' });
    assert.equal(missingReason.statusCode, 400);

    // Từ chối có lý do -> 200
    const rejected = await rejectEndpoint(state.users[ADMIN_ID], appId, {
      reason: 'Khu Rau củ tạm hết vị trí phù hợp',
    });
    assert.equal(rejected.statusCode, 200);
    assert.equal(rejected.jsonBody.data.status, 'rejected');
    assert.equal(rejected.jsonBody.data.admin_note, 'Khu Rau củ tạm hết vị trí phù hợp');
    assert.equal(state.stalls[STALL_VACANT_1].owner_id, null);

    const detail = await getMineByIdEndpoint(state.users[MERCHANT_1], appId);
    assert.equal(detail.jsonBody.data.status, 'rejected');
    assert.equal(detail.jsonBody.data.admin_note, 'Khu Rau củ tạm hết vị trí phù hợp');
  });

  it('kiểm tra SQL thật của repository và mount route trong app.js', () => {
    const repoSource = fs.readFileSync(
      path.join(__dirname, '../src/repositories/stall-application.repository.js'),
      'utf8'
    );
    assert.match(repoSource, /stall_id\s*=\s*COALESCE\(\$5,\s*stall_id\)/);
    assert.match(repoSource, /FOR UPDATE OF sa/);
    assert.match(repoSource, /WHERE id = \$1\s+FOR UPDATE/);
    assert.match(repoSource, /WHERE id = \$1 AND owner_id IS NULL AND status = 'pending'/);

    const appSource = fs.readFileSync(path.join(__dirname, '../src/app.js'), 'utf8');
    assert.match(appSource, /app\.use\('\/api\/stall-applications',\s*stallApplicationRoutes\)/);
  });
});
