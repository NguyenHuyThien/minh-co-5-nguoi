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
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.ConfirmPaymentRequest;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.ItemResponse;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.Order;
import vn.edu.vhu.ltdd.marketadmin.api.OrderPaymentActionHelper.ErrorFeedback;

/**
 * Kiểm thử hồi quy nghiệp vụ QR ngân hàng phương án 2 trên Android Admin:
 * - Điều kiện hiển thị nút "Xác nhận đã nhận tiền" (chỉ bank_transfer chưa paid & chưa hủy).
 * - Khóa phân công người đi chợ hộ trước khi đơn QR được BQL xác nhận paid.
 * - Hợp đồng PATCH /api/orders/:id/payment/confirm, chống bấm lặp và xử lý lỗi 409/mạng.
 */
public class OrderPaymentConfirmationTest {

    private static final String ORDER_ID = "77777777-7777-4777-8777-777777777701";
    private static final String OTHER_ORDER_ID = "99999999-9999-4999-8999-999999999999";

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
            return new Request.Builder()
                    .url("http://127.0.0.1:18080/api/orders/" + ORDER_ID + "/payment/confirm")
                    .build();
        }

        @Override
        public Timeout timeout() {
            return Timeout.NONE;
        }
    }

    private static ApiService fakeApi(
            AtomicInteger callCount,
            AtomicReference<String> capturedOrderId,
            AtomicReference<ConfirmPaymentRequest> capturedBody,
            Call<ItemResponse<Order>> callToReturn) {
        return (ApiService) Proxy.newProxyInstance(
                ApiService.class.getClassLoader(),
                new Class<?>[]{ApiService.class},
                (proxy, method, args) -> {
                    if ("confirmOrderPayment".equals(method.getName())) {
                        callCount.incrementAndGet();
                        capturedOrderId.set((String) args[0]);
                        capturedBody.set((ConfirmPaymentRequest) args[1]);
                        return callToReturn;
                    }
                    throw new UnsupportedOperationException("Unexpected call: " + method.getName());
                }
        );
    }

    @Test
    public void canConfirmBankTransferPayment_allowsOnlyAwaitingNonCancelledQrOrders() {
        assertTrue(OrderPaymentActionHelper.canConfirmBankTransferPayment(
                ORDER_ID, "bank_transfer", "pending", "pending"));
        assertTrue(OrderPaymentActionHelper.canConfirmBankTransferPayment(
                ORDER_ID, " BANK_TRANSFER ", "unpaid", "pending"));

        // Đơn tiền mặt hoặc bỏ trống payment_method (mặc định cash) -> không cho xác nhận QR
        assertFalse(OrderPaymentActionHelper.canConfirmBankTransferPayment(
                ORDER_ID, "cash", "pending", "pending"));
        assertFalse(OrderPaymentActionHelper.canConfirmBankTransferPayment(
                ORDER_ID, null, "pending", "pending"));

        // Đã paid / failed / refunded / đã hủy / thiếu orderId -> không cho xác nhận
        assertFalse(OrderPaymentActionHelper.canConfirmBankTransferPayment(
                ORDER_ID, "bank_transfer", "paid", "pending"));
        assertFalse(OrderPaymentActionHelper.canConfirmBankTransferPayment(
                ORDER_ID, "bank_transfer", "failed", "pending"));
        assertFalse(OrderPaymentActionHelper.canConfirmBankTransferPayment(
                ORDER_ID, "bank_transfer", "refunded", "pending"));
        assertFalse(OrderPaymentActionHelper.canConfirmBankTransferPayment(
                ORDER_ID, "bank_transfer", "pending", "cancelled"));
        assertFalse(OrderPaymentActionHelper.canConfirmBankTransferPayment(
                "", "bank_transfer", "pending", "pending"));
    }

    @Test
    public void canAssignShopper_blocksUnpaidQrAndAllowsPaidQrOrCash() {
        // Đơn QR chưa paid (cả pending/unpaid/failed) -> BỊ KHÓA phân công
        assertFalse(OrderPaymentActionHelper.canAssignShopper("pending", "bank_transfer", "pending"));
        assertFalse(OrderPaymentActionHelper.canAssignShopper("pending", "bank_transfer", "unpaid"));
        assertFalse(OrderPaymentActionHelper.canAssignShopper("pending", "bank_transfer", "failed"));

        // Đơn QR đã paid -> MỞ KHÓA phân công
        assertTrue(OrderPaymentActionHelper.canAssignShopper("pending", "bank_transfer", "paid"));
        assertTrue(OrderPaymentActionHelper.canAssignShopper("preparing", "bank_transfer", "paid"));

        // Đơn tiền mặt (kể cả legacy null method) -> giữ nguyên cho phân công khi chưa kết thúc
        assertTrue(OrderPaymentActionHelper.canAssignShopper("pending", "cash", "pending"));
        assertTrue(OrderPaymentActionHelper.canAssignShopper("pending", null, "unpaid"));

        // Đơn đã kết thúc -> luôn khóa phân công
        assertFalse(OrderPaymentActionHelper.canAssignShopper("delivered", "bank_transfer", "paid"));
        assertFalse(OrderPaymentActionHelper.canAssignShopper("completed", "cash", "paid"));
        assertFalse(OrderPaymentActionHelper.canAssignShopper("cancelled", "bank_transfer", "paid"));
    }

    @Test
    public void contractParsing_matchesBackendConfirmPaymentResponse() {
        Gson gson = new Gson();
        ConfirmPaymentRequest req = OrderPaymentActionHelper.createConfirmRequest("  Da doi soat sao ke  ");
        JsonObject serialized = JsonParser.parseString(gson.toJson(req)).getAsJsonObject();
        assertEquals("Da doi soat sao ke", serialized.get("note").getAsString());

        String backendJson = "{\"data\":{"
                + "\"id\":\"" + ORDER_ID + "\","
                + "\"payment_method\":\"bank_transfer\","
                + "\"payment_status\":\"paid\","
                + "\"payment_reference\":\"DCH112233445566\","
                + "\"payment_confirmed_by\":\"a0000000-0000-4000-8000-000000000001\","
                + "\"payment_confirmed_at\":\"2026-12-31T09:00:00.000Z\","
                + "\"payment_confirmation_note\":\"Da doi soat sao ke\","
                + "\"status\":\"pending\","
                + "\"total_amount\":65000.0"
                + "}}";
        Type type = new TypeToken<ItemResponse<Order>>() {}.getType();
        ItemResponse<Order> parsed = gson.fromJson(backendJson, type);

        Order extracted = OrderPaymentActionHelper.extractConfirmedOrder(parsed, ORDER_ID);
        assertNotNull(extracted);
        assertEquals("bank_transfer", extracted.paymentMethod);
        assertEquals("paid", extracted.paymentStatus);
        assertEquals("DCH112233445566", extracted.paymentReference);
        assertEquals("Da doi soat sao ke", extracted.paymentConfirmationNote);

        assertNull(OrderPaymentActionHelper.extractConfirmedOrder(parsed, OTHER_ORDER_ID));
        parsed.data.paymentStatus = "pending";
        assertNull(OrderPaymentActionHelper.extractConfirmedOrder(parsed, ORDER_ID));
    }

    @Test
    public void submitConfirmPayment_preventsDoubleClickAndUnlocksAssignOnSuccess() {
        AtomicInteger callCount = new AtomicInteger(0);
        AtomicReference<String> capturedId = new AtomicReference<>();
        AtomicReference<ConfirmPaymentRequest> capturedBody = new AtomicReference<>();
        ManualCall<ItemResponse<Order>> manualCall = new ManualCall<>();
        ApiService api = fakeApi(callCount, capturedId, capturedBody, manualCall);

        AtomicBoolean inFlight = new AtomicBoolean(false);
        AtomicReference<String> localPaymentStatus = new AtomicReference<>("pending");

        Call<ItemResponse<Order>> first = OrderPaymentActionHelper.submitConfirmPayment(
                api, ORDER_ID, "bank_transfer", localPaymentStatus.get(), "pending",
                "Khop sao ke", inFlight,
                new OrderPaymentActionHelper.ConfirmPaymentCallback() {
                    @Override
                    public void onSuccess(Order updatedOrder) {
                        localPaymentStatus.set(
                                OrderPaymentActionHelper.normalizePaymentStatus(updatedOrder.paymentStatus));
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
        assertEquals("Khop sao ke", capturedBody.get().note);

        // Bấm lặp lần 2 -> bị chặn tuyệt đối
        Call<ItemResponse<Order>> second = OrderPaymentActionHelper.submitConfirmPayment(
                api, ORDER_ID, "bank_transfer", localPaymentStatus.get(), "pending",
                "Bam lan 2", inFlight,
                new OrderPaymentActionHelper.ConfirmPaymentCallback() {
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
        assertNull(second);
        assertEquals(1, callCount.get());

        // Máy chủ trả về 200 với payment_status="paid"
        ItemResponse<Order> payload = new ItemResponse<>();
        payload.data = new Order();
        payload.data.id = ORDER_ID;
        payload.data.paymentMethod = "bank_transfer";
        payload.data.paymentStatus = "paid";
        payload.data.status = "pending";
        manualCall.deliverResponse(Response.success(payload));

        assertFalse(inFlight.get());
        assertEquals("paid", localPaymentStatus.get());
        assertFalse(OrderPaymentActionHelper.canConfirmBankTransferPayment(
                ORDER_ID, "bank_transfer", localPaymentStatus.get(), "pending"));
        assertTrue(OrderPaymentActionHelper.canAssignShopper(
                "pending", "bank_transfer", localPaymentStatus.get()));
    }

    @Test
    public void submitConfirmPayment_conflict409AndNetworkFailureKeepStateAndOfferReload() {
        AtomicInteger callCount = new AtomicInteger(0);
        AtomicReference<String> capturedId = new AtomicReference<>();
        AtomicReference<ConfirmPaymentRequest> capturedBody = new AtomicReference<>();
        ManualCall<ItemResponse<Order>> conflictCall = new ManualCall<>();
        ApiService api = fakeApi(callCount, capturedId, capturedBody, conflictCall);

        AtomicBoolean inFlight = new AtomicBoolean(false);
        AtomicReference<String> localPaymentStatus = new AtomicReference<>("pending");
        AtomicReference<ErrorFeedback> err409 = new AtomicReference<>();

        OrderPaymentActionHelper.submitConfirmPayment(
                api, ORDER_ID, "bank_transfer", localPaymentStatus.get(), "pending",
                null, inFlight,
                new OrderPaymentActionHelper.ConfirmPaymentCallback() {
                    @Override
                    public void onSuccess(Order updatedOrder) {
                        fail("409 must not succeed");
                    }

                    @Override
                    public void onError(ErrorFeedback feedback) {
                        err409.set(feedback);
                    }
                }
        );

        conflictCall.deliverResponse(Response.error(
                409,
                ResponseBody.create(
                        "{\"error\":\"Order payment has already been confirmed\"}",
                        MediaType.parse("application/json")
                )
        ));
        assertFalse(inFlight.get());
        assertEquals("pending", localPaymentStatus.get());
        assertNotNull(err409.get());
        assertTrue(err409.get().shouldOfferReload);
        assertTrue(err409.get().staleState);

        // Lỗi mạng giữ nguyên trạng thái và gợi ý tải lại
        ManualCall<ItemResponse<Order>> netCall = new ManualCall<>();
        ApiService netApi = fakeApi(callCount, capturedId, capturedBody, netCall);
        AtomicReference<ErrorFeedback> netErr = new AtomicReference<>();
        OrderPaymentActionHelper.submitConfirmPayment(
                netApi, ORDER_ID, "bank_transfer", localPaymentStatus.get(), "pending",
                null, inFlight,
                new OrderPaymentActionHelper.ConfirmPaymentCallback() {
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
        assertEquals("pending", localPaymentStatus.get());
        assertNotNull(netErr.get());
        assertTrue(netErr.get().shouldOfferReload);
    }
}
