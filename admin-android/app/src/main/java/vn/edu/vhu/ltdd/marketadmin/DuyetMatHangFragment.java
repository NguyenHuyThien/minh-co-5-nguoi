package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.os.Bundle;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.EditText;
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

import com.google.android.material.card.MaterialCardView;

import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import okhttp3.ResponseBody;
import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class DuyetMatHangFragment extends Fragment {

    private static final String ARG_INITIAL_FILTER = "INITIAL_FILTER";
    private static final int PAGE_SIZE = 100;
    private static final int MAX_PAGES = 20;

    private RecyclerView rvDuyetMatHang;
    private TextView tvThongKeMatHang;
    private TextView tvTrongMatHang;
    private EditText edtTimKiemMatHang;
    private Button btnLocAllMH, btnLocApprovedMH, btnLocRejectedMH, btnLocLockedMH;
    private MaterialCardView btnLocPendingMH;
    private TextView tvLabelPendingMH;
    private MaterialCardView cardTagPendingMH;
    private TextView tvTagPendingMH;

    private final List<MatHangItem> tatCaMatHang = new ArrayList<>();
    private final List<MatHangItem> danhSachHienThi = new ArrayList<>();
    private MatHangAdapter adapter;

    private String trangThaiDangLoc = "pending";
    private String tuKhoaTimKiem = "";
    private int requestVersion = 0;
    private boolean dangCapNhat = false;

    private final ExecutorService imageExecutor = Executors.newFixedThreadPool(3);
    private final Map<String, Bitmap> imageCache = new HashMap<>();

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuTheoCho(marketId);

    public static DuyetMatHangFragment newInstance(String initialFilter) {
        DuyetMatHangFragment fragment = new DuyetMatHangFragment();
        Bundle args = new Bundle();
        args.putString(ARG_INITIAL_FILTER, initialFilter != null ? initialFilter : "pending");
        fragment.setArguments(args);
        return fragment;
    }

    public static class MatHangItem {
        public final String id;
        public final String maSanPham;
        public final String tenSanPham;
        public final String tenGianHang;
        public final String maSap;
        public final String tenCho;
        public final String tenKhuVuc;
        public final String donVi;
        public final long giaBan;
        public final int soLuongTon;
        public final String moTa;
        public final String imageUrl;
        public String trangThai;
        public String lyDo;

        public MatHangItem(String id, String maSanPham, String tenSanPham, String tenGianHang,
                           String maSap, String tenCho, String tenKhuVuc, String donVi,
                           long giaBan, int soLuongTon, String moTa, String imageUrl,
                           String trangThai, String lyDo) {
            this.id = id;
            this.maSanPham = maSanPham;
            this.tenSanPham = tenSanPham;
            this.tenGianHang = tenGianHang;
            this.maSap = maSap;
            this.tenCho = tenCho;
            this.tenKhuVuc = tenKhuVuc;
            this.donVi = donVi;
            this.giaBan = giaBan;
            this.soLuongTon = soLuongTon;
            this.moTa = moTa;
            this.imageUrl = imageUrl;
            this.trangThai = trangThai;
            this.lyDo = lyDo;
        }
    }

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_duyet_mat_hang, container, false);

        if (getArguments() != null) {
            String filterArg = getArguments().getString(ARG_INITIAL_FILTER);
            if (filterArg != null && !filterArg.trim().isEmpty()) {
                trangThaiDangLoc = filterArg.trim().toLowerCase(Locale.ROOT);
            }
        }

        rvDuyetMatHang = view.findViewById(R.id.rvDuyetMatHang);
        tvThongKeMatHang = view.findViewById(R.id.tvThongKeMatHang);
        tvTrongMatHang = view.findViewById(R.id.tvTrongMatHang);
        edtTimKiemMatHang = view.findViewById(R.id.edtTimKiemMatHang);

        btnLocAllMH = view.findViewById(R.id.btnLocAllMH);
        btnLocPendingMH = view.findViewById(R.id.btnLocPendingMH);
        tvLabelPendingMH = view.findViewById(R.id.tvLabelPendingMH);
        cardTagPendingMH = view.findViewById(R.id.cardTagPendingMH);
        tvTagPendingMH = view.findViewById(R.id.tvTagPendingMH);
        btnLocApprovedMH = view.findViewById(R.id.btnLocApprovedMH);
        btnLocRejectedMH = view.findViewById(R.id.btnLocRejectedMH);
        btnLocLockedMH = view.findViewById(R.id.btnLocLockedMH);

        thietLapBoLocVaTimKiem();
        thietLapRecyclerView();
        apDungBoLoc();

        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        taiDuLieuTheoCho(MarketRepository.currentMarketId);
    }

    @Override
    public void onStop() {
        super.onStop();
        requestVersion++;
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    @Override
    public void onDestroyView() {
        super.onDestroyView();
        requestVersion++;
        dangCapNhat = false;
        if (rvDuyetMatHang != null) rvDuyetMatHang.setAdapter(null);
        adapter = null;
        rvDuyetMatHang = null;
        tvThongKeMatHang = null;
        tvTrongMatHang = null;
        edtTimKiemMatHang = null;
        btnLocAllMH = null;
        btnLocPendingMH = null;
        tvLabelPendingMH = null;
        cardTagPendingMH = null;
        tvTagPendingMH = null;
        btnLocApprovedMH = null;
        btnLocRejectedMH = null;
        btnLocLockedMH = null;
    }

    @Override
    public void onDestroy() {
        super.onDestroy();
        imageExecutor.shutdownNow();
        imageCache.clear();
    }

    private Map<String, String> taoBangMaSapTuApi(@Nullable List<ApiModels.Stall> stalls) {
        Map<String, String> map = new HashMap<>();
        if (stalls == null) return map;
        for (ApiModels.Stall st : stalls) {
            if (st == null || TextUtils.isEmpty(st.id)) continue;
            String key = st.id.trim().toLowerCase(Locale.ROOT);
            String code = !TextUtils.isEmpty(st.stallCode) ? st.stallCode.trim() : st.id.trim();
            map.put(key, code);
        }
        return map;
    }

    private String giaiMaSap(ApiModels.Product p, Map<String, String> stallCodeMap) {
        String stallId = p.stallId != null ? p.stallId.trim() : "";
        if (!stallId.isEmpty()) {
            String mapped = stallCodeMap.get(stallId.toLowerCase(Locale.ROOT));
            if (!TextUtils.isEmpty(mapped)) return mapped;
        }
        if (!TextUtils.isEmpty(p.stallName)) return p.stallName.trim();
        return stallId;
    }

    private void taiDuLieuTheoCho(String marketId) {
        final int currentVersion = ++requestVersion;
        tatCaMatHang.clear();
        apDungBoLoc();

        Context ctx = getContext();
        if (!isAdded() || ctx == null || marketId == null || marketId.trim().isEmpty()) {
            return;
        }

        final Context appCtx = ctx.getApplicationContext();
        final String targetMarketId = marketId.trim();
        final List<MatHangItem> tichLuy = new ArrayList<>();

        ApiClient.get(appCtx).getStalls(targetMarketId, null, null)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Stall>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        List<ApiModels.Stall> stalls = (response.isSuccessful()
                                && response.body() != null) ? response.body().data : null;
                        Map<String, String> stallCodeMap = taoBangMaSapTuApi(stalls);
                        taiTrangSanPham(appCtx, targetMarketId, 1, stallCodeMap, tichLuy, currentVersion);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        taiTrangSanPham(appCtx, targetMarketId, 1, new HashMap<>(), tichLuy, currentVersion);
                    }
                });
    }

    private void taiTrangSanPham(@NonNull Context appCtx,
                                 String targetMarketId,
                                 int page,
                                 Map<String, String> stallCodeMap,
                                 List<MatHangItem> tichLuy,
                                 int currentVersion) {
        ApiClient.get(appCtx).getProducts(null, targetMarketId, null, null, page, PAGE_SIZE)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Product>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Product>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;

                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            String tenChoHienTai = (!TextUtils.isEmpty(MarketRepository.currentMarketName))
                                    ? MarketRepository.currentMarketName.trim()
                                    : targetMarketId;

                            int baseIndex = tichLuy.size() + 1;
                            for (ApiModels.Product p : response.body().data) {
                                if (p == null) continue;
                                String itemMarketId = p.marketId != null ? p.marketId.trim() : "";
                                if (!targetMarketId.equals(itemMarketId)) continue;

                                String id = p.id != null ? p.id.trim() : "";
                                String maSp = "MH-" + String.format(Locale.ROOT, "%03d", baseIndex++);
                                String tenSp = !TextUtils.isEmpty(p.name) ? p.name.trim() : "Mặt hàng chưa đặt tên";
                                String tenGianHang = !TextUtils.isEmpty(p.stallName)
                                        ? p.stallName.trim()
                                        : (!TextUtils.isEmpty(p.stallId) ? p.stallId.trim() : "Sạp chưa rõ");
                                String maSap = giaiMaSap(p, stallCodeMap);
                                String khuVuc = MarketRepository.layTenKhuVuc(p.areaId);
                                String donVi = !TextUtils.isEmpty(p.unit) ? p.unit.trim() : "đơn vị";
                                String moTa = !TextUtils.isEmpty(p.description) ? p.description.trim() : "Không có mô tả";
                                String trangThai = chuanHoaTrangThaiSanPham(p.status, p.isInStock);
                                String lyDo = p.rejectionReason != null ? p.rejectionReason.trim() : "";

                                tichLuy.add(new MatHangItem(
                                        id, maSp, tenSp, tenGianHang, maSap, tenChoHienTai,
                                        khuVuc, donVi, p.price, p.stockQuantity, moTa,
                                        p.imageUrl, trangThai, lyDo
                                ));
                            }

                            ApiModels.Pagination pg = response.body().pagination;
                            int totalPages = (pg != null && pg.totalPages > 0) ? pg.totalPages : 1;
                            if (page < totalPages && page < MAX_PAGES
                                    && response.body().data.size() >= PAGE_SIZE) {
                                taiTrangSanPham(appCtx, targetMarketId, page + 1,
                                        stallCodeMap, tichLuy, currentVersion);
                                return;
                            }
                        } else if (!response.isSuccessful()) {
                            Toast.makeText(appCtx,
                                    "Không tải được danh sách mặt hàng (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }

                        tatCaMatHang.clear();
                        tatCaMatHang.addAll(tichLuy);
                        apDungBoLoc();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        Toast.makeText(appCtx,
                                "Lỗi kết nối khi tải mặt hàng",
                                Toast.LENGTH_SHORT).show();
                        tatCaMatHang.clear();
                        tatCaMatHang.addAll(tichLuy);
                        apDungBoLoc();
                    }
                });
    }

    private String chuanHoaTrangThaiSanPham(String status, boolean isInStock) {
        if (status != null) {
            switch (status.trim().toLowerCase(Locale.ROOT)) {
                case "pending":
                    return "pending";
                case "rejected":
                    return "rejected";
                case "locked":
                case "inactive":
                case "out_of_stock":
                    return "locked";
                case "approved":
                case "active":
                    return isInStock ? "approved" : "locked";
                default:
                    break;
            }
        }
        return isInStock ? "approved" : "locked";
    }

    private static String layNhanTrangThai(String trangThai) {
        if ("approved".equals(trangThai)) return "Đang bán";
        if ("rejected".equals(trangThai)) return "Từ chối";
        if ("locked".equals(trangThai)) return "Ngừng bán";
        return "Chờ duyệt";
    }

    private String docLoiServer(Response<?> response) {
        ResponseBody errorBody = response.errorBody();
        if (errorBody == null) return "";
        try {
            String raw = errorBody.string().trim();
            return raw.length() > 120 ? raw.substring(0, 120) + "..." : raw;
        } catch (IOException e) {
            return "";
        }
    }

    private void capNhatTrangThaiSanPham(MatHangItem item, String trangThaiMoi, @Nullable String lyDo) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null || TextUtils.isEmpty(item.id)) {
            Toast.makeText(ctx, "Thiếu mã định danh mặt hàng", Toast.LENGTH_SHORT).show();
            return;
        }
        if (dangCapNhat) {
            Toast.makeText(ctx, "Đang xử lý yêu cầu trước đó...", Toast.LENGTH_SHORT).show();
            return;
        }

        final Context appCtx = ctx.getApplicationContext();
        dangCapNhat = true;
        if (adapter != null) adapter.setActionEnabled(false);

        Map<String, String> body = new HashMap<>();
        body.put("status", trangThaiMoi);
        if (!TextUtils.isEmpty(lyDo)) {
            body.put("rejection_reason", lyDo.trim());
        }

        ApiClient.get(appCtx).updateProductStatus(item.id, body)
                .enqueue(new Callback<ApiModels.ItemResponse<ApiModels.Product>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.Product>> call,
                                           @NonNull Response<ApiModels.ItemResponse<ApiModels.Product>> response) {
                        dangCapNhat = false;
                        if (!isAdded()) return;
                        if (adapter != null) adapter.setActionEnabled(true);

                        if (response.isSuccessful()) {
                            Toast.makeText(appCtx,
                                    "Đã cập nhật " + layNhanTrangThai(trangThaiMoi) + " cho " + item.tenSanPham,
                                    Toast.LENGTH_SHORT).show();
                            taiDuLieuTheoCho(MarketRepository.currentMarketId);
                        } else {
                            String chiTiet = docLoiServer(response);
                            Toast.makeText(appCtx,
                                    "Cập nhật mặt hàng thất bại (" + response.code() + ")"
                                            + (TextUtils.isEmpty(chiTiet) ? "" : ": " + chiTiet),
                                    Toast.LENGTH_LONG).show();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.Product>> call,
                                          @NonNull Throwable t) {
                        dangCapNhat = false;
                        if (!isAdded()) return;
                        if (adapter != null) adapter.setActionEnabled(true);
                        Toast.makeText(appCtx, "Lỗi kết nối khi cập nhật mặt hàng", Toast.LENGTH_SHORT).show();
                    }
                });
    }

    private void thietLapBoLocVaTimKiem() {
        btnLocAllMH.setOnClickListener(v -> chonTrangThaiLoc("all"));
        if (btnLocPendingMH != null) {
            btnLocPendingMH.setOnClickListener(v -> chonTrangThaiLoc("pending"));
        }
        btnLocApprovedMH.setOnClickListener(v -> chonTrangThaiLoc("approved"));
        btnLocRejectedMH.setOnClickListener(v -> chonTrangThaiLoc("rejected"));
        btnLocLockedMH.setOnClickListener(v -> chonTrangThaiLoc("locked"));

        edtTimKiemMatHang.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {
            }

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {
                tuKhoaTimKiem = s == null ? "" : s.toString().trim().toLowerCase(Locale.ROOT);
                apDungBoLoc();
            }

            @Override
            public void afterTextChanged(Editable s) {
            }
        });
    }

    private void chonTrangThaiLoc(String trangThai) {
        trangThaiDangLoc = trangThai;
        capNhatMauNutLoc();
        apDungBoLoc();
    }

    private void capNhatMauNutLoc() {
        if (btnLocAllMH == null) return;
        Button[] buttons = {btnLocAllMH, btnLocApprovedMH, btnLocRejectedMH, btnLocLockedMH};
        String[] statuses = {"all", "approved", "rejected", "locked"};
        for (int i = 0; i < buttons.length; i++) {
            boolean active = statuses[i].equals(trangThaiDangLoc);
            buttons[i].setBackgroundColor(Color.parseColor(active ? "#1B5E20" : "#E0E6E0"));
            buttons[i].setTextColor(Color.parseColor(active ? "#FFFFFF" : "#212121"));
        }
        boolean pendingActive = "pending".equals(trangThaiDangLoc);
        if (btnLocPendingMH != null) {
            btnLocPendingMH.setCardBackgroundColor(Color.parseColor(pendingActive ? "#1B5E20" : "#E0E6E0"));
        }
        if (tvLabelPendingMH != null) {
            tvLabelPendingMH.setTextColor(Color.parseColor(pendingActive ? "#FFFFFF" : "#212121"));
        }
    }

    private void capNhatTagChoDuyet(int soChoDuyet) {
        if (tvTagPendingMH == null || !isAdded()) return;
        tvTagPendingMH.setText(String.valueOf(Math.max(soChoDuyet, 0)));
        boolean coViec = soChoDuyet > 0;
        if (cardTagPendingMH != null) {
            cardTagPendingMH.setCardBackgroundColor(Color.parseColor(coViec ? "#DC2626" : "#FFFFFF"));
            cardTagPendingMH.setStrokeColor(Color.parseColor(coViec ? "#DC2626" : "#E2E8F0"));
            cardTagPendingMH.setStrokeWidth((int) (1 * getResources().getDisplayMetrics().density));
        }
        tvTagPendingMH.setTextColor(Color.parseColor(coViec ? "#FFFFFF" : "#64748B"));
    }

    private void thietLapRecyclerView() {
        adapter = new MatHangAdapter(danhSachHienThi, imageCache, imageExecutor,
                new MatHangAdapter.OnMatHangActionListener() {
                    @Override
                    public void onXemChiTiet(MatHangItem item) {
                        hienDialogChiTiet(item);
                    }

                    @Override
                    public void onDuyet(MatHangItem item) {
                        capNhatTrangThaiSanPham(item, "approved", null);
                    }

                    @Override
                    public void onTuChoi(MatHangItem item) {
                        hienDialogNhapLyDoTuChoi(item);
                    }

                    @Override
                    public void onDoiTrangThaiBan(MatHangItem item) {
                        if ("locked".equals(item.trangThai)) {
                            capNhatTrangThaiSanPham(item, "approved", null);
                        } else {
                            capNhatTrangThaiSanPham(item, "locked", null);
                        }
                    }
                });
        rvDuyetMatHang.setLayoutManager(new LinearLayoutManager(getContext()));
        rvDuyetMatHang.setAdapter(adapter);
        capNhatMauNutLoc();
    }

    private void apDungBoLoc() {
        if (!isAdded() || tvThongKeMatHang == null || adapter == null) return;

        int choDuyet = 0;
        int dangBan = 0;
        for (MatHangItem item : tatCaMatHang) {
            if ("pending".equals(item.trangThai)) choDuyet++;
            if ("approved".equals(item.trangThai)) dangBan++;
        }
        tvThongKeMatHang.setText("Tổng: " + tatCaMatHang.size()
                + " · Chờ duyệt: " + choDuyet
                + " · Đang bán: " + dangBan);
        capNhatTagChoDuyet(choDuyet);

        danhSachHienThi.clear();
        for (MatHangItem item : tatCaMatHang) {
            boolean hopTrangThai = "all".equals(trangThaiDangLoc) || trangThaiDangLoc.equals(item.trangThai);
            boolean hopTuKhoa = TextUtils.isEmpty(tuKhoaTimKiem)
                    || item.tenSanPham.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || item.tenGianHang.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || item.maSap.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || item.maSanPham.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || item.tenKhuVuc.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem);

            if (hopTrangThai && hopTuKhoa) {
                danhSachHienThi.add(item);
            }
        }

        adapter.notifyDataSetChanged();
        if (tvTrongMatHang != null) {
            tvTrongMatHang.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
        }
        if (rvDuyetMatHang != null) {
            rvDuyetMatHang.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
        }
    }

    private void hienDialogChiTiet(MatHangItem item) {
        if (getContext() == null) return;
        float density = getResources().getDisplayMetrics().density;
        int pad = Math.round(16 * density);

        ScrollView scroll = new ScrollView(getContext());
        LinearLayout container = new LinearLayout(getContext());
        container.setOrientation(LinearLayout.VERTICAL);
        container.setPadding(pad, pad, pad, pad);
        scroll.addView(container);

        ImageView imgPreview = new ImageView(getContext());
        imgPreview.setScaleType(ImageView.ScaleType.FIT_CENTER);
        imgPreview.setAdjustViewBounds(true);
        imgPreview.setLayoutParams(new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                Math.round(260 * density)
        ));
        container.addView(imgPreview);
        taiAnhTuUrl(item.imageUrl, imgPreview);

        String viTriSap = TextUtils.isEmpty(item.maSap) ? "Chưa rõ mã sạp" : item.maSap;
        String info = "Mã MH: " + item.maSanPham
                + "\nTên mặt hàng: " + item.tenSanPham
                + "\nGian hàng: " + item.tenGianHang + " · Sạp " + viTriSap
                + "\nChợ & Khu vực: " + item.tenCho + " · " + item.tenKhuVuc
                + "\nGiá bán: " + String.format(Locale.ROOT, "%,dđ / %s", item.giaBan, item.donVi)
                + "\nTồn kho: " + item.soLuongTon
                + "\nTrạng thái: " + layNhanTrangThai(item.trangThai)
                + "\nMô tả: " + item.moTa
                + (TextUtils.isEmpty(item.lyDo) ? "" : "\nLý do: " + item.lyDo);

        TextView tvInfo = new TextView(getContext());
        tvInfo.setText(info);
        tvInfo.setTextSize(13.5f);
        tvInfo.setTextColor(Color.parseColor("#212121"));
        tvInfo.setPadding(0, Math.round(12 * density), 0, 0);
        container.addView(tvInfo);

        new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết mặt hàng")
                .setView(scroll)
                .setPositiveButton("Đóng", null)
                .show();
    }

    private void hienDialogNhapLyDoTuChoi(MatHangItem item) {
        if (getContext() == null) return;
        EditText edtLyDo = new EditText(getContext());
        edtLyDo.setHint("Nhập lý do từ chối (bắt buộc)...");

        new AlertDialog.Builder(getContext())
                .setTitle("Từ chối " + item.tenSanPham)
                .setView(edtLyDo)
                .setPositiveButton("Xác nhận", (dialog, which) -> {
                    String lyDo = edtLyDo.getText().toString().trim();
                    if (lyDo.isEmpty()) {
                        Toast.makeText(getContext(), "Vui lòng nhập lý do từ chối", Toast.LENGTH_SHORT).show();
                        return;
                    }
                    capNhatTrangThaiSanPham(item, "rejected", lyDo);
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void taiAnhTuUrl(@Nullable String urlStr, @NonNull ImageView target) {
        taiAnhCache(urlStr, target, imageCache, imageExecutor);
    }

    private static void taiAnhCache(@Nullable String urlStr,
                                    @NonNull ImageView target,
                                    @NonNull Map<String, Bitmap> cache,
                                    @NonNull ExecutorService executor) {
        target.setTag(urlStr);
        target.setImageResource(android.R.drawable.ic_menu_gallery);
        if (TextUtils.isEmpty(urlStr)) return;

        Bitmap cached = cache.get(urlStr);
        if (cached != null) {
            target.setImageBitmap(cached);
            return;
        }

        executor.execute(() -> {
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
                            cache.put(urlStr, bmp);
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

    private static class MatHangAdapter extends RecyclerView.Adapter<MatHangAdapter.MatHangViewHolder> {

        interface OnMatHangActionListener {
            void onXemChiTiet(MatHangItem item);
            void onDuyet(MatHangItem item);
            void onTuChoi(MatHangItem item);
            void onDoiTrangThaiBan(MatHangItem item);
        }

        private final List<MatHangItem> danhSach;
        private final Map<String, Bitmap> imageCache;
        private final ExecutorService imageExecutor;
        private final OnMatHangActionListener listener;
        private boolean actionEnabled = true;

        MatHangAdapter(List<MatHangItem> danhSach,
                       Map<String, Bitmap> imageCache,
                       ExecutorService imageExecutor,
                       OnMatHangActionListener listener) {
            this.danhSach = danhSach;
            this.imageCache = imageCache;
            this.imageExecutor = imageExecutor;
            this.listener = listener;
        }

        void setActionEnabled(boolean enabled) {
            this.actionEnabled = enabled;
            notifyDataSetChanged();
        }

        @NonNull
        @Override
        public MatHangViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
            View v = LayoutInflater.from(parent.getContext())
                    .inflate(R.layout.item_duyet_mat_hang, parent, false);
            return new MatHangViewHolder(v);
        }

        @Override
        public void onBindViewHolder(@NonNull MatHangViewHolder holder, int position) {
            MatHangItem item = danhSach.get(position);
            String viTriSap = TextUtils.isEmpty(item.maSap) ? "Chưa rõ mã sạp" : "Sạp " + item.maSap;

            holder.tvTieuDeMatHang.setText(item.maSanPham + " · " + item.tenSanPham);
            holder.tvGianHangChuSap.setText("Gian hàng: " + item.tenGianHang + " (" + viTriSap + ")");
            holder.tvGiaVaTonKho.setText(String.format(Locale.ROOT, "%,dđ/%s · Tồn: %d",
                    item.giaBan, item.donVi, item.soLuongTon));
            holder.tvMoTaMatHang.setText(item.moTa);

            holder.tvBadgeTrangThaiMH.setText(layNhanTrangThai(item.trangThai));
            if ("approved".equals(item.trangThai)) {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#E8F5E9"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#2E7D32"));
            } else if ("rejected".equals(item.trangThai)) {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#FFEBEE"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#C62828"));
            } else if ("locked".equals(item.trangThai)) {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#ECEFF1"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#37474F"));
            } else {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#FFF3E0"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#EF6C00"));
            }

            if (!TextUtils.isEmpty(item.lyDo)) {
                holder.tvLyDoMatHang.setVisibility(View.VISIBLE);
                holder.tvLyDoMatHang.setText("Lý do: " + item.lyDo);
            } else {
                holder.tvLyDoMatHang.setVisibility(View.GONE);
            }

            taiAnhCache(item.imageUrl, holder.imgAnhMatHang, imageCache, imageExecutor);

            holder.btnChiTietMH.setOnClickListener(v -> listener.onXemChiTiet(item));
            holder.btnDuyetMH.setEnabled(actionEnabled);
            holder.btnTuChoiHoacCamMH.setEnabled(actionEnabled);

            if ("pending".equals(item.trangThai)) {
                holder.btnDuyetMH.setVisibility(View.VISIBLE);
                holder.btnDuyetMH.setText("Duyệt");
                holder.btnTuChoiHoacCamMH.setVisibility(View.VISIBLE);
                holder.btnTuChoiHoacCamMH.setText("Từ chối");
                holder.btnDuyetMH.setOnClickListener(v -> listener.onDuyet(item));
                holder.btnTuChoiHoacCamMH.setOnClickListener(v -> listener.onTuChoi(item));
            } else {
                holder.btnDuyetMH.setVisibility(View.GONE);
                holder.btnTuChoiHoacCamMH.setVisibility(View.VISIBLE);
                holder.btnTuChoiHoacCamMH.setText("locked".equals(item.trangThai) ? "Mở bán" : "Ngừng bán");
                holder.btnTuChoiHoacCamMH.setOnClickListener(v -> listener.onDoiTrangThaiBan(item));
            }
        }

        @Override
        public int getItemCount() {
            return danhSach.size();
        }

        static class MatHangViewHolder extends RecyclerView.ViewHolder {
            ImageView imgAnhMatHang;
            TextView tvTieuDeMatHang, tvBadgeTrangThaiMH, tvGiaVaTonKho, tvGianHangChuSap, tvMoTaMatHang, tvLyDoMatHang;
            Button btnChiTietMH, btnDuyetMH, btnTuChoiHoacCamMH;

            MatHangViewHolder(@NonNull View itemView) {
                super(itemView);
                imgAnhMatHang = itemView.findViewById(R.id.imgAnhMatHang);
                tvTieuDeMatHang = itemView.findViewById(R.id.tvTieuDeMatHang);
                tvBadgeTrangThaiMH = itemView.findViewById(R.id.tvBadgeTrangThaiMH);
                tvGiaVaTonKho = itemView.findViewById(R.id.tvGiaVaTonKho);
                tvGianHangChuSap = itemView.findViewById(R.id.tvGianHangChuSap);
                tvMoTaMatHang = itemView.findViewById(R.id.tvMoTaMatHang);
                tvLyDoMatHang = itemView.findViewById(R.id.tvLyDoMatHang);
                btnChiTietMH = itemView.findViewById(R.id.btnChiTietMH);
                btnDuyetMH = itemView.findViewById(R.id.btnDuyetMH);
                btnTuChoiHoacCamMH = itemView.findViewById(R.id.btnTuChoiHoacCamMH);
            }
        }
    }
}