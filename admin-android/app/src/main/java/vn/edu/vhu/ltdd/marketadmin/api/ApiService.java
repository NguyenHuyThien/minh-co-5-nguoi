package vn.edu.vhu.ltdd.marketadmin.api;

import java.util.List;
import java.util.Map;

import okhttp3.RequestBody;
import retrofit2.Call;
import retrofit2.http.Body;
import retrofit2.http.GET;
import retrofit2.http.Header;
import retrofit2.http.PATCH;
import retrofit2.http.POST;
import retrofit2.http.PUT;
import retrofit2.http.Path;
import retrofit2.http.Query;

public interface ApiService {

    @POST("auth/login")
    Call<ApiModels.LoginResponse> login(@Body ApiModels.LoginRequest body);

    @POST("auth/register")
    Call<ApiModels.ItemResponse<ApiModels.User>> register(@Body ApiModels.RegisterRequest body);

    @GET("auth/me")
    Call<ApiModels.ItemResponse<ApiModels.User>> getMe();

    @GET("markets")
    Call<ApiModels.ListResponse<ApiModels.Market>> getMarkets();

    @GET("markets/{marketId}/areas")
    Call<ApiModels.ListResponse<ApiModels.Area>> getAreasByMarket(@Path("marketId") String marketId);

    @GET("stalls")
    Call<ApiModels.ListResponse<ApiModels.Stall>> getStalls(
            @Query("marketId") String marketId,
            @Query("areaId") String areaId,
            @Query("status") String status
    );

    @GET("stalls/{id}")
    Call<ApiModels.ItemResponse<ApiModels.Stall>> getStallById(@Path("id") String id);

    @PATCH("stalls/{id}/status")
    Call<ApiModels.ItemResponse<ApiModels.Stall>> updateStallStatus(
            @Path("id") String id,
            @Body Map<String, String> body
    );

    @GET("stall-applications")
    Call<ApiModels.ListResponse<ApiModels.StallApplication>> getStallApplications(
            @Query("marketId") String marketId,
            @Query("status") String status,
            @Query("page") int page,
            @Query("limit") int limit
    );

    @PATCH("stall-applications/{id}/approve")
    Call<ApiModels.ItemResponse<ApiModels.StallApplication>> approveStallApplication(
            @Path("id") String id,
            @Body Map<String, String> body
    );

    @PATCH("stall-applications/{id}/reject")
    Call<ApiModels.ItemResponse<ApiModels.StallApplication>> rejectStallApplication(
            @Path("id") String id,
            @Body Map<String, String> body
    );

    @GET("products")
    Call<ApiModels.ListResponse<ApiModels.Product>> getProducts(
            @Query("stallId") String stallId,
            @Query("marketId") String marketId,
            @Query("areaId") String areaId,
            @Query("search") String search,
            @Query("page") Integer page,
            @Query("limit") Integer limit
    );

    @GET("products/{id}")
    Call<ApiModels.ItemResponse<ApiModels.Product>> getProductById(@Path("id") String id);

    @PATCH("products/{id}/status")
    Call<ApiModels.ItemResponse<ApiModels.Product>> updateProductStatus(
            @Path("id") String id,
            @Body Map<String, String> body
    );

    @PUT("products/{id}/image")
    Call<ApiModels.ItemResponse<ApiModels.Product>> uploadProductImage(
            @Path("id") String id,
            @Header("Content-Type") String contentType,
            @Body RequestBody imageBody
    );

    @GET("orders")
    Call<ApiModels.ListResponse<ApiModels.Order>> getOrders(
            @Query("customer_id") String customerId,
            @Query("shopper_id") String shopperId,
            @Query("status") String status,
            @Query("market_id") String marketId
    );

    @GET("orders/{id}")
    Call<ApiModels.Order> getOrderById(@Path("id") String id);

    @PATCH("orders/{id}/status")
    Call<ApiModels.ItemResponse<ApiModels.Order>> updateOrderStatus(
            @Path("id") String id,
            @Body ApiModels.UpdateStatusRequest body
    );

    @PATCH("orders/{id}/assign")
    Call<ApiModels.OrderActionResponse> assignOrderShopper(
            @Path("id") String id,
            @Body ApiModels.AssignShopperRequest body
    );

    @PATCH("orders/{id}/payment/confirm")
    Call<ApiModels.ItemResponse<ApiModels.Order>> confirmOrderPayment(
            @Path("id") String id,
            @Body ApiModels.ConfirmPaymentRequest body
    );

    @GET("complaints")
    Call<ApiModels.ListResponse<ApiModels.Complaint>> getComplaints(
            @Query("status") String status,
            @Query("orderId") String orderId,
            @Query("customerId") String customerId,
            @Query("marketId") String marketId
    );

    @GET("complaints/{id}")
    Call<ApiModels.Complaint> getComplaintById(@Path("id") String id);

    @PATCH("complaints/{id}/status")
    Call<ApiModels.ComplaintActionResponse> updateComplaintStatus(
            @Path("id") String id,
            @Body ApiModels.UpdateComplaintStatusRequest body
    );

    @GET("users")
    Call<ApiModels.ListResponse<ApiModels.User>> getUsersByRole(
            @Query("role") String role,
            @Query("market_id") String marketId
    );

    @GET("shoppers")
    Call<ApiModels.ListResponse<ApiModels.User>> getShoppers(@Query("market_id") String marketId);

    @GET("reports/orders")
    Call<ApiModels.OrderReport> getOrderReport(
            @Query("from") String from,
            @Query("to") String to,
            @Query("marketId") String marketId,
            @Query("timezone") String timezone
    );

    @GET("reports/markets")
    Call<List<ApiModels.MarketRevenueReport>> getMarketRevenueReport(
            @Query("from") String from,
            @Query("to") String to
    );

    @GET("reports/markets")
    Call<List<ApiModels.MarketRevenueReport>> getMarketRevenueReport(
            @Query("from") String from,
            @Query("to") String to,
            @Query("timezone") String timezone
    );

    @GET("reports/admin-summary")
    Call<ApiModels.ItemResponse<ApiModels.AdminReportSummary>> getAdminReportSummary(
            @Query("from") String from,
            @Query("to") String to,
            @Query("marketId") String marketId,
            @Query("timezone") String timezone
    );
}