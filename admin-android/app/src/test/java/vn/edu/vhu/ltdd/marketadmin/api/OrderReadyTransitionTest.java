package vn.edu.vhu.ltdd.marketadmin.api;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import com.google.gson.Gson;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import com.google.gson.reflect.TypeToken;

import org.junit.Test;

import java.io.IOException;
import java.lang.reflect.Proxy;
import java.lang.reflect.Type;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

import okhttp3.MediaType;
import okhttp3.Request;
import okhttp3.ResponseBody;
import okio.Timeout;
import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.ItemResponse;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.Order;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.UpdateStatusRequest;
import vn.edu.vhu.ltdd.marketadmin.api.OrderStatusActionHelper.ErrorFeedback;

/**
 * Kiểm thử hồi quy thao tác BQL xác nhận đơn hàng "Sẵn sàng lấy hàng"
 * (preparing -> ready qua PATCH /api/orders/:id/status).
 */
public class OrderReadyTransitionTest {

    private static final String ORDER_ID = "5ce0dd0c-b12c-41ec-82e1-4c08a21a73a4";
    private static final String OTHER_ORDER_ID = "99999999-9999-4999-8999-999999999999";
    private static final String SHOPPER_ID = "55555555-5555-4555-8555-555555555503";

    private static final class ManualCall<T> implements Call<T> {
        private Callback<T> callback;
        private boolean executed;
        private boolean canceled;

        @Override
        public Response<T> execute() {
            throw new UnsupportedOperationException();
        }

        @Override
        public void enqueue(Callback<T> cb) {
            executed = true;
            this.callback = cb;
        }

        void deliverResponse(Response<T> response) {
            if (callback != null) {
                callback.onResponse(this, response);
            }
        }

        void deliverFailure(Throwable t) {
            if (callback != null) {
                callback.onFailure(this, t);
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
            return new ManualCall<>();
        }

        @Override
        public Request request() {
            return new Request.Builder().url("http://127.0.0.1:18080/api/orders/" + ORDER_ID + "/status").build();
        }

        @Override
        public Timeout timeout() {
            return Timeout.NONE;
        }
    }

    private static ApiService fakeApi(
            AtomicInteger callCount,
            AtomicReference<String> capturedOrderId,
            AtomicReference<UpdateStatusRequest> capturedBody,
            Call<ItemResponse<Order>> callToReturn) {
        return (ApiService) Proxy.newProxyInstance(
                ApiService.class.getClassLoader(),
                new Class<?>[]{ApiService.class},
                (proxy, method, args) -> {
                    if ("updateOrderStatus".equals(method.getName())) {
                        callCount.incrementAndGet();
                        capturedOrderId.set((String) args[0]);
                        capturedBody.set((UpdateStatusRequest) args[1]);
                        return callToReturn;
                    }
                    throw new UnsupportedOperationException("Unexpected call: " + method.getName());
                }
        );
    }

    @Test
    public void canMarkOrderReady_onlyAllowsAssignedPreparingOrder() {
        assertTrue(OrderStatusActionHelper.canMarkOrderReady(ORDER_ID, "preparing", SHOPPER_ID));
        assertTrue(OrderStatusActionHelper.canMarkOrderReady(ORDER_ID, "  PREPARING ", SHOPPER_ID));

        // Chưa phân công shopper hoặc thiếu ID -> không cho phép
        assertFalse(OrderStatusActionHelper.canMarkOrderReady(ORDER_ID, "preparing", null));
        assertFalse(OrderStatusActionHelper.canMarkOrderReady(ORDER_ID, "preparing", "   "));
        assertFalse(OrderStatusActionHelper.canMarkOrderReady("", "preparing", SHOPPER_ID));
        assertFalse(OrderStatusActionHelper.canMarkOrderReady(null, "preparing", SHOPPER_ID));

        // Mọi trạng thái khác preparing -> không hiển thị/không cho thao tác
        String[] disallowedStatuses = {
                "pending", "confirmed", "ready", "shopping",
                "delivering", "delivered", "completed", "cancelled", "", null
        };
        for (String st : disallowedStatuses) {
            assertFalse("Must reject status=" + st,
                    OrderStatusActionHelper.canMarkOrderReady(ORDER_ID, st, SHOPPER_ID));
        }
    }

    @Test
    public void requestAndResponseContract_matchExpressPatchOrderStatus() {
        Gson gson = new Gson();
        UpdateStatusRequest req = OrderStatusActionHelper.createMarkReadyRequest();
        JsonObject serialized = JsonParser.parseString(gson.toJson(req)).getAsJsonObject();
        assertEquals(1, serialized.size());
        assertEquals("ready", serialized.get("status").getAsString());

        // Mẫu JSON thật từ backend/src/controllers/order.controller.js: res.json({ data: order })
        String backendJson = "{\"data\":{"
                + "\"id\":\"" + ORDER_ID + "\","
                + "\"market_id\":\"55555555-5555-4555-8555-555555555501\","
                + "\"shopper_id\":\"" + SHOPPER_ID + "\","
                + "\"status\":\"ready\","
                + "\"delivery_fee\":15000.0,"
                + "\"total_amount\":96000.0"
                + "}}";
        Type type = new TypeToken<ItemResponse<Order>>() {}.getType();
        ItemResponse<Order> parsed = gson.fromJson(backendJson, type);

        Order extracted = OrderStatusActionHelper.extractUpdatedOrder(parsed, ORDER_ID);
        assertNotNull(extracted);
        assertEquals(ORDER_ID, extracted.id);
        assertEquals("ready", extracted.status);
        assertEquals(SHOPPER_ID, extracted.shopperId);

        // Sai orderId hoặc thiếu data/status đều bị từ chối
        assertNull(OrderStatusActionHelper.extractUpdatedOrder(parsed, OTHER_ORDER_ID));
        assertNull(OrderStatusActionHelper.extractUpdatedOrder(null, ORDER_ID));
        ItemResponse<Order> emptyBody = new ItemResponse<>();
        assertNull(OrderStatusActionHelper.extractUpdatedOrder(emptyBody, ORDER_ID));
    }

    @Test
    public void submitMarkOrderReady_preventsDoubleClickAndUpdatesFromServerResponse() {
        AtomicInteger callCount = new AtomicInteger(0);
        AtomicReference<String> capturedId = new AtomicReference<>();
        AtomicReference<UpdateStatusRequest> capturedBody = new AtomicReference<>();
        ManualCall<ItemResponse<Order>> manualCall = new ManualCall<>();
        ApiService api = fakeApi(callCount, capturedId, capturedBody, manualCall);

        AtomicBoolean inFlight = new AtomicBoolean(false);
        AtomicReference<String> localStatus = new AtomicReference<>("preparing");
        AtomicReference<Order> receivedOrder = new AtomicReference<>();

        Call<ItemResponse<Order>> first = OrderStatusActionHelper.submitMarkOrderReady(
                api, ORDER_ID, localStatus.get(), SHOPPER_ID, inFlight,
                new OrderStatusActionHelper.MarkReadyCallback() {
                    @Override
                    public void onSuccess(Order updatedOrder) {
                        receivedOrder.set(updatedOrder);
                        localStatus.set(OrderStatusActionHelper.normalizeStatus(updatedOrder.status));
                    }

                    @Override
                    public void onError(ErrorFeedback feedback) {
                        fail("Unexpected error: " + feedback.message);
                    }
                }
        );

        assertNotNull(first);
        assertTrue(inFlight.get());
        assertEquals(1, callCount.get());
        assertEquals(ORDER_ID, capturedId.get());
        assertEquals("ready", capturedBody.get().status);

        // Bấm lặp lần 2 khi yêu cầu đầu đang chạy -> bị chặn tuyệt đối, không gọi API thêm
        Call<ItemResponse<Order>> duplicate = OrderStatusActionHelper.submitMarkOrderReady(
                api, ORDER_ID, localStatus.get(), SHOPPER_ID, inFlight,
                new OrderStatusActionHelper.MarkReadyCallback() {
                    @Override
                    public void onSuccess(Order updatedOrder) {
                        fail("Duplicate click must not execute");
                    }

                    @Override
                    public void onError(ErrorFeedback feedback) {
                        fail("Duplicate click must not execute");
                    }
                }
        );
        assertNull(duplicate);
        assertEquals(1, callCount.get());

        // Máy chủ phản hồi 200 với status="ready"
        ItemResponse<Order> payload = new ItemResponse<>();
        payload.data = new Order();
        payload.data.id = ORDER_ID;
        payload.data.status = "ready";
        payload.data.shopperId = SHOPPER_ID;
        manualCall.deliverResponse(Response.success(payload));

        assertFalse(inFlight.get());
        assertNotNull(receivedOrder.get());
        assertEquals("ready", localStatus.get());
        // Mở lại chi tiết khi đã ready -> không còn đủ điều kiện hiển thị/bấm nút
        assertFalse(OrderStatusActionHelper.canMarkOrderReady(ORDER_ID, localStatus.get(), SHOPPER_ID));
    }

    @Test
    public void submitMarkOrderReady_conflict409KeepsStatusAndOffersReload() {
        AtomicInteger callCount = new AtomicInteger(0);
        AtomicReference<String> capturedId = new AtomicReference<>();
        AtomicReference<UpdateStatusRequest> capturedBody = new AtomicReference<>();
        ManualCall<ItemResponse<Order>> manualCall = new ManualCall<>();
        ApiService api = fakeApi(callCount, capturedId, capturedBody, manualCall);

        AtomicBoolean inFlight = new AtomicBoolean(false);
        AtomicReference<String> localStatus = new AtomicReference<>("preparing");
        AtomicReference<ErrorFeedback> capturedError = new AtomicReference<>();

        Call<ItemResponse<Order>> call = OrderStatusActionHelper.submitMarkOrderReady(
                api, ORDER_ID, localStatus.get(), SHOPPER_ID, inFlight,
                new OrderStatusActionHelper.MarkReadyCallback() {
                    @Override
                    public void onSuccess(Order updatedOrder) {
                        fail("409 must not succeed");
                    }

                    @Override
                    public void onError(ErrorFeedback feedback) {
                        capturedError.set(feedback);
                    }
                }
        );
        assertNotNull(call);

        ResponseBody errBody = ResponseBody.create(
                "{\"error\":\"Invalid status transition from ready to ready\"}",
                MediaType.parse("application/json")
        );
        manualCall.deliverResponse(Response.error(409, errBody));

        assertFalse(inFlight.get());
        assertEquals("preparing", localStatus.get());
        assertNotNull(capturedError.get());
        assertTrue(capturedError.get().shouldOfferReload);
        assertTrue(capturedError.get().staleState);
        assertTrue(capturedError.get().message.contains("tải lại"));
    }

    @Test
    public void submitMarkOrderReady_networkFailureAndMalformedBodyKeepStatus() {
        AtomicInteger callCount = new AtomicInteger(0);
        AtomicReference<String> capturedId = new AtomicReference<>();
        AtomicReference<UpdateStatusRequest> capturedBody = new AtomicReference<>();
        ManualCall<ItemResponse<Order>> netCall = new ManualCall<>();
        ApiService netApi = fakeApi(callCount, capturedId, capturedBody, netCall);

        AtomicBoolean inFlight = new AtomicBoolean(false);
        AtomicReference<String> localStatus = new AtomicReference<>("preparing");
        AtomicReference<ErrorFeedback> netErr = new AtomicReference<>();

        OrderStatusActionHelper.submitMarkOrderReady(
                netApi, ORDER_ID, localStatus.get(), SHOPPER_ID, inFlight,
                new OrderStatusActionHelper.MarkReadyCallback() {
                    @Override
                    public void onSuccess(Order updatedOrder) {
                        fail("Network failure must not succeed");
                    }

                    @Override
                    public void onError(ErrorFeedback feedback) {
                        netErr.set(feedback);
                    }
                }
        );
        netCall.deliverFailure(new IOException("timeout"));

        assertFalse(inFlight.get());
        assertEquals("preparing", localStatus.get());
        assertNotNull(netErr.get());
        assertTrue(netErr.get().shouldOfferReload);
        assertFalse(netErr.get().staleState);

        // Phản hồi 200 nhưng thiếu data -> giữ nguyên trạng thái và gợi ý tải lại
        ManualCall<ItemResponse<Order>> badCall = new ManualCall<>();
        ApiService badApi = fakeApi(callCount, capturedId, capturedBody, badCall);
        AtomicReference<ErrorFeedback> badErr = new AtomicReference<>();
        OrderStatusActionHelper.submitMarkOrderReady(
                badApi, ORDER_ID, localStatus.get(), SHOPPER_ID, inFlight,
                new OrderStatusActionHelper.MarkReadyCallback() {
                    @Override
                    public void onSuccess(Order updatedOrder) {
                        fail("Malformed 200 must not succeed");
                    }

                    @Override
                    public void onError(ErrorFeedback feedback) {
                        badErr.set(feedback);
                    }
                }
        );
        badCall.deliverResponse(Response.success(new ItemResponse<>()));

        assertFalse(inFlight.get());
        assertEquals("preparing", localStatus.get());
        assertNotNull(badErr.get());
        assertTrue(badErr.get().shouldOfferReload);
        assertTrue(badErr.get().staleState);
    }
}
