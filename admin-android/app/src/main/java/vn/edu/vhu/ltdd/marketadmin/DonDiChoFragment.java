package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.Editable;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.text.style.ForegroundColorSpan;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.EditText;
import android.widget.ProgressBar;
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
import java.util.Arrays;
import java.util.Collections;
import java.util.Date;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TimeZone;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.regex.Pattern;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.api.OrderPaymentActionHelper;
import vn.edu.vhu.ltdd.marketadmin.api.OrderStatusActionHelper;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class DonDiChoFragment extends Fragment {

    private static final Set<String> TRANG_THAI_CHO_XU_LY_KN = new HashSet<>(Arrays.asList(
            "pending", "open", "waiting", "new", "in_review", "chờ xử lý", "cho xu ly"
    ));

    private View cardMoKhieuNai;
    private View flIconKhieuNai;
    private TextView tvBadgeSoKhieuNai;
    private RecyclerView rvDonDiCho;
    private TextView tvThongKeDonDiCho;
    private TextView tvTrongDonDiCho;
    private EditText edtTimKiemDon;
    private Button btnLocDonAll, btnLocDonChoNhan, btnLocDonDangGiao, btnLocDonHoanTat, btnLocDonHuy;

    public static final List<DonDiCho> tatCaDonDiCho = new ArrayList<>();
    public static final List<NguoiDiChoTaiKhoan> danhSachNguoiDiCho = new ArrayList<>();

    private final List<DonDiCho> danhSachHienThi = new ArrayList<>();
    private final Map<String, List<KhieuNaiFragment.KhieuNai>> khieuNaiTheoDon = new HashMap<>();
    private final Map<String, Integer> choXuLyKhieuNaiTheoDon = new HashMap<>();
    private final Map<String, String> tenKhachHangTheoId = new HashMap<>();
    private final Map<String, String> tenShopperTheoId = new HashMap<>();
    private DonDiChoAdapter adapter;

    private String trangThaiDangLoc = "pending";
    private String tuKhoaTimKiem = "";
    private String thongBaoLoiShopper = "";
    private int tongKhieuNaiChoXuLyApi = -1;
    private int soChoGanHienTai = 0;

    private boolean dangTaiDon = false;
    @Nullable
    private String loiTaiDon = null;
    private int orderRequestVersion = 0;
    private int shopperRequestVersion = 0;
    private int complaintRequestVersion = 0;
    private final AtomicBoolean dangCapNhatTrangThaiDon = new AtomicBoolean(false);
    @Nullable
    private Call<ApiModels.ItemResponse<ApiModels.Order>> capNhatTrangThaiDangChay = null;
    private final AtomicBoolean dangXacNhanThanhToan = new AtomicBoolean(false);
    @Nullable
    private Call<ApiModels.ItemResponse<ApiModels.Order>> xacNhanThanhToanDangChay = null;
    @Nullable
    private AlertDialog dialogChiTietDangMo = null;
    @Nullable
    private Runnable capNhatDialogChiTietDangMo = null;

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> kichHoatTaiDuLieuTheoCho(marketId, marketName);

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
        public final String tomTatMon;
        public final long phiDichVu;
        public final long tongTien;
        public String nguoiDiChoId;
        public String tenNguoiDiCho;
        public String sdtNguoiDiCho;
        public String trangThai;
        public String lyDoHuy;
        public String paymentMethod;
        public String paymentStatus;
        public String paymentReference;
        public String paymentConfirmedAt;
        public String paymentConfirmationNote;

        public DonDiCho(String id, String maDon, String marketId, String tenCho,
                        String customerId, String tenKhachHang, String sdtKhachHang,
                        String diaChiGiao, String khungGio, String tomTatMon,
                        long phiDichVu, long tongTien, String nguoiDiChoId,
                        String tenNguoiDiCho, String sdtNguoiDiCho,
                        String trangThai, String lyDoHuy,
                        String paymentMethod, String paymentStatus, String paymentReference,
                        String paymentConfirmedAt, String paymentConfirmationNote) {
            this.id = id;
            this.maDon = maDon;
            this.marketId = marketId;
            this.tenCho = tenCho;
            this.customerId = customerId;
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
            this.paymentMethod = OrderPaymentActionHelper.normalizePaymentMethod(paymentMethod);
            this.paymentStatus = OrderPaymentActionHelper.normalizePaymentStatus(paymentStatus);
            this.paymentReference = paymentReference != null ? paymentReference.trim() : "";
            this.paymentConfirmedAt = paymentConfirmedAt != null ? paymentConfirmedAt.trim() : "";
            this.paymentConfirmationNote = paymentConfirmationNote != null ? paymentConfirmationNote.trim() : "";
        }
    }

    private static boolean daGanNguoiDiCho(@Nullable DonDiCho don) {
        if (don == null) return false;
        return !TextUtils.isEmpty(don.nguoiDiChoId) || !TextUtils.isEmpty(don.tenNguoiDiCho);
    }

    private static boolean laDonChoGan(@Nullable DonDiCho don) {
        if (don == null) return false;
        if (laTrangThaiKetThuc(don.trangThai)) return false;
        return !daGanNguoiDiCho(don) && "pending".equals(don.trangThai);
    }

    private static String layNhanTrangThai(String trangThai, boolean chuaCoNguoi) {
        if ("pending".equals(trangThai)) {
            return chuaCoNguoi ? "Đang tìm người đi chợ" : "Chờ nhận";
        }
        if ("confirmed".equals(trangThai)) return "Đã xác nhận";
        if ("preparing".equals(trangThai)) return "Đang chuẩn bị";
        if ("ready".equals(trangThai)) return "Sẵn sàng lấy hàng";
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
        edtTimKiemDon = view.findViewById(R.id.edtTimKiemDon);

        btnLocDonAll = view.findViewById(R.id.btnLocDonAll);
        btnLocDonChoNhan = view.findViewById(R.id.btnLocDonChoNhan);
        btnLocDonDangGiao = view.findViewById(R.id.btnLocDonDangGiao);
        btnLocDonHoanTat = view.findViewById(R.id.btnLocDonHoanTat);
        btnLocDonHuy = view.findViewById(R.id.btnLocDonHuy);

        if (btnLocDonHoanTat != null) {
            btnLocDonHoanTat.setText("Đã giao");
        }
        capNhatNhanTagChoNhan(0);

        thietLapTheKhieuNai();
        thietLapBoLocVaTimKiem();
        thietLapRecyclerView();
        apDungBoLoc();

        return view;
    }

    private void capNhatNhanTagChoNhan(int soChoGan) {
        soChoGanHienTai = Math.max(0, soChoGan);
        if (btnLocDonChoNhan == null) return;

        String prefix = "Chờ nhận ";
        String countText = "(" + soChoGanHienTai + ")";
        SpannableString spannable = new SpannableString(prefix + countText);
        if (soChoGanHienTai > 0) {
            int colorSo = "pending".equals(trangThaiDangLoc)
                    ? Color.parseColor("#FEE2E2")
                    : Color.parseColor("#DC2626");
            spannable.setSpan(
                    new ForegroundColorSpan(colorSo),
                    prefix.length(),
                    spannable.length(),
                    Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
            );
        }
        btnLocDonChoNhan.setText(spannable);
    }

    @Override
    public void onDestroyView() {
        super.onDestroyView();
        orderRequestVersion++;
        shopperRequestVersion++;
        complaintRequestVersion++;
        dangTaiDon = false;
        huyCapNhatTrangThaiDangChay();
        dongDialogChiTietNeuDangMo();
        rvDonDiCho = null;
        tvThongKeDonDiCho = null;
        tvTrongDonDiCho = null;
        tvBadgeSoKhieuNai = null;
        edtTimKiemDon = null;
        btnLocDonAll = null;
        btnLocDonChoNhan = null;
        btnLocDonDangGiao = null;
        btnLocDonHoanTat = null;
        btnLocDonHuy = null;
        cardMoKhieuNai = null;
        flIconKhieuNai = null;
        adapter = null;
    }

    private void thietLapTheKhieuNai() {
        if (getContext() == null) return;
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

    private boolean laTrangThaiChoXuLyKhieuNai(@Nullable String rawStatus) {
        if (TextUtils.isEmpty(rawStatus)) return false;
        String lower = rawStatus.trim().toLowerCase(Locale.ROOT);
        String normalized = boDauTiengViet(lower);
        return TRANG_THAI_CHO_XU_LY_KN.contains(lower)
                || TRANG_THAI_CHO_XU_LY_KN.contains(normalized);
    }

    private void capNhatBadgeKhieuNai() {
        if (tvBadgeSoKhieuNai == null) return;

        if (tongKhieuNaiChoXuLyApi >= 0) {
            tvBadgeSoKhieuNai.setText(tongKhieuNaiChoXuLyApi + " chờ xử lý");
            tvBadgeSoKhieuNai.setVisibility(View.VISIBLE);
            return;
        }

        int choXuLy = 0;
        String currentMarketId = MarketRepository.currentMarketId;

        for (KhieuNaiFragment.KhieuNai kn : KhieuNaiFragment.tatCaKhieuNai) {
            if (kn == null) continue;
            String mId = KhieuNaiFragment.orderMarketMap.get(kn.donId);
            boolean hopCho = TextUtils.isEmpty(currentMarketId)
                    || TextUtils.isEmpty(mId)
                    || currentMarketId.equals(mId);
            if (!hopCho) continue;

            if (laTrangThaiChoXuLyKhieuNai(kn.trangThai)) {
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
        kichHoatTaiDuLieuTheoCho(MarketRepository.currentMarketId, MarketRepository.currentMarketName);
    }

    @Override
    public void onStop() {
        super.onStop();
        orderRequestVersion++;
        shopperRequestVersion++;
        complaintRequestVersion++;
        dangTaiDon = false;
        huyCapNhatTrangThaiDangChay();
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    private void huyCapNhatTrangThaiDangChay() {
        if (capNhatTrangThaiDangChay != null) {
            capNhatTrangThaiDangChay.cancel();
            capNhatTrangThaiDangChay = null;
        }
        dangCapNhatTrangThaiDon.set(false);
        if (xacNhanThanhToanDangChay != null) {
            xacNhanThanhToanDangChay.cancel();
            xacNhanThanhToanDangChay = null;
        }
        dangXacNhanThanhToan.set(false);
    }

    private void dongDialogChiTietNeuDangMo() {
        capNhatDialogChiTietDangMo = null;
        if (dialogChiTietDangMo != null) {
            if (dialogChiTietDangMo.isShowing()) {
                dialogChiTietDangMo.dismiss();
            }
            dialogChiTietDangMo = null;
        }
    }

    private void kichHoatTaiDuLieuTheoCho(@Nullable String marketId, @Nullable String marketName) {
        danhSachNguoiDiCho.clear();
        tenShopperTheoId.clear();
        taiDanhSachNguoiDiCho(marketId);
        taiDonTheoCho(marketId, marketName);
        taiKhieuNaiTheoCho(marketId);
    }

    private void taiKhieuNaiTheoCho(@Nullable String marketId) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null) return;
        final Context appCtx = ctx.getApplicationContext();
        final int currentVersion = ++complaintRequestVersion;
        final String targetMarketId = !TextUtils.isEmpty(marketId) ? marketId.trim() : null;

        ApiClient.get(appCtx).getComplaints(null, null, null, targetMarketId)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Complaint>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Complaint>> response) {
                        if (!isAdded() || currentVersion != complaintRequestVersion) return;
                        if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                            tongKhieuNaiChoXuLyApi = -1;
                            capNhatBadgeKhieuNai();
                            return;
                        }

                        choXuLyKhieuNaiTheoDon.clear();
                        int countChoXuLy = 0;

                        for (ApiModels.Complaint c : response.body().data) {
                            if (c == null) continue;
                            if (laTrangThaiChoXuLyKhieuNai(c.status)) {
                                countChoXuLy++;
                                String orderId = c.orderId != null ? c.orderId.trim() : "";
                                if (!TextUtils.isEmpty(orderId)) {
                                    Integer prev = choXuLyKhieuNaiTheoDon.get(orderId);
                                    choXuLyKhieuNaiTheoDon.put(orderId, (prev == null ? 0 : prev) + 1);
                                }
                            }
                        }

                        tongKhieuNaiChoXuLyApi = countChoXuLy;
                        capNhatBadgeKhieuNai();
                        if (adapter != null) {
                            adapter.notifyDataSetChanged();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Complaint>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != complaintRequestVersion) return;
                        tongKhieuNaiChoXuLyApi = -1;
                        capNhatBadgeKhieuNai();
                    }
                });
    }

    private void taiDanhSachNguoiDiCho(@Nullable String marketId) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null) return;
        final Context appCtx = ctx.getApplicationContext();
        final int currentVersion = ++shopperRequestVersion;

        danhSachNguoiDiCho.clear();
        tenShopperTheoId.clear();
        thongBaoLoiShopper = "";

        String targetMarketId = !TextUtils.isEmpty(marketId) ? marketId.trim() : null;
        if (TextUtils.isEmpty(targetMarketId)) {
            thongBaoLoiShopper = "Chưa chọn chợ để tải danh sách người đi chợ hộ.";
            return;
        }

        ApiClient.get(appCtx).getShoppers(targetMarketId)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.User>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.User>> response) {
                        if (!isAdded() || currentVersion != shopperRequestVersion) return;

                        if (response.isSuccessful() && response.body() != null
                                && response.body().data != null) {
                            for (ApiModels.User u : response.body().data) {
                                if (u == null || TextUtils.isEmpty(u.id)) continue;
                                String id = u.id.trim();
                                String ten = !TextUtils.isEmpty(u.fullName) ? u.fullName.trim() : u.email;
                                if (TextUtils.isEmpty(ten)) {
                                    ten = rutGonMaNguoiDiCho(id);
                                }
                                String sdt = u.phone != null ? u.phone.trim() : "";
                                danhSachNguoiDiCho.add(new NguoiDiChoTaiKhoan(id, ten, sdt));
                                tenShopperTheoId.put(id, ten);
                            }

                            thongBaoLoiShopper = danhSachNguoiDiCho.isEmpty()
                                    ? "Chợ này chưa có người đi chợ hộ đang hoạt động."
                                    : "";
                            dongBoTenNguoiDung();
                            apDungBoLoc();
                            return;
                        }

                        thongBaoLoiShopper = "Không tải được danh sách người đi chợ hộ (mã " + response.code() + ").";
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.User>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != shopperRequestVersion) return;
                        String msg = t.getMessage();
                        thongBaoLoiShopper = "Không kết nối được API người đi chợ hộ: "
                                + (TextUtils.isEmpty(msg) ? "lỗi mạng" : msg);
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

    private void dongBoKhieuNai(@Nullable List<ApiModels.Order> orders) {
        if (orders != null) {
            KhieuNaiFragment.orderMarketMap.clear();
            for (ApiModels.Order o : orders) {
                if (o != null && !TextUtils.isEmpty(o.id) && !TextUtils.isEmpty(o.marketId)) {
                    KhieuNaiFragment.orderMarketMap.put(o.id.trim(), o.marketId.trim());
                }
            }
        }

        khieuNaiTheoDon.clear();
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

    private void taiDonTheoCho(@Nullable String marketId, @Nullable String marketName) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null) return;
        final Context appCtx = ctx.getApplicationContext();
        final int currentVersion = ++orderRequestVersion;

        dangTaiDon = true;
        loiTaiDon = null;
        apDungBoLoc();

        final String targetMarketId = !TextUtils.isEmpty(marketId) ? marketId.trim() : null;
        final String tenCho = !TextUtils.isEmpty(marketName)
                ? marketName.trim()
                : (!TextUtils.isEmpty(MarketRepository.currentMarketName)
                   ? MarketRepository.currentMarketName.trim()
                   : "Chợ");

        ApiClient.get(appCtx).getOrders(null, null, null, targetMarketId)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Order>> response) {
                        if (!isAdded() || currentVersion != orderRequestVersion) return;
                        dangTaiDon = false;

                        List<ApiModels.Order> rawOrders = null;
                        if (response.isSuccessful() && response.body() != null) {
                            rawOrders = response.body().data;
                            List<DonDiCho> dsMoi = new ArrayList<>();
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

                                    dsMoi.add(new DonDiCho(
                                            orderId,
                                            maDonHienThi,
                                            o.marketId != null ? o.marketId.trim() : (targetMarketId != null ? targetMarketId : ""),
                                            tenCho,
                                            customerId,
                                            khachHang,
                                            "",
                                            o.deliveryAddress != null ? o.deliveryAddress : "",
                                            dinhDangThoiGian(ngayDatRaw),
                                            tomTat,
                                            Math.round(o.deliveryFee),
                                            Math.round(o.totalAmount),
                                            shopperId,
                                            tenShopperHienThi,
                                            "",
                                            o.status != null ? o.status.trim().toLowerCase(Locale.ROOT) : "pending",
                                            o.cancellationReason != null ? o.cancellationReason.trim() : "",
                                            o.paymentMethod,
                                            o.paymentStatus,
                                            o.paymentReference,
                                            o.paymentConfirmedAt,
                                            o.paymentConfirmationNote
                                    ));
                                }
                            }
                            tatCaDonDiCho.clear();
                            tatCaDonDiCho.addAll(dsMoi);
                        } else {
                            loiTaiDon = "Không tải được danh sách đơn (mã " + response.code() + ")";
                            Toast.makeText(appCtx, loiTaiDon, Toast.LENGTH_SHORT).show();
                        }

                        dongBoKhieuNai(rawOrders);
                        apDungBoLoc();
                        if (capNhatDialogChiTietDangMo != null) {
                            capNhatDialogChiTietDangMo.run();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != orderRequestVersion) return;
                        dangTaiDon = false;
                        loiTaiDon = "Lỗi kết nối khi tải danh sách đơn";
                        dongBoKhieuNai(null);
                        Toast.makeText(appCtx, loiTaiDon, Toast.LENGTH_SHORT).show();
                        apDungBoLoc();
                        if (capNhatDialogChiTietDangMo != null) {
                            capNhatDialogChiTietDangMo.run();
                        }
                    }
                });
    }

    private void ganNguoiDiChoQuaApi(DonDiCho don, String shopperId, String tenHienThi, String sdt) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null || TextUtils.isEmpty(don.id)) return;
        final Context appCtx = ctx.getApplicationContext();

        ApiClient.get(appCtx)
                .assignOrderShopper(don.id, new ApiModels.AssignShopperRequest(shopperId))
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.OrderActionResponse> call,
                                           @NonNull Response<ApiModels.OrderActionResponse> response) {
                        if (!isAdded()) return;
                        if (response.isSuccessful()) {
                            don.nguoiDiChoId = shopperId;
                            don.tenNguoiDiCho = tenHienThi;
                            don.sdtNguoiDiCho = sdt != null ? sdt : "";
                            if ("pending".equals(don.trangThai)) {
                                don.trangThai = "confirmed";
                            }
                            apDungBoLoc();
                            Toast.makeText(appCtx,
                                    "Đã gán " + tenHienThi + " cho " + don.maDon,
                                    Toast.LENGTH_SHORT).show();
                            taiDonTheoCho(MarketRepository.currentMarketId, MarketRepository.currentMarketName);
                        } else {
                            String errMsg = response.code() == 409
                                    ? "Không thể gán người đi chợ (409): cần xác nhận nhận tiền cho đơn QR hoặc kiểm tra trạng thái đơn."
                                    : "Gán người đi chợ thất bại (" + response.code() + ")";
                            Toast.makeText(appCtx, errMsg, Toast.LENGTH_LONG).show();
                            taiDonTheoCho(MarketRepository.currentMarketId, MarketRepository.currentMarketName);
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.OrderActionResponse> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        Toast.makeText(appCtx,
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
        capNhatNhanTagChoNhan(soChoGanHienTai);
    }

    private void thietLapRecyclerView() {
        adapter = new DonDiChoAdapter(danhSachHienThi, khieuNaiTheoDon, choXuLyKhieuNaiTheoDon,
                new DonDiChoAdapter.OnDonDiChoActionListener() {
                    @Override
                    public void onXemChiTiet(DonDiCho don) {
                        hienDialogChiTietDon(don);
                    }

                    @Override
                    public void onGanNguoiDiCho(DonDiCho don) {
                        boolean chuaCoNguoi = !daGanNguoiDiCho(don);
                        boolean choPhepGiuDangTim = "pending".equals(don.trangThai) && chuaCoNguoi;
                        moDialogGanNguoi(don, choPhepGiuDangTim);
                    }
                });
        rvDonDiCho.setLayoutManager(new LinearLayoutManager(getContext()));
        rvDonDiCho.setAdapter(adapter);
        capNhatMauNutLoc();
    }

    private void apDungBoLoc() {
        if (!isAdded() || rvDonDiCho == null || adapter == null) return;

        String currentMarketId = MarketRepository.currentMarketId;
        int tongTheoCho = 0;
        int soChoGan = 0;
        int soDangXuLy = 0;
        int soDaGiao = 0;

        danhSachHienThi.clear();
        for (DonDiCho don : tatCaDonDiCho) {
            boolean hopCho = TextUtils.isEmpty(currentMarketId)
                    || TextUtils.isEmpty(don.marketId)
                    || currentMarketId.equals(don.marketId);
            if (!hopCho) continue;

            tongTheoCho++;
            if (laDonChoGan(don)) {
                soChoGan++;
            }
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
                    || boDauTiengViet(don.paymentReference).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.tenKhachHang).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.sdtKhachHang).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.tenNguoiDiCho).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.nguoiDiChoId).contains(tuKhoaTimKiem);

            if (hopTrangThai && hopTuKhoa) {
                danhSachHienThi.add(don);
            }
        }

        Collections.sort(danhSachHienThi, (a, b) -> {
            boolean aDaGan = daGanNguoiDiCho(a);
            boolean bDaGan = daGanNguoiDiCho(b);
            if (aDaGan != bDaGan) {
                return aDaGan ? 1 : -1;
            }
            String maA = a.maDon != null ? a.maDon : "";
            String maB = b.maDon != null ? b.maDon : "";
            return maA.compareToIgnoreCase(maB);
        });

        capNhatNhanTagChoNhan(soChoGan);

        if (tvThongKeDonDiCho != null) {
            if (dangTaiDon && tongTheoCho == 0) {
                tvThongKeDonDiCho.setText("Đang tải danh sách đơn...");
            } else {
                tvThongKeDonDiCho.setText("Tổng: " + tongTheoCho
                        + " đơn • Chờ gán: " + soChoGan
                        + " • Đang xử lý: " + soDangXuLy
                        + " • Đã giao: " + soDaGiao);
            }
        }

        capNhatBadgeKhieuNai();
        adapter.notifyDataSetChanged();
        rvDonDiCho.setAlpha(dangTaiDon ? 0.5f : 1.0f);

        if (tvTrongDonDiCho != null) {
            if (dangTaiDon && danhSachHienThi.isEmpty()) {
                tvTrongDonDiCho.setText("Đang tải đơn đi chợ hộ...");
                tvTrongDonDiCho.setVisibility(View.VISIBLE);
            } else if (!TextUtils.isEmpty(loiTaiDon) && danhSachHienThi.isEmpty()) {
                tvTrongDonDiCho.setText(loiTaiDon);
                tvTrongDonDiCho.setVisibility(View.VISIBLE);
            } else {
                tvTrongDonDiCho.setText(tongTheoCho == 0
                        ? "Chưa có đơn đi chợ hộ nào"
                        : "Không có đơn phù hợp bộ lọc");
                tvTrongDonDiCho.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
            }
        }
        rvDonDiCho.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private String taoNoiDungChiTietDon(DonDiCho don) {
        boolean chuaCoNguoi = !daGanNguoiDiCho(don);
        String nguoiDiCho;
        if (chuaCoNguoi) {
            nguoiDiCho = "pending".equals(don.trangThai) ? "Đang tìm người đi chợ" : "Chưa cập nhật";
        } else {
            String ten = !TextUtils.isEmpty(don.tenNguoiDiCho) ? don.tenNguoiDiCho : don.nguoiDiChoId;
            nguoiDiCho = ten + (TextUtils.isEmpty(don.sdtNguoiDiCho) ? "" : " (" + don.sdtNguoiDiCho + ")");
        }

        List<KhieuNaiFragment.KhieuNai> dsKn = khieuNaiTheoDon.get(don.id);
        int soKn = dsKn != null ? dsKn.size() : 0;
        if (soKn == 0 && choXuLyKhieuNaiTheoDon.containsKey(don.id)) {
            Integer cnt = choXuLyKhieuNaiTheoDon.get(don.id);
            soKn = cnt != null ? cnt : 0;
        }

        String ghiChuTrangThai;
        if ("preparing".equals(don.trangThai) && !chuaCoNguoi) {
            ghiChuTrangThai = " (chờ BQL xác nhận sẵn sàng lấy hàng)";
        } else if ("ready".equals(don.trangThai)) {
            ghiChuTrangThai = " (chờ người đi chợ hộ bắt đầu đi chợ)";
        } else {
            ghiChuTrangThai = " (do người đi chợ hộ cập nhật)";
        }

        boolean laDonQr = OrderPaymentActionHelper.isBankTransfer(don.paymentMethod);
        boolean daThanhToan = OrderPaymentActionHelper.isPaid(don.paymentStatus);
        String thongTinThanhToan = "\nPhương thức thanh toán: "
                + OrderPaymentActionHelper.paymentMethodLabel(don.paymentMethod)
                + "\nTrạng thái thanh toán: "
                + OrderPaymentActionHelper.paymentStatusLabel(don.paymentStatus)
                + (laDonQr && !TextUtils.isEmpty(don.paymentReference)
                    ? "\nMã đối soát QR: " + don.paymentReference : "")
                + (!TextUtils.isEmpty(don.paymentConfirmedAt)
                    ? "\nXác nhận nhận tiền lúc: " + dinhDangThoiGian(don.paymentConfirmedAt) : "")
                + (!TextUtils.isEmpty(don.paymentConfirmationNote)
                    ? "\nGhi chú đối soát: " + don.paymentConfirmationNote : "")
                + (laDonQr && !daThanhToan && !laTrangThaiKetThuc(don.trangThai)
                    ? "\nLưu ý: BQL cần đối soát sao kê và xác nhận đã nhận tiền trước khi phân công người đi chợ hộ." : "");

        return "Mã đơn: " + don.maDon
                + "\nChợ: " + don.tenCho
                + "\nKhách hàng: " + rutGonKhachHang(don.tenKhachHang)
                + (TextUtils.isEmpty(don.sdtKhachHang) ? "" : " (" + don.sdtKhachHang + ")")
                + "\nĐịa chỉ giao: " + don.diaChiGiao
                + "\nThời gian đặt: " + (TextUtils.isEmpty(don.khungGio) ? "Không rõ" : don.khungGio)
                + "\nMặt hàng: " + don.tomTatMon
                + "\nPhí đi chợ hộ: " + dinhDangTien(don.phiDichVu)
                + "\nTổng tiền: " + dinhDangTien(don.tongTien)
                + thongTinThanhToan
                + "\nNgười đi chợ hộ: " + nguoiDiCho
                + "\nTrạng thái: " + layNhanTrangThai(don.trangThai, chuaCoNguoi) + ghiChuTrangThai
                + (soKn > 0 ? "\nKhiếu nại liên quan: " + soKn + " đơn" : "")
                + (TextUtils.isEmpty(don.lyDoHuy) ? "" : "\nLý do hủy: " + don.lyDoHuy);
    }

    @Nullable
    private DonDiCho timDonTheoId(@Nullable String orderId) {
        if (TextUtils.isEmpty(orderId)) return null;
        String key = orderId.trim();
        for (DonDiCho item : tatCaDonDiCho) {
            if (item != null && key.equals(item.id)) {
                return item;
            }
        }
        return null;
    }

    private void hienDialogChiTietDon(DonDiCho donBanDau) {
        Context ctx = getContext();
        if (ctx == null || donBanDau == null) return;
        dongDialogChiTietNeuDangMo();

        View dialogView = LayoutInflater.from(ctx).inflate(R.layout.dialog_chi_tiet_don_di_cho, null);
        TextView tvTieuDe = dialogView.findViewById(R.id.tvChiTietDonTieuDe);
        TextView tvNoiDung = dialogView.findViewById(R.id.tvChiTietDonNoiDung);
        TextView tvThongBao = dialogView.findViewById(R.id.tvChiTietDonThongBao);
        ProgressBar progress = dialogView.findViewById(R.id.progressCapNhatTrangThai);
        Button btnXacNhanThanhToan = dialogView.findViewById(R.id.btnXacNhanThanhToan);
        Button btnSanSang = dialogView.findViewById(R.id.btnSanSangLayHang);
        Button btnTaiLai = dialogView.findViewById(R.id.btnTaiLaiChiTietDon);
        Button btnXemKhieuNai = dialogView.findViewById(R.id.btnXemKhieuNaiDon);
        Button btnDong = dialogView.findViewById(R.id.btnDongChiTietDon);

        final DonDiCho[] donHienTai = {donBanDau};
        final AtomicBoolean dialogActive = new AtomicBoolean(true);
        final boolean[] canTaiLaiViCu = {false};

        Runnable capNhatGiaoDienDialog = () -> {
            DonDiCho cur = donHienTai[0];
            tvTieuDe.setText("Chi tiết đơn " + cur.maDon);
            tvNoiDung.setText(taoNoiDungChiTietDon(cur));

            boolean duDieuKienXacNhanTien = OrderPaymentActionHelper.canConfirmBankTransferPayment(
                    cur.id, cur.paymentMethod, cur.paymentStatus, cur.trangThai);
            boolean dangXacNhanTien = dangXacNhanThanhToan.get();
            boolean duDieuKienSanSang = OrderStatusActionHelper.canMarkOrderReady(
                    cur.id, cur.trangThai, cur.nguoiDiChoId);
            boolean dangGui = dangCapNhatTrangThaiDon.get();

            if (btnXacNhanThanhToan != null) {
                btnXacNhanThanhToan.setVisibility(duDieuKienXacNhanTien ? View.VISIBLE : View.GONE);
                btnXacNhanThanhToan.setEnabled(duDieuKienXacNhanTien && !dangXacNhanTien && !dangGui && !canTaiLaiViCu[0]);
                btnXacNhanThanhToan.setText(dangXacNhanTien ? "Đang xác nhận..." : "Xác nhận đã nhận tiền");
            }
            btnSanSang.setVisibility(duDieuKienSanSang ? View.VISIBLE : View.GONE);
            btnSanSang.setEnabled(duDieuKienSanSang && !dangGui && !dangXacNhanTien && !canTaiLaiViCu[0]);
            btnSanSang.setText(dangGui ? "Đang cập nhật..." : "Sẵn sàng lấy hàng");
            progress.setVisibility((dangGui || dangXacNhanTien) ? View.VISIBLE : View.GONE);

            List<KhieuNaiFragment.KhieuNai> dsKn = khieuNaiTheoDon.get(cur.id);
            if (dsKn != null && !dsKn.isEmpty()) {
                btnXemKhieuNai.setVisibility(View.VISIBLE);
                btnXemKhieuNai.setText("Xem khiếu nại (" + dsKn.size() + ")");
                btnXemKhieuNai.setOnClickListener(v -> hienDialogKhieuNaiCuaDon(cur, dsKn));
            } else {
                btnXemKhieuNai.setVisibility(View.GONE);
            }
        };

        capNhatGiaoDienDialog.run();

        AlertDialog dialog = new AlertDialog.Builder(ctx)
                .setView(dialogView)
                .create();
        dialogChiTietDangMo = dialog;

        capNhatDialogChiTietDangMo = () -> {
            if (!dialogActive.get() || !isAdded()) return;
            DonDiCho moi = timDonTheoId(donBanDau.id);
            if (moi != null) {
                donHienTai[0] = moi;
                canTaiLaiViCu[0] = false;
                btnTaiLai.setVisibility(View.GONE);
                btnTaiLai.setEnabled(true);
                if (!dangCapNhatTrangThaiDon.get()
                        && tvThongBao.getVisibility() == View.VISIBLE
                        && tvThongBao.getCurrentTextColor() == Color.parseColor("#B91C1C")) {
                    tvThongBao.setVisibility(View.GONE);
                }
                capNhatGiaoDienDialog.run();
            } else if (!dangTaiDon) {
                canTaiLaiViCu[0] = true;
                if (btnXacNhanThanhToan != null) {
                    btnXacNhanThanhToan.setVisibility(View.GONE);
                }
                btnSanSang.setVisibility(View.GONE);
                btnTaiLai.setVisibility(View.VISIBLE);
                btnTaiLai.setEnabled(true);
                tvThongBao.setVisibility(View.VISIBLE);
                tvThongBao.setBackgroundColor(Color.parseColor("#FEF2F2"));
                tvThongBao.setTextColor(Color.parseColor("#B91C1C"));
                tvThongBao.setText(TextUtils.isEmpty(loiTaiDon)
                        ? "Không tìm thấy đơn hàng này trong danh sách chợ hiện tại."
                        : loiTaiDon);
            }
        };

        if (btnXacNhanThanhToan != null) {
            btnXacNhanThanhToan.setOnClickListener(v -> {
                if (!dialogActive.get() || !isAdded()) return;
                DonDiCho cur = donHienTai[0];
                if (!OrderPaymentActionHelper.canConfirmBankTransferPayment(
                        cur.id, cur.paymentMethod, cur.paymentStatus, cur.trangThai)) {
                    capNhatGiaoDienDialog.run();
                    return;
                }
                EditText edtGhiChu = new EditText(ctx);
                edtGhiChu.setHint("Ghi chú đối soát (không bắt buộc)");
                int pad = Math.round(16f * getResources().getDisplayMetrics().density);
                edtGhiChu.setPadding(pad, pad / 2, pad, pad / 2);

                String moTaXacNhan = "Xác nhận BQL đã nhận đủ " + dinhDangTien(cur.tongTien)
                        + " cho đơn " + cur.maDon
                        + (TextUtils.isEmpty(cur.paymentReference) ? "" : "\nMã đối soát: " + cur.paymentReference)
                        + "\n\nSau khi xác nhận, đơn có thể được phân công người đi chợ hộ.";

                new AlertDialog.Builder(ctx)
                        .setTitle("Xác nhận đã nhận tiền")
                        .setMessage(moTaXacNhan)
                        .setView(edtGhiChu)
                        .setNegativeButton("Hủy", null)
                        .setPositiveButton("Xác nhận", (confirmDialog, which) -> {
                            if (!dialogActive.get() || !isAdded()) return;
                            Context appCtx = requireContext().getApplicationContext();
                            String ghiChu = edtGhiChu.getText() != null ? edtGhiChu.getText().toString() : null;
                            tvThongBao.setVisibility(View.GONE);
                            btnTaiLai.setVisibility(View.GONE);
                            canTaiLaiViCu[0] = false;

                            Call<ApiModels.ItemResponse<ApiModels.Order>> call =
                                    OrderPaymentActionHelper.submitConfirmPayment(
                                            ApiClient.get(appCtx),
                                            cur.id,
                                            cur.paymentMethod,
                                            cur.paymentStatus,
                                            cur.trangThai,
                                            ghiChu,
                                            dangXacNhanThanhToan,
                                            new OrderPaymentActionHelper.ConfirmPaymentCallback() {
                                                @Override
                                                public void onSuccess(ApiModels.Order updatedOrder) {
                                                    xacNhanThanhToanDangChay = null;
                                                    if (!isAdded()) return;

                                                    cur.paymentStatus = OrderPaymentActionHelper.normalizePaymentStatus(updatedOrder.paymentStatus);
                                                    if (!OrderPaymentActionHelper.isBlank(updatedOrder.paymentConfirmedAt)) {
                                                        cur.paymentConfirmedAt = updatedOrder.paymentConfirmedAt.trim();
                                                    }
                                                    if (updatedOrder.paymentConfirmationNote != null) {
                                                        cur.paymentConfirmationNote = updatedOrder.paymentConfirmationNote.trim();
                                                    }
                                                    DonDiCho trongDs = timDonTheoId(cur.id);
                                                    if (trongDs != null && trongDs != cur) {
                                                        trongDs.paymentStatus = cur.paymentStatus;
                                                        trongDs.paymentConfirmedAt = cur.paymentConfirmedAt;
                                                        trongDs.paymentConfirmationNote = cur.paymentConfirmationNote;
                                                    }
                                                    apDungBoLoc();

                                                    if (dialogActive.get()) {
                                                        canTaiLaiViCu[0] = false;
                                                        btnTaiLai.setVisibility(View.GONE);
                                                        tvThongBao.setVisibility(View.VISIBLE);
                                                        tvThongBao.setBackgroundColor(Color.parseColor("#ECFDF5"));
                                                        tvThongBao.setTextColor(Color.parseColor("#166534"));
                                                        tvThongBao.setText("Đã xác nhận nhận tiền chuyển khoản. Đơn hiện có thể phân công người đi chợ hộ.");
                                                        capNhatGiaoDienDialog.run();
                                                    }

                                                    Toast.makeText(appCtx,
                                                            "Đã xác nhận thanh toán cho " + cur.maDon,
                                                            Toast.LENGTH_SHORT).show();
                                                    taiDonTheoCho(MarketRepository.currentMarketId, MarketRepository.currentMarketName);
                                                }

                                                @Override
                                                public void onError(OrderPaymentActionHelper.ErrorFeedback feedback) {
                                                    xacNhanThanhToanDangChay = null;
                                                    if (!isAdded()) return;
                                                    if (dialogActive.get()) {
                                                        canTaiLaiViCu[0] = feedback.staleState;
                                                        tvThongBao.setVisibility(View.VISIBLE);
                                                        tvThongBao.setBackgroundColor(Color.parseColor("#FEF2F2"));
                                                        tvThongBao.setTextColor(Color.parseColor("#B91C1C"));
                                                        tvThongBao.setText(feedback.message);
                                                        btnTaiLai.setVisibility(feedback.shouldOfferReload ? View.VISIBLE : View.GONE);
                                                        btnTaiLai.setEnabled(true);
                                                        capNhatGiaoDienDialog.run();
                                                    }
                                                    Toast.makeText(appCtx, feedback.message, Toast.LENGTH_LONG).show();
                                                }
                                            });

                            if (call != null) {
                                xacNhanThanhToanDangChay = call;
                                capNhatGiaoDienDialog.run();
                            }
                        })
                        .show();
            });
        }

        btnSanSang.setOnClickListener(v -> {
            if (!dialogActive.get() || !isAdded()) return;
            DonDiCho cur = donHienTai[0];
            if (!OrderStatusActionHelper.canMarkOrderReady(cur.id, cur.trangThai, cur.nguoiDiChoId)) {
                capNhatGiaoDienDialog.run();
                return;
            }
            Context appCtx = requireContext().getApplicationContext();
            tvThongBao.setVisibility(View.GONE);
            btnTaiLai.setVisibility(View.GONE);
            canTaiLaiViCu[0] = false;

            Call<ApiModels.ItemResponse<ApiModels.Order>> call =
                    OrderStatusActionHelper.submitMarkOrderReady(
                            ApiClient.get(appCtx),
                            cur.id,
                            cur.trangThai,
                            cur.nguoiDiChoId,
                            dangCapNhatTrangThaiDon,
                            new OrderStatusActionHelper.MarkReadyCallback() {
                                @Override
                                public void onSuccess(ApiModels.Order updatedOrder) {
                                    capNhatTrangThaiDangChay = null;
                                    if (!isAdded()) return;

                                    String nextStatus = OrderStatusActionHelper.normalizeStatus(updatedOrder.status);
                                    cur.trangThai = nextStatus;
                                    if (!OrderStatusActionHelper.isBlank(updatedOrder.shopperId)) {
                                        cur.nguoiDiChoId = updatedOrder.shopperId.trim();
                                    }
                                    DonDiCho trongDs = timDonTheoId(cur.id);
                                    if (trongDs != null && trongDs != cur) {
                                        trongDs.trangThai = nextStatus;
                                        if (!OrderStatusActionHelper.isBlank(updatedOrder.shopperId)) {
                                            trongDs.nguoiDiChoId = updatedOrder.shopperId.trim();
                                        }
                                    }
                                    apDungBoLoc();

                                    if (dialogActive.get()) {
                                        canTaiLaiViCu[0] = false;
                                        btnTaiLai.setVisibility(View.GONE);
                                        tvThongBao.setVisibility(View.VISIBLE);
                                        tvThongBao.setBackgroundColor(Color.parseColor("#ECFDF5"));
                                        tvThongBao.setTextColor(Color.parseColor("#166534"));
                                        tvThongBao.setText("Đã chuyển trạng thái sang "
                                                + layNhanTrangThai(cur.trangThai, !daGanNguoiDiCho(cur)) + ".");
                                        capNhatGiaoDienDialog.run();
                                    }

                                    Toast.makeText(appCtx,
                                            "Đã xác nhận " + cur.maDon + " sẵn sàng lấy hàng",
                                            Toast.LENGTH_SHORT).show();
                                    taiDonTheoCho(MarketRepository.currentMarketId, MarketRepository.currentMarketName);
                                }

                                @Override
                                public void onError(OrderStatusActionHelper.ErrorFeedback feedback) {
                                    capNhatTrangThaiDangChay = null;
                                    if (!isAdded()) return;
                                    // Tuyệt đối giữ nguyên cur.trangThai khi thất bại
                                    if (dialogActive.get()) {
                                        canTaiLaiViCu[0] = feedback.staleState;
                                        tvThongBao.setVisibility(View.VISIBLE);
                                        tvThongBao.setBackgroundColor(Color.parseColor("#FEF2F2"));
                                        tvThongBao.setTextColor(Color.parseColor("#B91C1C"));
                                        tvThongBao.setText(feedback.message);
                                        btnTaiLai.setVisibility(feedback.shouldOfferReload ? View.VISIBLE : View.GONE);
                                        btnTaiLai.setEnabled(true);
                                        capNhatGiaoDienDialog.run();
                                    }
                                    Toast.makeText(appCtx, feedback.message, Toast.LENGTH_LONG).show();
                                }
                            });

            if (call != null) {
                capNhatTrangThaiDangChay = call;
                capNhatGiaoDienDialog.run();
            }
        });

        btnTaiLai.setOnClickListener(v -> {
            if (!dialogActive.get() || !isAdded()) return;
            btnTaiLai.setEnabled(false);
            tvThongBao.setVisibility(View.VISIBLE);
            tvThongBao.setBackgroundColor(Color.parseColor("#EFF6FF"));
            tvThongBao.setTextColor(Color.parseColor("#1D4ED8"));
            tvThongBao.setText("Đang tải lại dữ liệu đơn từ máy chủ...");
            taiDonTheoCho(MarketRepository.currentMarketId, MarketRepository.currentMarketName);
        });

        btnDong.setOnClickListener(v -> dialog.dismiss());

        dialog.setOnDismissListener(d -> {
            dialogActive.set(false);
            capNhatDialogChiTietDangMo = null;
            if (dialogChiTietDangMo == dialog) {
                dialogChiTietDangMo = null;
            }
        });

        dialog.show();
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

        if (!OrderPaymentActionHelper.canAssignShopper(don.trangThai, don.paymentMethod, don.paymentStatus)) {
            Toast.makeText(getContext(),
                    "Đơn chuyển khoản QR cần BQL mở chi tiết và xác nhận đã nhận tiền trước khi phân công.",
                    Toast.LENGTH_LONG).show();
            return;
        }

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
        private final Map<String, Integer> choXuLyKhieuNaiTheoDon;
        private final OnDonDiChoActionListener listener;

        DonDiChoAdapter(List<DonDiCho> danhSach,
                        Map<String, List<KhieuNaiFragment.KhieuNai>> khieuNaiTheoDon,
                        Map<String, Integer> choXuLyKhieuNaiTheoDon,
                        OnDonDiChoActionListener listener) {
            this.danhSach = danhSach;
            this.khieuNaiTheoDon = khieuNaiTheoDon;
            this.choXuLyKhieuNaiTheoDon = choXuLyKhieuNaiTheoDon;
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
            if (soKn == 0 && choXuLyKhieuNaiTheoDon.containsKey(don.id)) {
                Integer cnt = choXuLyKhieuNaiTheoDon.get(don.id);
                soKn = cnt != null ? cnt : 0;
            }

            holder.tvMaDonHang.setText(don.maDon
                    + (soKn > 0 ? " · Có " + soKn + " khiếu nại" : ""));
            holder.tvKhachHangDon.setText("Khách hàng: " + rutGonKhachHang(don.tenKhachHang)
                    + (TextUtils.isEmpty(don.khungGio) ? "" : "\n" + don.khungGio));
            holder.tvDanhSachMonTomTat.setText("Địa chỉ: " + don.diaChiGiao);
            holder.tvTongTienDon.setText("Tổng tiền: " + dinhDangTien(don.tongTien));
            if (holder.tvThanhToanDon != null) {
                holder.tvThanhToanDon.setText(OrderPaymentActionHelper.buildListPaymentSummary(
                        don.paymentMethod, don.paymentStatus, don.paymentReference));
                if (OrderPaymentActionHelper.isPaid(don.paymentStatus)) {
                    holder.tvThanhToanDon.setTextColor(Color.parseColor("#15803D"));
                } else if (OrderPaymentActionHelper.isBankTransfer(don.paymentMethod)) {
                    holder.tvThanhToanDon.setTextColor(Color.parseColor("#B45309"));
                } else {
                    holder.tvThanhToanDon.setTextColor(Color.parseColor("#475569"));
                }
            }

            boolean chuaCoNguoi = !daGanNguoiDiCho(don);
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
            boolean duocGan = OrderPaymentActionHelper.canAssignShopper(
                    don.trangThai, don.paymentMethod, don.paymentStatus);
            holder.btnGanNguoiDiCho.setVisibility(daKetThuc ? View.GONE : View.VISIBLE);
            if (!daKetThuc && !duocGan) {
                holder.btnGanNguoiDiCho.setEnabled(false);
                holder.btnGanNguoiDiCho.setAlpha(0.55f);
                holder.btnGanNguoiDiCho.setText("Chờ nhận tiền");
            } else {
                holder.btnGanNguoiDiCho.setEnabled(true);
                holder.btnGanNguoiDiCho.setAlpha(1.0f);
                if ("pending".equals(don.trangThai) && chuaCoNguoi) {
                    holder.btnGanNguoiDiCho.setText("Gán người ›");
                } else {
                    holder.btnGanNguoiDiCho.setText(chuaCoNguoi ? "Gán người ›" : "Đổi người ›");
                }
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
                    tvTongTienDon, tvThanhToanDon, tvNguoiDiChoDon, tvGhiChuHuyDon;
            Button btnChiTietDon, btnGanNguoiDiCho;

            DonViewHolder(@NonNull View itemView) {
                super(itemView);
                viewTrangThaiStripe = itemView.findViewById(R.id.viewTrangThaiStripe);
                tvMaDonHang = itemView.findViewById(R.id.tvMaDonHang);
                tvBadgeTrangThaiDon = itemView.findViewById(R.id.tvBadgeTrangThaiDon);
                tvKhachHangDon = itemView.findViewById(R.id.tvKhachHangDon);
                tvDanhSachMonTomTat = itemView.findViewById(R.id.tvDanhSachMonTomTat);
                tvTongTienDon = itemView.findViewById(R.id.tvTongTienDon);
                tvThanhToanDon = itemView.findViewById(R.id.tvThanhToanDon);
                tvNguoiDiChoDon = itemView.findViewById(R.id.tvNguoiDiChoDon);
                tvGhiChuHuyDon = itemView.findViewById(R.id.tvGhiChuHuyDon);
                btnChiTietDon = itemView.findViewById(R.id.btnChiTietDon);
                btnGanNguoiDiCho = itemView.findViewById(R.id.btnGanNguoiDiCho);
            }
        }
    }
}