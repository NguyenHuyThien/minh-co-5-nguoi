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
 * Nghiệp vụ thuần Java cho thanh toán QR ngân hàng phương án 2 trên Android Admin:
 * - Xác định điều kiện hiển thị nút "Xác nhận đã nhận tiền" (chỉ đơn bank_transfer chưa paid và chưa hủy).
 * - Khóa phân công shopper trước khi đơn QR được BQL xác nhận đã nhận tiền.
 * - Gửi PATCH /api/orders/:id/payment/confirm có chống bấm lặp và xử lý lỗi 409/mạng.
 */
public final class OrderPaymentActionHelper {

    public static final String METHOD_CASH = "cash";
    public static final String METHOD_BANK_TRANSFER = "bank_transfer";

    public static final String PAYMENT_PENDING = "pending";
    public static final String PAYMENT_UNPAID = "unpaid";
    public static final String PAYMENT_PAID = "paid";
    public static final String PAYMENT_FAILED = "failed";
    public static final String PAYMENT_REFUNDED = "refunded";

    private OrderPaymentActionHelper() {}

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

    public interface ConfirmPaymentCallback {
        void onSuccess(ApiModels.Order updatedOrder);
        void onError(ErrorFeedback feedback);
    }

    public static boolean isBlank(String value) {
        return value == null || value.trim().isEmpty();
    }

    public static String normalizePaymentMethod(String rawMethod) {
        if (isBlank(rawMethod)) {
            return METHOD_CASH;
        }
        return rawMethod.trim().toLowerCase(Locale.ROOT);
    }

    public static String normalizePaymentStatus(String rawStatus) {
        if (isBlank(rawStatus)) {
            return PAYMENT_PENDING;
        }
        return rawStatus.trim().toLowerCase(Locale.ROOT);
    }

    public static String normalizeOrderStatus(String rawStatus) {
        return rawStatus == null ? "" : rawStatus.trim().toLowerCase(Locale.ROOT);
    }

    public static boolean isBankTransfer(String paymentMethod) {
        return METHOD_BANK_TRANSFER.equals(normalizePaymentMethod(paymentMethod));
    }

    public static boolean isPaid(String paymentStatus) {
        return PAYMENT_PAID.equals(normalizePaymentStatus(paymentStatus));
    }

    public static boolean isAwaitingPayment(String paymentStatus) {
        String normalized = normalizePaymentStatus(paymentStatus);
        return PAYMENT_PENDING.equals(normalized) || PAYMENT_UNPAID.equals(normalized);
    }

    public static boolean isTerminalOrderStatus(String orderStatus) {
        String normalized = normalizeOrderStatus(orderStatus);
        return "delivered".equals(normalized)
                || "completed".equals(normalized)
                || "cancelled".equals(normalized);
    }

    /**
     * Chỉ cho phép BQL xác nhận đã nhận tiền đối với đơn chuyển khoản QR đang chờ thanh toán
     * (pending hoặc unpaid) và chưa bị hủy.
     */
    public static boolean canConfirmBankTransferPayment(
            String orderId,
            String paymentMethod,
            String paymentStatus,
            String orderStatus) {
        return !isBlank(orderId)
                && isBankTransfer(paymentMethod)
                && isAwaitingPayment(paymentStatus)
                && !"cancelled".equals(normalizeOrderStatus(orderStatus));
    }

    /**
     * Đơn chuyển khoản QR chưa được BQL xác nhận paid bị khóa phân công người đi chợ hộ.
     */
    public static boolean canAssignShopper(
            String orderStatus,
            String paymentMethod,
            String paymentStatus) {
        if (isTerminalOrderStatus(orderStatus)) {
            return false;
        }
        if (isBankTransfer(paymentMethod) && !isPaid(paymentStatus)) {
            return false;
        }
        return true;
    }

    public static String paymentMethodLabel(String paymentMethod) {
        return isBankTransfer(paymentMethod) ? "Chuyển khoản QR" : "Tiền mặt";
    }

    public static String paymentStatusLabel(String paymentStatus) {
        String normalized = normalizePaymentStatus(paymentStatus);
        if (PAYMENT_PAID.equals(normalized)) return "Đã thanh toán";
        if (PAYMENT_UNPAID.equals(normalized)) return "Chưa thanh toán";
        if (PAYMENT_FAILED.equals(normalized)) return "Thanh toán thất bại";
        if (PAYMENT_REFUNDED.equals(normalized)) return "Đã hoàn tiền";
        return "Chờ thanh toán";
    }

    public static String buildListPaymentSummary(
            String paymentMethod,
            String paymentStatus,
            String paymentReference) {
        StringBuilder sb = new StringBuilder();
        sb.append(paymentMethodLabel(paymentMethod))
                .append(" • ")
                .append(paymentStatusLabel(paymentStatus));
        if (isBankTransfer(paymentMethod) && !isBlank(paymentReference)) {
            sb.append(" • ").append(paymentReference.trim());
        }
        return sb.toString();
    }

    public static ApiModels.ConfirmPaymentRequest createConfirmRequest(String note) {
        String trimmed = note == null ? null : note.trim();
        return new ApiModels.ConfirmPaymentRequest(
                (trimmed == null || trimmed.isEmpty()) ? null : trimmed
        );
    }

    public static ApiModels.Order extractConfirmedOrder(
            ApiModels.ItemResponse<ApiModels.Order> body,
            String expectedOrderId) {
        if (body == null || body.data == null) {
            return null;
        }
        ApiModels.Order updated = body.data;
        if (isBlank(updated.id) || !isPaid(updated.paymentStatus)) {
            return null;
        }
        if (!isBlank(expectedOrderId)
                && !expectedOrderId.trim().equalsIgnoreCase(updated.id.trim())) {
            return null;
        }
        return updated;
    }

    public static ErrorFeedback parseConfirmPaymentError(int httpCode, String rawErrorBody) {
        String serverMsg = extractServerErrorText(rawErrorBody);
        String lower = serverMsg.toLowerCase(Locale.ROOT);

        if (httpCode == 409) {
            if (lower.contains("already been confirmed") || lower.contains("already confirmed")) {
                return new ErrorFeedback(
                        "Đơn hàng này đã được xác nhận thanh toán trước đó. Vui lòng tải lại để cập nhật.",
                        true,
                        true
                );
            }
            if (lower.contains("cancelled")) {
                return new ErrorFeedback(
                        "Đơn hàng đã bị hủy nên không thể xác nhận thanh toán. Vui lòng tải lại danh sách.",
                        true,
                        true
                );
            }
            if (lower.contains("only bank transfer")) {
                return new ErrorFeedback(
                        "Đơn thanh toán tiền mặt không cần xác nhận chuyển khoản thủ công.",
                        true,
                        true
                );
            }
            return new ErrorFeedback(
                    "Không thể xác nhận thanh toán do trạng thái đơn đã thay đổi (409). Vui lòng tải lại.",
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
                    "Phiên đăng nhập không hợp lệ hoặc tài khoản không có quyền BQL (" + httpCode + ").",
                    false,
                    false
            );
        }

        if (httpCode == 400) {
            return new ErrorFeedback(
                    "Dữ liệu xác nhận thanh toán không hợp lệ (400). Vui lòng kiểm tra ghi chú và thử lại.",
                    false,
                    false
            );
        }

        return new ErrorFeedback(
                "Không thể xác nhận đã nhận tiền (mã lỗi " + httpCode + "). Trạng thái thanh toán được giữ nguyên.",
                true,
                false
        );
    }

    public static ErrorFeedback networkErrorFeedback(Throwable t) {
        String detail = (t != null && !isBlank(t.getMessage())) ? t.getMessage().trim() : "lỗi mạng";
        return new ErrorFeedback(
                "Lỗi kết nối khi xác nhận thanh toán (" + detail + "). Vui lòng tải lại để kiểm tra trước khi thử lại.",
                true,
                false
        );
    }

    public static ErrorFeedback invalidResponseFeedback() {
        return new ErrorFeedback(
                "Máy chủ phản hồi nhưng thiếu xác nhận trạng thái đã thanh toán. Vui lòng tải lại để đối chiếu.",
                true,
                true
        );
    }

    public static Call<ApiModels.ItemResponse<ApiModels.Order>> submitConfirmPayment(
            ApiService apiService,
            String orderId,
            String paymentMethod,
            String paymentStatus,
            String orderStatus,
            String note,
            AtomicBoolean inFlight,
            ConfirmPaymentCallback callback) {
        if (apiService == null || inFlight == null || callback == null) {
            return null;
        }
        if (!canConfirmBankTransferPayment(orderId, paymentMethod, paymentStatus, orderStatus)) {
            return null;
        }
        if (!inFlight.compareAndSet(false, true)) {
            return null;
        }

        final String trimmedId = orderId.trim();
        Call<ApiModels.ItemResponse<ApiModels.Order>> call =
                apiService.confirmOrderPayment(trimmedId, createConfirmRequest(note));
        call.enqueue(new Callback<>() {
            @Override
            public void onResponse(Call<ApiModels.ItemResponse<ApiModels.Order>> c,
                                   Response<ApiModels.ItemResponse<ApiModels.Order>> response) {
                inFlight.set(false);
                if (c.isCanceled()) {
                    return;
                }
                if (response.isSuccessful()) {
                    ApiModels.Order updated = extractConfirmedOrder(response.body(), trimmedId);
                    if (updated != null) {
                        callback.onSuccess(updated);
                    } else {
                        callback.onError(invalidResponseFeedback());
                    }
                    return;
                }

                String rawErr = "";
                try (ResponseBody errBody = response.errorBody()) {
                    if (errBody != null) {
                        rawErr = errBody.string();
                    }
                } catch (IOException ignored) {
                }
                callback.onError(parseConfirmPaymentError(response.code(), rawErr));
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

    private static String extractServerErrorText(String rawErrorBody) {
        if (isBlank(rawErrorBody)) {
            return "";
        }
        try {
            JsonElement parsed = JsonParser.parseString(rawErrorBody);
            if (parsed != null && parsed.isJsonObject()) {
                JsonObject obj = parsed.getAsJsonObject();
                for (String key : new String[]{"error", "message", "detail"}) {
                    if (obj.has(key) && obj.get(key).isJsonPrimitive()) {
                        String val = obj.get(key).getAsString();
                        if (!isBlank(val)) {
                            return val.trim();
                        }
                    }
                }
            }
        } catch (Exception ignored) {
        }
        return rawErrorBody.trim();
    }
}
