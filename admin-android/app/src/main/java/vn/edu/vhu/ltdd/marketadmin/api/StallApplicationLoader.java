package vn.edu.vhu.ltdd.marketadmin.api;

import androidx.annotation.NonNull;

import java.util.ArrayList;
import java.util.List;
import java.util.function.BooleanSupplier;
import java.util.function.Consumer;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.ListResponse;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels.StallApplication;

public final class StallApplicationLoader {
    private static final int PAGE_SIZE = 100;

    private StallApplicationLoader() {
    }

    public static void load(ApiService api, String marketId, String status,
                            BooleanSupplier isCurrent, Consumer<List<StallApplication>> onLoaded,
                            Consumer<String> onError) {
        loadPage(api, marketId, status, 1, new ArrayList<>(), isCurrent, onLoaded, onError);
    }

    private static void loadPage(ApiService api, String marketId, String status, int page,
                                 List<StallApplication> applications, BooleanSupplier isCurrent,
                                 Consumer<List<StallApplication>> onLoaded, Consumer<String> onError) {
        api.getStallApplications(marketId, status, page, PAGE_SIZE).enqueue(new Callback<>() {
            @Override
            public void onResponse(@NonNull Call<ListResponse<StallApplication>> call,
                                   @NonNull Response<ListResponse<StallApplication>> response) {
                if (!isCurrent.getAsBoolean()) return;
                ListResponse<StallApplication> body = response.body();
                if (!response.isSuccessful() || body == null || body.data == null || body.pagination == null) {
                    onError.accept("Không tải được hồ sơ gian hàng (" + response.code() + ")");
                    return;
                }

                applications.addAll(body.data);
                if (page < body.pagination.totalPages) {
                    loadPage(api, marketId, status, page + 1, applications, isCurrent, onLoaded, onError);
                } else {
                    onLoaded.accept(applications);
                }
            }

            @Override
            public void onFailure(@NonNull Call<ListResponse<StallApplication>> call,
                                  @NonNull Throwable error) {
                if (isCurrent.getAsBoolean()) {
                    onError.accept("Lỗi kết nối khi tải hồ sơ gian hàng");
                }
            }
        });
    }
}
