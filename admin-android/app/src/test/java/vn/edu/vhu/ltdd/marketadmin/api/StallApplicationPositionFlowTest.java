package vn.edu.vhu.ltdd.marketadmin.api;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import org.junit.Test;

import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicReference;

import okhttp3.MediaType;
import okhttp3.Request;
import okhttp3.ResponseBody;
import okio.Timeout;
import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.ItemResponse;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.ListResponse;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.Pagination;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.Stall;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.StallApplication;
import vn.edu.vhu.ltdd.marketadmin.api.StallPositionSelectionHelper.MapGridResult;
import vn.edu.vhu.ltdd.marketadmin.api.StallPositionSelectionHelper.MapSlotItem;
import vn.edu.vhu.ltdd.marketadmin.api.StallPositionSelectionHelper.SlotState;

public class StallApplicationPositionFlowTest {

    private static final String MARKET_1 = "11111111-1111-4111-8111-111111111111";
    private static final String MARKET_2 = "22222222-2222-4222-8222-222222222222";
    private static final String AREA_A = "21111111-1111-4111-8111-111111111111";
    private static final String AREA_B = "21111111-1111-4111-8111-111111111112";

    private static final String STALL_A01_ACTIVE = "31111111-1111-4111-8111-111111111101";
    private static final String STALL_A02_LOCKED = "31111111-1111-4111-8111-111111111102";
    private static final String STALL_A04_RESERVED = "31111111-1111-4111-8111-111111111104";
    private static final String STALL_A05_VACANT = "31111111-1111-4111-8111-111111111105";
    private static final String STALL_B04_OTHER_AREA = "31111111-1111-4111-8111-111111111204";
    private static final String STALL_M2_OTHER_MARKET = "32222222-2222-4222-8222-222222222105";

    private static final String APP_UNASSIGNED = "50000000-0000-4000-8000-000000000001";
    private static final String APP_LEGACY = "50000000-0000-4000-8000-000000000002";

    private static Stall makeStall(String id, String marketId, String areaId,
                                   String code, String status, String ownerId, String ownerName) {
        Stall s = new Stall();
        s.id = id;
        s.marketId = marketId;
        s.areaId = areaId;
        s.stallCode = code;
        s.status = status;
        s.ownerId = ownerId;
        s.ownerName = ownerName;
        s.mapX = 50.0;
        s.mapY = 20.0;
        return s;
    }

    private static StallApplication makeApp(String id, String status, String stallId, String stallCode) {
        StallApplication app = new StallApplication();
        app.id = id;
        app.status = status;
        app.marketId = MARKET_1;
        app.areaId = AREA_A;
        app.stallId = stallId;
        app.stallCode = stallCode;
        app.requestedStallName = "Sạp Thử " + id;
        return app;
    }

    private static <T> Call<T> immediateCall(Response<T> response) {
        return new Call<>() {
            private boolean executed;
            private boolean canceled;

            @Override
            public Response<T> execute() {
                executed = true;
                return response;
            }

            @Override
            public void enqueue(Callback<T> callback) {
                executed = true;
                if (!canceled) {
                    callback.onResponse(this, response);
                }
            }

            @Override
            public boolean isExecuted() {
                return executed;
            }

            @Override
            public void cancel() {
                canceled = true;
            }

            @Override
            public boolean isCanceled() {
                return canceled;
            }

            @Override
            public Call<T> clone() {
                return immediateCall(response);
            }

            @Override
            public Request request() {
                return new Request.Builder().url("https://fixture.example.invalid/api/").build();
            }

            @Override
            public Timeout timeout() {
                return Timeout.NONE;
            }
        };
    }

    @Test
    public void loaderTaiDuHaiTrangVaBoQuaPhanHoiCu() {
        List<Integer> requestedPages = new ArrayList<>();
        ApiService fakeApi = (ApiService) Proxy.newProxyInstance(
                ApiService.class.getClassLoader(),
                new Class<?>[]{ApiService.class},
                (proxy, method, args) -> {
                    if ("getStallApplications".equals(method.getName())) {
                        int page = (Integer) args[2];
                        requestedPages.add(page);
                        ListResponse<StallApplication> body = new ListResponse<>();
                        body.pagination = new Pagination();
                        body.pagination.page = page;
                        body.pagination.limit = 100;
                        body.pagination.total = 2;
                        body.pagination.totalPages = 2;
                        body.data = Collections.singletonList(
                                page == 1
                                        ? makeApp(APP_UNASSIGNED, "pending", null, null)
                                        : makeApp(APP_LEGACY, "pending", STALL_A04_RESERVED, "A04")
                        );
                        return immediateCall(Response.success(body));
                    }
                    throw new UnsupportedOperationException(method.getName());
                }
        );

        AtomicReference<List<StallApplication>> loaded = new AtomicReference<>();
        AtomicReference<String> error = new AtomicReference<>();
        StallApplicationLoader.load(fakeApi, MARKET_1, "pending", () -> true, loaded::set, error::set);

        assertNull(error.get());
        assertEquals(Arrays.asList(1, 2), requestedPages);
        assertNotNull(loaded.get());
        assertEquals(2, loaded.get().size());
        assertNull(loaded.get().get(0).stallId);
        assertEquals(STALL_A04_RESERVED, loaded.get().get(1).stallId);

        // Nếu isCurrent = false thì không gọi callback
        AtomicBoolean called = new AtomicBoolean(false);
        StallApplicationLoader.load(fakeApi, MARKET_1, "pending", () -> false,
                list -> called.set(true), msg -> called.set(true));
        assertFalse(called.get());
    }

    @Test
    public void soDoChiChoChonOTrongDungChoVaKhuVoHieuOThueKhoaCoHoSoKhacKhu() {
        List<StallApplication> pendingApps = Arrays.asList(
                makeApp(APP_UNASSIGNED, "pending", null, null),
                makeApp(APP_LEGACY, "pending", STALL_A04_RESERVED, "A04")
        );
        Set<String> reservedByOthers = StallPositionSelectionHelper.collectPendingStallIds(
                pendingApps, APP_UNASSIGNED);
        assertEquals(Collections.singleton(STALL_A04_RESERVED), reservedByOthers);

        List<Stall> stalls = Arrays.asList(
                makeStall(STALL_A05_VACANT, MARKET_1, AREA_A, "A05", "pending", null, null),
                makeStall(STALL_A01_ACTIVE, MARKET_1, AREA_A, "A01", "approved", "owner-1", "Lan"),
                makeStall(STALL_A02_LOCKED, MARKET_1, AREA_A, "A02", "locked", "owner-2", "Hòa"),
                makeStall(STALL_A04_RESERVED, MARKET_1, AREA_A, "A04", "pending", null, null),
                makeStall(STALL_B04_OTHER_AREA, MARKET_1, AREA_B, "B04", "pending", null, null),
                makeStall(STALL_M2_OTHER_MARKET, MARKET_2, AREA_A, "A05", "pending", null, null)
        );
        Map<String, String> areaNames = new HashMap<>();
        areaNames.put(AREA_A, "Rau củ");
        areaNames.put(AREA_B, "Thịt cá");

        MapGridResult grid = StallPositionSelectionHelper.buildMapGrid(
                stalls, areaNames, MARKET_1, AREA_A, reservedByOthers);

        assertEquals(4, grid.columnCount);
        assertEquals(1, grid.selectableCount);
        assertEquals("Rau củ", grid.columnAreaNames.get("A"));
        assertEquals("Thịt cá", grid.columnAreaNames.get("B"));

        Map<String, MapSlotItem> byId = new HashMap<>();
        for (MapSlotItem cell : grid.cells) {
            if (cell.stall != null) {
                byId.put(cell.stall.id, cell);
            }
        }
        // Chợ khác bị loại hoàn toàn khỏi sơ đồ
        assertFalse(byId.containsKey(STALL_M2_OTHER_MARKET));

        // Chỉ duy nhất A05 trống cùng chợ & cùng khu được phép chọn
        assertTrue(byId.get(STALL_A05_VACANT).selectable);
        assertEquals(SlotState.SELECTABLE_VACANT, byId.get(STALL_A05_VACANT).state);

        // Các ô đã thuê, khóa, có hồ sơ chờ khác, hoặc khác khu đều bị vô hiệu hóa
        assertFalse(byId.get(STALL_A01_ACTIVE).selectable);
        assertEquals(SlotState.OCCUPIED_APPROVED, byId.get(STALL_A01_ACTIVE).state);

        assertFalse(byId.get(STALL_A02_LOCKED).selectable);
        assertEquals(SlotState.LOCKED, byId.get(STALL_A02_LOCKED).state);

        assertFalse(byId.get(STALL_A04_RESERVED).selectable);
        assertEquals(SlotState.RESERVED_PENDING, byId.get(STALL_A04_RESERVED).state);

        assertFalse(byId.get(STALL_B04_OTHER_AREA).selectable);
        assertEquals(SlotState.OTHER_AREA, byId.get(STALL_B04_OTHER_AREA).state);
    }

    @Test
    public void taoPayloadDuyetTuongThichHoSoCuVaBatBuocChonOChoHoSoMoi() {
        // Hồ sơ chưa gán ô mà không chọn -> chặn ở client
        try {
            StallPositionSelectionHelper.buildApproveBody(null, null);
            fail("Phải yêu cầu chọn ô sạp trống khi hồ sơ chưa có stallId");
        } catch (IllegalArgumentException expected) {
            assertTrue(expected.getMessage().contains("ô sạp trống"));
        }

        // Hồ sơ chưa gán ô đã chọn A05 -> gửi {"stallId": STALL_A05_VACANT}
        Map<String, String> assignedBody = StallPositionSelectionHelper.buildApproveBody(null, STALL_A05_VACANT);
        assertEquals(Collections.singletonMap("stallId", STALL_A05_VACANT), assignedBody);

        // Hồ sơ cũ đã có stallId -> gửi {} tương thích ngược
        Map<String, String> legacyBody = StallPositionSelectionHelper.buildApproveBody(STALL_A04_RESERVED, null);
        assertTrue(legacyBody.isEmpty());
    }

    @Test
    public void xuLyXungDot409VaSaiKhu400BaoLoiRoVaYeuCauLamMoi() {
        assertTrue(StallPositionSelectionHelper.shouldRefreshAfterApproveFailure(409));
        assertTrue(StallPositionSelectionHelper.shouldRefreshAfterApproveFailure(404));
        assertTrue(StallPositionSelectionHelper.shouldRefreshAfterApproveFailure(400));
        assertFalse(StallPositionSelectionHelper.shouldRefreshAfterApproveFailure(500));

        String conflictUnavailable = StallPositionSelectionHelper.parseApproveErrorMessage(
                409, "{\"error\":\"The requested stall position is not available\"}");
        assertTrue(conflictUnavailable.contains("không còn trống"));

        String conflictTaken = StallPositionSelectionHelper.parseApproveErrorMessage(
                409, "{\"error\":\"This stall position already has a pending application\"}");
        assertTrue(conflictTaken.contains("hồ sơ chờ duyệt khác"));

        String processed = StallPositionSelectionHelper.parseApproveErrorMessage(
                409, "{\"error\":\"Application has already been processed\"}");
        assertTrue(processed.contains("đã được xử lý"));
        assertTrue(StallPositionSelectionHelper.isApplicationAlreadyProcessed(
                409, "{\"error\":\"Application has already been processed\"}"));

        String wrongArea = StallPositionSelectionHelper.parseApproveErrorMessage(
                400, "{\"error\":\"The selected stall position does not belong to the application market and area\"}");
        assertTrue(wrongArea.contains("đúng chợ hoặc khu vực"));

        String missingSlot = StallPositionSelectionHelper.parseApproveErrorMessage(
                400, "{\"error\":\"A vacant stallId in the application market and area is required\"}");
        assertTrue(missingSlot.contains("chọn một ô sạp trống"));
    }

    @Test
    public void luongDuyetVaTuChoiQuaFakeApiGuiDungBodyVaXuLyXungDot409() throws Exception {
        AtomicReference<Map<String, String>> capturedApproveBody = new AtomicReference<>();
        AtomicReference<Map<String, String>> capturedRejectBody = new AtomicReference<>();
        AtomicBoolean slotTaken = new AtomicBoolean(false);

        ApiService fakeApi = (ApiService) Proxy.newProxyInstance(
                ApiService.class.getClassLoader(),
                new Class<?>[]{ApiService.class},
                (proxy, method, args) -> {
                    if ("approveStallApplication".equals(method.getName())) {
                        String id = (String) args[0];
                        @SuppressWarnings("unchecked")
                        Map<String, String> body = (Map<String, String>) args[1];
                        capturedApproveBody.set(body);
                        if (slotTaken.get()) {
                            ResponseBody err = ResponseBody.create(
                                    "{\"error\":\"The requested stall position is not available\"}",
                                    MediaType.parse("application/json"));
                            return immediateCall(Response.error(409, err));
                        }
                        slotTaken.set(true);
                        ItemResponse<StallApplication> ok = new ItemResponse<>();
                        ok.data = makeApp(id, "approved", body.get("stallId"), "A05");
                        return immediateCall(Response.success(ok));
                    }
                    if ("rejectStallApplication".equals(method.getName())) {
                        String id = (String) args[0];
                        @SuppressWarnings("unchecked")
                        Map<String, String> body = (Map<String, String>) args[1];
                        capturedRejectBody.set(body);
                        ItemResponse<StallApplication> ok = new ItemResponse<>();
                        ok.data = makeApp(id, "rejected", null, null);
                        ok.data.adminNote = body.get("reason");
                        return immediateCall(Response.success(ok));
                    }
                    throw new UnsupportedOperationException(method.getName());
                }
        );

        // Lượt 1 duyệt vào ô trống A05 -> 200
        Map<String, String> body = StallPositionSelectionHelper.buildApproveBody(null, STALL_A05_VACANT);
        Response<ItemResponse<StallApplication>> first = fakeApi.approveStallApplication(APP_UNASSIGNED, body).execute();
        assertTrue(first.isSuccessful());
        assertEquals(STALL_A05_VACANT, capturedApproveBody.get().get("stallId"));
        assertEquals("approved", first.body().data.status);
        assertEquals("A05", first.body().data.stallCode);

        // Lượt 2 tranh cùng ô A05 -> 409 xung đột
        Response<ItemResponse<StallApplication>> second = fakeApi.approveStallApplication("other-app", body).execute();
        assertEquals(409, second.code());
        assertTrue(StallPositionSelectionHelper.shouldRefreshAfterApproveFailure(second.code()));

        // Từ chối kèm lý do -> 200
        Response<ItemResponse<StallApplication>> rejected = fakeApi.rejectStallApplication(
                "other-app", Collections.singletonMap("reason", "Thiếu thông tin mặt hàng")).execute();
        assertTrue(rejected.isSuccessful());
        assertEquals("Thiếu thông tin mặt hàng", capturedRejectBody.get().get("reason"));
        assertEquals("rejected", rejected.body().data.status);
        assertEquals("Thiếu thông tin mặt hàng", rejected.body().data.adminNote);
    }
}
