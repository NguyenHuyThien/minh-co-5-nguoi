package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.EditText;
import android.widget.HorizontalScrollView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.google.android.material.button.MaterialButton;
import com.google.android.material.card.MaterialCardView;

import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.text.Normalizer;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TimeZone;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Pattern;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class KhieuNaiFragment extends Fragment {

    private static final String ARG_INITIAL_FILTER = "INITIAL_FILTER";

    private RecyclerView rvKhieuNai;
    private TextView tvThongKeKhieuNai;
    private TextView tvTrongKhieuNai;
    private EditText edtTimKiemKhieuNai;

    @Nullable
    private MaterialButton btnLocKnAll;
    @Nullable
    private MaterialCardView cardLocKnPending;
    @Nullable
    private TextView btnLocKnPending;
    @Nullable
    private MaterialButton btnLocKnResolved;

    @Nullable
    private MaterialCardView cardTagCanXuLy;
    @Nullable
    private TextView tvTagCanXuLy;

    public static final List<KhieuNai> tatCaKhieuNai = new ArrayList<>();
    public static final Map<String, String> orderMarketMap = new HashMap<>();

    private final List<KhieuNai> danhSachHienThi = new ArrayList<>();
    private final Set<String> dangCapNhatIds = new HashSet<>();
    private KhieuNaiAdapter adapter;

    private final ExecutorService imageExecutor = Executors.newFixedThreadPool(3);
    private final Map<String, Bitmap> imageCache = new HashMap<>();

    private String trangThaiLoc = "open";
    private String tuKhoa = "";

    private boolean dangTaiKn = false;
    @Nullable
    private String loiTaiKn = null;
    private int requestVersion = 0;

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiKhieuNai();

    public static KhieuNaiFragment newInstance(@Nullable String initialFilter) {
        KhieuNaiFragment fragment = new KhieuNaiFragment();
        Bundle args = new Bundle();
        args.putString(ARG_INITIAL_FILTER, chuanHoaBoLoc(initialFilter));
        fragment.setArguments(args);
        return fragment;
    }

    private static String chuanHoaBoLoc(@Nullable String raw) {
        if (TextUtils.isEmpty(raw)) return "open";
        String s = raw.trim().toLowerCase(Locale.ROOT);
        if ("all".equals(s) || "tat_ca".equals(s)) return "all";
        if ("closed".equals(s) || "resolved".equals(s) || "rejected".equals(s)) return "closed";
        return "open";
    }

    public static class KhieuNai {
        public final String id;
        public final String maKhieuNai;
        public final String donId;
        public final String maDon;
        public final String marketId;
        public final String tenCho;
        public final String tenSap;
        public final String tenKhachHang;
        public final String sdtKhachHang;
        public String phanLoai;
        public final String noiDung;
        public final String anhUrl;
        public final String thoiGianGui;
        public String trangThai;
        public String huongXuLy;
        public String xuLyBoi;

        public KhieuNai(String id, String maKhieuNai, String donId, String maDon,
                        String marketId, String tenCho, String tenSap,
                        String tenKhachHang, String sdtKhachHang,
                        String phanLoai, String noiDung, String anhUrl,
                        String thoiGianGui, String trangThai,
                        String huongXuLy, String xuLyBoi) {
            this.id = id;
            this.maKhieuNai = maKhieuNai;
            this.donId = donId;
            this.maDon = maDon;
            this.marketId = marketId;
            this.tenCho = tenCho;
            this.tenSap = tenSap;
            this.tenKhachHang = tenKhachHang;
            this.sdtKhachHang = sdtKhachHang;
            this.phanLoai = phanLoai;
            this.noiDung = noiDung;
            this.anhUrl = anhUrl;
            this.thoiGianGui = thoiGianGui;
            this.trangThai = trangThai;
            this.huongXuLy = huongXuLy;
            this.xuLyBoi = xuLyBoi;
        }
    }

    private static String dinhDangThoiGian(String raw) {
        if (TextUtils.isEmpty(raw)) return "Chưa rõ";
        String s = raw.trim();
        String[] patterns = {
                "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",
                "yyyy-MM-dd'T'HH:mm:ss'Z'"
        };
        for (String p : patterns) {
            try {
                SimpleDateFormat in = new SimpleDateFormat(p, Locale.US);
                in.setTimeZone(TimeZone.getTimeZone("UTC"));
                Date date = in.parse(s);
                if (date != null) {
                    SimpleDateFormat out = new SimpleDateFormat("dd/MM/yyyy HH:mm", Locale.getDefault());
                    out.setTimeZone(TimeZone.getTimeZone("Asia/Ho_Chi_Minh"));
                    return out.format(date);
                }
            } catch (Exception ignored) {
            }
        }
        return s;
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

    @Nullable
    private TextView timTextViewTheoTen(View root, String name) {
        if (root == null || getContext() == null) return null;
        int id = getContext().getResources().getIdentifier(name, "id", getContext().getPackageName());
        if (id == 0) return null;
        View v = root.findViewById(id);
        return (v instanceof TextView) ? (TextView) v : null;
    }

    @Nullable
    private MaterialCardView timCardTheoTen(View root, String name) {
        if (root == null || getContext() == null) return null;
        int id = getContext().getResources().getIdentifier(name, "id", getContext().getPackageName());
        if (id == 0) return null;
        View v = root.findViewById(id);
        return (v instanceof MaterialCardView) ? (MaterialCardView) v : null;
    }

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_khieu_nai, container, false);

        if (getArguments() != null) {
            trangThaiLoc = chuanHoaBoLoc(getArguments().getString(ARG_INITIAL_FILTER));
        } else {
            trangThaiLoc = "open";
        }

        rvKhieuNai = view.findViewById(R.id.rvKhieuNai);
        tvThongKeKhieuNai = view.findViewById(R.id.tvThongKeKhieuNai);
        tvTrongKhieuNai = view.findViewById(R.id.tvTrongKhieuNai);
        edtTimKiemKhieuNai = view.findViewById(R.id.edtTimKiemKhieuNai);

        btnLocKnAll = view.findViewById(R.id.btnLocKnAll);
        cardLocKnPending = timCardTheoTen(view, "cardLocKnPending");
        btnLocKnPending = view.findViewById(R.id.btnLocKnPending);
        btnLocKnResolved = view.findViewById(R.id.btnLocKnResolved);

        cardTagCanXuLy = timCardTheoTen(view, "cardTagCanXuLy");
        tvTagCanXuLy = timTextViewTheoTen(view, "tvTagCanXuLy");

        if (btnLocKnPending != null) btnLocKnPending.setText("Cần xử lý");
        if (btnLocKnResolved != null) btnLocKnResolved.setText("Đã đóng");

        thietLapBoLocVaTimKiem();
        thietLapRecyclerView();
        capNhatTagCanXuLy(demCanXuLyHienTai(), false);
        apDungBoLoc();

        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        taiKhieuNai();
    }

    @Override
    public void onStop() {
        super.onStop();
        requestVersion++;
        dangTaiKn = false;
        dangCapNhatIds.clear();
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    @Override
    public void onDestroyView() {
        super.onDestroyView();
        if (rvKhieuNai != null) rvKhieuNai.setAdapter(null);
        rvKhieuNai = null;
        tvThongKeKhieuNai = null;
        tvTrongKhieuNai = null;
        edtTimKiemKhieuNai = null;
        btnLocKnAll = null;
        cardLocKnPending = null;
        btnLocKnPending = null;
        btnLocKnResolved = null;
        cardTagCanXuLy = null;
        tvTagCanXuLy = null;
        adapter = null;
    }

    @Override
    public void onDestroy() {
        super.onDestroy();
        imageExecutor.shutdownNow();
        imageCache.clear();
    }

    private int demCanXuLyHienTai() {
        String currentMarketId = !TextUtils.isEmpty(MarketRepository.currentMarketId)
                ? MarketRepository.currentMarketId.trim()
                : null;
        int count = 0;
        for (KhieuNai kn : tatCaKhieuNai) {
            if (kn == null) continue;
            String mappedMarketId = !TextUtils.isEmpty(kn.marketId)
                    ? kn.marketId.trim()
                    : (!TextUtils.isEmpty(kn.donId) ? orderMarketMap.get(kn.donId) : null);
            boolean hopCho = TextUtils.isEmpty(currentMarketId)
                    || (!TextUtils.isEmpty(mappedMarketId) && currentMarketId.equals(mappedMarketId));
            if (!hopCho) continue;
            boolean daDong = "resolved".equals(kn.trangThai) || "rejected".equals(kn.trangThai);
            if (!daDong) count++;
        }
        return count;
    }

    private void capNhatTagCanXuLy(int soCanXuLy, boolean isLoading) {
        int count = Math.max(soCanXuLy, 0);
        if (btnLocKnPending != null) {
            btnLocKnPending.setText("Cần xử lý");
        }
        if (tvTagCanXuLy != null && isAdded()) {
            tvTagCanXuLy.setText(isLoading ? "..." : String.valueOf(count));
            boolean coViec = !isLoading && count > 0;
            if (cardTagCanXuLy != null) {
                cardTagCanXuLy.setCardBackgroundColor(Color.parseColor(coViec ? "#DC2626" : "#F1F5F9"));
                cardTagCanXuLy.setStrokeColor(Color.parseColor(coViec ? "#DC2626" : "#CBD5E1"));
                cardTagCanXuLy.setStrokeWidth((int) (1 * getResources().getDisplayMetrics().density));
            }
            tvTagCanXuLy.setTextColor(Color.parseColor(coViec ? "#FFFFFF" : "#475569"));
        }
    }

    private void taiKhieuNai() {
        Context ctx = getContext();
        if (!isAdded() || ctx == null) return;
        final Context appCtx = ctx.getApplicationContext();
        final int currentVersion = ++requestVersion;

        dangTaiKn = true;
        loiTaiKn = null;
        apDungBoLoc();

        final String targetMarketId = !TextUtils.isEmpty(MarketRepository.currentMarketId)
                ? MarketRepository.currentMarketId.trim()
                : null;
        final String currentMarketName = !TextUtils.isEmpty(MarketRepository.currentMarketName)
                ? MarketRepository.currentMarketName.trim()
                : "Chợ";

        ApiClient.get(appCtx).getComplaints(null, null, null, targetMarketId)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Complaint>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Complaint>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        dangTaiKn = false;

                        if (response.isSuccessful() && response.body() != null) {
                            List<ApiModels.Complaint> items = response.body().data;
                            List<KhieuNai> dsMoi = new ArrayList<>();

                            if (items != null && !items.isEmpty()) {
                                int idx = 1;
                                for (ApiModels.Complaint c : items) {
                                    if (c == null) continue;
                                    String orderId = c.orderId != null ? c.orderId.trim() : "";
                                    DonDiChoFragment.DonDiCho donKhop = timDonTheoId(orderId);

                                    String mappedMarketId = !TextUtils.isEmpty(targetMarketId)
                                            ? targetMarketId
                                            : (donKhop != null && !TextUtils.isEmpty(donKhop.marketId)
                                               ? donKhop.marketId
                                               : (!TextUtils.isEmpty(orderId) ? orderMarketMap.get(orderId) : null));
                                    String marketIdItem = mappedMarketId != null ? mappedMarketId : "";
                                    String tenChoItem = donKhop != null && !TextUtils.isEmpty(donKhop.tenCho)
                                            ? donKhop.tenCho : currentMarketName;

                                    if (!TextUtils.isEmpty(orderId) && !TextUtils.isEmpty(marketIdItem)) {
                                        orderMarketMap.put(orderId, marketIdItem);
                                    }

                                    String maKn = (c.id != null && c.id.length() > 8)
                                            ? "KN-" + c.id.substring(0, 6).toUpperCase(Locale.ROOT)
                                            : "KN-" + String.format(Locale.ROOT, "%03d", idx++);
                                    String maDon = (donKhop != null && !TextUtils.isEmpty(donKhop.maDon))
                                            ? donKhop.maDon
                                            : ((!TextUtils.isEmpty(orderId) && orderId.length() > 8)
                                               ? "#" + orderId.substring(0, 8).toUpperCase(Locale.ROOT)
                                               : orderId);
                                    String tenKhach = (donKhop != null && !TextUtils.isEmpty(donKhop.tenKhachHang))
                                            ? donKhop.tenKhachHang
                                            : (!TextUtils.isEmpty(c.customerId) ? c.customerId : "Khách hàng");
                                    String noiDung = !TextUtils.isEmpty(c.content)
                                            ? c.content : (c.title != null ? c.title : "");
                                    String anhUrl = (c.images != null && !c.images.isEmpty()
                                            && c.images.get(0).imageUrl != null)
                                            ? c.images.get(0).imageUrl : "";

                                    dsMoi.add(new KhieuNai(
                                            c.id != null ? c.id : "",
                                            maKn,
                                            orderId,
                                            maDon,
                                            marketIdItem,
                                            tenChoItem,
                                            "",
                                            tenKhach,
                                            "",
                                            c.title != null ? c.title : "",
                                            noiDung,
                                            anhUrl,
                                            c.createdAt != null ? c.createdAt : "",
                                            c.status != null ? c.status.trim().toLowerCase(Locale.ROOT) : "pending",
                                            c.adminResponse != null ? c.adminResponse : "",
                                            !TextUtils.isEmpty(c.adminResponse) ? "Ban quản lý chợ" : ""
                                    ));
                                }
                            }

                            tatCaKhieuNai.clear();
                            tatCaKhieuNai.addAll(dsMoi);
                        } else {
                            loiTaiKn = "Không tải được danh sách khiếu nại (mã " + response.code() + ")";
                            Toast.makeText(appCtx, loiTaiKn, Toast.LENGTH_SHORT).show();
                        }
                        apDungBoLoc();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Complaint>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        dangTaiKn = false;
                        loiTaiKn = "Lỗi kết nối khi tải danh sách khiếu nại";
                        Toast.makeText(appCtx, loiTaiKn, Toast.LENGTH_SHORT).show();
                        apDungBoLoc();
                    }
                });
    }

    @Nullable
    private DonDiChoFragment.DonDiCho timDonTheoId(String orderId) {
        if (TextUtils.isEmpty(orderId)) return null;
        for (DonDiChoFragment.DonDiCho don : DonDiChoFragment.tatCaDonDiCho) {
            if (orderId.equals(don.id)) return don;
        }
        return null;
    }

    private void capNhatKhieuNaiQuaApi(KhieuNai kn, String trangThaiMoi, String adminResponse) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null || TextUtils.isEmpty(kn.id)) return;
        if (dangCapNhatIds.contains(kn.id)) return;

        final Context appCtx = ctx.getApplicationContext();
        dangCapNhatIds.add(kn.id);
        if (adapter != null) adapter.notifyDataSetChanged();

        ApiClient.get(appCtx)
                .updateComplaintStatus(kn.id,
                        new ApiModels.UpdateComplaintStatusRequest(trangThaiMoi, adminResponse))
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ComplaintActionResponse> call,
                                           @NonNull Response<ApiModels.ComplaintActionResponse> response) {
                        dangCapNhatIds.remove(kn.id);
                        if (!isAdded()) return;
                        if (response.isSuccessful()) {
                            kn.trangThai = trangThaiMoi;
                            if (adminResponse != null) {
                                kn.huongXuLy = adminResponse;
                            }
                            if ("resolved".equals(trangThaiMoi) || "rejected".equals(trangThaiMoi)) {
                                kn.xuLyBoi = "Ban quản lý chợ";
                            }
                            apDungBoLoc();
                            Toast.makeText(appCtx,
                                    kn.maKhieuNai + " -> " + layNhanTrangThaiKn(trangThaiMoi),
                                    Toast.LENGTH_SHORT).show();
                        } else {
                            if (adapter != null) adapter.notifyDataSetChanged();
                            Toast.makeText(appCtx,
                                    "Cập nhật khiếu nại thất bại (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ComplaintActionResponse> call,
                                          @NonNull Throwable t) {
                        dangCapNhatIds.remove(kn.id);
                        if (!isAdded()) return;
                        if (adapter != null) adapter.notifyDataSetChanged();
                        Toast.makeText(appCtx,
                                "Lỗi kết nối khi cập nhật khiếu nại",
                                Toast.LENGTH_SHORT).show();
                    }
                });
    }

    private void thietLapBoLocVaTimKiem() {
        if (btnLocKnAll != null) btnLocKnAll.setOnClickListener(v -> chonTrangThai("all"));
        View.OnClickListener openClick = v -> chonTrangThai("open");
        if (cardLocKnPending != null) cardLocKnPending.setOnClickListener(openClick);
        if (btnLocKnPending != null) btnLocKnPending.setOnClickListener(openClick);
        if (btnLocKnResolved != null) btnLocKnResolved.setOnClickListener(v -> chonTrangThai("closed"));

        edtTimKiemKhieuNai.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {
                tuKhoa = boDauTiengViet(s == null ? "" : s.toString().trim());
                apDungBoLoc();
            }

            @Override
            public void afterTextChanged(Editable s) {}
        });
    }

    private void chonTrangThai(String trangThai) {
        trangThaiLoc = trangThai;
        capNhatMauNut();
        apDungBoLoc();
    }

    private void capNhatMauNut() {
        boolean allActive = "all".equals(trangThaiLoc);
        boolean openActive = "open".equals(trangThaiLoc);
        boolean closedActive = "closed".equals(trangThaiLoc);

        int activeBg = Color.parseColor("#15803D");
        int inactiveBg = Color.parseColor("#FFFFFF");
        int inactiveStroke = Color.parseColor("#CBD5E1");
        int inactiveText = Color.parseColor("#334155");

        if (btnLocKnAll != null) {
            btnLocKnAll.setBackgroundTintList(ColorStateList.valueOf(allActive ? activeBg : inactiveBg));
            btnLocKnAll.setTextColor(allActive ? Color.WHITE : inactiveText);
            btnLocKnAll.setStrokeColor(ColorStateList.valueOf(allActive ? activeBg : inactiveStroke));
        }

        if (cardLocKnPending != null) {
            cardLocKnPending.setCardBackgroundColor(openActive ? activeBg : inactiveBg);
            cardLocKnPending.setStrokeColor(openActive ? activeBg : inactiveStroke);
        }
        if (btnLocKnPending != null) {
            btnLocKnPending.setTextColor(openActive ? Color.WHITE : inactiveText);
        }

        if (btnLocKnResolved != null) {
            btnLocKnResolved.setBackgroundTintList(ColorStateList.valueOf(closedActive ? activeBg : inactiveBg));
            btnLocKnResolved.setTextColor(closedActive ? Color.WHITE : inactiveText);
            btnLocKnResolved.setStrokeColor(ColorStateList.valueOf(closedActive ? activeBg : inactiveStroke));
        }
    }

    private void thietLapRecyclerView() {
        adapter = new KhieuNaiAdapter(danhSachHienThi, dangCapNhatIds, new KhieuNaiAdapter.OnKhieuNaiActionListener() {
            @Override
            public void onXemChiTiet(KhieuNai kn) {
                hienDialogChiTiet(kn);
            }

            @Override
            public void onTiepNhan(KhieuNai kn) {
                capNhatKhieuNaiQuaApi(kn, "processing",
                        TextUtils.isEmpty(kn.huongXuLy) ? "BQL đã tiếp nhận và đang xác minh" : kn.huongXuLy);
            }

            @Override
            public void onXuLyHoacXemKetQua(KhieuNai kn) {
                if ("resolved".equals(kn.trangThai) || "rejected".equals(kn.trangThai)) {
                    hienDialogChiTiet(kn);
                } else {
                    hienDialogCapNhatXuLy(kn);
                }
            }
        });
        rvKhieuNai.setLayoutManager(new LinearLayoutManager(getContext()));
        rvKhieuNai.setAdapter(adapter);
        capNhatMauNut();
    }

    private void apDungBoLoc() {
        if (!isAdded() || rvKhieuNai == null || adapter == null) return;

        String currentMarketId = !TextUtils.isEmpty(MarketRepository.currentMarketId)
                ? MarketRepository.currentMarketId.trim()
                : null;
        int tong = 0;
        int choXuLy = 0;
        int daGiaiQuyet = 0;
        int tuChoi = 0;

        danhSachHienThi.clear();
        for (KhieuNai kn : tatCaKhieuNai) {
            if (kn == null) continue;

            String mappedMarketId = !TextUtils.isEmpty(kn.marketId)
                    ? kn.marketId.trim()
                    : (!TextUtils.isEmpty(kn.donId) ? orderMarketMap.get(kn.donId) : null);
            boolean hopCho = TextUtils.isEmpty(currentMarketId)
                    || (!TextUtils.isEmpty(mappedMarketId) && currentMarketId.equals(mappedMarketId));
            if (!hopCho) continue;

            tong++;
            boolean isResolved = "resolved".equals(kn.trangThai);
            boolean isRejected = "rejected".equals(kn.trangThai);
            boolean daDong = isResolved || isRejected;

            if (isResolved) daGiaiQuyet++;
            else if (isRejected) tuChoi++;
            else choXuLy++;

            boolean hopTrangThai = "all".equals(trangThaiLoc)
                    || ("closed".equals(trangThaiLoc) && daDong)
                    || ("open".equals(trangThaiLoc) && !daDong);

            boolean hopTuKhoa = TextUtils.isEmpty(tuKhoa)
                    || boDauTiengViet(kn.maKhieuNai).contains(tuKhoa)
                    || boDauTiengViet(kn.maDon).contains(tuKhoa)
                    || boDauTiengViet(kn.tenSap).contains(tuKhoa)
                    || boDauTiengViet(kn.tenKhachHang).contains(tuKhoa)
                    || boDauTiengViet(kn.noiDung).contains(tuKhoa);

            if (hopTrangThai && hopTuKhoa) {
                danhSachHienThi.add(kn);
            }
        }

        capNhatTagCanXuLy(choXuLy, dangTaiKn && tong == 0);

        if (tvThongKeKhieuNai != null) {
            if (dangTaiKn && tong == 0) {
                tvThongKeKhieuNai.setText("Đang tải danh sách khiếu nại...");
            } else {
                tvThongKeKhieuNai.setText("Tổng: " + tong
                        + " • Cần xử lý: " + choXuLy
                        + " • Đã giải quyết: " + daGiaiQuyet
                        + " • Từ chối: " + tuChoi);
            }
        }

        adapter.notifyDataSetChanged();
        rvKhieuNai.setAlpha(dangTaiKn ? 0.5f : 1.0f);

        if (tvTrongKhieuNai != null) {
            if (dangTaiKn && danhSachHienThi.isEmpty()) {
                tvTrongKhieuNai.setText("Đang tải khiếu nại...");
                tvTrongKhieuNai.setVisibility(View.VISIBLE);
            } else if (!TextUtils.isEmpty(loiTaiKn) && danhSachHienThi.isEmpty()) {
                tvTrongKhieuNai.setText(loiTaiKn);
                tvTrongKhieuNai.setVisibility(View.VISIBLE);
            } else {
                tvTrongKhieuNai.setText(tong == 0
                        ? "Chưa có khiếu nại nào cho chợ này"
                        : "Không có khiếu nại phù hợp bộ lọc");
                tvTrongKhieuNai.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
            }
        }
        rvKhieuNai.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private void taiAnhTuUrl(@Nullable String urlStr, @NonNull ImageView target) {
        target.setTag(urlStr);
        target.setImageResource(android.R.drawable.ic_menu_gallery);
        if (TextUtils.isEmpty(urlStr)) return;

        Bitmap cached = imageCache.get(urlStr);
        if (cached != null) {
            target.setImageBitmap(cached);
            return;
        }

        imageExecutor.execute(() -> {
            HttpURLConnection conn = null;
            try {
                URL url = new URL(urlStr);
                conn = (HttpURLConnection) url.openConnection();
                conn.setConnectTimeout(10000);
                conn.setReadTimeout(15000);
                conn.setInstanceFollowRedirects(true);
                conn.connect();
                if (conn.getResponseCode() == HttpURLConnection.HTTP_OK) {
                    try (InputStream is = conn.getInputStream()) {
                        Bitmap bmp = BitmapFactory.decodeStream(is);
                        if (bmp != null) {
                            imageCache.put(urlStr, bmp);
                            target.post(() -> {
                                if (urlStr.equals(target.getTag())) {
                                    target.setImageBitmap(bmp);
                                }
                            });
                        }
                    }
                }
            } catch (IOException ignored) {
            } finally {
                if (conn != null) conn.disconnect();
            }
        });
    }

    private void hienDialogChiTiet(KhieuNai kn) {
        if (getContext() == null) return;
        float d = getResources().getDisplayMetrics().density;
        int pad = Math.round(16 * d);

        ScrollView scroll = new ScrollView(getContext());
        LinearLayout container = new LinearLayout(getContext());
        container.setOrientation(LinearLayout.VERTICAL);
        container.setPadding(pad, pad, pad, pad);
        scroll.addView(container);

        if (!TextUtils.isEmpty(kn.anhUrl)) {
            ImageView imgPreview = new ImageView(getContext());
            imgPreview.setScaleType(ImageView.ScaleType.FIT_CENTER);
            imgPreview.setAdjustViewBounds(true);
            imgPreview.setBackgroundColor(Color.parseColor("#F1F5F9"));
            imgPreview.setLayoutParams(new LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    Math.round(260 * d)
            ));
            container.addView(imgPreview);
            taiAnhTuUrl(kn.anhUrl, imgPreview);
        }

        String chiTiet = "Mã khiếu nại: " + kn.maKhieuNai
                + "\nĐơn hàng: " + (TextUtils.isEmpty(kn.maDon) ? kn.donId : kn.maDon)
                + "\nChợ: " + kn.tenCho
                + (TextUtils.isEmpty(kn.tenSap) ? "" : "\nSạp hàng liên quan: " + kn.tenSap)
                + "\nKhách hàng: " + rutGonKhachHang(kn.tenKhachHang)
                + (TextUtils.isEmpty(kn.sdtKhachHang) ? "" : " (" + kn.sdtKhachHang + ")")
                + (TextUtils.isEmpty(kn.thoiGianGui) ? "" : "\nNgày tạo: " + dinhDangThoiGian(kn.thoiGianGui))
                + "\nPhân loại / Tiêu đề: " + (TextUtils.isEmpty(kn.phanLoai) ? "Chưa phân loại" : kn.phanLoai)
                + "\nNội dung khiếu nại:\n" + kn.noiDung
                + "\nTrạng thái: " + layNhanTrangThaiKn(kn.trangThai)
                + (TextUtils.isEmpty(kn.huongXuLy) ? "" : "\nHướng xử lý / Kết luận: " + kn.huongXuLy)
                + (TextUtils.isEmpty(kn.xuLyBoi) ? "" : "\nNgười xử lý: " + kn.xuLyBoi);

        TextView tvInfo = new TextView(getContext());
        tvInfo.setText(chiTiet);
        tvInfo.setTextSize(13.5f);
        tvInfo.setTextColor(Color.parseColor("#0F172A"));
        tvInfo.setPadding(0, Math.round(12 * d), 0, 0);
        container.addView(tvInfo);

        AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết khiếu nại " + kn.maKhieuNai)
                .setView(scroll)
                .setPositiveButton("Đóng", null);

        if (!TextUtils.isEmpty(kn.donId)) {
            builder.setNeutralButton("Xem đơn hàng", (dialog, which) -> moChiTietDonHang(kn));
        }
        builder.show();
    }

    private void moChiTietDonHang(KhieuNai kn) {
        if (getContext() == null) return;
        DonDiChoFragment.DonDiCho don = timDonTheoId(kn.donId);
        String msg;
        if (don != null) {
            msg = "Mã đơn: " + don.maDon
                    + "\nChợ: " + don.tenCho
                    + "\nKhách hàng: " + rutGonKhachHang(don.tenKhachHang)
                    + "\nĐịa chỉ giao: " + don.diaChiGiao
                    + "\nMặt hàng: " + don.tomTatMon
                    + "\nTổng tiền: " + don.tongTien + " đ"
                    + "\nNgười đi chợ: " + (TextUtils.isEmpty(don.tenNguoiDiCho) ? "Chưa phân công" : don.tenNguoiDiCho)
                    + "\nTrạng thái đơn: " + don.trangThai;
        } else {
            String mappedMarketId = orderMarketMap.get(kn.donId);
            msg = "Mã đơn: " + (TextUtils.isEmpty(kn.maDon) ? kn.donId : kn.maDon)
                    + "\nID đơn: " + kn.donId
                    + (!TextUtils.isEmpty(mappedMarketId)
                    ? "\nMarket ID: " + mappedMarketId
                    : "\nChưa có trong cache đơn hiện tại (mở màn Đơn đi chợ hộ để đồng bộ đầy đủ).");
        }

        new AlertDialog.Builder(getContext())
                .setTitle("Đơn hàng liên quan")
                .setMessage(msg)
                .setPositiveButton("Đóng", null)
                .show();
    }

    private static String layNhanTrangThaiKn(String status) {
        if ("resolved".equals(status)) return "Đã xử lý";
        if ("rejected".equals(status)) return "Từ chối";
        if ("processing".equals(status)) return "Đang xác minh";
        return "Chờ xử lý";
    }

    private void hienDialogCapNhatXuLy(KhieuNai kn) {
        if (getContext() == null) return;

        float d = getResources().getDisplayMetrics().density;
        int pad = Math.round(20 * d);
        int gap = Math.round(8 * d);

        LinearLayout root = new LinearLayout(getContext());
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(pad, Math.round(18 * d), pad, Math.round(16 * d));

        GradientDrawable bgRoot = new GradientDrawable();
        bgRoot.setColor(Color.WHITE);
        bgRoot.setCornerRadius(20f * d);
        root.setBackground(bgRoot);

        TextView tvTitle = new TextView(getContext());
        tvTitle.setText("Cập nhật xử lý • " + kn.maKhieuNai);
        tvTitle.setTextSize(17f);
        tvTitle.setTextColor(Color.parseColor("#0F172A"));
        tvTitle.getPaint().setFakeBoldText(true);
        root.addView(tvTitle);

        TextView tvSub = new TextView(getContext());
        tvSub.setText("Chọn hướng xử lý và nhập phản hồi gửi cho khách hàng");
        tvSub.setTextSize(12.5f);
        tvSub.setTextColor(Color.parseColor("#64748B"));
        tvSub.setPadding(0, Math.round(4 * d), 0, Math.round(14 * d));
        root.addView(tvSub);

        LinearLayout tabRow = new LinearLayout(getContext());
        tabRow.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout.LayoutParams tabRowLp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
        );
        tabRowLp.bottomMargin = Math.round(14 * d);
        tabRow.setLayoutParams(tabRowLp);

        TextView btnTabXuLy = new TextView(getContext());
        btnTabXuLy.setText("Đã xử lý");
        btnTabXuLy.setTextSize(13.5f);
        btnTabXuLy.getPaint().setFakeBoldText(true);
        btnTabXuLy.setGravity(Gravity.CENTER);
        btnTabXuLy.setPadding(0, Math.round(11 * d), 0, Math.round(11 * d));
        LinearLayout.LayoutParams lpLeft = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        lpLeft.setMarginEnd(gap);
        btnTabXuLy.setLayoutParams(lpLeft);

        TextView btnTabTuChoi = new TextView(getContext());
        btnTabTuChoi.setText("Từ chối");
        btnTabTuChoi.setTextSize(13.5f);
        btnTabTuChoi.getPaint().setFakeBoldText(true);
        btnTabTuChoi.setGravity(Gravity.CENTER);
        btnTabTuChoi.setPadding(0, Math.round(11 * d), 0, Math.round(11 * d));
        LinearLayout.LayoutParams lpRight = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        btnTabTuChoi.setLayoutParams(lpRight);

        tabRow.addView(btnTabXuLy);
        tabRow.addView(btnTabTuChoi);
        root.addView(tabRow);

        TextView tvLabelGoiY = new TextView(getContext());
        tvLabelGoiY.setTextSize(12.5f);
        tvLabelGoiY.getPaint().setFakeBoldText(true);
        root.addView(tvLabelGoiY);

        String[] goiYXuLy = {
                "Hoàn tiền 100%",
                "Giao bù / Đổi món",
                "Nhắc nhở sạp hàng",
                "Nhắc người đi chợ"
        };
        String[] goiYTuChoi = {
                "Không đủ minh chứng",
                "Đơn giao đúng hẹn",
                "Khiếu nại trùng / sai đơn"
        };

        HorizontalScrollView hsvXuLy = taoHangGoiYBoGoc(goiYXuLy, d, gap, "#DCFCE7", "#15803D", "#86EFAC");
        HorizontalScrollView hsvTuChoi = taoHangGoiYBoGoc(goiYTuChoi, d, gap, "#FEE2E2", "#B91C1C", "#FCA5A5");
        root.addView(hsvXuLy);
        root.addView(hsvTuChoi);

        TextView tvLabelInput = new TextView(getContext());
        tvLabelInput.setTextSize(12.5f);
        tvLabelInput.setTextColor(Color.parseColor("#334155"));
        tvLabelInput.getPaint().setFakeBoldText(true);
        tvLabelInput.setPadding(0, Math.round(8 * d), 0, Math.round(6 * d));
        root.addView(tvLabelInput);

        EditText edtNoiDung = new EditText(getContext());
        edtNoiDung.setMinLines(3);
        edtNoiDung.setMaxLines(5);
        edtNoiDung.setGravity(Gravity.TOP | Gravity.START);
        edtNoiDung.setTextSize(13.5f);
        edtNoiDung.setTextColor(Color.parseColor("#0F172A"));
        edtNoiDung.setHintTextColor(Color.parseColor("#94A3B8"));
        edtNoiDung.setPadding(Math.round(12 * d), Math.round(10 * d), Math.round(12 * d), Math.round(10 * d));
        GradientDrawable bgEdt = new GradientDrawable();
        bgEdt.setColor(Color.parseColor("#F8FAFC"));
        bgEdt.setCornerRadius(12f * d);
        bgEdt.setStroke(Math.round(d), Color.parseColor("#CBD5E1"));
        edtNoiDung.setBackground(bgEdt);
        root.addView(edtNoiDung);

        LinearLayout actionRow = new LinearLayout(getContext());
        actionRow.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout.LayoutParams actionLp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
        );
        actionLp.topMargin = Math.round(16 * d);
        actionRow.setLayoutParams(actionLp);

        TextView btnHuy = new TextView(getContext());
        btnHuy.setText("Hủy");
        btnHuy.setTextSize(13.5f);
        btnHuy.setTextColor(Color.parseColor("#475569"));
        btnHuy.getPaint().setFakeBoldText(true);
        btnHuy.setGravity(Gravity.CENTER);
        btnHuy.setPadding(0, Math.round(11 * d), 0, Math.round(11 * d));
        GradientDrawable bgHuy = new GradientDrawable();
        bgHuy.setColor(Color.parseColor("#F1F5F9"));
        bgHuy.setCornerRadius(999f * d);
        btnHuy.setBackground(bgHuy);
        LinearLayout.LayoutParams huyLp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        huyLp.setMarginEnd(gap);
        btnHuy.setLayoutParams(huyLp);

        TextView btnXacNhan = new TextView(getContext());
        btnXacNhan.setTextSize(13.5f);
        btnXacNhan.setTextColor(Color.WHITE);
        btnXacNhan.getPaint().setFakeBoldText(true);
        btnXacNhan.setGravity(Gravity.CENTER);
        btnXacNhan.setPadding(0, Math.round(11 * d), 0, Math.round(11 * d));
        LinearLayout.LayoutParams okLp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.3f);
        btnXacNhan.setLayoutParams(okLp);

        actionRow.addView(btnHuy);
        actionRow.addView(btnXacNhan);
        root.addView(actionRow);

        final String[] mode = {"rejected".equals(kn.trangThai) ? "rejected" : "resolved"};
        final String[] draftXuLy = {"resolved".equals(kn.trangThai) ? kn.huongXuLy : ""};
        final String[] draftTuChoi = {"rejected".equals(kn.trangThai) ? kn.huongXuLy : ""};

        Runnable capNhatUI = () -> {
            boolean isXuLy = "resolved".equals(mode[0]);

            GradientDrawable bgTabXuLy = new GradientDrawable();
            bgTabXuLy.setCornerRadius(999f * d);
            if (isXuLy) {
                bgTabXuLy.setColor(Color.parseColor("#15803D"));
                btnTabXuLy.setTextColor(Color.WHITE);
            } else {
                bgTabXuLy.setColor(Color.parseColor("#F1F5F9"));
                bgTabXuLy.setStroke(Math.round(d), Color.parseColor("#E2E8F0"));
                btnTabXuLy.setTextColor(Color.parseColor("#475569"));
            }
            btnTabXuLy.setBackground(bgTabXuLy);

            GradientDrawable bgTabTuChoi = new GradientDrawable();
            bgTabTuChoi.setCornerRadius(999f * d);
            if (!isXuLy) {
                bgTabTuChoi.setColor(Color.parseColor("#B91C1C"));
                btnTabTuChoi.setTextColor(Color.WHITE);
            } else {
                bgTabTuChoi.setColor(Color.parseColor("#F1F5F9"));
                bgTabTuChoi.setStroke(Math.round(d), Color.parseColor("#E2E8F0"));
                btnTabTuChoi.setTextColor(Color.parseColor("#475569"));
            }
            btnTabTuChoi.setBackground(bgTabTuChoi);

            hsvXuLy.setVisibility(isXuLy ? View.VISIBLE : View.GONE);
            hsvTuChoi.setVisibility(isXuLy ? View.GONE : View.VISIBLE);

            tvLabelGoiY.setText(isXuLy ? "Gợi ý cách xử lý" : "Gợi ý lý do từ chối");
            tvLabelGoiY.setTextColor(Color.parseColor(isXuLy ? "#15803D" : "#B91C1C"));
            tvLabelInput.setText(isXuLy ? "Cách xử lý *" : "Lý do từ chối *");

            edtNoiDung.setHint(isXuLy
                    ? "Nhập hướng giải quyết (VD: Hoàn tiền 100% qua ví...)"
                    : "Nhập lý do từ chối (VD: Không đủ minh chứng...)");
            edtNoiDung.setText(isXuLy ? draftXuLy[0] : draftTuChoi[0]);
            edtNoiDung.setSelection(edtNoiDung.getText().length());
            edtNoiDung.setError(null);

            GradientDrawable bgOk = new GradientDrawable();
            bgOk.setColor(Color.parseColor(isXuLy ? "#15803D" : "#B91C1C"));
            bgOk.setCornerRadius(999f * d);
            btnXacNhan.setBackground(bgOk);
            btnXacNhan.setText(isXuLy ? "Xác nhận xử lý" : "Xác nhận từ chối");
        };

        edtNoiDung.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {
                String val = s == null ? "" : s.toString();
                if ("resolved".equals(mode[0])) draftXuLy[0] = val;
                else draftTuChoi[0] = val;
            }

            @Override
            public void afterTextChanged(Editable s) {}
        });

        ganClickChip(hsvXuLy, edtNoiDung, draftXuLy);
        ganClickChip(hsvTuChoi, edtNoiDung, draftTuChoi);

        btnTabXuLy.setOnClickListener(v -> {
            mode[0] = "resolved";
            capNhatUI.run();
        });
        btnTabTuChoi.setOnClickListener(v -> {
            mode[0] = "rejected";
            capNhatUI.run();
        });

        AlertDialog dialog = new AlertDialog.Builder(getContext())
                .setView(root)
                .create();
        if (dialog.getWindow() != null) {
            dialog.getWindow().setBackgroundDrawableResource(android.R.color.transparent);
        }

        btnHuy.setOnClickListener(v -> dialog.dismiss());
        btnXacNhan.setOnClickListener(v -> {
            String noiDung = edtNoiDung.getText().toString().trim();
            if (TextUtils.isEmpty(noiDung)) {
                edtNoiDung.setError("resolved".equals(mode[0])
                        ? "Vui lòng nhập cách xử lý"
                        : "Vui lòng nhập lý do từ chối");
                edtNoiDung.requestFocus();
                return;
            }
            capNhatKhieuNaiQuaApi(kn, mode[0], noiDung);
            dialog.dismiss();
        });

        capNhatUI.run();
        dialog.show();
    }

    private void ganClickChip(HorizontalScrollView hsv,
                              EditText edtNoiDung,
                              String[] draftHolder) {
        if (hsv.getChildCount() == 0) return;
        LinearLayout row = (LinearLayout) hsv.getChildAt(0);
        for (int i = 0; i < row.getChildCount(); i++) {
            TextView chip = (TextView) row.getChildAt(i);
            String label = chip.getText().toString();
            chip.setOnClickListener(v -> {
                draftHolder[0] = label;
                edtNoiDung.setText(label);
                edtNoiDung.setSelection(label.length());
                edtNoiDung.setError(null);
            });
        }
    }

    private HorizontalScrollView taoHangGoiYBoGoc(String[] items,
                                                  float d,
                                                  int gap,
                                                  String bgHex,
                                                  String textHex,
                                                  String strokeHex) {
        HorizontalScrollView hsv = new HorizontalScrollView(getContext());
        hsv.setHorizontalScrollBarEnabled(false);
        hsv.setPadding(0, Math.round(6 * d), 0, Math.round(6 * d));

        LinearLayout row = new LinearLayout(getContext());
        row.setOrientation(LinearLayout.HORIZONTAL);

        for (int i = 0; i < items.length; i++) {
            TextView chip = new TextView(getContext());
            chip.setText(items[i]);
            chip.setTextSize(12f);
            chip.setTextColor(Color.parseColor(textHex));
            chip.setPadding(Math.round(12 * d), Math.round(6 * d), Math.round(12 * d), Math.round(6 * d));

            GradientDrawable bgChip = new GradientDrawable();
            bgChip.setColor(Color.parseColor(bgHex));
            bgChip.setCornerRadius(999f * d);
            bgChip.setStroke(Math.round(d), Color.parseColor(strokeHex));
            chip.setBackground(bgChip);

            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
            );
            if (i < items.length - 1) lp.setMarginEnd(gap);
            chip.setLayoutParams(lp);
            row.addView(chip);
        }

        hsv.addView(row);
        return hsv;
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

    private static class KhieuNaiAdapter extends RecyclerView.Adapter<KhieuNaiAdapter.KnViewHolder> {

        interface OnKhieuNaiActionListener {
            void onXemChiTiet(KhieuNai kn);
            void onTiepNhan(KhieuNai kn);
            void onXuLyHoacXemKetQua(KhieuNai kn);
        }

        private final List<KhieuNai> danhSach;
        private final Set<String> dangCapNhatIds;
        private final OnKhieuNaiActionListener listener;

        KhieuNaiAdapter(List<KhieuNai> danhSach,
                        Set<String> dangCapNhatIds,
                        OnKhieuNaiActionListener listener) {
            this.danhSach = danhSach;
            this.dangCapNhatIds = dangCapNhatIds;
            this.listener = listener;
        }

        @NonNull
        @Override
        public KnViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
            View v = LayoutInflater.from(parent.getContext())
                    .inflate(R.layout.item_khieu_nai, parent, false);
            return new KnViewHolder(v);
        }

        @Override
        public void onBindViewHolder(@NonNull KnViewHolder holder, int position) {
            KhieuNai kn = danhSach.get(position);
            boolean isPending = TextUtils.isEmpty(kn.trangThai) || "pending".equals(kn.trangThai);
            boolean isResolved = "resolved".equals(kn.trangThai);
            boolean isRejected = "rejected".equals(kn.trangThai);
            boolean isProcessing = "processing".equals(kn.trangThai);
            boolean isClosed = isResolved || isRejected;
            boolean isUpdating = !TextUtils.isEmpty(kn.id) && dangCapNhatIds.contains(kn.id);

            holder.tvTieuDeKhieuNai.setText(kn.maKhieuNai
                    + (TextUtils.isEmpty(kn.maDon) ? "" : " - Đơn " + kn.maDon));

            holder.tvBadgeTrangThaiKn.setText(layNhanTrangThaiKn(kn.trangThai));
            String bgHex;
            String textHex;
            if (isResolved) {
                bgHex = "#DCFCE7";
                textHex = "#15803D";
            } else if (isRejected) {
                bgHex = "#FEE2E2";
                textHex = "#B91C1C";
            } else if (isProcessing) {
                bgHex = "#E0F2FE";
                textHex = "#0369A1";
            } else {
                bgHex = "#FEF3C7";
                textHex = "#B45309";
            }
            apDungNenBadge(holder.tvBadgeTrangThaiKn, bgHex);
            holder.tvBadgeTrangThaiKn.setTextColor(Color.parseColor(textHex));

            holder.tvKhachHangKn.setText("Khách hàng: " + rutGonKhachHang(kn.tenKhachHang));
            holder.tvThoiGianKn.setText("Ngày tạo: " + dinhDangThoiGian(kn.thoiGianGui));
            holder.tvNoiDungKn.setText("Nội dung: " + kn.noiDung);

            if (!TextUtils.isEmpty(kn.huongXuLy)) {
                holder.layoutKetQuaKn.setVisibility(View.VISIBLE);
                String prefix = isRejected ? "Lý do từ chối: " : "Kết quả: ";
                holder.tvKetQuaKn.setText(prefix + kn.huongXuLy);
            } else {
                holder.layoutKetQuaKn.setVisibility(View.GONE);
            }

            holder.btnXuLyKn.setEnabled(!isUpdating);
            holder.btnXuLyKn.setText(isUpdating
                    ? "Đang cập nhật..."
                    : (isClosed ? "Xem kết quả" : "Cập nhật xử lý"));

            holder.btnChiTietKn.setOnClickListener(v -> listener.onXemChiTiet(kn));
            holder.btnXuLyKn.setOnClickListener(v -> listener.onXuLyHoacXemKetQua(kn));

            if (holder.btnTiepNhanKn != null) {
                boolean showTiepNhan = isPending && !isClosed;
                holder.btnTiepNhanKn.setVisibility(showTiepNhan ? View.VISIBLE : View.GONE);
                holder.btnTiepNhanKn.setEnabled(!isUpdating);
                holder.btnTiepNhanKn.setOnClickListener(v -> listener.onTiepNhan(kn));
            }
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

        static class KnViewHolder extends RecyclerView.ViewHolder {
            TextView tvTieuDeKhieuNai, tvBadgeTrangThaiKn, tvKhachHangKn,
                    tvThoiGianKn, tvNoiDungKn, tvKetQuaKn;
            View layoutKetQuaKn;
            Button btnChiTietKn, btnXuLyKn;
            @Nullable
            Button btnTiepNhanKn;

            KnViewHolder(@NonNull View itemView) {
                super(itemView);
                tvTieuDeKhieuNai = itemView.findViewById(R.id.tvTieuDeKhieuNai);
                tvBadgeTrangThaiKn = itemView.findViewById(R.id.tvBadgeTrangThaiKn);
                tvKhachHangKn = itemView.findViewById(R.id.tvKhachHangKn);
                tvThoiGianKn = itemView.findViewById(R.id.tvThoiGianKn);
                tvNoiDungKn = itemView.findViewById(R.id.tvNoiDungKn);
                layoutKetQuaKn = itemView.findViewById(R.id.layoutKetQuaKn);
                tvKetQuaKn = itemView.findViewById(R.id.tvKetQuaKn);
                btnChiTietKn = itemView.findViewById(R.id.btnChiTietKn);
                btnXuLyKn = itemView.findViewById(R.id.btnXuLyKn);
                int tiepNhanId = itemView.getResources().getIdentifier(
                        "btnTiepNhanKn", "id", itemView.getContext().getPackageName());
                if (tiepNhanId != 0) {
                    View v = itemView.findViewById(tiepNhanId);
                    if (v instanceof Button) btnTiepNhanKn = (Button) v;
                }
            }
        }
    }
}