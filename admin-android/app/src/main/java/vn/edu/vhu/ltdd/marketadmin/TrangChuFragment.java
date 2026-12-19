package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.os.Bundle;
import android.text.TextUtils;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;

import java.util.List;
import java.util.Locale;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;
import vn.edu.vhu.ltdd.marketadmin.api.TokenStore;


public class TrangChuFragment extends Fragment {

    private TextView tvTenChoTrangChu;
    private TextView tvThongKeNhanhCho;

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiThongKeCho(marketId, marketName);

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_trang_chu, container, false);

        tvTenChoTrangChu = view.findViewById(R.id.tvTenChoTrangChu);
        tvThongKeNhanhCho = view.findViewById(R.id.tvThongKeNhanhCho);

        view.findViewById(R.id.cardSoDoCho).setOnClickListener(
                v -> moManHinh(new SoDoChoFragment(), "Quản lý sơ đồ chợ"));
        view.findViewById(R.id.cardDuyetGianHang).setOnClickListener(
                v -> moManHinh(new DuyetGianHangFragment(), "Duyệt hồ sơ gian hàng"));
        view.findViewById(R.id.cardTieuThuong).setOnClickListener(
                v -> moManHinh(new TieuThuongFragment(), "Quản lý tiểu thương"));
        view.findViewById(R.id.cardDuyetMatHang).setOnClickListener(
                v -> moManHinh(new DuyetMatHangFragment(), "Duyệt mặt hàng"));
        view.findViewById(R.id.cardDonDiCho).setOnClickListener(
                v -> moManHinh(new DonDiChoFragment(), "Theo dõi đơn đi chợ hộ"));
        view.findViewById(R.id.cardKhieuNai).setOnClickListener(
                v -> moManHinh(new KhieuNaiFragment(), "Xử lý khiếu nại"));
        view.findViewById(R.id.cardBaoCao).setOnClickListener(
                v -> moManHinh(new BaoCaoFragment(), "Báo cáo thống kê"));
        view.findViewById(R.id.btnDangXuat).setOnClickListener(
                v -> xacNhanDangXuat());

        hienThiTenChoVaSoLieu(MarketRepository.currentMarketName, 0, 0, 0);
        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        taiThongKeCho(MarketRepository.currentMarketId, MarketRepository.currentMarketName);
    }

    @Override
    public void onStop() {
        super.onStop();
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    private void taiThongKeCho(String marketId, String marketName) {
        String tenCho = !TextUtils.isEmpty(marketName)
                ? marketName.trim()
                : (!TextUtils.isEmpty(MarketRepository.currentMarketName)
                   ? MarketRepository.currentMarketName.trim()
                   : "Chợ");

        hienThiTenChoVaSoLieu(tenCho, 0, 0, 0);

        if (getContext() == null || TextUtils.isEmpty(marketId)) {
            return;
        }

        String targetMarketId = marketId.trim();

        ApiClient.get(getContext()).getStalls(targetMarketId, null, null)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Stall>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                        if (!isAdded()) return;

                        int hoatDong = 0;
                        int sapTrong = 0;
                        int choDuyet = 0;

                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            List<ApiModels.Stall> ds = response.body().data;
                            for (ApiModels.Stall st : ds) {
                                String itemMarketId = st.marketId != null ? st.marketId.trim() : "";
                                if (!targetMarketId.equals(itemMarketId)) {
                                    continue;
                                }

                                String status = st.status != null
                                        ? st.status.trim().toLowerCase(Locale.ROOT)
                                        : "";

                                if ("pending".equals(status)) {
                                    choDuyet++;
                                } else if ("approved".equals(status) || "active".equals(status)) {
                                    hoatDong++;
                                } else if (TextUtils.isEmpty(status)
                                        || "empty".equals(status)
                                        || "available".equals(status)
                                        || "vacant".equals(status)
                                        || TextUtils.isEmpty(st.ownerId)) {
                                    sapTrong++;
                                }
                            }
                        }

                        hienThiTenChoVaSoLieu(tenCho, hoatDong, sapTrong, choDuyet);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        hienThiTenChoVaSoLieu(tenCho, 0, 0, 0);
                    }
                });
    }

    private void hienThiTenChoVaSoLieu(String tenCho, int hoatDong, int sapTrong, int choDuyet) {
        if (tvTenChoTrangChu != null) {
            tvTenChoTrangChu.setText(tenCho);
        }
        if (tvThongKeNhanhCho != null) {
            tvThongKeNhanhCho.setText("Hoạt động: " + hoatDong
                    + " • Sạp trống: " + sapTrong
                    + " • Chờ duyệt: " + choDuyet);
        }
    }

    private void xacNhanDangXuat() {
        if (getContext() == null || getActivity() == null) return;

        new AlertDialog.Builder(getContext())
                .setTitle("Đăng xuất")
                .setMessage("Bạn có chắc muốn đăng xuất khỏi tài khoản quản lý?")
                .setPositiveButton("Đăng xuất", (dialog, which) -> {
                    TokenStore.xoaToken(getContext());
                    getContext().getSharedPreferences("auth_prefs", Context.MODE_PRIVATE)
                            .edit()
                            .clear()
                            .apply();

                    MarketRepository.currentMarketId = null;
                    MarketRepository.currentMarketName = "Đang tải chợ...";

                    Toast.makeText(getContext(), "Đã đăng xuất", Toast.LENGTH_SHORT).show();

                    android.content.Intent intent = new android.content.Intent(
                            getActivity(), LoginActivity.class);
                    intent.setFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK
                            | android.content.Intent.FLAG_ACTIVITY_CLEAR_TASK);
                    startActivity(intent);
                    getActivity().finish();
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void moManHinh(Fragment fragment, String title) {
        if (getActivity() instanceof MainActivity) {
            ((MainActivity) getActivity()).moFragmentCon(fragment, title);
        }
    }
}