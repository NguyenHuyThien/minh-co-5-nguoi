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
        public String role;
        public String status;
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
}