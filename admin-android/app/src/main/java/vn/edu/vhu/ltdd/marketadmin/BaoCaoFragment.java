package vn.edu.vhu.ltdd.marketadmin;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.os.Bundle;
import android.text.TextUtils;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.AdapterView;
import android.widget.FrameLayout;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;

import java.text.NumberFormat;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TimeZone;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.api.ApiService;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class BaoCaoFragment extends Fragment {

    private static final String TIMEZONE_VN = "Asia/Ho_Chi_Minh";

    private TextView tvTieuDeBaoCao;
    private TextView tvTongQuanBaoCao;
    private TextView tvNgayBaoCao;
    private Spinner spLocThoiGianBaoCao;
    private TextView btnLamMoiBaoCao;
    private TextView tvBcGianHangHoatDong;
    private TextView tvBcGianHangNgung;
    private TextView tvBcTongDonHang;
    private TextView tvBcTyLeDonHuy;
    private TextView tvTieuDeBieuDoTron;
    private TextView tvDonHoanTat;
    private TextView tvDonDangXuLy;
    private TextView tvDonDaHuy;
    private TextView tvChiTietTrangThaiDon;
    private TextView tvChiTietDoanhSoKhuVuc;
    private TextView tvHoatDongSoLuong;
    private TextView tvTamNgungSoLuong;
    private FrameLayout containerBieuDoTron;
    private FrameLayout containerBieuDoKhuVuc;

    private BieuDoTronView bieuDoTronView;
    private BieuDoDoanhSoView bieuDoView;

    public static final List<DoanhSoKhuVuc> danhSachDoanhSoKhuVuc = new ArrayList<>();

    private boolean dangTaiBaoCao = false;
    private boolean coDuLieuHopLe = false;
    private boolean dangDungFallback = false;
    @Nullable
    private String loiBaoCao = null;
    @Nullable
    private Date lanCapNhatCuoi = null;

    private long soSapHoatDongApi = 0L;
    private long soSapNgungApi = 0L;
    private long tongDonApi = 0L;
    private long donHoanTatApi = 0L;
    private long donDangXuLyApi = 0L;
    private long donDaHuyApi = 0L;
    private double tyLeHuyApi = 0.0;
    private long doanhSoHoanTatApi = 0L;
    private int requestVersion = 0;

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuBaoCao();

    public static class DoanhSoKhuVuc {
        public final String marketId;
        public final String tenKhuVuc;
        public final boolean active;
        public final long doanhSo;

        public DoanhSoKhuVuc(String marketId, String tenKhuVuc, boolean active, long doanhSo) {
            this.marketId = marketId;
            this.tenKhuVuc = tenKhuVuc;
            this.active = active;
            this.doanhSo = doanhSo;
        }
    }

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_bao_cao, container, false);

        tvTieuDeBaoCao = view.findViewById(R.id.tvTieuDeBaoCao);
        tvTongQuanBaoCao = view.findViewById(R.id.tvTongQuanBaoCao);
        tvNgayBaoCao = view.findViewById(R.id.tvNgayBaoCao);
        spLocThoiGianBaoCao = view.findViewById(R.id.spLocThoiGianBaoCao);
        btnLamMoiBaoCao = view.findViewById(R.id.btnLamMoiBaoCao);
        tvBcGianHangHoatDong = view.findViewById(R.id.tvBcGianHangHoatDong);
        tvBcGianHangNgung = view.findViewById(R.id.tvBcGianHangNgung);
        tvBcTongDonHang = view.findViewById(R.id.tvBcTongDonHang);
        tvBcTyLeDonHuy = view.findViewById(R.id.tvBcTyLeDonHuy);
        tvTieuDeBieuDoTron = view.findViewById(R.id.tvTieuDeBieuDoTron);
        tvDonHoanTat = view.findViewById(R.id.tvDonHoanTat);
        tvDonDangXuLy = view.findViewById(R.id.tvDonDangXuLy);
        tvDonDaHuy = view.findViewById(R.id.tvDonDaHuy);
        tvChiTietTrangThaiDon = view.findViewById(R.id.tvChiTietTrangThaiDon);
        tvChiTietDoanhSoKhuVuc = view.findViewById(R.id.tvChiTietDoanhSoKhuVuc);
        tvHoatDongSoLuong = view.findViewById(R.id.tvHoatDongSoLuong);
        tvTamNgungSoLuong = view.findViewById(R.id.tvTamNgungSoLuong);
        containerBieuDoTron = view.findViewById(R.id.containerBieuDoTron);
        containerBieuDoKhuVuc = view.findViewById(R.id.containerBieuDoKhuVuc);

        if (btnLamMoiBaoCao != null) {
            btnLamMoiBaoCao.setOnClickListener(v -> taiDuLieuBaoCao());
        }
        if (spLocThoiGianBaoCao != null) {
            spLocThoiGianBaoCao.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
                @Override
                public void onItemSelected(AdapterView<?> parent, View v, int position, long id) {
                    capNhatNhanKhoangThoiGian();
                    taiDuLieuBaoCao();
                }

                @Override
                public void onNothingSelected(AdapterView<?> parent) {
                }
            });
        }

        Context ctx = getContext();
        if (ctx != null) {
            Context appCtx = ctx.getApplicationContext();
            if (containerBieuDoTron != null) {
                bieuDoTronView = new BieuDoTronView(appCtx);
                containerBieuDoTron.removeAllViews();
                containerBieuDoTron.addView(bieuDoTronView, new FrameLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT));
            }
            if (containerBieuDoKhuVuc != null) {
                bieuDoView = new BieuDoDoanhSoView(appCtx);
                containerBieuDoKhuVuc.removeAllViews();
                containerBieuDoKhuVuc.addView(bieuDoView, new FrameLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT));
            }
        }

        capNhatNhanKhoangThoiGian();
        capNhatGiaoDien();
        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        taiDuLieuBaoCao();
    }

    @Override
    public void onStop() {
        super.onStop();
        requestVersion++;
        dangTaiBaoCao = false;
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    @Override
    public void onDestroyView() {
        super.onDestroyView();
        if (containerBieuDoTron != null) containerBieuDoTron.removeAllViews();
        if (containerBieuDoKhuVuc != null) containerBieuDoKhuVuc.removeAllViews();
        bieuDoTronView = null;
        bieuDoView = null;

        tvTieuDeBaoCao = null;
        tvTongQuanBaoCao = null;
        tvNgayBaoCao = null;
        spLocThoiGianBaoCao = null;
        btnLamMoiBaoCao = null;
        tvBcGianHangHoatDong = null;
        tvBcGianHangNgung = null;
        tvBcTongDonHang = null;
        tvBcTyLeDonHuy = null;
        tvTieuDeBieuDoTron = null;
        tvDonHoanTat = null;
        tvDonDangXuLy = null;
        tvDonDaHuy = null;
        tvChiTietTrangThaiDon = null;
        tvChiTietDoanhSoKhuVuc = null;
        tvHoatDongSoLuong = null;
        tvTamNgungSoLuong = null;
        containerBieuDoTron = null;
        containerBieuDoKhuVuc = null;
    }

    private String[] layKhoangThoiGianIso() {
        int pos = spLocThoiGianBaoCao != null ? spLocThoiGianBaoCao.getSelectedItemPosition() : 0;
        SimpleDateFormat sdf = new SimpleDateFormat("yyyy-MM-dd", Locale.US);
        sdf.setTimeZone(TimeZone.getTimeZone(TIMEZONE_VN));

        Calendar toCal = Calendar.getInstance(TimeZone.getTimeZone(TIMEZONE_VN));
        String to = sdf.format(toCal.getTime());

        Calendar fromCal = (Calendar) toCal.clone();
        if (pos == 1) {
            fromCal.add(Calendar.DAY_OF_YEAR, -6);
        } else if (pos == 2) {
            fromCal.add(Calendar.DAY_OF_YEAR, -29);
        }
        return new String[]{sdf.format(fromCal.getTime()), to};
    }

    private void capNhatNhanKhoangThoiGian() {
        if (tvNgayBaoCao == null) return;
        String[] range = layKhoangThoiGianIso();
        tvNgayBaoCao.setText("Kỳ báo cáo: " + range[0] + " → " + range[1]);
    }

    private void taiDuLieuBaoCao() {
        Context ctx = getContext();
        if (!isAdded() || ctx == null) return;

        final Context appCtx = ctx.getApplicationContext();
        final int currentVersion = ++requestVersion;
        dangTaiBaoCao = true;
        dangDungFallback = false;
        loiBaoCao = null;
        capNhatGiaoDien();

        String[] range = layKhoangThoiGianIso();
        String marketId = !TextUtils.isEmpty(MarketRepository.currentMarketId)
                ? MarketRepository.currentMarketId.trim()
                : null;

        ApiService api = ApiClient.get(appCtx);
        api.getAdminReportSummary(range[0], range[1], marketId, TIMEZONE_VN)
                .enqueue(new Callback<ApiModels.ItemResponse<ApiModels.AdminReportSummary>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.AdminReportSummary>> call,
                                           @NonNull Response<ApiModels.ItemResponse<ApiModels.AdminReportSummary>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;

                        if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                            chayFallbackBaoCao(appCtx, api, range[0], range[1], marketId, currentVersion, response.code());
                            return;
                        }

                        dangTaiBaoCao = false;
                        dangDungFallback = false;
                        lanCapNhatCuoi = new Date();
                        apDungSummaryTuServer(response.body().data, marketId);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.AdminReportSummary>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        chayFallbackBaoCao(appCtx, api, range[0], range[1], marketId, currentVersion, -1);
                    }
                });
    }

    private void chayFallbackBaoCao(@NonNull Context appCtx,
                                    @NonNull ApiService api,
                                    @NonNull String from,
                                    @NonNull String to,
                                    @Nullable String marketId,
                                    int currentVersion,
                                    int summaryCode) {
        final FallbackState state = new FallbackState();

        if (!TextUtils.isEmpty(MarketRepository.currentMarketId)) {
            state.marketNames.put(
                    MarketRepository.currentMarketId.trim(),
                    layTenChoTheoId(MarketRepository.currentMarketId)
            );
        }
        for (DoanhSoKhuVuc old : danhSachDoanhSoKhuVuc) {
            if (old != null && !TextUtils.isEmpty(old.marketId)) {
                state.marketNames.putIfAbsent(old.marketId.trim(), old.tenKhuVuc);
                state.marketActive.putIfAbsent(old.marketId.trim(), old.active);
            }
        }

        final Runnable tryRender = () -> {
            if (!isAdded() || currentVersion != requestVersion) return;
            if (!state.marketsDone || !state.stallsDone || !state.ordersDone || !state.revenueDone) return;

            dangTaiBaoCao = false;
            if (!state.marketsOk && !state.stallsOk && !state.ordersOk && !state.revenueOk) {
                dangDungFallback = false;
                coDuLieuHopLe = false;
                loiBaoCao = summaryCode > 0
                        ? "Không tải được báo cáo (mã " + summaryCode + ")"
                        : "Lỗi kết nối máy chủ thống kê";
                hienToastLoi(loiBaoCao);
                capNhatGiaoDien();
                return;
            }

            dangDungFallback = true;
            coDuLieuHopLe = true;
            lanCapNhatCuoi = new Date();
            loiBaoCao = summaryCode == 404
                    ? "Fallback summary 404"
                    : "Fallback thống kê";

            tongDonApi = state.tongDon;
            donHoanTatApi = state.donHoanTat;
            donDaHuyApi = state.donDaHuy;
            donDangXuLyApi = Math.max(0L, tongDonApi - donHoanTatApi - donDaHuyApi);
            tyLeHuyApi = tongDonApi == 0L ? 0.0 : (donDaHuyApi * 100.0) / tongDonApi;

            soSapHoatDongApi = state.sapHoatDong;
            soSapNgungApi = state.sapNgung;

            Map<String, Long> mergedRevenue = new LinkedHashMap<>();
            for (Map.Entry<String, Long> entry : state.revenueByMarketFromOrders.entrySet()) {
                mergedRevenue.put(entry.getKey(), Math.max(0L, entry.getValue()));
            }
            for (Map.Entry<String, Long> entry : state.revenueByMarketFromReport.entrySet()) {
                long reportRev = Math.max(0L, entry.getValue());
                if (reportRev > 0L || !mergedRevenue.containsKey(entry.getKey())) {
                    mergedRevenue.put(entry.getKey(), reportRev);
                }
            }

            danhSachDoanhSoKhuVuc.clear();
            for (Map.Entry<String, String> entry : state.marketNames.entrySet()) {
                String mId = entry.getKey();
                String name = entry.getValue();
                boolean isActive = state.marketActive.containsKey(mId) ? state.marketActive.get(mId) : true;
                long rev = mergedRevenue.containsKey(mId) ? mergedRevenue.get(mId) : 0L;
                danhSachDoanhSoKhuVuc.add(new DoanhSoKhuVuc(mId, name, isActive, rev));
            }
            for (Map.Entry<String, Long> entry : mergedRevenue.entrySet()) {
                String mId = entry.getKey();
                if (state.marketNames.containsKey(mId)) continue;
                danhSachDoanhSoKhuVuc.add(new DoanhSoKhuVuc(mId, layTenChoTheoId(mId), true, entry.getValue()));
            }

            long selectedRev = 0L;
            if (!TextUtils.isEmpty(marketId) && mergedRevenue.containsKey(marketId)) {
                selectedRev = mergedRevenue.get(marketId);
            } else {
                for (long v : mergedRevenue.values()) {
                    selectedRev += v;
                }
            }
            doanhSoHoanTatApi = selectedRev > 0L ? selectedRev : state.doanhThuTuDon;

            capNhatGiaoDien();
        };

        api.getMarkets().enqueue(new Callback<ApiModels.ListResponse<ApiModels.Market>>() {
            @Override
            public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Market>> call,
                                   @NonNull Response<ApiModels.ListResponse<ApiModels.Market>> response) {
                if (!isAdded() || currentVersion != requestVersion) return;
                state.marketsDone = true;
                if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                    state.marketsOk = true;
                    state.marketNames.clear();
                    state.marketActive.clear();
                    for (ApiModels.Market m : response.body().data) {
                        if (m == null || TextUtils.isEmpty(m.id)) continue;
                        String id = m.id.trim();
                        boolean active = TextUtils.isEmpty(m.status) || "active".equalsIgnoreCase(m.status.trim());
                        String baseName = !TextUtils.isEmpty(m.name) ? m.name.trim() : id;
                        String label = active ? baseName : (baseName + " (ngừng)");
                        state.marketNames.put(id, label);
                        state.marketActive.put(id, active);
                    }
                }
                tryRender.run();
            }

            @Override
            public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Market>> call,
                                  @NonNull Throwable t) {
                if (!isAdded() || currentVersion != requestVersion) return;
                state.marketsDone = true;
                tryRender.run();
            }
        });

        api.getStalls(marketId, null, null)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Stall>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        state.stallsDone = true;
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            state.stallsOk = true;
                            long active = 0L;
                            long inactive = 0L;
                            for (ApiModels.Stall s : response.body().data) {
                                if (s == null) continue;
                                if (!TextUtils.isEmpty(marketId) && !TextUtils.isEmpty(s.marketId)
                                        && !marketId.equals(s.marketId.trim())) {
                                    continue;
                                }
                                String st = s.status != null ? s.status.trim().toLowerCase(Locale.ROOT) : "";
                                if ("approved".equals(st) || "active".equals(st)) {
                                    active++;
                                } else if ("locked".equals(st) || "inactive".equals(st) || "rejected".equals(st)) {
                                    inactive++;
                                }
                            }
                            state.sapHoatDong = active;
                            state.sapNgung = inactive;
                        }
                        tryRender.run();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        state.stallsDone = true;
                        tryRender.run();
                    }
                });

        api.getOrders(null, null, null, null)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Order>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Order>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        state.ordersDone = true;
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            state.ordersOk = true;
                            long total = 0L;
                            long done = 0L;
                            long cancelled = 0L;
                            long revDoneSelected = 0L;
                            for (ApiModels.Order o : response.body().data) {
                                if (o == null) continue;
                                String orderMarketId = o.marketId != null ? o.marketId.trim() : "";
                                String st = o.status != null ? o.status.trim().toLowerCase(Locale.ROOT) : "";
                                boolean isDone = "delivered".equals(st) || "completed".equals(st);
                                boolean isCancelled = "cancelled".equals(st);
                                long amount = Math.max(0L, Math.round(o.totalAmount));

                                if (isDone && !TextUtils.isEmpty(orderMarketId)) {
                                    long prev = state.revenueByMarketFromOrders.containsKey(orderMarketId)
                                            ? state.revenueByMarketFromOrders.get(orderMarketId) : 0L;
                                    state.revenueByMarketFromOrders.put(orderMarketId, prev + amount);
                                }

                                if (!TextUtils.isEmpty(marketId) && !marketId.equals(orderMarketId)) {
                                    continue;
                                }
                                total++;
                                if (isDone) {
                                    done++;
                                    revDoneSelected += amount;
                                } else if (isCancelled) {
                                    cancelled++;
                                }
                            }
                            state.tongDon = total;
                            state.donHoanTat = done;
                            state.donDaHuy = cancelled;
                            state.doanhThuTuDon = revDoneSelected;
                        }
                        tryRender.run();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        state.ordersDone = true;
                        tryRender.run();
                    }
                });

        api.getMarketRevenueReport(from, to)
                .enqueue(new Callback<List<ApiModels.MarketRevenueReport>>() {
                    @Override
                    public void onResponse(@NonNull Call<List<ApiModels.MarketRevenueReport>> call,
                                           @NonNull Response<List<ApiModels.MarketRevenueReport>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        state.revenueDone = true;
                        if (response.isSuccessful() && response.body() != null) {
                            state.revenueOk = true;
                            for (ApiModels.MarketRevenueReport r : response.body()) {
                                if (r == null || TextUtils.isEmpty(r.marketId)) continue;
                                String mId = r.marketId.trim();
                                long prev = state.revenueByMarketFromReport.containsKey(mId)
                                        ? state.revenueByMarketFromReport.get(mId) : 0L;
                                state.revenueByMarketFromReport.put(mId, prev + Math.max(0L, Math.round(r.totalRevenue)));
                            }
                        }
                        tryRender.run();
                    }

                    @Override
                    public void onFailure(@NonNull Call<List<ApiModels.MarketRevenueReport>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        state.revenueDone = true;
                        tryRender.run();
                    }
                });
    }

    private String layTenChoTheoId(@Nullable String marketId) {
        if (TextUtils.isEmpty(marketId)) return "Chợ";
        String id = marketId.trim();
        if (!TextUtils.isEmpty(MarketRepository.currentMarketId)
                && id.equals(MarketRepository.currentMarketId.trim())
                && !TextUtils.isEmpty(MarketRepository.currentMarketName)) {
            return MarketRepository.currentMarketName.trim();
        }
        return id;
    }

    private static class FallbackState {
        boolean marketsDone = false;
        boolean stallsDone = false;
        boolean ordersDone = false;
        boolean revenueDone = false;

        boolean marketsOk = false;
        boolean stallsOk = false;
        boolean ordersOk = false;
        boolean revenueOk = false;

        long sapHoatDong = 0L;
        long sapNgung = 0L;
        long tongDon = 0L;
        long donHoanTat = 0L;
        long donDaHuy = 0L;
        long doanhThuTuDon = 0L;

        final Map<String, String> marketNames = new LinkedHashMap<>();
        final Map<String, Boolean> marketActive = new LinkedHashMap<>();
        final Map<String, Long> revenueByMarketFromOrders = new LinkedHashMap<>();
        final Map<String, Long> revenueByMarketFromReport = new LinkedHashMap<>();
    }

    private void apDungSummaryTuServer(@NonNull ApiModels.AdminReportSummary data,
                                       @Nullable String selectedMarketId) {
        coDuLieuHopLe = true;
        dangDungFallback = false;
        loiBaoCao = null;

        tongDonApi = Math.max(0L, data.totalOrders);
        donHoanTatApi = Math.max(0L, data.completedOrders);
        donDaHuyApi = Math.max(0L, data.cancelledOrders);
        donDangXuLyApi = Math.max(0L, tongDonApi - donHoanTatApi - donDaHuyApi);
        doanhSoHoanTatApi = Math.max(0L, Math.round(data.completedRevenue));
        soSapHoatDongApi = Math.max(0L, data.totalActiveStalls);
        tyLeHuyApi = tongDonApi == 0L ? 0.0 : data.cancelRate;

        long inactiveMarkets = 0L;
        danhSachDoanhSoKhuVuc.clear();
        if (data.markets != null) {
            for (ApiModels.MarketStatItem m : data.markets) {
                if (m == null) continue;
                boolean isActive = TextUtils.isEmpty(m.marketStatus)
                        || "active".equalsIgnoreCase(m.marketStatus.trim());
                if (!isActive) inactiveMarkets++;
                String baseName = !TextUtils.isEmpty(m.marketName) ? m.marketName.trim() : m.marketId;
                String label = isActive ? baseName : (baseName + " (ngừng)");
                danhSachDoanhSoKhuVuc.add(new DoanhSoKhuVuc(
                        m.marketId != null ? m.marketId.trim() : "",
                        label,
                        isActive,
                        Math.max(0L, Math.round(m.completedRevenue))
                ));
            }
        }
        soSapNgungApi = inactiveMarkets;

        if (!TextUtils.isEmpty(selectedMarketId) && danhSachDoanhSoKhuVuc.isEmpty() && doanhSoHoanTatApi > 0L) {
            String tenCho = !TextUtils.isEmpty(MarketRepository.currentMarketName)
                    ? MarketRepository.currentMarketName.trim()
                    : selectedMarketId;
            danhSachDoanhSoKhuVuc.add(new DoanhSoKhuVuc(selectedMarketId, tenCho, true, doanhSoHoanTatApi));
        }

        capNhatGiaoDien();
    }

    private void hienToastLoi(String msg) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null) return;
        Toast.makeText(ctx, msg, Toast.LENGTH_SHORT).show();
    }

    private String dinhDangNhanCapNhatTheoNgay() {
        Date ref = lanCapNhatCuoi != null ? lanCapNhatCuoi : new Date();
        SimpleDateFormat fmt = new SimpleDateFormat("dd/MM/yyyy · HH:mm", Locale.getDefault());
        fmt.setTimeZone(TimeZone.getTimeZone(TIMEZONE_VN));
        return "Cập nhật " + fmt.format(ref);
    }

    private void capNhatGiaoDien() {
        if (!isAdded() || tvTieuDeBaoCao == null) return;

        String currentMarketId = MarketRepository.currentMarketId;
        String tenCho = TextUtils.isEmpty(MarketRepository.currentMarketName)
                ? "Tất cả chợ" : MarketRepository.currentMarketName.trim();

        tvTieuDeBaoCao.setText("Báo cáo - " + tenCho);
        if (tvTieuDeBieuDoTron != null) {
            tvTieuDeBieuDoTron.setText("Trạng thái đơn hàng");
        }

        float chartAlpha = dangTaiBaoCao ? 0.5f : 1.0f;
        if (containerBieuDoTron != null) containerBieuDoTron.setAlpha(chartAlpha);
        if (containerBieuDoKhuVuc != null) containerBieuDoKhuVuc.setAlpha(chartAlpha);

        if (tvTongQuanBaoCao != null) {
            if (dangTaiBaoCao) {
                tvTongQuanBaoCao.setText("Đang tải thống kê...");
            } else if (coDuLieuHopLe || dangDungFallback) {
                tvTongQuanBaoCao.setText(dinhDangNhanCapNhatTheoNgay());
            } else if (!TextUtils.isEmpty(loiBaoCao)) {
                tvTongQuanBaoCao.setText(loiBaoCao);
            } else {
                tvTongQuanBaoCao.setText(dinhDangNhanCapNhatTheoNgay());
            }
        }

        if (tvBcGianHangHoatDong != null) tvBcGianHangHoatDong.setText(String.valueOf(soSapHoatDongApi));
        if (tvBcGianHangNgung != null) tvBcGianHangNgung.setText(String.valueOf(soSapNgungApi));
        if (tvHoatDongSoLuong != null) tvHoatDongSoLuong.setText(soSapHoatDongApi + " sạp hàng");
        if (tvTamNgungSoLuong != null) tvTamNgungSoLuong.setText(soSapNgungApi + " sạp hàng");

        if (tvBcTongDonHang != null) tvBcTongDonHang.setText(String.valueOf(tongDonApi));

        double ptHoanTat = tongDonApi == 0L ? 0.0 : (donHoanTatApi * 100.0) / tongDonApi;
        double ptDangXuLy = tongDonApi == 0L ? 0.0 : (donDangXuLyApi * 100.0) / tongDonApi;
        double ptHuy = tongDonApi == 0L ? 0.0 : tyLeHuyApi;

        if (tvBcTyLeDonHuy != null) tvBcTyLeDonHuy.setText(String.format(Locale.US, "%.1f%%", ptHuy));
        if (tvDonHoanTat != null) tvDonHoanTat.setText(String.format(Locale.US, "%d đơn (%.1f%%)", donHoanTatApi, ptHoanTat));
        if (tvDonDangXuLy != null) tvDonDangXuLy.setText(String.format(Locale.US, "%d đơn (%.1f%%)", donDangXuLyApi, ptDangXuLy));
        if (tvDonDaHuy != null) tvDonDaHuy.setText(String.format(Locale.US, "%d đơn (%.1f%%)", donDaHuyApi, ptHuy));
        if (tvChiTietTrangThaiDon != null) {
            tvChiTietTrangThaiDon.setText("Hoàn tất: " + donHoanTatApi
                    + " · Đang xử lý: " + donDangXuLyApi
                    + " · Đã hủy: " + donDaHuyApi);
        }

        if (bieuDoTronView != null) {
            bieuDoTronView.setData(donHoanTatApi, donDangXuLyApi, donDaHuyApi);
        }

        Map<String, BarItem> mapBars = new LinkedHashMap<>();
        for (DoanhSoKhuVuc item : danhSachDoanhSoKhuVuc) {
            if (item == null) continue;
            String kv = TextUtils.isEmpty(item.tenKhuVuc) ? "Chợ" : item.tenKhuVuc;
            boolean isSelected = !TextUtils.isEmpty(currentMarketId) && currentMarketId.equals(item.marketId);
            mapBars.put(kv, new BarItem(kv, item.doanhSo, isSelected));
        }

        List<BarItem> bars = new ArrayList<>(mapBars.values());
        NumberFormat nf = NumberFormat.getInstance(new Locale("vi", "VN"));
        StringBuilder sb = new StringBuilder();
        for (BarItem bar : bars) {
            if (sb.length() > 0) sb.append("\n");
            sb.append(bar.selected ? "▶ " : "• ")
                    .append(bar.label)
                    .append(": ")
                    .append(nf.format(bar.value))
                    .append(" đ");
        }

        if (tvChiTietDoanhSoKhuVuc != null) {
            if (sb.length() == 0) {
                tvChiTietDoanhSoKhuVuc.setText(coDuLieuHopLe
                        ? "Chưa có dữ liệu doanh số trong kỳ này"
                        : "Chưa có dữ liệu doanh số");
            } else {
                tvChiTietDoanhSoKhuVuc.setText(sb.toString());
            }
        }

        if (bieuDoView != null) {
            bieuDoView.setData(bars);
        }
    }

    private static class BarItem {
        final String label;
        final long value;
        final boolean selected;

        BarItem(String label, long value, boolean selected) {
            this.label = label;
            this.value = value;
            this.selected = selected;
        }
    }

    private static class BieuDoTronView extends View {
        private long hoanTat = 0L;
        private long dangXuLy = 0L;
        private long daHuy = 0L;

        private final Paint arcPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint holePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint centerNumberPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint centerSubPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF oval = new RectF();

        BieuDoTronView(Context context) {
            super(context);
            arcPaint.setStyle(Paint.Style.FILL);
            holePaint.setStyle(Paint.Style.FILL);
            holePaint.setColor(Color.WHITE);

            centerNumberPaint.setColor(Color.parseColor("#0F172A"));
            centerNumberPaint.setTextSize(36f);
            centerNumberPaint.setFakeBoldText(true);
            centerNumberPaint.setTextAlign(Paint.Align.CENTER);

            centerSubPaint.setColor(Color.parseColor("#64748B"));
            centerSubPaint.setTextSize(20f);
            centerSubPaint.setTextAlign(Paint.Align.CENTER);
        }

        void setData(long hoanTat, long dangXuLy, long daHuy) {
            this.hoanTat = Math.max(0L, hoanTat);
            this.dangXuLy = Math.max(0L, dangXuLy);
            this.daHuy = Math.max(0L, daHuy);
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            int width = getWidth();
            int height = getHeight();
            if (width <= 0 || height <= 0) return;

            float size = Math.min(width, height) - 16f;
            float cx = width / 2f;
            float cy = height / 2f;
            float radius = size / 2f;
            oval.set(cx - radius, cy - radius, cx + radius, cy + radius);

            long tong = hoanTat + dangXuLy + daHuy;
            if (tong <= 0) {
                arcPaint.setColor(Color.parseColor("#E2E8F0"));
                canvas.drawArc(oval, 0f, 360f, true, arcPaint);
                canvas.drawCircle(cx, cy, radius * 0.60f, holePaint);
                canvas.drawText("0", cx, cy + 4f, centerNumberPaint);
                canvas.drawText("Đơn hàng", cx, cy + 28f, centerSubPaint);
                return;
            }

            float startAngle = -90f;
            if (hoanTat > 0) {
                float sweep = (hoanTat * 360f) / tong;
                arcPaint.setColor(Color.parseColor("#16A34A"));
                canvas.drawArc(oval, startAngle, sweep, true, arcPaint);
                startAngle += sweep;
            }
            if (dangXuLy > 0) {
                float sweep = (dangXuLy * 360f) / tong;
                arcPaint.setColor(Color.parseColor("#2563EB"));
                canvas.drawArc(oval, startAngle, sweep, true, arcPaint);
                startAngle += sweep;
            }
            if (daHuy > 0) {
                float sweep = (daHuy * 360f) / tong;
                arcPaint.setColor(Color.parseColor("#DC2626"));
                canvas.drawArc(oval, startAngle, sweep, true, arcPaint);
            }

            canvas.drawCircle(cx, cy, radius * 0.60f, holePaint);
            canvas.drawText(String.valueOf(tong), cx, cy + 4f, centerNumberPaint);
            canvas.drawText("Đơn hàng", cx, cy + 28f, centerSubPaint);
        }
    }

    private static class BieuDoDoanhSoView extends View {
        private final List<BarItem> items = new ArrayList<>();
        private final Paint activeBarPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint normalBarPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint axisPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint gridPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint boldTextPaint = new Paint(Paint.ANTI_ALIAS_FLAG);

        BieuDoDoanhSoView(Context context) {
            super(context);
            activeBarPaint.setColor(Color.parseColor("#16A34A"));
            normalBarPaint.setColor(Color.parseColor("#86EFAC"));

            axisPaint.setColor(Color.parseColor("#CBD5E1"));
            axisPaint.setStrokeWidth(2.5f);

            gridPaint.setColor(Color.parseColor("#E2E8F0"));
            gridPaint.setStrokeWidth(1.5f);

            textPaint.setColor(Color.parseColor("#475569"));
            textPaint.setTextSize(24f);
            textPaint.setTextAlign(Paint.Align.CENTER);

            boldTextPaint.setColor(Color.parseColor("#0F172A"));
            boldTextPaint.setTextSize(24f);
            boldTextPaint.setFakeBoldText(true);
            boldTextPaint.setTextAlign(Paint.Align.CENTER);
        }

        void setData(List<BarItem> newItems) {
            items.clear();
            if (newItems != null) {
                items.addAll(newItems);
            }
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            int width = getWidth();
            int height = getHeight();
            if (width <= 0 || height <= 0) return;

            float leftPad = 24f;
            float rightPad = 24f;
            float bottomAxisY = height - 48f;
            float topAreaY = 42f;
            float usableHeight = bottomAxisY - topAreaY;

            canvas.drawLine(leftPad, topAreaY, width - rightPad, topAreaY, gridPaint);
            canvas.drawLine(leftPad, topAreaY + usableHeight * 0.5f, width - rightPad, topAreaY + usableHeight * 0.5f, gridPaint);
            canvas.drawLine(leftPad, bottomAxisY, width - rightPad, bottomAxisY, axisPaint);

            if (items.isEmpty()) {
                canvas.drawText("Chưa có dữ liệu biểu đồ", width / 2f, height / 2f, textPaint);
                return;
            }

            long maxVal = 1L;
            for (BarItem item : items) {
                if (item.value > maxVal) maxVal = item.value;
            }

            int count = items.size();
            float usableWidth = width - leftPad - rightPad;
            float slotWidth = usableWidth / count;
            float barWidth = Math.min(slotWidth * 0.54f, 88f);

            for (int i = 0; i < count; i++) {
                BarItem item = items.get(i);
                float centerX = leftPad + slotWidth * i + slotWidth / 2f;
                float ratio = item.value <= 0 ? 0.02f : (float) item.value / (float) maxVal;
                float barHeight = Math.max(6f, ratio * usableHeight);
                float left = centerX - barWidth / 2f;
                float top = bottomAxisY - barHeight;

                RectF rect = new RectF(left, top, centerX + barWidth / 2f, bottomAxisY);
                canvas.drawRoundRect(rect, 10f, 10f, item.selected ? activeBarPaint : normalBarPaint);

                String valueLabel = dinhDangGiaTri(item.value);
                canvas.drawText(valueLabel, centerX, top - 10f, item.selected ? boldTextPaint : textPaint);

                String shortLabel = catNhanVuaKhung(item.label, slotWidth - 10f);
                canvas.drawText(shortLabel, centerX, height - 14f, item.selected ? boldTextPaint : textPaint);
            }
        }

        private String dinhDangGiaTri(long value) {
            if (value >= 1_000_000L) {
                return String.format(Locale.US, "%.1fM", value / 1_000_000.0);
            }
            NumberFormat nf = NumberFormat.getInstance(new Locale("vi", "VN"));
            return nf.format(Math.round(value / 1000.0)) + "k";
        }

        private String catNhanVuaKhung(String raw, float maxWidth) {
            if (TextUtils.isEmpty(raw)) return "";
            if (textPaint.measureText(raw) <= maxWidth) return raw;
            String ellipsis = "…";
            int end = raw.length();
            while (end > 1 && textPaint.measureText(raw.substring(0, end) + ellipsis) > maxWidth) {
                end--;
            }
            return raw.substring(0, end) + ellipsis;
        }
    }
}