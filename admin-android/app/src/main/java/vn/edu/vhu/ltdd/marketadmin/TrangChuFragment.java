package vn.edu.vhu.ltdd.marketadmin;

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
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class TrangChuFragment extends Fragment {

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

    private int kpiRequestVersion = 0;

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_trang_chu, container, false);

        anhXaView(view);
        ganSuKienDieuHuong(view);
        ganToggleXemThem();
        capNhatThongTinChoVaKpi();

        return view;
    }

    @Override
    public void onResume() {
        super.onResume();
        capNhatThongTinChoVaKpi();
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

    private void capNhatThongTinChoVaKpi() {
        if (!isAdded() || getContext() == null) return;

        capNhatTenChoHienThi();

        final int version = ++kpiRequestVersion;
        final String marketId = MarketRepository.currentMarketId;

        if (marketId == null || marketId.trim().isEmpty()) {
            ganKpiMacDinh("--", "--");
            ganBadgeCanXuLy(-1, -1, -1, -1);
            return;
        }

        ApiClient.get(requireContext()).getStalls(marketId, null, null)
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
                        int hoatDong = 0;
                        int sapTrong = 0;
                        int choDuyet = 0;

                        for (ApiModels.Stall s : ds) {
                            String status = s.status != null ? s.status.trim().toLowerCase(Locale.ROOT) : "";
                            if (status.contains("pending") || status.contains("cho_duyet")) {
                                choDuyet++;
                            } else if (status.contains("empty") || status.contains("trong") || status.contains("available")) {
                                sapTrong++;
                            } else {
                                hoatDong++;
                            }
                        }

                        if (tvKpiSapHoatDong != null) {
                            tvKpiSapHoatDong.setText(String.valueOf(hoatDong));
                        }
                        if (tvThongKeNhanhCho != null) {
                            tvThongKeNhanhCho.setText("Hoạt động: " + hoatDong
                                    + " • Sạp trống: " + sapTrong
                                    + " • Chờ duyệt: " + choDuyet);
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

        taiThongKeCanXuLyVaDoanhThu(marketId, version);
    }

    private void taiThongKeCanXuLyVaDoanhThu(String marketId, int version) {
        if (getContext() == null) return;

        ApiClient.get(requireContext()).getProducts(null, marketId, null, null, 1, 100)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Product>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Product>> response) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                            capNhatBadge(tvBadgeMatHangChoDuyet, -1, "mặt hàng");
                            return;
                        }
                        int choDuyet = 0;
                        for (ApiModels.Product p : response.body().data) {
                            String itemMarketId = p.marketId != null ? p.marketId.trim() : "";
                            if (!itemMarketId.isEmpty() && !marketId.equals(itemMarketId)) continue;
                            String st = p.status != null ? p.status.trim().toLowerCase(Locale.ROOT) : "";
                            if ("pending".equals(st)) choDuyet++;
                        }
                        capNhatBadge(tvBadgeMatHangChoDuyet, choDuyet, "mặt hàng");
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        capNhatBadge(tvBadgeMatHangChoDuyet, -1, "mặt hàng");
                    }
                });

        ApiClient.get(requireContext()).getOrders(null, null, null, marketId)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Order>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Order>> response) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        Set<String> orderIdsCuaCho = new HashSet<>();
                        int doiGan = 0;
                        double doanhThuHomNay = 0;
                        String homNayPrefix = new SimpleDateFormat("yyyy-MM-dd", Locale.ROOT)
                                .format(new Date());

                        boolean ok = response.isSuccessful() && response.body() != null && response.body().data != null;
                        if (ok) {
                            for (ApiModels.Order o : response.body().data) {
                                if (o == null) continue;
                                if (!TextUtils.isEmpty(o.id)) {
                                    String oid = o.id.trim();
                                    orderIdsCuaCho.add(oid);
                                    KhieuNaiFragment.orderMarketMap.put(oid, marketId);
                                }
                                String st = o.status != null ? o.status.trim().toLowerCase(Locale.ROOT) : "";
                                if ("pending".equals(st) && TextUtils.isEmpty(o.shopperId)) {
                                    doiGan++;
                                }

                                boolean laHomNay = o.createdAt != null && o.createdAt.startsWith(homNayPrefix);
                                boolean hopLe = !"cancelled".equals(st)
                                        && !"canceled".equals(st)
                                        && !"rejected".equals(st);
                                if (laHomNay && hopLe) {
                                    doanhThuHomNay += o.totalAmount;
                                }
                            }
                            capNhatBadge(tvBadgeDonDoiGan, doiGan, "đơn");
                            if (tvKpiDoanhThuHomNay != null) {
                                tvKpiDoanhThuHomNay.setText(formatTienNgan(doanhThuHomNay));
                            }
                        } else {
                            capNhatBadge(tvBadgeDonDoiGan, -1, "đơn");
                            if (tvKpiDoanhThuHomNay != null) tvKpiDoanhThuHomNay.setText("--");
                        }

                        taiKhiieuNaiCanXuLy(marketId, orderIdsCuaCho, version);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || version != kpiRequestVersion) return;
                        capNhatBadge(tvBadgeDonDoiGan, -1, "đơn");
                        if (tvKpiDoanhThuHomNay != null) tvKpiDoanhThuHomNay.setText("--");
                        taiKhiieuNaiCanXuLy(marketId, Collections.emptySet(), version);
                    }
                });
    }

    private void taiKhiieuNaiCanXuLy(String marketId, Set<String> orderIdsCuaCho, int version) {
        if (getContext() == null) return;

        ApiClient.get(requireContext()).getComplaints(null, null, null)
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
                                    ? KhieuNaiFragment.orderMarketMap.get(oid) : null;
                            if (orderIdsCuaCho.contains(oid) || marketId.equals(mappedMarket)) {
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
        if (badge == null) return;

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