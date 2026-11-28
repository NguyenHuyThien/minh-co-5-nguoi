package vn.edu.vhu.ltdd.marketadmin.api;

import okhttp3.RequestBody;
import retrofit2.Call;
import retrofit2.http.Body;
import retrofit2.http.GET;
import retrofit2.http.Header;
import retrofit2.http.POST;
import retrofit2.http.PUT;
import retrofit2.http.Path;
import retrofit2.http.Query;

public interface ApiService {

    @POST("auth/login")
    Call<ApiModels.LoginResponse> login(@Body ApiModels.LoginRequest body);

    @GET("auth/me")
    Call<ApiModels.ItemResponse<ApiModels.User>> getMe();

    @GET("markets")
    Call<ApiModels.ListResponse<ApiModels.Market>> getMarkets(@Query("status") String status);

    @GET("markets/{marketId}/areas")
    Call<ApiModels.ListResponse<ApiModels.Area>> getAreasByMarket(@Path("marketId") String marketId);

    @GET("stalls")
    Call<ApiModels.ListResponse<ApiModels.Stall>> getStalls(
            @Query("marketId") String marketId,
            @Query("areaId") String areaId,
            @Query("status") String status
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

    @PUT("products/{id}/image")
    Call<ApiModels.ItemResponse<ApiModels.Product>> uploadProductImage(
            @Path("id") String id,
            @Header("Content-Type") String contentType,
            @Body RequestBody imageBody
    );
    @POST("auth/register")
    Call<ApiModels.ItemResponse<ApiModels.User>> register(@Body ApiModels.RegisterRequest body);
}