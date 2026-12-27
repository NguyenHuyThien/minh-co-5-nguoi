package vn.edu.vhu.ltdd.marketadmin;

import android.content.Context;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.TextUtils;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewParent;
import android.widget.Spinner;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;

import com.google.android.material.card.MaterialCardView;

import java.text.SimpleDateFormat;
import java.util.Collections;
import java.util.Date;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TimeZone;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class TrangChuFragment extends Fragment {

    private static final int PRODUCT_PAGE_SIZE = 100;
    private static final String TIMEZONE_VN = "Asia/Ho_Chi_Minh";

    private TextView tvTenChoTrangChu;
    private TextView tvKpiSapHoatDong;
    private TextView tvKpiDoanhThuHomNay;
    private TextView tvThongKeNhanhCho;
    private TextView btnXemThemDichVu;
    private View layoutDichVuMoRong;

    private TextView tvBadgeHoSoChoDuyet;
    private TextView tvBadgeMatHangChoDuyet;
    private TextView tvBadgeDonDoiGan;
    private TextView tvBadgeKhieuNaiCanXuLy;

    private final Set<String> activeMarketIds = new HashSet<>();
    private final Map<String, String> orderMarketMapLocal = new HashMap<>();
    private int kpiRequestVersion = 0;

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> capNhatThongTinChoVaKpi();

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_trang_chu, container, false);

        anhXaView(view);
        ganSuKienDieuHuong(view);
        ganToggleXemThem();
        capNhatTenChoHienThi();

        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        capNhatThongTinChoVaKpi();
    }

    @Override
    public void onStop() {
        super.onStop();
        kpiRequestVersion++;
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    @Override
    public void onDestroyView() {
        super.onDestroyView();
        kpiRequestVersion++;
        orderMarketMapLocal.clear();
        tvTenChoTrangChu = null;
        tvKpiSapHoatDong = null;
        tvKpiDoanhThuHomNay = null;
        tvThongKeNhanhCho = null;
        btnXemThemDichVu = null;
        layoutDichVuMoRong = null;
        tvBadgeHoSoChoDuyet = null;
        tvBadgeMatHangChoDuyet = null;
        tvBadgeDonDoiGan = null;
        tvBadgeKhieuNaiCanXuLy = null;
    }

    public void reloadTuServer() {
        capNhatThongTinChoVaKpi();
    }

    public void capNhatTenChoHienThi() {
        if (tvTenChoTrangChu == null) return;

        String marketName = MarketRepository.currentMarketName;
        if (marketName == null || marketName.trim().isEmpty()) {
            if (getActivity() != null) {
                Spinner sp = getActivity().findViewById(R.id.spMainChonCho);
                if (sp != null && sp.getSelectedItem() != null) {
                    marketName = sp.getSelectedItem().toString();
                }
            }
        }

        tvTenChoTrangChu.setText(
                (marketName != null && !marketName.trim().isEmpty())
                        ? marketName
                        : "Đang tải chợ..."
        );
    }

    private void anhXaView(View view) {
        tvTenChoTrangChu = view.findViewById(R.id.tvTenChoTrangChu);
        tvKpiSapHoatDong = view.findViewById(R.id.tvKpiSapHoatDong);
        tvKpiDoanhThuHomNay = view.findViewById(R.id.tvKpiDoanhThuHomNay);
        tvThongKeNhanhCho = view.findViewById(R.id.tvThongKeNhanhCho);
        btnXemThemDichVu = view.findViewById(R.id.btnXemThemDichVu);
        layoutDichVuMoRong = view.findViewById(R.id.layoutDichVuMoRong);

        tvBadgeHoSoChoDuyet = view.findViewById(R.id.tvBadgeHoSoChoDuyet);
        tvBadgeMatHangChoDuyet = view.findViewById(R.id.tvBadgeMatHangChoDuyet);
        tvBadgeDonDoiGan = view.findViewById(R.id.tvBadgeDonDoiGan);
        tvBadgeKhieuNaiCanXuLy = view.findViewById(R.id.tvBadgeKhieuNaiCanXuLy);
    }

    private void ganSuKienDieuHuong(View view) {
        moManKhiBam(view, R.id.cardSoDoCho, new SoDoChoFragment(), "Quản lý sơ đồ chợ");
        moManKhiBam(view, R.id.cardDuyetGianHang, KiemDuyetFragment.newInstance(0), "Kiểm duyệt");
        moManKhiBam(view, R.id.cardTieuThuong, new TieuThuongFragment(), "Quản lý tiểu thương");
        moManKhiBam(view, R.id.cardDuyetMatHang, KiemDuyetFragment.newInstance(1), "Kiểm duyệt");
        moManKhiBam(view, R.id.cardDonDiCho, new DonDiChoFragment(), "Theo dõi đơn đi chợ hộ");
        moManKhiBam(view, R.id.cardKhieuNai, new KhieuNaiFragment(), "Xử lý khiếu nại");
        moManKhiBam(view, R.id.cardBaoCao, new BaoCaoFragment(), "Báo cáo thống kê");

        moManKhiBam(view, R.id.rowHoSoChoDuyet, KiemDuyetFragment.newInstance(0), "Kiểm duyệt");
        moManKhiBam(view, R.id.rowMatHangChoDuyet, KiemDuyetFragment.newInstance(1), "Kiểm duyệt");
        moManKhiBam(view, R.id.rowDonDoiGan, new DonDiChoFragment(), "Theo dõi đơn đi chợ hộ");
        moManKhiBam(view, R.id.rowKhieuNaiCanXuLy, new KhieuNaiFragment(), "Xử lý khiếu nại");
    }

    private void moManKhiBam(View root, int id, Fragment fragment, String title) {
        View target = root.findViewById(id);
        if (target == null) return;
        target.setOnClickListener(v -> {
            if (getActivity() instanceof MainActivity) {
                ((MainActivity) getActivity()).moFragmentCon(fragment, title);
            }
        });
    }

    private void ganToggleXemThem() {
        if (layoutDichVuMoRong == null || btnXemThemDichVu == null) return;

        layoutDichVuMoRong.setVisibility(View.GONE);
        btnXemThemDichVu.setText("Xem thêm");

        btnXemThemDichVu.setOnClickListener(v -> {
            boolean dangAn = layoutDichVuMoRong.getVisibility() != View.VISIBLE;
            layoutDichVuMoRong.setVisibility(dangAn ? View.VISIBLE : View.GONE);
            btnXemThemDichVu.setText(dangAn ? "Thu gọn" : "Xem thêm");
        });
    }

    private boolean laChoDangHoatDong(@Nullable String marketId) {
        if (TextUtils.isEmpty(marketId)) return false;
        return activeMarketIds.contains(marketId.trim());
    }

    private static String layNgayHomNayVN() {
        SimpleDateFormat sdf = new SimpleDateFormat("yyyy-MM-dd", Locale.ROOT);
        sdf.setTimeZone(TimeZone.getTimeZone(TIMEZONE_VN));
        return sdf.format(new Date());
    }

    private static boolean laThoiGianHomNayVN(@Nullable String rawIso, String homNayVN) {
        if (TextUtils.isEmpty(rawIso)) return false;
        String s = rawIso.trim();
        String[] patterns = {
                "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",
                "yyyy-MM-dd'T'HH:mm:ss'Z'",
                "yyyy-MM-dd'T'HH:mm:ssXXX",
                "yyyy-MM-dd HH:mm:ss",
                "yyyy-MM-dd"
        };
        for (String p : patterns) {
            try {
                SimpleDateFormat in = new SimpleDateFormat(p, Locale.US);
                if (p.endsWith("'Z'")) {
                    in.setTimeZone(TimeZone.getTimeZone("UTC"));
                }
                Date d = in.parse(s);
                if (d != null) {
                    SimpleDateFormat out = new SimpleDateFormat("yyyy-MM-dd", Locale.ROOT);
                    out.setTimeZone(TimeZone.getTimeZone(TIMEZONE_VN));
                    return homNayVN.equals(out.format(d));
                }
            } catch (Exception ignored) {
            }
        }
        return s.startsWith(homNayVN);
    }

    private void capNhatThongTinChoVaKpi() {
        Context ctx = getContext();
        if (!isAdded() || ctx == null) return;
        final Context appCtx = ctx.getApplicationContext();

        capNhatTenChoHienThi();

        final int version = ++kpiRequestVersion;
        final String marketId = MarketRepository.currentMarketId;

        if (marketId == null || marketId.trim().isEmpty()) {
            orderMarketMapLocal.clear();
            ganKpiMacDinh("--", "--");
            ganBadgeCanXuLy(-1, -1, -1, -1);
            return;
        }

        final String targetMarketId = marketId.trim();

        ApiClient.get(appCtx).getMarkets()
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Market>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Market>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Market>> response) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        activeMarketIds.clear();
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            for (ApiModels.Market m : response.body().data) {
                                if (m == null || TextUtils.isEmpty(m.id)) continue;
                                String st = m.status != null ? m.status.trim().toLowerCase(Locale.ROOT) : "";
                                if ("active".equals(st)) {
                                    activeMarketIds.add(m.id.trim());
                                }
                            }
                        }
                        taiStallsTrangChu(appCtx, targetMarketId, version);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Market>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        taiStallsTrangChu(appCtx, targetMarketId, version);
                    }
                });

        taiThongKeCanXuLyVaDoanhThu(appCtx, targetMarketId, version);
    }

    private void taiStallsTrangChu(Context appCtx, String marketId, int version) {
        if (!isAdded()) return;

        ApiClient.get(appCtx).getStalls(marketId, null, null)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Stall>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                            if (tvKpiSapHoatDong != null) tvKpiSapHoatDong.setText("--");
                            capNhatBadge(tvBadgeHoSoChoDuyet, -1, "hồ sơ");
                            return;
                        }

                        List<ApiModels.Stall> ds = response.body().data;
                        int demApproved = 0;
                        int sapTrong = 0;
                        int choDuyet = 0;

                        for (ApiModels.Stall s : ds) {
                            if (s == null) continue;
                            String itemMarketId = s.marketId != null ? s.marketId.trim() : "";
                            if (!itemMarketId.isEmpty() && !marketId.equals(itemMarketId)) continue;

                            String status = s.status != null ? s.status.trim().toLowerCase(Locale.ROOT) : "";
                            if ("approved".equals(status)) {
                                demApproved++;
                            } else if ("pending".equals(status) || status.contains("cho_duyet")) {
                                choDuyet++;
                            } else if ("empty".equals(status) || status.contains("trong") || "available".equals(status)) {
                                sapTrong++;
                            }
                        }

                        boolean choActive = laChoDangHoatDong(marketId);
                        int hoatDong = choActive ? demApproved : 0;

                        if (tvKpiSapHoatDong != null) {
                            tvKpiSapHoatDong.setText(String.valueOf(hoatDong));
                        }
                        if (tvThongKeNhanhCho != null) {
                            String suffix = choActive ? "" : " (chợ ngừng)";
                            tvThongKeNhanhCho.setText("Hoạt động: " + hoatDong
                                    + " • Sạp trống: " + sapTrong
                                    + " • Chờ duyệt: " + choDuyet + suffix);
                        }
                        capNhatBadge(tvBadgeHoSoChoDuyet, choDuyet, "hồ sơ");
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        if (tvKpiSapHoatDong != null) tvKpiSapHoatDong.setText("--");
                        capNhatBadge(tvBadgeHoSoChoDuyet, -1, "hồ sơ");
                    }
                });
    }

    private void taiThongKeCanXuLyVaDoanhThu(Context appCtx, String marketId, int version) {
        if (!isAdded()) return;

        taiMatHangChoDuyetTrang(appCtx, marketId, version, 1, 0);

        ApiClient.get(appCtx).getOrders(null, null, null, marketId)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Order>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Order>> response) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        Set<String> orderIdsCuaCho = new HashSet<>();
                        Map<String, String> mapChoCuaVersion = new HashMap<>();
                        int doiGan = 0;
                        double doanhThuHomNay = 0;
                        double doanhThuTongCho = 0;
                        String homNayVN = layNgayHomNayVN();

                        boolean ok = response.isSuccessful() && response.body() != null && response.body().data != null;
                        if (ok) {
                            for (ApiModels.Order o : response.body().data) {
                                if (o == null) continue;
                                String itemMarketId = o.marketId != null ? o.marketId.trim() : "";
                                if (!itemMarketId.isEmpty() && !marketId.equals(itemMarketId)) continue;

                                if (!TextUtils.isEmpty(o.id)) {
                                    String oid = o.id.trim();
                                    orderIdsCuaCho.add(oid);
                                    mapChoCuaVersion.put(oid, marketId);
                                }
                                String st = o.status != null ? o.status.trim().toLowerCase(Locale.ROOT) : "";
                                if ("pending".equals(st) && TextUtils.isEmpty(o.shopperId)) {
                                    doiGan++;
                                }

                                boolean isDone = "completed".equals(st) || "delivered".equals(st);
                                if (isDone) {
                                    doanhThuTongCho += Math.max(0.0, o.totalAmount);
                                    if (laThoiGianHomNayVN(o.createdAt, homNayVN)) {
                                        doanhThuHomNay += Math.max(0.0, o.totalAmount);
                                    }
                                }
                            }
                            orderMarketMapLocal.clear();
                            orderMarketMapLocal.putAll(mapChoCuaVersion);

                            capNhatBadge(tvBadgeDonDoiGan, doiGan, "đơn");
                            if (doanhThuHomNay > 0 || doanhThuTongCho > 0) {
                                double hienThi = doanhThuHomNay > 0 ? doanhThuHomNay : doanhThuTongCho;
                                if (tvKpiDoanhThuHomNay != null) {
                                    tvKpiDoanhThuHomNay.setText(formatTienNgan(hienThi));
                                }
                            } else {
                                taiFallbackDoanhThuCho(appCtx, marketId, version, true);
                            }
                        } else {
                            orderMarketMapLocal.clear();
                            capNhatBadge(tvBadgeDonDoiGan, -1, "đơn");
                            taiFallbackDoanhThuCho(appCtx, marketId, version, false);
                        }

                        taiKhieuNaiCanXuLy(appCtx, marketId, orderIdsCuaCho, version);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        orderMarketMapLocal.clear();
                        capNhatBadge(tvBadgeDonDoiGan, -1, "đơn");
                        taiFallbackDoanhThuCho(appCtx, marketId, version, false);
                        taiKhieuNaiCanXuLy(appCtx, marketId, Collections.emptySet(), version);
                    }
                });
    }

    private void taiFallbackDoanhThuCho(Context appCtx,
                                        String marketId,
                                        int version,
                                        boolean ordersOkWithZero) {
        String homNayVN = layNgayHomNayVN();
        ApiClient.get(appCtx).getMarketRevenueReport(homNayVN, homNayVN)
                .enqueue(new Callback<List<ApiModels.MarketRevenueReport>>() {
                    @Override
                    public void onResponse(@NonNull Call<List<ApiModels.MarketRevenueReport>> call,
                                           @NonNull Response<List<ApiModels.MarketRevenueReport>> response) {
                        if (!isAdded() || version != kpiRequestVersion || tvKpiDoanhThuHomNay == null) return;
                        if (response.isSuccessful() && response.body() != null) {
                            double rev = 0;
                            for (ApiModels.MarketRevenueReport r : response.body()) {
                                if (r == null) continue;
                                if (marketId.equals(r.marketId != null ? r.marketId.trim() : "")) {
                                    rev += Math.max(0.0, r.totalRevenue);
                                }
                            }
                            if (rev > 0 || ordersOkWithZero) {
                                tvKpiDoanhThuHomNay.setText(formatTienNgan(rev));
                                return;
                            }
                        }

                        for (BaoCaoFragment.DoanhSoKhuVuc item : BaoCaoFragment.danhSachDoanhSoKhuVuc) {
                            if (item != null && marketId.equals(item.marketId)) {
                                tvKpiDoanhThuHomNay.setText(formatTienNgan(item.doanhSo));
                                return;
                            }
                        }
                        tvKpiDoanhThuHomNay.setText(ordersOkWithZero ? "0đ" : "--");
                    }

                    @Override
                    public void onFailure(@NonNull Call<List<ApiModels.MarketRevenueReport>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || version != kpiRequestVersion || tvKpiDoanhThuHomNay == null) return;
                        for (BaoCaoFragment.DoanhSoKhuVuc item : BaoCaoFragment.danhSachDoanhSoKhuVuc) {
                            if (item != null && marketId.equals(item.marketId)) {
                                tvKpiDoanhThuHomNay.setText(formatTienNgan(item.doanhSo));
                                return;
                            }
                        }
                        tvKpiDoanhThuHomNay.setText(ordersOkWithZero ? "0đ" : "--");
                    }
                });
    }

    private void taiMatHangChoDuyetTrang(Context appCtx,
                                         String marketId,
                                         int version,
                                         int page,
                                         int accumulatedPending) {
        if (!isAdded()) return;

        ApiClient.get(appCtx).getProducts(null, marketId, null, null, page, PRODUCT_PAGE_SIZE)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Product>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Product>> response) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                            capNhatBadge(tvBadgeMatHangChoDuyet, page == 1 ? -1 : accumulatedPending, "mặt hàng");
                            return;
                        }

                        List<ApiModels.Product> items = response.body().data;
                        int pagePending = 0;
                        for (ApiModels.Product p : items) {
                            if (p == null) continue;
                            String itemMarketId = p.marketId != null ? p.marketId.trim() : "";
                            if (!itemMarketId.isEmpty() && !marketId.equals(itemMarketId)) continue;
                            String st = p.status != null ? p.status.trim().toLowerCase(Locale.ROOT) : "";
                            if ("pending".equals(st)) pagePending++;
                        }

                        int totalPending = accumulatedPending + pagePending;
                        ApiModels.Pagination pagination = response.body().pagination;
                        boolean hasNextPage;
                        if (pagination != null && pagination.totalPages > 0) {
                            hasNextPage = page < pagination.totalPages && page < 20;
                        } else {
                            hasNextPage = items.size() >= PRODUCT_PAGE_SIZE && page < 20;
                        }

                        if (hasNextPage) {
                            taiMatHangChoDuyetTrang(appCtx, marketId, version, page + 1, totalPending);
                        } else {
                            capNhatBadge(tvBadgeMatHangChoDuyet, totalPending, "mặt hàng");
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        capNhatBadge(tvBadgeMatHangChoDuyet, page == 1 ? -1 : accumulatedPending, "mặt hàng");
                    }
                });
    }

    private void taiKhieuNaiCanXuLy(Context appCtx, String marketId, Set<String> orderIdsCuaCho, int version) {
        if (!isAdded()) return;

        ApiClient.get(appCtx).getComplaints(null, null, null, marketId)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Complaint>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Complaint>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Complaint>> response) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                            capNhatBadge(tvBadgeKhieuNaiCanXuLy, -1, "khiếu nại");
                            return;
                        }
                        int canXuLy = 0;
                        for (ApiModels.Complaint c : response.body().data) {
                            if (c == null) continue;
                            String st = c.status != null ? c.status.trim().toLowerCase(Locale.ROOT) : "";
                            if ("resolved".equals(st) || "rejected".equals(st)) continue;

                            String oid = c.orderId != null ? c.orderId.trim() : "";
                            String mappedMarket = !TextUtils.isEmpty(oid)
                                    ? orderMarketMapLocal.get(oid) : null;
                            if (TextUtils.isEmpty(mappedMarket) && !TextUtils.isEmpty(oid)) {
                                mappedMarket = KhieuNaiFragment.orderMarketMap.get(oid);
                            }
                            boolean thuocCho = TextUtils.isEmpty(oid)
                                    || orderIdsCuaCho.contains(oid)
                                    || marketId.equals(mappedMarket)
                                    || mappedMarket == null;
                            if (thuocCho) {
                                canXuLy++;
                            }
                        }
                        capNhatBadge(tvBadgeKhieuNaiCanXuLy, canXuLy, "khiếu nại");
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Complaint>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        capNhatBadge(tvBadgeKhieuNaiCanXuLy, -1, "khiếu nại");
                    }
                });
    }

    private void ganKpiMacDinh(String sapHoatDong, String doanhThu) {
        if (tvKpiSapHoatDong != null) tvKpiSapHoatDong.setText(sapHoatDong);
        if (tvKpiDoanhThuHomNay != null) tvKpiDoanhThuHomNay.setText(doanhThu);
    }

    private void ganBadgeCanXuLy(int hoSo, int matHang, int donDoiGan, int khieuNai) {
        capNhatBadge(tvBadgeHoSoChoDuyet, hoSo, "hồ sơ");
        capNhatBadge(tvBadgeMatHangChoDuyet, matHang, "mặt hàng");
        capNhatBadge(tvBadgeDonDoiGan, donDoiGan, "đơn");
        capNhatBadge(tvBadgeKhieuNaiCanXuLy, khieuNai, "khiếu nại");
    }

    private String formatTienNgan(double vnd) {
        if (vnd >= 1_000_000_000d) {
            return String.format(Locale.ROOT, "%.1fB", vnd / 1_000_000_000d);
        }
        if (vnd >= 1_000_000d) {
            return String.format(Locale.ROOT, "%.1fM", vnd / 1_000_000d);
        }
        if (vnd >= 1_000d) {
            return String.format(Locale.ROOT, "%.0fk", vnd / 1_000d);
        }
        return String.format(Locale.ROOT, "%.0fđ", vnd);
    }

    private void capNhatBadge(TextView badge, int count, String donVi) {
        if (badge == null || !isAdded()) return;

        boolean coViec = count > 0;
        badge.setText(count >= 0 ? String.valueOf(count) : "--");

        int bgColor = coViec
                ? Color.parseColor("#DC2626")
                : Color.parseColor("#FFFFFF");
        int textColor = coViec
                ? Color.WHITE
                : Color.parseColor("#64748B");
        int strokeColor = coViec
                ? Color.parseColor("#DC2626")
                : Color.parseColor("#E2E8F0");
        int strokeWidthPx = (int) (1 * getResources().getDisplayMetrics().density);

        ViewParent parent = badge.getParent();
        if (parent instanceof MaterialCardView) {
            MaterialCardView card = (MaterialCardView) parent;
            card.setCardBackgroundColor(bgColor);
            card.setStrokeColor(strokeColor);
            card.setStrokeWidth(strokeWidthPx);
        } else if (parent instanceof View) {
            GradientDrawable bg = new GradientDrawable();
            bg.setColor(bgColor);
            bg.setCornerRadius(999f);
            bg.setStroke(strokeWidthPx, strokeColor);
            ((View) parent).setBackground(bg);
        }

        badge.setTextColor(textColor);
    }
}