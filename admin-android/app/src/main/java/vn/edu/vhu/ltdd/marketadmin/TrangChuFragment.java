package vn.edu.vhu.ltdd.marketadmin;

import android.os.Bundle;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;

import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;
import vn.edu.vhu.ltdd.marketadmin.model.SapHang;

public class TrangChuFragment extends Fragment {

    private TextView tvTenChoTrangChu;
    private TextView tvThongKeNhanhCho;

    private final MarketRepository.OnMarketChangeListener marketListener = (marketId, marketName) -> capNhatTongQuan();

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater, @Nullable ViewGroup container, @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_trang_chu, container, false);

        MarketRepository.khoiTaoDuLieu();

        tvTenChoTrangChu = view.findViewById(R.id.tvTenChoTrangChu);
        tvThongKeNhanhCho = view.findViewById(R.id.tvThongKeNhanhCho);

        view.findViewById(R.id.cardSoDoCho).setOnClickListener(v -> moManHinh(new SoDoChoFragment(), "Quản lý sơ đồ chợ"));
        view.findViewById(R.id.cardDuyetGianHang).setOnClickListener(v -> moManHinh(new DuyetGianHangFragment(), "Duyệt hồ sơ gian hàng"));
        view.findViewById(R.id.cardTieuThuong).setOnClickListener(v -> moManHinh(new TieuThuongFragment(), "Quản lý tiểu thương"));
        view.findViewById(R.id.cardDuyetMatHang).setOnClickListener(v -> moManHinh(new DuyetMatHangFragment(), "Duyệt mặt hàng"));
        view.findViewById(R.id.cardDonDiCho).setOnClickListener(v -> moManHinh(new DonDiChoFragment(), "Theo dõi đơn đi chợ hộ"));
        view.findViewById(R.id.cardKhieuNai).setOnClickListener(v -> moManHinh(new KhieuNaiFragment(), "Xử lý khiếu nại"));
        view.findViewById(R.id.cardBaoCao).setOnClickListener(v -> moManHinh(new BaoCaoFragment(), "Báo cáo thống kê"));

        capNhatTongQuan();
        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        capNhatTongQuan();
    }

    @Override
    public void onStop() {
        super.onStop();
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    private void capNhatTongQuan() {
        if (tvTenChoTrangChu != null) {
            tvTenChoTrangChu.setText(MarketRepository.currentMarketName);
        }
        int hoatDong = 0, trong = 0, choDuyet = 0;
        for (SapHang s : MarketRepository.dsSap) {
            if (s.trangThai == 2) hoatDong++;
            else if (s.trangThai == 0) trong++;
            else if (s.trangThai == 1) choDuyet++;
        }
        if (tvThongKeNhanhCho != null) {
            tvThongKeNhanhCho.setText("Hoạt động: " + hoatDong + " • Sạp trống: " + trong + " • Chờ duyệt: " + choDuyet);
        }
    }

    private void moManHinh(Fragment fragment, String title) {
        if (getActivity() instanceof MainActivity) {
            ((MainActivity) getActivity()).moFragmentCon(fragment, title);
        }
    }
}