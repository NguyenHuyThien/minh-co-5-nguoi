package vn.edu.vhu.ltdd.marketadmin.api;

import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;

import java.io.IOException;
import java.util.Locale;
import java.util.concurrent.atomic.AtomicBoolean;

import okhttp3.ResponseBody;
import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;

/**
 * Nghiệp vụ thuần Java cho thao tác BQL xác nhận đơn hàng "Sẵn sàng lấy hàng"
 * (chuyển trạng thái preparing -> ready qua PATCH /api/orders/:id/status).
 */
public final class OrderStatusActionHelper {

    public static final String STATUS_PREPARING = "preparing";
    public static final String STATUS_READY = "ready";

    private OrderStatusActionHelper() {}

    public static final class ErrorFeedback {
        public final String message;
        public final boolean shouldOfferReload;
        public final boolean staleState;

        public ErrorFeedback(String message, boolean shouldOfferReload, boolean staleState) {
            this.message = message;
            this.shouldOfferReload = shouldOfferReload;
            this.staleState = staleState;
        }
    }

    public interface MarkReadyCallback {
        void onSuccess(ApiModels.Order updatedOrder);
        void onError(ErrorFeedback feedback);
    }

    public static boolean isBlank(String value) {
        return value == null || value.trim().isEmpty();
    }

    public static String normalizeStatus(String rawStatus) {
        return rawStatus == null ? "" : rawStatus.trim().toLowerCase(Locale.ROOT);
    }

    /**
     * Chỉ cho phép BQL xác nhận Sẵn sàng lấy hàng khi đơn hợp lệ, đã phân công shopper
     * và đang ở trạng thái preparing.
     */
    public static boolean canMarkOrderReady(String orderId, String status, String shopperId) {
        return !isBlank(orderId)
                && STATUS_PREPARING.equals(normalizeStatus(status))
                && !isBlank(shopperId);
    }

    public static ApiModels.UpdateStatusRequest createMarkReadyRequest() {
        return new ApiModels.UpdateStatusRequest(STATUS_READY);
    }

    /**
     * Trích xuất và kiểm tra đối tượng Order máy chủ trả về trong { "data": { ... } }.
     */
    public static ApiModels.Order extractUpdatedOrder(ApiModels.ItemResponse<ApiModels.Order> body,
                                                      String expectedOrderId) {
        if (body == null || body.data == null) {
            return null;
        }
        ApiModels.Order updated = body.data;
        if (isBlank(updated.id) || isBlank(updated.status)) {
            return null;
        }
        if (!isBlank(expectedOrderId)
                && !expectedOrderId.trim().equalsIgnoreCase(updated.id.trim())) {
            return null;
        }
        return updated;
    }

    public static ErrorFeedback parseUpdateStatusError(int httpCode, String rawErrorBody) {
        String serverMsg = extractServerErrorText(rawErrorBody);
        String lower = serverMsg.toLowerCase(Locale.ROOT);

        if (httpCode == 409) {
            if (lower.contains("already ended")) {
                return new ErrorFeedback(
                        "Đơn hàng đã kết thúc hoặc bị hủy trên máy chủ. Vui lòng tải lại danh sách đơn.",
                        true,
                        true
                );
            }
            if (lower.contains("concurrency") || lower.contains("changed during processing")) {
                return new ErrorFeedback(
                        "Trạng thái đơn vừa thay đổi trên máy chủ. Vui lòng tải lại để xem dữ liệu mới nhất.",
                        true,
                        true
                );
            }
            if (lower.contains("invalid status transition")) {
                return new ErrorFeedback(
                        "Đơn hàng không còn ở trạng thái Đang chuẩn bị trên máy chủ. Vui lòng tải lại để cập nhật.",
                        true,
                        true
                );
            }
            return new ErrorFeedback(
                    "Không thể chuyển sang Sẵn sàng lấy hàng do trạng thái đơn đã thay đổi (409). Vui lòng tải lại.",
                    true,
                    true
            );
        }

        if (httpCode == 404) {
            return new ErrorFeedback(
                    "Không tìm thấy đơn hàng trên máy chủ (404). Vui lòng tải lại danh sách.",
                    true,
                    true
            );
        }

        if (httpCode == 401 || httpCode == 403) {
            return new ErrorFeedback(
                    "Phiên đăng nhập không hợp lệ hoặc không có quyền BQL (" + httpCode + ").",
                    false,
                    false
            );
        }

        if (httpCode == 400) {
            return new ErrorFeedback(
                    "Yêu cầu cập nhật trạng thái không hợp lệ (400). Vui lòng tải lại đơn và thử lại.",
                    true,
                    false
            );
        }

        return new ErrorFeedback(
                "Không thể cập nhật trạng thái Sẵn sàng lấy hàng (mã lỗi " + httpCode + "). Trạng thái hiện tại được giữ nguyên.",
                true,
                false
        );
    }

    public static ErrorFeedback networkErrorFeedback(Throwable t) {
        String detail = (t != null && !isBlank(t.getMessage())) ? t.getMessage().trim() : "lỗi mạng";
        return new ErrorFeedback(
                "Lỗi kết nối khi cập nhật Sẵn sàng lấy hàng (" + detail + "). Trạng thái hiện tại được giữ nguyên; bạn có thể tải lại để kiểm tra.",
                true,
                false
        );
    }

    public static ErrorFeedback invalidResponseFeedback() {
        return new ErrorFeedback(
                "Máy chủ phản hồi nhưng dữ liệu đơn không hợp lệ. Vui lòng tải lại để xác minh trạng thái mới nhất.",
                true,
                true
        );
    }

    /**
     * Gửi PATCH /api/orders/:id/status với status="ready" có kiểm tra điều kiện và chống bấm lặp.
     * Trả về null nếu không đủ điều kiện hoặc đang có yêu cầu khác chạy song song.
     */
    public static Call<ApiModels.ItemResponse<ApiModels.Order>> submitMarkOrderReady(
            ApiService apiService,
            String orderId,
            String currentStatus,
            String shopperId,
            AtomicBoolean inFlight,
            MarkReadyCallback callback) {
        if (apiService == null || inFlight == null || callback == null) {
            return null;
        }
        if (!canMarkOrderReady(orderId, currentStatus, shopperId)) {
            return null;
        }
        if (!inFlight.compareAndSet(false, true)) {
            return null;
        }

        final String trimmedId = orderId.trim();
        Call<ApiModels.ItemResponse<ApiModels.Order>> call =
                apiService.updateOrderStatus(trimmedId, createMarkReadyRequest());
        call.enqueue(new Callback<>() {
            @Override
            public void onResponse(Call<ApiModels.ItemResponse<ApiModels.Order>> c,
                                   Response<ApiModels.ItemResponse<ApiModels.Order>> response) {
                inFlight.set(false);
                if (c.isCanceled()) {
                    return;
                }
                if (response.isSuccessful()) {
                    ApiModels.Order updated = extractUpdatedOrder(response.body(), trimmedId);
                    if (updated != null) {
                        callback.onSuccess(updated);
                    } else {
                        callback.onError(invalidResponseFeedback());
                    }
                    return;
                }
                callback.onError(parseUpdateStatusError(response.code(), readErrorBodySafely(response.errorBody())));
            }

            @Override
            public void onFailure(Call<ApiModels.ItemResponse<ApiModels.Order>> c, Throwable t) {
                inFlight.set(false);
                if (c.isCanceled()) {
                    return;
                }
                callback.onError(networkErrorFeedback(t));
            }
        });
        return call;
    }

    static String extractServerErrorText(String rawErrorBody) {
        if (isBlank(rawErrorBody)) {
            return "";
        }
        try {
            JsonElement el = JsonParser.parseString(rawErrorBody);
            if (el != null && el.isJsonObject()) {
                JsonObject obj = el.getAsJsonObject();
                if (obj.has("error") && obj.get("error").isJsonPrimitive()) {
                    return obj.get("error").getAsString();
                }
                if (obj.has("message") && obj.get("message").isJsonPrimitive()) {
                    return obj.get("message").getAsString();
                }
            }
        } catch (Exception ignored) {
            // Fall back to raw text
        }
        return rawErrorBody.trim();
    }

    private static String readErrorBodySafely(ResponseBody errorBody) {
        if (errorBody == null) {
            return "";
        }
        try {
            return errorBody.string();
        } catch (IOException ignored) {
            return "";
        }
    }
}
