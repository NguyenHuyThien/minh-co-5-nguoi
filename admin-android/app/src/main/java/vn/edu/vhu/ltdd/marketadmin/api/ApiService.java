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

    // Markets

    @GET("markets")
    Call<ApiModels.ListResponse<ApiModels.Market>> getMarkets();

    // Areas
    @GET("markets/{marketId}/areas")
    Call<List<ApiModels.Area>> getAreasByMarket(@Path("marketId") String marketId);

    // Stalls
    @GET("stalls")
    Call<ApiModels.ListResponse<ApiModels.Stall>> getStalls(
            @Query("market_id") String marketId,
            @Query("area_id") String areaId
    );

    @GET("stalls/{id}")
    Call<ApiModels.Stall> getStallById(@Path("id") String id);

    @PATCH("stalls/{id}/status")
    Call<ApiModels.Stall> updateStallStatus(
            @Path("id") String id,
            @Body Map<String, String> body
    );

    // Products
    @GET("products")
    Call<ApiModels.ListResponse<ApiModels.Product>> getProducts(
            @Query("stall_id") String stallId,
            @Query("status") String status
    );

    @GET("products/{id}")
    Call<ApiModels.Product> getProductById(@Path("id") String id);

    @PATCH("products/{id}/status")
    Call<ApiModels.Product> updateProductStatus(
            @Path("id") String id,
            @Body Map<String, String> body
    );

    @PUT("products/{id}/image")
    Call<ApiModels.ItemResponse<ApiModels.Product>> uploadProductImage(
            @Path("id") String id,
            @Header("Content-Type") String contentType,
            @Body RequestBody imageBody
    );
}