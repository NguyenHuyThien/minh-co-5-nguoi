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

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;

import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class BaoCaoFragment extends Fragment {

    private TextView tvTieuDeBaoCao;
    private TextView tvTongQuanBaoCao;
    private TextView tvBcGianHangHoatDong;
    private TextView tvBcTyLeDonHuy;
    private TextView tvChiTietDoanhSoKhuVuc;
    private FrameLayout containerBieuDoKhuVuc;
    private BieuDoDoanhSoView bieuDoView;

    public static final List<GianHangThongKe> danhSachGianHang = new ArrayList<>();
    public static final List<DoanhSoKhuVuc> danhSachDoanhSoKhuVuc = new ArrayList<>();

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> capNhatBaoCao();

    public static class GianHangThongKe {
        public final String marketId;
        public final String khuVuc;
        public final String trangThaiDuyet; // CHO_DUYET, DA_DUYET, TU_CHOI, KHOA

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

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_bao_cao, container, false);

        tvTieuDeBaoCao = view.findViewById(R.id.tvTieuDeBaoCao);
        tvTongQuanBaoCao = view.findViewById(R.id.tvTongQuanBaoCao);
        tvBcGianHangHoatDong = view.findViewById(R.id.tvBcGianHangHoatDong);
        tvBcTyLeDonHuy = view.findViewById(R.id.tvBcTyLeDonHuy);
        tvChiTietDoanhSoKhuVuc = view.findViewById(R.id.tvChiTietDoanhSoKhuVuc);
        containerBieuDoKhuVuc = view.findViewById(R.id.containerBieuDoKhuVuc);

        if (getContext() != null) {
            bieuDoView = new BieuDoDoanhSoView(getContext());
            containerBieuDoKhuVuc.removeAllViews();
            containerBieuDoKhuVuc.addView(bieuDoView, new FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT));
        }

        capNhatBaoCao();
        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        capNhatBaoCao();
    }

    @Override
    public void onStop() {
        super.onStop();
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    private void capNhatBaoCao() {
        String currentMarketId = MarketRepository.currentMarketId;
        String tenCho = TextUtils.isEmpty(MarketRepository.currentMarketName)
                ? "Tất cả chợ" : MarketRepository.currentMarketName;

        tvTieuDeBaoCao.setText("Báo cáo • " + tenCho);

        int soGianHangHoatDong = 0;
        for (GianHangThongKe gh : danhSachGianHang) {
            if (thuocChoHienTai(gh.marketId, currentMarketId) && "DA_DUYET".equals(gh.trangThaiDuyet)) {
                soGianHangHoatDong++;
            }
        }
        tvBcGianHangHoatDong.setText(soGianHangHoatDong + " gian");

        int tongDon = 0;
        int soDonHuy = 0;
        for (DonDiChoFragment.DonDiCho don : DonDiChoFragment.tatCaDonDiCho) {
            if (thuocChoHienTai(don.marketId, currentMarketId)) {
                tongDon++;
                if ("cancelled".equals(don.trangThai)) {
                    soDonHuy++;
                }
            }
        }
        double tyLeHuy = tongDon == 0 ? 0.0 : (soDonHuy * 100.0) / tongDon;
        String tyLeText = String.format(Locale.US, "%.1f%%", tyLeHuy);
        tvBcTyLeDonHuy.setText(tyLeText);
        tvTongQuanBaoCao.setText("Tỷ lệ đơn bị hủy: " + tyLeText + " (" + soDonHuy + "/" + tongDon + " đơn)");

        Map<String, Long> mapDoanhSo = new LinkedHashMap<>();
        for (DoanhSoKhuVuc item : danhSachDoanhSoKhuVuc) {
            if (thuocChoHienTai(item.marketId, currentMarketId)) {
                String kv = TextUtils.isEmpty(item.tenKhuVuc) ? "Khu khác" : item.tenKhuVuc;
                long hienTai = mapDoanhSo.containsKey(kv) ? mapDoanhSo.get(kv) : 0L;
                mapDoanhSo.put(kv, hienTai + item.doanhSo);
            }
        }

        List<BarItem> bars = new ArrayList<>();
        StringBuilder sb = new StringBuilder();
        NumberFormat nf = NumberFormat.getInstance(new Locale("vi", "VN"));

        for (Map.Entry<String, Long> entry : mapDoanhSo.entrySet()) {
            bars.add(new BarItem(entry.getKey(), entry.getValue()));
            if (sb.length() > 0) sb.append("\n");
            sb.append("• ").append(entry.getKey()).append(": ").append(nf.format(entry.getValue())).append(" đ");
        }

        if (sb.length() == 0) {
            tvChiTietDoanhSoKhuVuc.setText("Chưa có dữ liệu doanh số theo khu vực");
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

        BarItem(String label, long value) {
            this.label = label;
            this.value = value;
        }
    }

    private static class BieuDoDoanhSoView extends View {
        private final List<BarItem> items = new ArrayList<>();
        private final Paint barPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint axisPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);

        BieuDoDoanhSoView(Context context) {
            super(context);
            barPaint.setColor(Color.parseColor("#15803D"));
            axisPaint.setColor(Color.parseColor("#CBD5E1"));
            axisPaint.setStrokeWidth(2f);
            textPaint.setColor(Color.parseColor("#334155"));
            textPaint.setTextSize(28f);
            textPaint.setTextAlign(Paint.Align.CENTER);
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

            float bottomAxisY = height - 44f;
            float topAreaY = 28f;
            canvas.drawLine(24f, bottomAxisY, width - 24f, bottomAxisY, axisPaint);

            if (items.isEmpty()) {
                canvas.drawText("Chưa có dữ liệu biểu đồ", width / 2f, height / 2f, textPaint);
                return;
            }

            long maxVal = 1L;
            for (BarItem item : items) {
                if (item.value > maxVal) maxVal = item.value;
            }

            int count = items.size();
            float usableWidth = width - 48f;
            float slotWidth = usableWidth / count;
            float barWidth = Math.min(slotWidth * 0.55f, 96f);
            float usableHeight = bottomAxisY - topAreaY;

            for (int i = 0; i < count; i++) {
                BarItem item = items.get(i);
                float centerX = 24f + slotWidth * i + slotWidth / 2f;
                float ratio = (float) item.value / (float) maxVal;
                float barHeight = Math.max(8f, ratio * usableHeight);
                float left = centerX - barWidth / 2f;
                float top = bottomAxisY - barHeight;

                RectF rect = new RectF(left, top, centerX + barWidth / 2f, bottomAxisY);
                canvas.drawRoundRect(rect, 10f, 10f, barPaint);

                long valueInK = item.value / 1000L;
                canvas.drawText(valueInK + "k", centerX, top - 8f, textPaint);
                canvas.drawText(item.label, centerX, height - 14f, textPaint);
            }
        }
    }
    private void napDuLieuMauTest() {
        String marketId = TextUtils.isEmpty(MarketRepository.currentMarketId)
                ? "" : MarketRepository.currentMarketId;
        String tenCho = TextUtils.isEmpty(MarketRepository.currentMarketName)
                ? "Chợ Bình Tây" : MarketRepository.currentMarketName;

        if (danhSachGianHang.isEmpty()) {
            danhSachGianHang.add(new GianHangThongKe(marketId, "Rau củ", "DA_DUYET"));
            danhSachGianHang.add(new GianHangThongKe(marketId, "Thịt cá", "DA_DUYET"));
            danhSachGianHang.add(new GianHangThongKe(marketId, "Đồ khô", "DA_DUYET"));
            danhSachGianHang.add(new GianHangThongKe(marketId, "Gia dụng", "CHO_DUYET"));
            danhSachGianHang.add(new GianHangThongKe(marketId, "Thịt cá", "KHOA"));
        }

        if (danhSachDoanhSoKhuVuc.isEmpty()) {
            danhSachDoanhSoKhuVuc.add(new DoanhSoKhuVuc(marketId, "Rau củ", 1450000L));
            danhSachDoanhSoKhuVuc.add(new DoanhSoKhuVuc(marketId, "Thịt cá", 2380000L));
            danhSachDoanhSoKhuVuc.add(new DoanhSoKhuVuc(marketId, "Đồ khô", 920000L));
            danhSachDoanhSoKhuVuc.add(new DoanhSoKhuVuc(marketId, "Gia dụng", 640000L));
        }

        if (DonDiChoFragment.tatCaDonDiCho.isEmpty()) {
            DonDiChoFragment.tatCaDonDiCho.add(new DonDiChoFragment.DonDiCho(
                    "bc_don_1", "#DH101", marketId, tenCho,
                    "Nguyễn Văn A", "0901111111", "Quận 6",
                    "08:00 - 09:00", "Rau cải, thịt heo",
                    25000, 220000,
                    "ndc_01", "Trần Thị Bích", "0987654321",
                    "delivered", ""
            ));
            DonDiChoFragment.tatCaDonDiCho.add(new DonDiChoFragment.DonDiCho(
                    "bc_don_2", "#DH102", marketId, tenCho,
                    "Trần Thị B", "0902222222", "Quận 6",
                    "09:00 - 10:00", "Cá thu, cà chua",
                    25000, 310000,
                    "ndc_01", "Trần Thị Bích", "0987654321",
                    "delivered", ""
            ));
            DonDiChoFragment.tatCaDonDiCho.add(new DonDiChoFragment.DonDiCho(
                    "bc_don_3", "#DH103", marketId, tenCho,
                    "Lê Văn C", "0903333333", "Quận 5",
                    "10:00 - 11:00", "Gạo ST25",
                    20000, 190000,
                    "ndc_02", "Lê Hoàng Nam", "0912345670",
                    "shopping", ""
            ));
            DonDiChoFragment.tatCaDonDiCho.add(new DonDiChoFragment.DonDiCho(
                    "bc_don_4", "#DH104", marketId, tenCho,
                    "Phạm Thị D", "0904444444", "Quận 6",
                    "15:00 - 16:00", "Trái cây",
                    20000, 150000,
                    null, "", "",
                    "cancelled", "Khách hủy đơn"
            ));
        }
    }
}