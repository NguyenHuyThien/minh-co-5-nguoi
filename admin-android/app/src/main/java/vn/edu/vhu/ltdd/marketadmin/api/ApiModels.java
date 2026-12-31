package vn.edu.vhu.ltdd.marketadmin.api;

import com.google.gson.annotations.SerializedName;
import java.util.List;

public class ApiModels {

    public static class ListResponse<T> {
        public List<T> data;
        public Pagination pagination;
    }

    public static class ItemResponse<T> {
        public T data;
    }

    public static class Pagination {
        public int page;
        public int limit;
        public int total;
        public int totalPages;
    }

    public static class LoginRequest {
        public String email;
        public String password;

        public LoginRequest(String email, String password) {
            this.email = email;
            this.password = password;
        }
    }

    public static class LoginResponse {
        public String token;
        public User user;
    }

    public static class User {
        public String id;
        public String email;
        @SerializedName("full_name")
        public String fullName;
        public String phone;
        public String role;
        public String status;
        @SerializedName("market_id")
        public String marketId;
    }

    public static class Market {
        public String id;
        public String name;
        public String address;
        public String description;
        public double latitude;
        public double longitude;
        public String status;
        @SerializedName("created_at")
        public String createdAt;
    }

    public static class Area {
        public String id;
        @SerializedName("market_id")
        public String marketId;
        public String name;
        public String description;
        @SerializedName("map_image_url")
        public String mapImageUrl;
        @SerializedName("map_width")
        public int mapWidth;
        @SerializedName("map_height")
        public int mapHeight;
        @SerializedName("created_at")
        public String createdAt;
    }

    public static class Stall {
        public String id;
        @SerializedName("market_id")
        public String marketId;
        @SerializedName("area_id")
        public String areaId;
        @SerializedName("stall_code")
        public String stallCode;
        public String name;
        public String description;
        @SerializedName("owner_id")
        public String ownerId;
        @SerializedName("owner_name")
        public String ownerName;
        @SerializedName("contact_phone")
        public String contactPhone;
        public String status;
        @SerializedName("map_x")
        public double mapX;
        @SerializedName("map_y")
        public double mapY;
        @SerializedName("created_at")
        public String createdAt;
        @SerializedName("updated_at")
        public String updatedAt;
        @SerializedName("rejection_reason")
        public String rejectionReason;
    }

    public static class StallApplication {
        public String id;
        public String status;
        @SerializedName("market_id")
        public String marketId;
        @SerializedName("area_id")
        public String areaId;
        @SerializedName("stall_id")
        public String stallId;
        @SerializedName("stall_code")
        public String stallCode;
        @SerializedName("stall_status")
        public String stallStatus;
        @SerializedName("market_name")
        public String marketName;
        @SerializedName("area_name")
        public String areaName;
        @SerializedName("applicant_id")
        public String applicantId;
        @SerializedName("applicant_name")
        public String applicantName;
        @SerializedName("requested_stall_name")
        public String requestedStallName;
        @SerializedName("business_description")
        public String businessDescription;
        @SerializedName("contact_phone")
        public String contactPhone;
        @SerializedName("admin_note")
        public String adminNote;
        @SerializedName("created_at")
        public String createdAt;
        @SerializedName("reviewed_at")
        public String reviewedAt;
    }

    public static class Product {
        public String id;
        @SerializedName("stall_id")
        public String stallId;
        public String name;
        public String description;
        public long price;
        public String unit;
        @SerializedName("image_url")
        public String imageUrl;
        @SerializedName("stock_quantity")
        public int stockQuantity;
        @SerializedName("is_in_stock")
        public boolean isInStock;
        public String status;
        @SerializedName("stall_name")
        public String stallName;
        @SerializedName("market_id")
        public String marketId;
        @SerializedName("area_id")
        public String areaId;
        @SerializedName("created_at")
        public String createdAt;
        @SerializedName("updated_at")
        public String updatedAt;
        @SerializedName("rejection_reason")
        public String rejectionReason;
    }

    public static class RegisterRequest {
        public String email;
        public String password;
        @SerializedName("full_name")
        public String fullName;
        public String role;
        public String phone;

        public RegisterRequest(String email, String password, String fullName, String role, String phone) {
            this.email = email;
            this.password = password;
            this.fullName = fullName;
            this.role = role;
            this.phone = phone;
        }
    }

    public static class Order {
        public String id;
        @SerializedName("market_id")
        public String marketId;
        @SerializedName("customer_id")
        public String customerId;
        @SerializedName("customer_name")
        public String customerName;
        @SerializedName("shopper_id")
        public String shopperId;
        @SerializedName("delivery_address")
        public String deliveryAddress;
        @SerializedName("delivery_note")
        public String deliveryNote;
        @SerializedName("delivery_slot")
        public String deliverySlot;
        public double subtotal;
        @SerializedName("delivery_fee")
        public double deliveryFee;
        @SerializedName("total_amount")
        public double totalAmount;
        @SerializedName("payment_method")
        public String paymentMethod;
        @SerializedName("payment_status")
        public String paymentStatus;
        @SerializedName("payment_reference")
        public String paymentReference;
        @SerializedName("payment_confirmed_by")
        public String paymentConfirmedBy;
        @SerializedName("payment_confirmed_by_name")
        public String paymentConfirmedByName;
        @SerializedName("payment_confirmed_at")
        public String paymentConfirmedAt;
        @SerializedName("payment_confirmation_note")
        public String paymentConfirmationNote;
        @SerializedName("cancellation_reason")
        public String cancellationReason;
        public String status;
        @SerializedName("created_at")
        public String createdAt;
        @SerializedName("updated_at")
        public String updatedAt;
        public List<OrderItem> items;
    }

    public static class OrderItem {
        public String id;
        @SerializedName("order_id")
        public String orderId;
        @SerializedName("product_id")
        public String productId;
        @SerializedName("stall_id")
        public String stallId;
        @SerializedName("product_name")
        public String productName;
        @SerializedName("unit_price")
        public double unitPrice;
        public int quantity;
        public String note;
        @SerializedName("line_total")
        public double lineTotal;
    }

    public static class AssignShopperRequest {
        @SerializedName("shopper_id")
        public String shopperId;

        public AssignShopperRequest(String shopperId) {
            this.shopperId = shopperId;
        }
    }

    public static class UpdateStatusRequest {
        public String status;

        public UpdateStatusRequest(String status) {
            this.status = status;
        }
    }

    public static class ConfirmPaymentRequest {
        public String note;

        public ConfirmPaymentRequest(String note) {
            this.note = note;
        }
    }

    public static class Complaint {
        public String id;
        @SerializedName("order_id")
        public String orderId;
        @SerializedName("customer_id")
        public String customerId;
        public String title;
        public String content;
        public String status;
        @SerializedName("admin_response")
        public String adminResponse;
        @SerializedName("created_at")
        public String createdAt;
        @SerializedName("resolved_at")
        public String resolvedAt;
        public List<ComplaintImage> images;
    }

    public static class ComplaintImage {
        public String id;
        @SerializedName("complaint_id")
        public String complaintId;
        @SerializedName("image_url")
        public String imageUrl;
        @SerializedName("created_at")
        public String createdAt;
    }

    public static class UpdateComplaintStatusRequest {
        public String status;
        @SerializedName("admin_response")
        public String adminResponse;

        public UpdateComplaintStatusRequest(String status, String adminResponse) {
            this.status = status;
            this.adminResponse = adminResponse;
        }
    }

    public static class OrderReport {
        @SerializedName("total_orders")
        public long totalOrders;
        @SerializedName("pending_orders")
        public long pendingOrders;
        @SerializedName("completed_orders")
        public long completedOrders;
        @SerializedName("cancelled_orders")
        public long cancelledOrders;
        @SerializedName("completed_revenue")
        public double completedRevenue;
    }

    public static class MarketRevenueReport {
        @SerializedName("market_id")
        public String marketId;
        @SerializedName("total_orders")
        public long totalOrders;
        @SerializedName("total_revenue")
        public double totalRevenue;
    }

    public static class OrderActionResponse {
        public String message;
        public Order order;
    }

    public static class ComplaintActionResponse {
        public String message;
        public Complaint complaint;
    }
    public static class AdminReportSummary {
        @SerializedName("timezone")
        public String timezone;
        @SerializedName("total_orders")
        public long totalOrders;
        @SerializedName("completed_orders")
        public long completedOrders;
        @SerializedName("cancelled_orders")
        public long cancelledOrders;
        @SerializedName("cancel_rate")
        public double cancelRate;
        @SerializedName("completed_revenue")
        public double completedRevenue;
        @SerializedName("total_active_stalls")
        public long totalActiveStalls;
        @SerializedName("markets")
        public List<MarketStatItem> markets;
    }

    public static class MarketStatItem {
        @SerializedName("market_id")
        public String marketId;
        @SerializedName("market_name")
        public String marketName;
        @SerializedName("market_status")
        public String marketStatus;
        @SerializedName("active_stalls")
        public long activeStalls;
        @SerializedName("completed_revenue")
        public double completedRevenue;
        @SerializedName("total_orders")
        public long totalOrders;
        @SerializedName("cancelled_orders")
        public long cancelledOrders;
    }
}