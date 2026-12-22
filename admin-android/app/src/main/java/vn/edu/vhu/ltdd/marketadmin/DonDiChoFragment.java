package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.app.DatePickerDialog;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.EditText;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import java.lang.reflect.Field;
import java.text.Normalizer;
import java.text.NumberFormat;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Date;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TimeZone;
import java.util.regex.Pattern;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class DonDiChoFragment extends Fragment {

    private View cardMoKhieuNai;
    private View flIconKhieuNai;
    private TextView tvBadgeSoKhieuNai;
    private RecyclerView rvDonDiCho;
    private TextView tvThongKeDonDiCho;
    private TextView tvTrongDonDiCho;
    private TextView tvNgayDonHang;
    private EditText edtTimKiemDon;
    private Button btnLocDonAll, btnLocDonChoNhan, btnLocDonDangGiao, btnLocDonHoanTat, btnLocDonHuy;

    public static final List<DonDiCho> tatCaDonDiCho = new ArrayList<>();
    public static final List<NguoiDiChoTaiKhoan> danhSachNguoiDiCho = new ArrayList<>();

    private final List<DonDiCho> danhSachHienThi = new ArrayList<>();
    private final Map<String, List<KhieuNaiFragment.KhieuNai>> khieuNaiTheoDon = new HashMap<>();
    private final Map<String, String> tenKhachHangTheoId = new HashMap<>();
    private final Map<String, String> tenShopperTheoId = new HashMap<>();
    private final Calendar ngayDangChon = Calendar.getInstance(TimeZone.getTimeZone("Asia/Ho_Chi_Minh"));
    private DonDiChoAdapter adapter;

    private String trangThaiDangLoc = "all";
    private String tuKhoaTimKiem = "";
    private String thongBaoLoiShopper = "";

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> {
                danhSachNguoiDiCho.clear();
                tenShopperTheoId.clear();
                taiDanhSachNguoiDiCho(marketId);
                taiDanhSachKhachHang();
                taiDonTheoCho(marketId, marketName);
            };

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
        public final String customerId;
        public String tenKhachHang;
        public final String sdtKhachHang;
        public final String diaChiGiao;
        public final String khungGio;
        public final String ngayDatKey;
        public final String tomTatMon;
        public final long phiDichVu;
        public final long tongTien;
        public String nguoiDiChoId;
        public String tenNguoiDiCho;
        public String sdtNguoiDiCho;
        public String trangThai;
        public String lyDoHuy;

        public DonDiCho(String id, String maDon, String marketId, String tenCho,
                        String customerId, String tenKhachHang, String sdtKhachHang,
                        String diaChiGiao, String khungGio, String ngayDatKey, String tomTatMon,
                        long phiDichVu, long tongTien, String nguoiDiChoId,
                        String tenNguoiDiCho, String sdtNguoiDiCho,
                        String trangThai, String lyDoHuy) {
            this.id = id;
            this.maDon = maDon;
            this.marketId = marketId;
            this.tenCho = tenCho;
            this.customerId = customerId;
            this.tenKhachHang = tenKhachHang;
            this.sdtKhachHang = sdtKhachHang;
            this.diaChiGiao = diaChiGiao;
            this.khungGio = khungGio;
            this.ngayDatKey = ngayDatKey;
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
        NumberFormat nf = NumberFormat.getInstance(Locale.forLanguageTag("vi-VN"));
        return nf.format(soTien) + " đ";
    }

    private static Date parseIsoDate(String raw) {
        if (TextUtils.isEmpty(raw)) return null;
        String s = raw.trim();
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
                if (d != null) return d;
            } catch (Exception ignored) {
            }
        }
        return null;
    }

    private static String dinhDangThoiGian(String raw) {
        if (TextUtils.isEmpty(raw)) return "";
        Date date = parseIsoDate(raw);
        if (date != null) {
            SimpleDateFormat out = new SimpleDateFormat("dd/MM/yyyy • HH:mm", Locale.getDefault());
            out.setTimeZone(TimeZone.getTimeZone("Asia/Ho_Chi_Minh"));
            return out.format(date);
        }
        return raw.trim();
    }

    private static String layKhoaNgayLocal(long millis) {
        SimpleDateFormat out = new SimpleDateFormat("yyyy-MM-dd", Locale.US);
        out.setTimeZone(TimeZone.getTimeZone("Asia/Ho_Chi_Minh"));
        return out.format(new Date(millis));
    }

    private static String layKhoaNgayTuChuoi(String raw) {
        if (TextUtils.isEmpty(raw)) return "";
        Date date = parseIsoDate(raw);
        if (date != null) {
            return layKhoaNgayLocal(date.getTime());
        }
        String s = raw.trim();
        return s.length() >= 10 ? s.substring(0, 10) : "";
    }

    private static String layTruongNgayDat(ApiModels.Order o) {
        if (o == null) return "";
        String[] candidates = {"createdAt", "created_at", "orderDate", "order_date", "deliverySlot"};
        for (String name : candidates) {
            try {
                Field f = o.getClass().getField(name);
                Object v = f.get(o);
                if (v != null && !TextUtils.isEmpty(String.valueOf(v).trim())) {
                    return String.valueOf(v).trim();
                }
            } catch (Exception ignored) {
            }
        }
        return o.deliverySlot != null ? o.deliverySlot.trim() : "";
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

        cardMoKhieuNai = view.findViewById(R.id.cardMoKhieuNai);
        flIconKhieuNai = view.findViewById(R.id.flIconKhieuNai);
        tvBadgeSoKhieuNai = view.findViewById(R.id.tvBadgeSoKhieuNai);

        rvDonDiCho = view.findViewById(R.id.rvDonDiCho);
        tvThongKeDonDiCho = view.findViewById(R.id.tvThongKeDonDiCho);
        tvTrongDonDiCho = view.findViewById(R.id.tvTrongDonDiCho);
        tvNgayDonHang = view.findViewById(R.id.tvNgayDonHang);
        edtTimKiemDon = view.findViewById(R.id.edtTimKiemDon);

        btnLocDonAll = view.findViewById(R.id.btnLocDonAll);
        btnLocDonChoNhan = view.findViewById(R.id.btnLocDonChoNhan);
        btnLocDonDangGiao = view.findViewById(R.id.btnLocDonDangGiao);
        btnLocDonHoanTat = view.findViewById(R.id.btnLocDonHoanTat);
        btnLocDonHuy = view.findViewById(R.id.btnLocDonHuy);

        if (btnLocDonHoanTat != null) {
            btnLocDonHoanTat.setText("Đã giao");
        }

        thietLapTheKhieuNai();
        thietLapBoLocNgay();
        thietLapBoLocVaTimKiem();
        thietLapRecyclerView();
        apDungBoLoc();

        return view;
    }

    private void thietLapBoLocNgay() {
        View btnNgayTruoc = getView() != null ? getView().findViewById(R.id.btnNgayTruoc) : null;
        View btnNgaySau = getView() != null ? getView().findViewById(R.id.btnNgaySau) : null;
        if (btnNgayTruoc != null) {
            btnNgayTruoc.setOnClickListener(v -> {
                ngayDangChon.add(Calendar.DAY_OF_YEAR, -1);
                capNhatNhanNgayDon();
                apDungBoLoc();
            });
        }
        if (btnNgaySau != null) {
            btnNgaySau.setOnClickListener(v -> {
                ngayDangChon.add(Calendar.DAY_OF_YEAR, 1);
                capNhatNhanNgayDon();
                apDungBoLoc();
            });
        }
        if (tvNgayDonHang != null) {
            tvNgayDonHang.setOnClickListener(v -> {
                if (getContext() == null) return;
                new DatePickerDialog(
                        getContext(),
                        (picker, year, month, dayOfMonth) -> {
                            ngayDangChon.set(Calendar.YEAR, year);
                            ngayDangChon.set(Calendar.MONTH, month);
                            ngayDangChon.set(Calendar.DAY_OF_MONTH, dayOfMonth);
                            capNhatNhanNgayDon();
                            apDungBoLoc();
                        },
                        ngayDangChon.get(Calendar.YEAR),
                        ngayDangChon.get(Calendar.MONTH),
                        ngayDangChon.get(Calendar.DAY_OF_MONTH)
                ).show();
            });
        }
        capNhatNhanNgayDon();
    }

    private void capNhatNhanNgayDon() {
        if (tvNgayDonHang == null) return;
        SimpleDateFormat out = new SimpleDateFormat("dd/MM/yyyy", Locale.getDefault());
        out.setTimeZone(TimeZone.getTimeZone("Asia/Ho_Chi_Minh"));
        String keyChon = layKhoaNgayLocal(ngayDangChon.getTimeInMillis());
        String keyHomNay = layKhoaNgayLocal(System.currentTimeMillis());
        String prefix = keyChon.equals(keyHomNay) ? "Hôm nay • " : "";
        tvNgayDonHang.setText(prefix + out.format(ngayDangChon.getTime()));
    }

    private void thietLapTheKhieuNai() {
        float d = getResources().getDisplayMetrics().density;

        if (cardMoKhieuNai != null) {
            GradientDrawable bgCard = new GradientDrawable();
            bgCard.setColor(Color.parseColor("#ECFDF5"));
            bgCard.setCornerRadius(16f * d);
            bgCard.setStroke(Math.round(d), Color.parseColor("#A7F3D0"));
            cardMoKhieuNai.setBackground(bgCard);

            cardMoKhieuNai.setOnClickListener(v -> {
                if (getActivity() instanceof MainActivity) {
                    ((MainActivity) getActivity()).moFragmentCon(new KhieuNaiFragment(), "Xử lý khiếu nại");
                } else {
                    requireActivity().getSupportFragmentManager()
                            .beginTransaction()
                            .replace(R.id.fragment_container, new KhieuNaiFragment())
                            .addToBackStack("Xử lý khiếu nại")
                            .commit();
                }
            });
        }

        if (flIconKhieuNai != null) {
            GradientDrawable bgIcon = new GradientDrawable();
            bgIcon.setColor(Color.parseColor("#166534"));
            bgIcon.setCornerRadius(12f * d);
            flIconKhieuNai.setBackground(bgIcon);
        }

        if (tvBadgeSoKhieuNai != null) {
            GradientDrawable bgPill = new GradientDrawable();
            bgPill.setColor(Color.parseColor("#FFF7ED"));
            bgPill.setCornerRadius(999f * d);
            bgPill.setStroke(Math.round(d), Color.parseColor("#FDBA74"));
            tvBadgeSoKhieuNai.setBackground(bgPill);
        }
    }

    private void capNhatBadgeKhieuNai() {
        if (tvBadgeSoKhieuNai == null) return;
        int choXuLy = 0;
        String currentMarketId = MarketRepository.currentMarketId;

        for (KhieuNaiFragment.KhieuNai kn : KhieuNaiFragment.tatCaKhieuNai) {
            if (kn == null) continue;
            String mId = KhieuNaiFragment.orderMarketMap.get(kn.donId);
            boolean hopCho = TextUtils.isEmpty(currentMarketId)
                    || TextUtils.isEmpty(mId)
                    || currentMarketId.equals(mId);
            if (!hopCho) continue;

            String st = kn.trangThai != null ? kn.trangThai.trim().toLowerCase(Locale.ROOT) : "";
            if ("pending".equals(st) || "chờ xử lý".equals(st) || "open".equals(st)) {
                choXuLy++;
            }
        }

        tvBadgeSoKhieuNai.setText(choXuLy + " chờ xử lý");
        tvBadgeSoKhieuNai.setVisibility(View.VISIBLE);
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        danhSachNguoiDiCho.clear();
        tenShopperTheoId.clear();
        taiDanhSachNguoiDiCho(MarketRepository.currentMarketId);
        taiDanhSachKhachHang();
        taiDonTheoCho(MarketRepository.currentMarketId, MarketRepository.currentMarketName);
    }

    @Override
    public void onStop() {
        super.onStop();
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    private void taiDanhSachKhachHang() {
        if (getContext() == null) return;

        ApiClient.get(getContext()).getUsersByRole("customer", null)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.User>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.User>> response) {
                        if (!isAdded()) return;
                        if (response.isSuccessful() && response.body() != null
                                && response.body().data != null && !response.body().data.isEmpty()) {
                            for (ApiModels.User u : response.body().data) {
                                if (u == null || TextUtils.isEmpty(u.id)) continue;
                                String ten = !TextUtils.isEmpty(u.fullName) ? u.fullName.trim() : u.email;
                                if (!TextUtils.isEmpty(ten)) {
                                    tenKhachHangTheoId.put(u.id.trim(), ten);
                                }
                            }
                            dongBoTenNguoiDung();
                            apDungBoLoc();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.User>> call,
                                          @NonNull Throwable t) {
                    }
                });
    }

    private void taiDanhSachNguoiDiCho(String marketId) {
        if (getContext() == null) return;

        thongBaoLoiShopper = "";
        String targetMarketId = !TextUtils.isEmpty(marketId) ? marketId.trim() : null;
        ApiClient.get(getContext()).getUsersByRole("shopper", targetMarketId)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.User>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.User>> response) {
                        if (!isAdded()) return;
                        danhSachNguoiDiCho.clear();
                        tenShopperTheoId.clear();

                        if (response.isSuccessful() && response.body() != null
                                && response.body().data != null && !response.body().data.isEmpty()) {
                            for (ApiModels.User u : response.body().data) {
                                if (u == null || TextUtils.isEmpty(u.id)) continue;
                                if (!TextUtils.isEmpty(targetMarketId)
                                        && !TextUtils.isEmpty(u.marketId)
                                        && !targetMarketId.equals(u.marketId.trim())) {
                                    continue;
                                }
                                String ten = !TextUtils.isEmpty(u.fullName) ? u.fullName.trim() : u.email;
                                String sdt = u.phone != null ? u.phone.trim() : "";
                                String id = u.id.trim();
                                danhSachNguoiDiCho.add(new NguoiDiChoTaiKhoan(id, ten, sdt));
                                if (!TextUtils.isEmpty(ten)) {
                                    tenShopperTheoId.put(id, ten);
                                }
                            }
                            if (danhSachNguoiDiCho.isEmpty()) {
                                thongBaoLoiShopper = "Chưa có người đi chợ hộ nào cho chợ này trên Render.";
                            }
                            dongBoTenNguoiDung();
                            apDungBoLoc();
                        } else {
                            thongBaoLoiShopper = "Chưa có dữ liệu người đi chợ hộ trên Render.";
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.User>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        danhSachNguoiDiCho.clear();
                        tenShopperTheoId.clear();
                        thongBaoLoiShopper = "Không kết nối được API người đi chợ hộ trên Render: " + t.getMessage();
                    }
                });
    }

    private void dongBoTenNguoiDung() {
        for (DonDiCho don : tatCaDonDiCho) {
            if (!TextUtils.isEmpty(don.customerId) && tenKhachHangTheoId.containsKey(don.customerId)) {
                don.tenKhachHang = tenKhachHangTheoId.get(don.customerId);
            }
            if (!TextUtils.isEmpty(don.nguoiDiChoId) && tenShopperTheoId.containsKey(don.nguoiDiChoId)) {
                don.tenNguoiDiCho = tenShopperTheoId.get(don.nguoiDiChoId);
            }
        }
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
                .enqueue(new Callback<>() {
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

                                    String customerId = o.customerId != null ? o.customerId.trim() : "";
                                    String khachHang;
                                    if (!TextUtils.isEmpty(o.customerName)) {
                                        khachHang = o.customerName.trim();
                                    } else if (!TextUtils.isEmpty(customerId) && tenKhachHangTheoId.containsKey(customerId)) {
                                        khachHang = tenKhachHangTheoId.get(customerId);
                                    } else if (!TextUtils.isEmpty(customerId)) {
                                        khachHang = customerId;
                                    } else {
                                        khachHang = "Khách hàng";
                                    }

                                    String tomTat = !TextUtils.isEmpty(o.deliveryNote)
                                            ? o.deliveryNote.trim()
                                            : "Xem chi tiết mặt hàng trong đơn";

                                    String shopperId = o.shopperId != null ? o.shopperId.trim() : "";
                                    String tenShopperHienThi = (!TextUtils.isEmpty(shopperId) && tenShopperTheoId.containsKey(shopperId))
                                            ? tenShopperTheoId.get(shopperId)
                                            : rutGonMaNguoiDiCho(shopperId);

                                    String ngayDatRaw = layTruongNgayDat(o);
                                    String ngayDatKey = layKhoaNgayTuChuoi(ngayDatRaw);

                                    tatCaDonDiCho.add(new DonDiCho(
                                            orderId,
                                            maDonHienThi,
                                            o.marketId != null ? o.marketId.trim() : (targetMarketId != null ? targetMarketId : ""),
                                            tenCho,
                                            customerId,
                                            khachHang,
                                            "",
                                            o.deliveryAddress != null ? o.deliveryAddress : "",
                                            dinhDangThoiGian(ngayDatRaw),
                                            ngayDatKey,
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
                        } else if (!response.isSuccessful()) {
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

    private void ganNguoiDiChoQuaApi(DonDiCho don, String shopperId, String tenHienThi) {
        if (getContext() == null || TextUtils.isEmpty(don.id)) return;

        ApiClient.get(getContext())
                .assignOrderShopper(don.id, new ApiModels.AssignShopperRequest(shopperId))
                .enqueue(new Callback<>() {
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
        String ngayChonKey = layKhoaNgayLocal(ngayDangChon.getTimeInMillis());
        int tongTheoNgay = 0;
        int soDangXuLy = 0;
        int soDaGiao = 0;

        danhSachHienThi.clear();
        for (DonDiCho don : tatCaDonDiCho) {
            boolean hopCho = TextUtils.isEmpty(currentMarketId)
                    || TextUtils.isEmpty(don.marketId)
                    || currentMarketId.equals(don.marketId);
            if (!hopCho) continue;

            if (TextUtils.isEmpty(don.ngayDatKey) || !ngayChonKey.equals(don.ngayDatKey)) {
                continue;
            }

            tongTheoNgay++;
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

        tvThongKeDonDiCho.setText("Tổng: " + tongTheoNgay
                + " đơn • Đang xử lý: " + soDangXuLy
                + " • Đã giao: " + soDaGiao);

        capNhatBadgeKhieuNai();
        adapter.notifyDataSetChanged();
        tvTrongDonDiCho.setText(tongTheoNgay == 0
                ? "Không có đơn nào đặt trong ngày đã chọn"
                : "Không có đơn phù hợp bộ lọc");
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
                + "\nThời gian đặt: " + (TextUtils.isEmpty(don.khungGio) ? "Trong ngày" : don.khungGio)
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
                    (dialog, which) -> hienDialogKhieuNaiCuaDon(don, dsKn));
        }
        builder.show();
    }

    private void hienDialogKhieuNaiCuaDon(DonDiCho don, List<KhieuNaiFragment.KhieuNai> dsKn) {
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

        if (danhSachNguoiDiCho.isEmpty()) {
            String thongBao = !TextUtils.isEmpty(thongBaoLoiShopper)
                    ? thongBaoLoiShopper
                    : "Chưa tải được danh sách người đi chợ hộ từ Render.";
            new AlertDialog.Builder(getContext())
                    .setTitle("Không có người đi chợ hộ")
                    .setMessage(thongBao)
                    .setPositiveButton("Thử lại", (dialog, which) ->
                            taiDanhSachNguoiDiCho(MarketRepository.currentMarketId))
                    .setNegativeButton("Đóng", null)
                    .show();
            return;
        }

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
                    ganNguoiDiChoQuaApi(don, duocChon.id, duocChon.hoTen);
                })
                .setNegativeButton("Hủy", null);

        if (choPhepGiuDangTim) {
            builder.setNeutralButton("Giữ trạng thái", (dialog, which) ->
                    Toast.makeText(getContext(),
                            don.maDon + " vẫn giữ trạng thái trên hệ thống",
                            Toast.LENGTH_SHORT).show());
        }
        builder.show();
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
                    + (soKn > 0 ? " · Có " + soKn + " khiếu nại" : ""));
            holder.tvKhachHangDon.setText("Khách hàng: " + rutGonKhachHang(don.tenKhachHang)
                    + (TextUtils.isEmpty(don.khungGio) ? "" : "\n" + don.khungGio));
            holder.tvDanhSachMonTomTat.setText("Địa chỉ: " + don.diaChiGiao);
            holder.tvTongTienDon.setText("Tổng tiền: " + dinhDangTien(don.tongTien));

            boolean chuaCoNguoi = TextUtils.isEmpty(don.tenNguoiDiCho) && TextUtils.isEmpty(don.nguoiDiChoId);
            if (chuaCoNguoi) {
                if ("pending".equals(don.trangThai)) {
                    holder.tvNguoiDiChoDon.setText("Người đi chợ hộ:\nĐang tìm người đi chợ");
                    holder.tvNguoiDiChoDon.setTextColor(Color.parseColor("#B45309"));
                } else if (laTrangThaiKetThuc(don.trangThai)) {
                    holder.tvNguoiDiChoDon.setText("Người đi chợ hộ:\nKhông ghi nhận");
                    holder.tvNguoiDiChoDon.setTextColor(Color.parseColor("#64748B"));
                } else {
                    holder.tvNguoiDiChoDon.setText("Người đi chợ hộ:\nChưa cập nhật");
                    holder.tvNguoiDiChoDon.setTextColor(Color.parseColor("#475569"));
                }
            } else {
                String ten = !TextUtils.isEmpty(don.tenNguoiDiCho) ? don.tenNguoiDiCho : don.nguoiDiChoId;
                String sdt = TextUtils.isEmpty(don.sdtNguoiDiCho) ? "" : " (" + don.sdtNguoiDiCho + ")";
                holder.tvNguoiDiChoDon.setText("Người đi chợ hộ:\n" + ten + sdt);
                holder.tvNguoiDiChoDon.setTextColor(Color.parseColor("#065F46"));
            }

            holder.tvBadgeTrangThaiDon.setText(layNhanTrangThai(don.trangThai, chuaCoNguoi));
            String badgeBg;
            String badgeText;
            String stripeColor;
            if ("delivered".equals(don.trangThai) || "completed".equals(don.trangThai)) {
                badgeBg = "#DCFCE7";
                badgeText = "#15803D";
                stripeColor = "#22C55E";
            } else if ("confirmed".equals(don.trangThai)
                    || "preparing".equals(don.trangThai)
                    || "ready".equals(don.trangThai)
                    || "shopping".equals(don.trangThai)
                    || "delivering".equals(don.trangThai)) {
                badgeBg = "#E0F2FE";
                badgeText = "#0369A1";
                stripeColor = "#0EA5E9";
            } else if ("cancelled".equals(don.trangThai)) {
                badgeBg = "#FEE2E2";
                badgeText = "#B91C1C";
                stripeColor = "#EF4444";
            } else {
                badgeBg = "#FEF3C7";
                badgeText = "#B45309";
                stripeColor = "#F59E0B";
            }
            apDungNenBadge(holder.tvBadgeTrangThaiDon, badgeBg);
            holder.tvBadgeTrangThaiDon.setTextColor(Color.parseColor(badgeText));
            if (holder.viewTrangThaiStripe != null) {
                holder.viewTrangThaiStripe.setBackgroundColor(Color.parseColor(stripeColor));
            }

            if (!TextUtils.isEmpty(don.lyDoHuy)) {
                holder.tvGhiChuHuyDon.setVisibility(View.VISIBLE);
                holder.tvGhiChuHuyDon.setText("Lý do hủy: " + don.lyDoHuy);
            } else {
                holder.tvGhiChuHuyDon.setVisibility(View.GONE);
            }

            boolean daKetThuc = laTrangThaiKetThuc(don.trangThai);
            holder.btnGanNguoiDiCho.setVisibility(daKetThuc ? View.GONE : View.VISIBLE);
            if ("pending".equals(don.trangThai) && chuaCoNguoi) {
                holder.btnGanNguoiDiCho.setText("Gán người ›");
            } else {
                holder.btnGanNguoiDiCho.setText(chuaCoNguoi ? "Gán người ›" : "Đổi người ›");
            }
            holder.btnGanNguoiDiCho.setMaxLines(1);
            holder.btnGanNguoiDiCho.setEllipsize(TextUtils.TruncateAt.END);

            holder.itemView.setOnClickListener(v -> listener.onXemChiTiet(don));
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
            View viewTrangThaiStripe;
            TextView tvMaDonHang, tvBadgeTrangThaiDon, tvKhachHangDon, tvDanhSachMonTomTat,
                    tvTongTienDon, tvNguoiDiChoDon, tvGhiChuHuyDon;
            Button btnChiTietDon, btnGanNguoiDiCho;

            DonViewHolder(@NonNull View itemView) {
                super(itemView);
                viewTrangThaiStripe = itemView.findViewById(R.id.viewTrangThaiStripe);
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