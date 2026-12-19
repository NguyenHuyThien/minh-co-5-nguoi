package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.Editable;
import android.text.InputType;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import java.text.Normalizer;
import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Pattern;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class DonDiChoFragment extends Fragment {

    private RecyclerView rvDonDiCho;
    private TextView tvThongKeDonDiCho;
    private TextView tvTrongDonDiCho;
    private EditText edtTimKiemDon;
    private Button btnLocDonAll, btnLocDonChoNhan, btnLocDonDangGiao, btnLocDonHoanTat, btnLocDonHuy;

    public static final List<DonDiCho> tatCaDonDiCho = new ArrayList<>();
    public static final List<NguoiDiChoTaiKhoan> danhSachNguoiDiCho = new ArrayList<>();

    private final List<DonDiCho> danhSachHienThi = new ArrayList<>();
    private final Map<String, List<KhieuNaiFragment.KhieuNai>> khieuNaiTheoDon = new HashMap<>();
    private DonDiChoAdapter adapter;

    private String trangThaiDangLoc = "all";
    private String tuKhoaTimKiem = "";

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDonTheoCho(marketId, marketName);

    public static class NguoiDiChoTaiKhoan {
        public final String id;
        public final String hoTen;
        public final String sdt;

        public NguoiDiChoTaiKhoan(String id, String hoTen, String sdt) {
            this.id = id;
            this.hoTen = hoTen;
            this.sdt = sdt;
        }
    }

    public static class DonDiCho {
        public final String id;
        public final String maDon;
        public final String marketId;
        public final String tenCho;
        public final String tenKhachHang;
        public final String sdtKhachHang;
        public final String diaChiGiao;
        public final String khungGio;
        public final String tomTatMon;
        public final long phiDichVu;
        public final long tongTien;
        public String nguoiDiChoId;
        public String tenNguoiDiCho;
        public String sdtNguoiDiCho;
        public String trangThai;
        public String lyDoHuy;

        public DonDiCho(String id, String maDon, String marketId, String tenCho,
                        String tenKhachHang, String sdtKhachHang, String diaChiGiao,
                        String khungGio, String tomTatMon, long phiDichVu, long tongTien,
                        String nguoiDiChoId, String tenNguoiDiCho, String sdtNguoiDiCho,
                        String trangThai, String lyDoHuy) {
            this.id = id;
            this.maDon = maDon;
            this.marketId = marketId;
            this.tenCho = tenCho;
            this.tenKhachHang = tenKhachHang;
            this.sdtKhachHang = sdtKhachHang;
            this.diaChiGiao = diaChiGiao;
            this.khungGio = khungGio;
            this.tomTatMon = tomTatMon;
            this.phiDichVu = phiDichVu;
            this.tongTien = tongTien;
            this.nguoiDiChoId = nguoiDiChoId;
            this.tenNguoiDiCho = tenNguoiDiCho;
            this.sdtNguoiDiCho = sdtNguoiDiCho;
            this.trangThai = trangThai;
            this.lyDoHuy = lyDoHuy;
        }
    }

    private static String layNhanTrangThai(String trangThai, boolean chuaCoNguoi) {
        if ("pending".equals(trangThai)) {
            return chuaCoNguoi ? "Đang tìm người đi chợ" : "Chờ nhận";
        }
        if ("confirmed".equals(trangThai)) return "Đã xác nhận";
        if ("preparing".equals(trangThai)) return "Đang chuẩn bị";
        if ("ready".equals(trangThai)) return "Sẵn sàng giao";
        if ("shopping".equals(trangThai)) return "Đang đi chợ";
        if ("delivering".equals(trangThai)) return "Đang giao";
        if ("delivered".equals(trangThai) || "completed".equals(trangThai)) return "Đã giao";
        if ("cancelled".equals(trangThai)) return "Đã hủy";
        return "Chờ nhận";
    }

    private static boolean laTrangThaiKetThuc(String trangThai) {
        return "delivered".equals(trangThai)
                || "completed".equals(trangThai)
                || "cancelled".equals(trangThai);
    }

    private static String dinhDangTien(long soTien) {
        NumberFormat nf = NumberFormat.getInstance(new Locale("vi", "VN"));
        return nf.format(soTien) + " đ";
    }

    private static String rutGonKhachHang(String raw) {
        if (TextUtils.isEmpty(raw)) return "Khách hàng";
        String s = raw.trim();
        if (s.length() >= 24 && s.contains("-")) {
            return "KH-" + s.substring(0, 4).toUpperCase(Locale.ROOT)
                    + "…" + s.substring(s.length() - 4).toUpperCase(Locale.ROOT);
        }
        return s;
    }

    private static String rutGonMaNguoiDiCho(String shopperId) {
        if (TextUtils.isEmpty(shopperId)) return "";
        String s = shopperId.trim();
        return "NV-" + s.substring(0, Math.min(6, s.length())).toUpperCase(Locale.ROOT);
    }

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_don_di_cho, container, false);

        rvDonDiCho = view.findViewById(R.id.rvDonDiCho);
        tvThongKeDonDiCho = view.findViewById(R.id.tvThongKeDonDiCho);
        tvTrongDonDiCho = view.findViewById(R.id.tvTrongDonDiCho);
        edtTimKiemDon = view.findViewById(R.id.edtTimKiemDon);

        btnLocDonAll = view.findViewById(R.id.btnLocDonAll);
        btnLocDonChoNhan = view.findViewById(R.id.btnLocDonChoNhan);
        btnLocDonDangGiao = view.findViewById(R.id.btnLocDonDangGiao);
        btnLocDonHoanTat = view.findViewById(R.id.btnLocDonHoanTat);
        btnLocDonHuy = view.findViewById(R.id.btnLocDonHuy);

        if (btnLocDonHoanTat != null) {
            btnLocDonHoanTat.setText("Đã giao");
        }

        thietLapBoLocVaTimKiem();
        thietLapRecyclerView();
        apDungBoLoc();

        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        taiDonTheoCho(MarketRepository.currentMarketId, MarketRepository.currentMarketName);
    }

    @Override
    public void onStop() {
        super.onStop();
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    private void dongBoKhieuNai(List<ApiModels.Order> orders) {
        KhieuNaiFragment.orderMarketMap.clear();
        khieuNaiTheoDon.clear();

        if (orders != null) {
            for (ApiModels.Order o : orders) {
                if (o != null && !TextUtils.isEmpty(o.id) && !TextUtils.isEmpty(o.marketId)) {
                    KhieuNaiFragment.orderMarketMap.put(o.id.trim(), o.marketId.trim());
                }
            }
        }

        for (DonDiCho don : tatCaDonDiCho) {
            if (!TextUtils.isEmpty(don.id) && !TextUtils.isEmpty(don.marketId)) {
                KhieuNaiFragment.orderMarketMap.putIfAbsent(don.id.trim(), don.marketId.trim());
            }
        }

        for (KhieuNaiFragment.KhieuNai kn : KhieuNaiFragment.tatCaKhieuNai) {
            if (kn == null || TextUtils.isEmpty(kn.donId)) continue;
            String key = kn.donId.trim();
            List<KhieuNaiFragment.KhieuNai> ds = khieuNaiTheoDon.get(key);
            if (ds == null) {
                ds = new ArrayList<>();
                khieuNaiTheoDon.put(key, ds);
            }
            ds.add(kn);
        }
    }

    private void taiDonTheoCho(String marketId, String marketName) {
        if (getContext() == null) return;

        String targetMarketId = !TextUtils.isEmpty(marketId) ? marketId.trim() : null;
        String tenCho = !TextUtils.isEmpty(marketName)
                ? marketName.trim()
                : (!TextUtils.isEmpty(MarketRepository.currentMarketName)
                   ? MarketRepository.currentMarketName.trim()
                   : "Chợ");

        ApiClient.get(getContext()).getOrders(null, null, null, targetMarketId)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Order>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Order>> response) {
                        if (!isAdded()) return;

                        List<ApiModels.Order> rawOrders = null;
                        if (response.isSuccessful() && response.body() != null) {
                            rawOrders = response.body().data;
                            tatCaDonDiCho.clear();
                            if (rawOrders != null) {
                                for (ApiModels.Order o : rawOrders) {
                                    String orderId = o.id != null ? o.id.trim() : "";
                                    String maDonHienThi = (orderId.length() > 8)
                                            ? "#" + orderId.substring(0, 8).toUpperCase(Locale.ROOT)
                                            : (!TextUtils.isEmpty(orderId) ? orderId : "#DH");
                                    String khachHang = !TextUtils.isEmpty(o.customerName)
                                            ? o.customerName.trim()
                                            : (!TextUtils.isEmpty(o.customerId) ? o.customerId.trim() : "Khách hàng");
                                    String tomTat = !TextUtils.isEmpty(o.deliveryNote)
                                            ? o.deliveryNote.trim()
                                            : "Xem chi tiết mặt hàng trong đơn";

                                    String shopperId = o.shopperId != null ? o.shopperId.trim() : "";
                                    String tenShopperHienThi = rutGonMaNguoiDiCho(shopperId);

                                    tatCaDonDiCho.add(new DonDiCho(
                                            orderId,
                                            maDonHienThi,
                                            o.marketId != null ? o.marketId.trim() : (targetMarketId != null ? targetMarketId : ""),
                                            tenCho,
                                            khachHang,
                                            "",
                                            o.deliveryAddress != null ? o.deliveryAddress : "",
                                            o.deliverySlot != null ? o.deliverySlot : "",
                                            tomTat,
                                            Math.round(o.deliveryFee),
                                            Math.round(o.totalAmount),
                                            shopperId,
                                            tenShopperHienThi,
                                            "",
                                            o.status != null ? o.status.trim().toLowerCase(Locale.ROOT) : "pending",
                                            ""
                                    ));
                                }
                            }
                        } else if (response.isSuccessful()) {
                            Toast.makeText(getContext(),
                                    "Dữ liệu đơn hàng rỗng hoặc lệch cấu trúc JSON",
                                    Toast.LENGTH_SHORT).show();
                        } else {
                            Toast.makeText(getContext(),
                                    "Không tải được danh sách đơn (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }

                        dongBoKhieuNai(rawOrders);
                        apDungBoLoc();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        dongBoKhieuNai(null);
                        Toast.makeText(getContext(),
                                "Lỗi kết nối khi tải danh sách đơn",
                                Toast.LENGTH_SHORT).show();
                        apDungBoLoc();
                    }
                });
    }

    private void ganNguoiDiChoQuaApi(DonDiCho don, String shopperId, String tenHienThi, String sdt) {
        if (getContext() == null || TextUtils.isEmpty(don.id)) return;

        ApiClient.get(getContext())
                .assignOrderShopper(don.id, new ApiModels.AssignShopperRequest(shopperId))
                .enqueue(new Callback<ApiModels.OrderActionResponse>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.OrderActionResponse> call,
                                           @NonNull Response<ApiModels.OrderActionResponse> response) {
                        if (!isAdded()) return;
                        if (response.isSuccessful()) {
                            Toast.makeText(getContext(),
                                    "Đã gán " + tenHienThi + " cho " + don.maDon,
                                    Toast.LENGTH_SHORT).show();
                            taiDonTheoCho(MarketRepository.currentMarketId, MarketRepository.currentMarketName);
                        } else {
                            Toast.makeText(getContext(),
                                    "Gán người đi chợ thất bại (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.OrderActionResponse> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        Toast.makeText(getContext(),
                                "Lỗi kết nối khi gán người đi chợ",
                                Toast.LENGTH_SHORT).show();
                    }
                });
    }

    private void thietLapBoLocVaTimKiem() {
        btnLocDonAll.setOnClickListener(v -> chonTrangThaiLoc("all"));
        btnLocDonChoNhan.setOnClickListener(v -> chonTrangThaiLoc("pending"));
        btnLocDonDangGiao.setOnClickListener(v -> chonTrangThaiLoc("shopping"));
        btnLocDonHoanTat.setOnClickListener(v -> chonTrangThaiLoc("delivered"));
        btnLocDonHuy.setOnClickListener(v -> chonTrangThaiLoc("cancelled"));

        edtTimKiemDon.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {
                tuKhoaTimKiem = boDauTiengViet(s == null ? "" : s.toString().trim());
                apDungBoLoc();
            }

            @Override
            public void afterTextChanged(Editable s) {}
        });
    }

    private void chonTrangThaiLoc(String trangThai) {
        trangThaiDangLoc = trangThai;
        capNhatMauNutLoc();
        apDungBoLoc();
    }

    private void capNhatMauNutLoc() {
        Button[] buttons = {btnLocDonAll, btnLocDonChoNhan, btnLocDonDangGiao, btnLocDonHoanTat, btnLocDonHuy};
        String[] statuses = {"all", "pending", "shopping", "delivered", "cancelled"};
        for (int i = 0; i < buttons.length; i++) {
            boolean active = statuses[i].equals(trangThaiDangLoc);
            buttons[i].setBackgroundColor(Color.parseColor(active ? "#15803D" : "#E2E8F0"));
            buttons[i].setTextColor(Color.parseColor(active ? "#FFFFFF" : "#1E293B"));
        }
    }

    private void thietLapRecyclerView() {
        adapter = new DonDiChoAdapter(danhSachHienThi, khieuNaiTheoDon,
                new DonDiChoAdapter.OnDonDiChoActionListener() {
                    @Override
                    public void onXemChiTiet(DonDiCho don) {
                        hienDialogChiTietDon(don);
                    }

                    @Override
                    public void onGanNguoiDiCho(DonDiCho don) {
                        boolean chuaCoNguoi = TextUtils.isEmpty(don.tenNguoiDiCho)
                                && TextUtils.isEmpty(don.nguoiDiChoId);
                        boolean choPhepGiuDangTim = "pending".equals(don.trangThai) && chuaCoNguoi;
                        moDialogGanNguoi(don, choPhepGiuDangTim);
                    }
                });
        rvDonDiCho.setLayoutManager(new LinearLayoutManager(getContext()));
        rvDonDiCho.setAdapter(adapter);
        capNhatMauNutLoc();
    }

    private void apDungBoLoc() {
        String currentMarketId = MarketRepository.currentMarketId;
        int tongTheoCho = 0;
        int soDangXuLy = 0;
        int soDaGiao = 0;

        danhSachHienThi.clear();
        for (DonDiCho don : tatCaDonDiCho) {
            boolean hopCho = TextUtils.isEmpty(currentMarketId)
                    || TextUtils.isEmpty(don.marketId)
                    || currentMarketId.equals(don.marketId);
            if (!hopCho) continue;

            tongTheoCho++;
            if ("confirmed".equals(don.trangThai)
                    || "preparing".equals(don.trangThai)
                    || "ready".equals(don.trangThai)
                    || "shopping".equals(don.trangThai)
                    || "delivering".equals(don.trangThai)) {
                soDangXuLy++;
            }
            if ("delivered".equals(don.trangThai) || "completed".equals(don.trangThai)) {
                soDaGiao++;
            }

            boolean hopTrangThai;
            if ("all".equals(trangThaiDangLoc)) {
                hopTrangThai = true;
            } else if ("delivered".equals(trangThaiDangLoc)) {
                hopTrangThai = "delivered".equals(don.trangThai) || "completed".equals(don.trangThai);
            } else if ("shopping".equals(trangThaiDangLoc)) {
                hopTrangThai = "confirmed".equals(don.trangThai)
                        || "preparing".equals(don.trangThai)
                        || "ready".equals(don.trangThai)
                        || "shopping".equals(don.trangThai)
                        || "delivering".equals(don.trangThai);
            } else {
                hopTrangThai = trangThaiDangLoc.equals(don.trangThai);
            }

            boolean hopTuKhoa = TextUtils.isEmpty(tuKhoaTimKiem)
                    || boDauTiengViet(don.maDon).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.tenKhachHang).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.sdtKhachHang).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.tenNguoiDiCho).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.nguoiDiChoId).contains(tuKhoaTimKiem);

            if (hopTrangThai && hopTuKhoa) {
                danhSachHienThi.add(don);
            }
        }

        tvThongKeDonDiCho.setText("Tổng: " + tongTheoCho
                + " đơn • Đang xử lý: " + soDangXuLy
                + " • Đã giao: " + soDaGiao);

        adapter.notifyDataSetChanged();
        tvTrongDonDiCho.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
        rvDonDiCho.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private void hienDialogChiTietDon(DonDiCho don) {
        if (getContext() == null) return;
        boolean chuaCoNguoi = TextUtils.isEmpty(don.tenNguoiDiCho) && TextUtils.isEmpty(don.nguoiDiChoId);
        String nguoiDiCho;
        if (chuaCoNguoi) {
            nguoiDiCho = "pending".equals(don.trangThai) ? "Đang tìm người đi chợ" : "Chưa cập nhật";
        } else {
            String ten = !TextUtils.isEmpty(don.tenNguoiDiCho) ? don.tenNguoiDiCho : don.nguoiDiChoId;
            nguoiDiCho = ten + (TextUtils.isEmpty(don.sdtNguoiDiCho) ? "" : " (" + don.sdtNguoiDiCho + ")");
        }

        List<KhieuNaiFragment.KhieuNai> dsKn = khieuNaiTheoDon.get(don.id);
        int soKn = dsKn != null ? dsKn.size() : 0;

        String chiTiet = "Mã đơn: " + don.maDon
                + "\nChợ: " + don.tenCho
                + "\nKhách hàng: " + rutGonKhachHang(don.tenKhachHang)
                + (TextUtils.isEmpty(don.sdtKhachHang) ? "" : " (" + don.sdtKhachHang + ")")
                + "\nĐịa chỉ giao: " + don.diaChiGiao
                + "\nKhung giờ nhận: " + (TextUtils.isEmpty(don.khungGio) ? "Trong ngày" : don.khungGio)
                + "\nMặt hàng: " + don.tomTatMon
                + "\nPhí đi chợ hộ: " + dinhDangTien(don.phiDichVu)
                + "\nTổng tiền: " + dinhDangTien(don.tongTien)
                + "\nNgười đi chợ hộ: " + nguoiDiCho
                + "\nTrạng thái: " + layNhanTrangThai(don.trangThai, chuaCoNguoi) + " (do người đi chợ hộ cập nhật)"
                + (soKn > 0 ? "\nKhiếu nại liên quan: " + soKn + " đơn" : "")
                + (TextUtils.isEmpty(don.lyDoHuy) ? "" : "\nLý do hủy: " + don.lyDoHuy);

        AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết đơn " + don.maDon)
                .setMessage(chiTiet)
                .setPositiveButton("Đóng", null);

        if (soKn > 0) {
            builder.setNeutralButton("Xem khiếu nại (" + soKn + ")",
                    (dialog, which) -> hienDialogKhiieuNaiCuaDon(don, dsKn));
        }
        builder.show();
    }

    private void hienDialogKhiieuNaiCuaDon(DonDiCho don, List<KhieuNaiFragment.KhieuNai> dsKn) {
        if (getContext() == null || dsKn == null || dsKn.isEmpty()) return;
        StringBuilder sb = new StringBuilder();
        for (KhieuNaiFragment.KhieuNai kn : dsKn) {
            sb.append("• ").append(kn.maKhieuNai)
                    .append(" [").append(kn.trangThai).append("]")
                    .append(TextUtils.isEmpty(kn.phanLoai) ? "" : " - " + kn.phanLoai)
                    .append("\n  ").append(kn.noiDung).append("\n\n");
        }
        new AlertDialog.Builder(getContext())
                .setTitle("Khiếu nại của đơn " + don.maDon)
                .setMessage(sb.toString().trim())
                .setPositiveButton("Đóng", null)
                .show();
    }

    private void moDialogGanNguoi(DonDiCho don, boolean choPhepGiuDangTim) {
        if (getContext() == null) return;

        if (!danhSachNguoiDiCho.isEmpty()) {
            String[] luaChon = new String[danhSachNguoiDiCho.size()];
            int viTriChon = 0;
            for (int i = 0; i < danhSachNguoiDiCho.size(); i++) {
                NguoiDiChoTaiKhoan ndc = danhSachNguoiDiCho.get(i);
                luaChon[i] = ndc.hoTen + (TextUtils.isEmpty(ndc.sdt) ? "" : " • " + ndc.sdt);
                if (!TextUtils.isEmpty(don.nguoiDiChoId) && don.nguoiDiChoId.equals(ndc.id)) {
                    viTriChon = i;
                }
            }
            final int[] chon = {viTriChon};

            AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                    .setTitle(choPhepGiuDangTim
                            ? "Xác nhận & gán • " + don.maDon
                            : "Đổi người đi chợ • " + don.maDon)
                    .setSingleChoiceItems(luaChon, viTriChon, (dialog, which) -> chon[0] = which)
                    .setPositiveButton(choPhepGiuDangTim ? "Xác nhận & gán" : "Lưu", (dialog, which) -> {
                        NguoiDiChoTaiKhoan duocChon = danhSachNguoiDiCho.get(chon[0]);
                        ganNguoiDiChoQuaApi(don, duocChon.id, duocChon.hoTen, duocChon.sdt);
                    })
                    .setNegativeButton("Hủy", null);

            if (choPhepGiuDangTim) {
                builder.setNeutralButton("Giữ trạng thái", (dialog, which) ->
                        Toast.makeText(getContext(),
                                don.maDon + " vẫn giữ trạng thái trên hệ thống",
                                Toast.LENGTH_SHORT).show());
            }
            builder.show();
        } else {
            hienDialogNhapNguoiDiChoTam(don, choPhepGiuDangTim);
        }
    }

    private void hienDialogNhapNguoiDiChoTam(DonDiCho don, boolean choPhepGiuDangTim) {
        if (getContext() == null) return;
        LinearLayout layout = new LinearLayout(getContext());
        layout.setOrientation(LinearLayout.VERTICAL);
        int pad = (int) (20 * getResources().getDisplayMetrics().density);
        layout.setPadding(pad, pad / 2, pad, 0);

        EditText edtShopperId = new EditText(getContext());
        edtShopperId.setHint("UUID người đi chợ hộ (tài khoản thật)");
        edtShopperId.setSingleLine(true);
        if (!TextUtils.isEmpty(don.nguoiDiChoId)) {
            edtShopperId.setText(don.nguoiDiChoId);
        }
        layout.addView(edtShopperId);

        EditText edtTen = new EditText(getContext());
        edtTen.setHint("Họ tên hiển thị (tùy chọn)");
        edtTen.setSingleLine(true);
        if (!TextUtils.isEmpty(don.tenNguoiDiCho)) {
            edtTen.setText(don.tenNguoiDiCho);
        }
        layout.addView(edtTen);

        EditText edtSdt = new EditText(getContext());
        edtSdt.setHint("Số điện thoại (tùy chọn)");
        edtSdt.setInputType(InputType.TYPE_CLASS_PHONE);
        edtSdt.setSingleLine(true);
        if (!TextUtils.isEmpty(don.sdtNguoiDiCho)) {
            edtSdt.setText(don.sdtNguoiDiCho);
        }
        layout.addView(edtSdt);

        AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                .setTitle(choPhepGiuDangTim
                        ? "Xác nhận & gán • " + don.maDon
                        : "Đổi người đi chợ • " + don.maDon)
                .setView(layout)
                .setPositiveButton(choPhepGiuDangTim ? "Xác nhận & gán" : "Lưu", null)
                .setNegativeButton("Hủy", null);

        if (choPhepGiuDangTim) {
            builder.setNeutralButton("Giữ trạng thái", (dialog, which) ->
                    Toast.makeText(getContext(),
                            don.maDon + " vẫn giữ trạng thái trên hệ thống",
                            Toast.LENGTH_SHORT).show());
        }

        AlertDialog dialog = builder.create();
        dialog.setOnShowListener(d -> dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String shopperId = edtShopperId.getText().toString().trim();
            String ten = edtTen.getText().toString().trim();
            String sdt = edtSdt.getText().toString().trim();
            if (TextUtils.isEmpty(shopperId)) {
                edtShopperId.setError("Vui lòng nhập UUID người đi chợ");
                return;
            }
            String tenHienThi = TextUtils.isEmpty(ten) ? rutGonMaNguoiDiCho(shopperId) : ten;
            ganNguoiDiChoQuaApi(don, shopperId, tenHienThi, sdt);
            dialog.dismiss();
        }));
        dialog.show();
    }

    private String boDauTiengViet(String text) {
        if (text == null) return "";
        String temp = Normalizer.normalize(text, Normalizer.Form.NFD);
        Pattern pattern = Pattern.compile("\\p{InCombiningDiacriticalMarks}+");
        return pattern.matcher(temp).replaceAll("")
                .replace('đ', 'd')
                .replace('Đ', 'D')
                .toLowerCase(Locale.ROOT);
    }

    private static class DonDiChoAdapter extends RecyclerView.Adapter<DonDiChoAdapter.DonViewHolder> {

        interface OnDonDiChoActionListener {
            void onXemChiTiet(DonDiCho don);
            void onGanNguoiDiCho(DonDiCho don);
        }

        private final List<DonDiCho> danhSach;
        private final Map<String, List<KhieuNaiFragment.KhieuNai>> khieuNaiTheoDon;
        private final OnDonDiChoActionListener listener;

        DonDiChoAdapter(List<DonDiCho> danhSach,
                        Map<String, List<KhieuNaiFragment.KhieuNai>> khieuNaiTheoDon,
                        OnDonDiChoActionListener listener) {
            this.danhSach = danhSach;
            this.khieuNaiTheoDon = khieuNaiTheoDon;
            this.listener = listener;
        }

        @NonNull
        @Override
        public DonViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
            View v = LayoutInflater.from(parent.getContext())
                    .inflate(R.layout.item_don_di_cho, parent, false);
            return new DonViewHolder(v);
        }

        @Override
        public void onBindViewHolder(@NonNull DonViewHolder holder, int position) {
            DonDiCho don = danhSach.get(position);
            List<KhieuNaiFragment.KhieuNai> dsKn = khieuNaiTheoDon.get(don.id);
            int soKn = dsKn != null ? dsKn.size() : 0;

            holder.tvMaDonHang.setText(don.maDon
                    + (TextUtils.isEmpty(don.tenCho) ? "" : " · " + don.tenCho)
                    + (soKn > 0 ? " · Có " + soKn + " khiếu nại" : ""));
            holder.tvKhachHangDon.setText("Khách: " + rutGonKhachHang(don.tenKhachHang)
                    + (TextUtils.isEmpty(don.sdtKhachHang) ? "" : " (" + don.sdtKhachHang + ")")
                    + (TextUtils.isEmpty(don.khungGio) ? "" : " • " + don.khungGio));
            holder.tvDanhSachMonTomTat.setText("Mặt hàng: " + don.tomTatMon);
            holder.tvTongTienDon.setText("Tổng tiền: " + dinhDangTien(don.tongTien));

            boolean chuaCoNguoi = TextUtils.isEmpty(don.tenNguoiDiCho) && TextUtils.isEmpty(don.nguoiDiChoId);
            if (chuaCoNguoi) {
                if ("pending".equals(don.trangThai)) {
                    holder.tvNguoiDiChoDon.setText("Người đi chợ hộ: Đang tìm người đi chợ");
                    holder.tvNguoiDiChoDon.setTextColor(Color.parseColor("#B45309"));
                } else if (laTrangThaiKetThuc(don.trangThai)) {
                    holder.tvNguoiDiChoDon.setText("Người đi chợ hộ: Không ghi nhận");
                    holder.tvNguoiDiChoDon.setTextColor(Color.parseColor("#64748B"));
                } else {
                    holder.tvNguoiDiChoDon.setText("Người đi chợ hộ: Chưa cập nhật");
                    holder.tvNguoiDiChoDon.setTextColor(Color.parseColor("#475569"));
                }
            } else {
                String ten = !TextUtils.isEmpty(don.tenNguoiDiCho) ? don.tenNguoiDiCho : don.nguoiDiChoId;
                String sdt = TextUtils.isEmpty(don.sdtNguoiDiCho) ? "" : " (" + don.sdtNguoiDiCho + ")";
                holder.tvNguoiDiChoDon.setText("Người đi chợ hộ: " + ten + sdt);
                holder.tvNguoiDiChoDon.setTextColor(Color.parseColor("#0F766E"));
            }

            holder.tvBadgeTrangThaiDon.setText(layNhanTrangThai(don.trangThai, chuaCoNguoi));
            String badgeBg;
            String badgeText;
            if ("delivered".equals(don.trangThai) || "completed".equals(don.trangThai)) {
                badgeBg = "#DCFCE7";
                badgeText = "#15803D";
            } else if ("confirmed".equals(don.trangThai)
                    || "preparing".equals(don.trangThai)
                    || "ready".equals(don.trangThai)
                    || "shopping".equals(don.trangThai)
                    || "delivering".equals(don.trangThai)) {
                badgeBg = "#E0F2FE";
                badgeText = "#0369A1";
            } else if ("cancelled".equals(don.trangThai)) {
                badgeBg = "#FEE2E2";
                badgeText = "#B91C1C";
            } else {
                badgeBg = "#FEF3C7";
                badgeText = "#B45309";
            }
            apDungNenBadge(holder.tvBadgeTrangThaiDon, badgeBg);
            holder.tvBadgeTrangThaiDon.setTextColor(Color.parseColor(badgeText));

            if (!TextUtils.isEmpty(don.lyDoHuy)) {
                holder.tvGhiChuHuyDon.setVisibility(View.VISIBLE);
                holder.tvGhiChuHuyDon.setText("Lý do hủy: " + don.lyDoHuy);
            } else {
                holder.tvGhiChuHuyDon.setVisibility(View.GONE);
            }

            boolean daKetThuc = laTrangThaiKetThuc(don.trangThai);
            holder.btnGanNguoiDiCho.setVisibility(daKetThuc ? View.GONE : View.VISIBLE);
            if ("pending".equals(don.trangThai) && chuaCoNguoi) {
                holder.btnGanNguoiDiCho.setText("Xác nhận & gán");
            } else {
                holder.btnGanNguoiDiCho.setText(chuaCoNguoi ? "Gán người đi chợ" : "Đổi người đi chợ");
            }
            holder.btnGanNguoiDiCho.setMaxLines(1);
            holder.btnGanNguoiDiCho.setEllipsize(TextUtils.TruncateAt.END);

            holder.btnChiTietDon.setOnClickListener(v -> listener.onXemChiTiet(don));
            holder.btnGanNguoiDiCho.setOnClickListener(v -> listener.onGanNguoiDiCho(don));
        }

        private static void apDungNenBadge(TextView tv, String bgHex) {
            float d = tv.getResources().getDisplayMetrics().density;
            tv.setBackgroundResource(R.drawable.bg_pill_shape);
            if (tv.getBackground() instanceof GradientDrawable) {
                GradientDrawable gd = (GradientDrawable) tv.getBackground().mutate();
                gd.setCornerRadius(999f * d);
                gd.setColor(Color.parseColor(bgHex));
            }
        }

        @Override
        public int getItemCount() {
            return danhSach.size();
        }

        static class DonViewHolder extends RecyclerView.ViewHolder {
            TextView tvMaDonHang, tvBadgeTrangThaiDon, tvKhachHangDon, tvDanhSachMonTomTat,
                    tvTongTienDon, tvNguoiDiChoDon, tvGhiChuHuyDon;
            Button btnChiTietDon, btnGanNguoiDiCho;

            DonViewHolder(@NonNull View itemView) {
                super(itemView);
                tvMaDonHang = itemView.findViewById(R.id.tvMaDonHang);
                tvBadgeTrangThaiDon = itemView.findViewById(R.id.tvBadgeTrangThaiDon);
                tvKhachHangDon = itemView.findViewById(R.id.tvKhachHangDon);
                tvDanhSachMonTomTat = itemView.findViewById(R.id.tvDanhSachMonTomTat);
                tvTongTienDon = itemView.findViewById(R.id.tvTongTienDon);
                tvNguoiDiChoDon = itemView.findViewById(R.id.tvNguoiDiChoDon);
                tvGhiChuHuyDon = itemView.findViewById(R.id.tvGhiChuHuyDon);
                btnChiTietDon = itemView.findViewById(R.id.btnChiTietDon);
                btnGanNguoiDiCho = itemView.findViewById(R.id.btnGanNguoiDiCho);
            }
        }
    }
}