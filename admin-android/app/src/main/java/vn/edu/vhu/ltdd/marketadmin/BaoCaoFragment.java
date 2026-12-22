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
import android.widget.FrameLayout;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;

import java.text.NumberFormat;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class BaoCaoFragment extends Fragment {

    private TextView tvTieuDeBaoCao;
    private TextView tvTongQuanBaoCao;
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

    public static final List<GianHangThongKe> danhSachGianHang = new ArrayList<>();
    public static final List<DoanhSoKhuVuc> danhSachDoanhSoKhuVuc = new ArrayList<>();

    private int soGianHangHoatDongApi = 0;
    private int soGianHangNgungApi = 0;
    private long tongDonApi = 0L;
    private long soDonHoanTatApi = 0L;
    private long soDonDangXuLyApi = 0L;
    private long soDonHuyApi = 0L;
    private long doanhSoChoHienTaiApi = 0L;

    private int requestVersion = 0;

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuBaoCao();

    public static class GianHangThongKe {
        public final String marketId;
        public final String khuVuc;
        public final String trangThaiDuyet;

        public GianHangThongKe(String marketId, String khuVuc, String trangThaiDuyet) {
            this.marketId = marketId;
            this.khuVuc = khuVuc;
            this.trangThaiDuyet = trangThaiDuyet;
        }
    }

    public static class DoanhSoKhuVuc {
        public final String marketId;
        public final String tenKhuVuc;
        public long doanhSo;

        public DoanhSoKhuVuc(String marketId, String tenKhuVuc, long doanhSo) {
            this.marketId = marketId;
            this.tenKhuVuc = tenKhuVuc;
            this.doanhSo = doanhSo;
        }
    }

    public static void capNhatDanhSachGianHang(List<GianHangThongKe> items) {
        danhSachGianHang.clear();
        if (items != null) {
            danhSachGianHang.addAll(items);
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

        if (getContext() != null) {
            if (containerBieuDoTron != null) {
                bieuDoTronView = new BieuDoTronView(getContext());
                containerBieuDoTron.removeAllViews();
                containerBieuDoTron.addView(bieuDoTronView, new FrameLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT));
            }

            if (containerBieuDoKhuVuc != null) {
                bieuDoView = new BieuDoDoanhSoView(getContext());
                containerBieuDoKhuVuc.removeAllViews();
                containerBieuDoKhuVuc.addView(bieuDoView, new FrameLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT));
            }
        }

        capNhatBaoCao();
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
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    private void taiDuLieuBaoCao() {
        final int currentVersion = ++requestVersion;
        soGianHangHoatDongApi = 0;
        soGianHangNgungApi = 0;
        tongDonApi = 0L;
        soDonHoanTatApi = 0L;
        soDonDangXuLyApi = 0L;
        soDonHuyApi = 0L;
        doanhSoChoHienTaiApi = 0L;
        danhSachDoanhSoKhuVuc.clear();
        capNhatBaoCao();

        if (getContext() == null) return;

        final String currentMarketId = !TextUtils.isEmpty(MarketRepository.currentMarketId)
                ? MarketRepository.currentMarketId.trim()
                : null;
        final String tenChoHienTai = !TextUtils.isEmpty(MarketRepository.currentMarketName)
                ? MarketRepository.currentMarketName.trim()
                : "Tất cả chợ";

        ApiClient.get(getContext()).getStalls(currentMarketId, null, null)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            int demApproved = 0;
                            int demNgung = 0;
                            List<GianHangThongKe> listTam = new ArrayList<>();
                            for (ApiModels.Stall s : response.body().data) {
                                String status = s.status != null ? s.status.trim().toLowerCase(Locale.ROOT) : "";
                                String trangThaiDuyet = "approved".equals(status)
                                        ? "DA_DUYET"
                                        : status.toUpperCase(Locale.ROOT);
                                if ("approved".equals(status) || "active".equals(status)) {
                                    demApproved++;
                                } else if ("locked".equals(status) || "suspended".equals(status) || "inactive".equals(status)) {
                                    demNgung++;
                                }
                                listTam.add(new GianHangThongKe(
                                        s.marketId != null ? s.marketId : "",
                                        s.areaId != null ? s.areaId : "",
                                        trangThaiDuyet
                                ));
                            }
                            soGianHangHoatDongApi = demApproved;
                            soGianHangNgungApi = demNgung;
                            capNhatDanhSachGianHang(listTam);
                            capNhatBaoCao();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        Toast.makeText(getContext(),
                                "Không tải được danh sách sạp hàng",
                                Toast.LENGTH_SHORT).show();
                    }
                });

        ApiClient.get(getContext()).getOrders(null, null, null, currentMarketId)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Order>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            long tong = 0L;
                            long hoanTat = 0L;
                            long dangXuLy = 0L;
                            long huy = 0L;
                            long doanhSo = 0L;

                            for (ApiModels.Order o : response.body().data) {
                                tong++;
                                String status = o.status != null ? o.status.trim().toLowerCase(Locale.ROOT) : "";
                                if ("completed".equals(status)) {
                                    hoanTat++;
                                    doanhSo += Math.round(o.totalAmount);
                                } else if ("cancelled".equals(status)) {
                                    huy++;
                                } else {
                                    dangXuLy++;
                                    doanhSo += Math.round(o.totalAmount);
                                }
                            }

                            tongDonApi = tong;
                            soDonHoanTatApi = hoanTat;
                            soDonDangXuLyApi = dangXuLy;
                            soDonHuyApi = huy;
                            doanhSoChoHienTaiApi = doanhSo;
                            capNhatBaoCao();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        Toast.makeText(getContext(),
                                "Không tải được danh sách đơn hàng",
                                Toast.LENGTH_SHORT).show();
                    }
                });

        ApiClient.get(getContext()).getMarkets()
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Market>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Market>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                            return;
                        }

                        List<ApiModels.Market> markets = response.body().data;
                        if (markets.isEmpty()) return;

                        final Map<String, DoanhSoKhuVuc> mapCho = new LinkedHashMap<>();
                        for (ApiModels.Market m : markets) {
                            String id = m.id != null ? m.id.trim() : "";
                            String ten = !TextUtils.isEmpty(m.name) ? m.name.trim() : id;
                            long doanhSoKhoiTao = (!TextUtils.isEmpty(currentMarketId) && currentMarketId.equals(id))
                                    ? doanhSoChoHienTaiApi : 0L;
                            mapCho.put(id, new DoanhSoKhuVuc(id, ten, doanhSoKhoiTao));
                        }
                        dongBoDanhSachDoanhSo(mapCho);
                        capNhatBaoCao();

                        for (ApiModels.Market m : markets) {
                            final String marketId = m.id != null ? m.id.trim() : "";
                            if (TextUtils.isEmpty(marketId)) continue;

                            ApiClient.get(getContext()).getOrders(null, null, null, marketId)
                                    .enqueue(new Callback<>() {
                                        @Override
                                        public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                                               @NonNull Response<ApiModels.ListResponse<ApiModels.Order>> res) {
                                            if (!isAdded() || currentVersion != requestVersion) return;
                                            long tongDoanhSo = 0L;
                                            if (res.isSuccessful() && res.body() != null && res.body().data != null) {
                                                for (ApiModels.Order o : res.body().data) {
                                                    String status = o.status != null ? o.status.trim().toLowerCase(Locale.ROOT) : "";
                                                    if (!"cancelled".equals(status)) {
                                                        tongDoanhSo += Math.round(o.totalAmount);
                                                    }
                                                }
                                            }
                                            DoanhSoKhuVuc item = mapCho.get(marketId);
                                            if (item != null) {
                                                item.doanhSo = tongDoanhSo;
                                            }
                                            if (marketId.equals(currentMarketId)) {
                                                doanhSoChoHienTaiApi = tongDoanhSo;
                                            }
                                            dongBoDanhSachDoanhSo(mapCho);
                                            capNhatBaoCao();
                                        }

                                        @Override
                                        public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                                              @NonNull Throwable t) {
                                        }
                                    });
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Market>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        danhSachDoanhSoKhuVuc.clear();
                        if (doanhSoChoHienTaiApi > 0) {
                            danhSachDoanhSoKhuVuc.add(new DoanhSoKhuVuc(
                                    currentMarketId != null ? currentMarketId : "",
                                    tenChoHienTai,
                                    doanhSoChoHienTaiApi
                            ));
                        }
                        capNhatBaoCao();
                    }
                });
    }

    private void dongBoDanhSachDoanhSo(Map<String, DoanhSoKhuVuc> mapCho) {
        danhSachDoanhSoKhuVuc.clear();
        danhSachDoanhSoKhuVuc.addAll(mapCho.values());
    }

    private void capNhatBaoCao() {
        if (tvTieuDeBaoCao == null) return;

        String currentMarketId = MarketRepository.currentMarketId;
        String tenCho = TextUtils.isEmpty(MarketRepository.currentMarketName)
                ? "Tất cả chợ" : MarketRepository.currentMarketName.trim();

        tvTieuDeBaoCao.setText("Báo cáo - " + tenCho);
        if (tvTieuDeBieuDoTron != null) {
            tvTieuDeBieuDoTron.setText("Trạng thái đơn hàng");
        }

        SimpleDateFormat sdf = new SimpleDateFormat("dd/MM/yyyy HH:mm", Locale.getDefault());
        tvTongQuanBaoCao.setText("Cập nhật lúc: " + sdf.format(new Date()));

        int soGianHangHoatDong = soGianHangHoatDongApi;
        int soGianHangNgung = soGianHangNgungApi;
        if (soGianHangHoatDong == 0 && soGianHangNgung == 0 && !danhSachGianHang.isEmpty()) {
            for (GianHangThongKe gh : danhSachGianHang) {
                if (thuocChoHienTai(gh.marketId, currentMarketId)) {
                    if ("DA_DUYET".equals(gh.trangThaiDuyet)) {
                        soGianHangHoatDong++;
                    } else if ("LOCKED".equals(gh.trangThaiDuyet) || "SUSPENDED".equals(gh.trangThaiDuyet)) {
                        soGianHangNgung++;
                    }
                }
            }
        }

        tvBcGianHangHoatDong.setText(String.valueOf(soGianHangHoatDong));
        if (tvBcGianHangNgung != null) {
            tvBcGianHangNgung.setText(String.valueOf(soGianHangNgung));
        }
        if (tvHoatDongSoLuong != null) {
            tvHoatDongSoLuong.setText(soGianHangHoatDong + " sạp hàng");
        }
        if (tvTamNgungSoLuong != null) {
            tvTamNgungSoLuong.setText(soGianHangNgung + " sạp hàng");
        }

        long tongDon = tongDonApi;
        long hoanTat = soDonHoanTatApi;
        long dangXuLy = soDonDangXuLyApi;
        long soDonHuy = soDonHuyApi;
        long doanhSoChoFallback = doanhSoChoHienTaiApi;

        if (tongDon == 0 && !DonDiChoFragment.tatCaDonDiCho.isEmpty()) {
            doanhSoChoFallback = 0L;
            hoanTat = 0L;
            dangXuLy = 0L;
            soDonHuy = 0L;
            for (DonDiChoFragment.DonDiCho don : DonDiChoFragment.tatCaDonDiCho) {
                if (thuocChoHienTai(don.marketId, currentMarketId)) {
                    tongDon++;
                    if ("completed".equals(don.trangThai)) {
                        hoanTat++;
                        doanhSoChoFallback += don.tongTien;
                    } else if ("cancelled".equals(don.trangThai)) {
                        soDonHuy++;
                    } else {
                        dangXuLy++;
                        doanhSoChoFallback += don.tongTien;
                    }
                }
            }
        }

        if (tvBcTongDonHang != null) {
            tvBcTongDonHang.setText(String.valueOf(tongDon));
        }

        double tyLeHuy = tongDon == 0 ? 0.0 : (soDonHuy * 100.0) / tongDon;
        double ptHoanTat = tongDon == 0 ? 0.0 : (hoanTat * 100.0) / tongDon;
        double ptDangXuLy = tongDon == 0 ? 0.0 : (dangXuLy * 100.0) / tongDon;

        tvBcTyLeDonHuy.setText(String.format(Locale.US, "%.1f%%", tyLeHuy));

        if (tvDonHoanTat != null) {
            tvDonHoanTat.setText(String.format(Locale.US, "%d đơn (%.1f%%)", hoanTat, ptHoanTat));
        }
        if (tvDonDangXuLy != null) {
            tvDonDangXuLy.setText(String.format(Locale.US, "%d đơn (%.1f%%)", dangXuLy, ptDangXuLy));
        }
        if (tvDonDaHuy != null) {
            tvDonDaHuy.setText(String.format(Locale.US, "%d đơn (%.1f%%)", soDonHuy, tyLeHuy));
        }

        if (bieuDoTronView != null) {
            bieuDoTronView.setData(hoanTat, dangXuLy, soDonHuy);
        }

        Map<String, BarItem> mapBars = new LinkedHashMap<>();
        for (DoanhSoKhuVuc item : danhSachDoanhSoKhuVuc) {
            String kv = TextUtils.isEmpty(item.tenKhuVuc) ? "Chợ" : item.tenKhuVuc;
            boolean isSelected = !TextUtils.isEmpty(currentMarketId) && currentMarketId.equals(item.marketId);
            mapBars.put(kv, new BarItem(kv, item.doanhSo, isSelected));
        }

        if (mapBars.isEmpty() && doanhSoChoFallback > 0) {
            mapBars.put(tenCho, new BarItem(tenCho, doanhSoChoFallback, true));
        }

        List<BarItem> bars = new ArrayList<>(mapBars.values());
        StringBuilder sb = new StringBuilder();
        NumberFormat nf = NumberFormat.getInstance(new Locale("vi", "VN"));

        for (BarItem bar : bars) {
            if (sb.length() > 0) sb.append("\n");
            sb.append(bar.selected ? "▶ " : "• ")
                    .append(bar.label)
                    .append(": ")
                    .append(nf.format(bar.value))
                    .append(" đ");
        }

        if (sb.length() == 0) {
            tvChiTietDoanhSoKhuVuc.setText("Chưa có dữ liệu doanh số");
        } else {
            tvChiTietDoanhSoKhuVuc.setText(sb.toString());
        }

        if (bieuDoView != null) {
            bieuDoView.setData(bars);
        }
    }

    private static boolean thuocChoHienTai(String itemMarketId, String currentMarketId) {
        return TextUtils.isEmpty(currentMarketId)
                || TextUtils.isEmpty(itemMarketId)
                || currentMarketId.equals(itemMarketId);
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