package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.EditText;
import android.widget.ImageView;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.google.android.material.card.MaterialCardView;

import java.io.InputStream;
import java.lang.ref.SoftReference;
import java.lang.ref.WeakReference;
import java.net.HttpURLConnection;
import java.net.URL;
import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class DuyetMatHangFragment extends Fragment {

    private static final String ARG_INITIAL_FILTER = "INITIAL_FILTER";
    private static final int MAX_CACHE_ENTRIES = 60;

    private RecyclerView rvDuyetMatHang;
    private TextView tvThongKeMatHang;
    private TextView tvTrongMatHang;
    private EditText edtTimKiemMatHang;

    private View btnLocAllMH;
    private View btnLocPendingMH;
    private View btnLocApprovedMH;
    private View btnLocRejectedMH;
    private View btnLocLockedMH;

    private TextView tvLabelPendingMH;
    private MaterialCardView cardTagPendingMH;
    private TextView tvTagPendingMH;

    private final List<MatHangDuyet> tatCaMatHang = new ArrayList<>();
    private final List<MatHangDuyet> danhSachHienThi = new ArrayList<>();
    private MatHangAdapter adapter;

    private String trangThaiDangLoc = "pending";
    private String tuKhoaTimKiem = "";
    private int requestVersion = 0;
    private boolean dangCapNhat = false;

    private static final ExecutorService IMAGE_EXECUTOR = Executors.newFixedThreadPool(3);
    private static final Handler MAIN_HANDLER = new Handler(Looper.getMainLooper());
    private static final Map<String, SoftReference<Bitmap>> IMAGE_CACHE =
            new LinkedHashMap<String, SoftReference<Bitmap>>(MAX_CACHE_ENTRIES, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(Entry<String, SoftReference<Bitmap>> eldest) {
                    return size() > MAX_CACHE_ENTRIES;
                }
            };

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuTheoCho(marketId);

    public static DuyetMatHangFragment newInstance(String initialFilter) {
        DuyetMatHangFragment fragment = new DuyetMatHangFragment();
        Bundle args = new Bundle();
        args.putString(ARG_INITIAL_FILTER, initialFilter != null ? initialFilter : "pending");
        fragment.setArguments(args);
        return fragment;
    }

    public static class MatHangDuyet {
        public final String maDinhDanh;
        public final String maMatHang;
        public final String tenMatHang;
        public final String danhMuc;
        public final String donViTinh;
        public final long giaBan;
        public final String maSap;
        public final String tenGianHang;
        public final String tenTieuThuong;
        public final String tenCho;
        public final String moTaSanPham;
        public final String imageUrl;
        public final int anhResId;
        public String trangThai;
        public String lyDoHoacGhiChu;

        public MatHangDuyet(String maDinhDanh, String maMatHang, String tenMatHang, String danhMuc,
                            String donViTinh, long giaBan, String maSap,
                            String tenGianHang, String tenTieuThuong, String tenCho,
                            String moTaSanPham, String imageUrl, int anhResId,
                            String trangThai, String lyDoHoacGhiChu) {
            this.maDinhDanh = maDinhDanh;
            this.maMatHang = maMatHang;
            this.tenMatHang = tenMatHang;
            this.danhMuc = danhMuc;
            this.donViTinh = donViTinh;
            this.giaBan = giaBan;
            this.maSap = maSap;
            this.tenGianHang = tenGianHang;
            this.tenTieuThuong = tenTieuThuong;
            this.tenCho = tenCho;
            this.moTaSanPham = moTaSanPham;
            this.imageUrl = imageUrl;
            this.anhResId = anhResId;
            this.trangThai = trangThai;
            this.lyDoHoacGhiChu = lyDoHoacGhiChu;
        }
    }

    private static String layNhanTrangThaiTiengViet(String trangThai) {
        if ("approved".equals(trangThai)) return "Đã duyệt";
        if ("rejected".equals(trangThai)) return "Từ chối";
        if ("locked".equals(trangThai)) return "Đã khóa";
        if ("hidden".equals(trangThai)) return "Ngừng bán";
        return "Chờ duyệt";
    }

    private static String dinhDangTien(long gia) {
        NumberFormat nf = NumberFormat.getInstance(new Locale("vi", "VN"));
        return nf.format(gia) + " đ";
    }

    private static int layAnhHopLe(int anhResId) {
        return anhResId != 0 ? anhResId : android.R.drawable.ic_menu_gallery;
    }

    private static void hienThiAnhSanPham(ImageView imageView, MatHangDuyet mh) {
        if (imageView == null) return;
        int fallbackRes = layAnhHopLe(mh.anhResId);
        String url = mh.imageUrl != null ? mh.imageUrl.trim() : "";

        imageView.setTag(url);
        imageView.setImageResource(fallbackRes);

        if (TextUtils.isEmpty(url)) return;

        synchronized (IMAGE_CACHE) {
            SoftReference<Bitmap> ref = IMAGE_CACHE.get(url);
            Bitmap cached = ref != null ? ref.get() : null;
            if (cached != null && !cached.isRecycled()) {
                imageView.setImageBitmap(cached);
                return;
            }
            if (ref != null) {
                IMAGE_CACHE.remove(url);
            }
        }

        final WeakReference<ImageView> viewRef = new WeakReference<>(imageView);
        IMAGE_EXECUTOR.execute(() -> {
            HttpURLConnection connection = null;
            try {
                URL targetUrl = new URL(url);
                connection = (HttpURLConnection) targetUrl.openConnection();
                connection.setConnectTimeout(6000);
                connection.setReadTimeout(8000);
                connection.setDoInput(true);
                connection.connect();

                if (connection.getResponseCode() == HttpURLConnection.HTTP_OK) {
                    try (InputStream input = connection.getInputStream()) {
                        Bitmap bitmap = BitmapFactory.decodeStream(input);
                        if (bitmap != null) {
                            synchronized (IMAGE_CACHE) {
                                IMAGE_CACHE.put(url, new SoftReference<>(bitmap));
                            }
                            MAIN_HANDLER.post(() -> {
                                ImageView target = viewRef.get();
                                if (target != null && url.equals(target.getTag()) && !bitmap.isRecycled()) {
                                    target.setImageBitmap(bitmap);
                                }
                            });
                        }
                    }
                }
            } catch (Exception ignored) {
            } finally {
                if (connection != null) {
                    connection.disconnect();
                }
            }
        });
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
        btnLocApprovedMH = view.findViewById(R.id.btnLocApprovedMH);
        btnLocRejectedMH = view.findViewById(R.id.btnLocRejectedMH);
        btnLocLockedMH = view.findViewById(R.id.btnLocLockedMH);

        tvLabelPendingMH = timTextViewTheoTen(view, "tvLabelPendingMH");
        cardTagPendingMH = timCardTheoTen(view, "cardTagPendingMH");
        tvTagPendingMH = timTextViewTheoTen(view, "tvTagPendingMH");

        if (btnLocLockedMH instanceof TextView) {
            ((TextView) btnLocLockedMH).setText("Ngừng bán");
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
        btnLocApprovedMH = null;
        btnLocRejectedMH = null;
        btnLocLockedMH = null;
        tvLabelPendingMH = null;
        cardTagPendingMH = null;
        tvTagPendingMH = null;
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

        ApiClient.get(appCtx).getAreasByMarket(targetMarketId)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Area>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Area>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Area>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            MarketRepository.capNhatDanhSachKhuVuc(response.body().data);
                        }
                        taiDanhSachSanPham(appCtx, targetMarketId, currentVersion);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Area>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        taiDanhSachSanPham(appCtx, targetMarketId, currentVersion);
                    }
                });
    }

    private void taiDanhSachSanPham(@NonNull Context appCtx, String targetMarketId, int currentVersion) {
        ApiClient.get(appCtx).getProducts(null, targetMarketId, null, null, 1, 100)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Product>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Product>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;

                        List<MatHangDuyet> dsMoi = new ArrayList<>();
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            String tenChoHienTai = (MarketRepository.currentMarketName != null
                                    && !MarketRepository.currentMarketName.trim().isEmpty())
                                    ? MarketRepository.currentMarketName.trim()
                                    : targetMarketId;

                            int index = 1;
                            for (ApiModels.Product p : response.body().data) {
                                if (p == null) continue;
                                String itemMarketId = p.marketId != null ? p.marketId.trim() : "";
                                if (!itemMarketId.isEmpty() && !targetMarketId.equals(itemMarketId)) {
                                    continue;
                                }

                                String id = p.id != null ? p.id : "";
                                String maMatHang = "MH-" + String.format(Locale.ROOT, "%03d", index++);
                                String tenMatHang = (p.name != null && !p.name.trim().isEmpty())
                                        ? p.name.trim()
                                        : "Mặt hàng chưa đặt tên";
                                String danhMuc = MarketRepository.layTenKhuVuc(p.areaId);
                                String donVi = (p.unit != null && !p.unit.trim().isEmpty())
                                        ? p.unit.trim()
                                        : "sản phẩm";
                                String maSap = (p.stallId != null && !p.stallId.trim().isEmpty())
                                        ? p.stallId.trim()
                                        : "-";
                                String tenGianHang = (p.stallName != null && !p.stallName.trim().isEmpty())
                                        ? p.stallName.trim()
                                        : "Gian hàng";
                                String moTa = (p.description != null && !p.description.trim().isEmpty())
                                        ? p.description.trim()
                                        : "Không có mô tả sản phẩm";
                                String imageUrl = p.imageUrl != null ? p.imageUrl.trim() : "";
                                String trangThai = chuanHoaTrangThaiSanPham(p.status);
                                String lyDo = p.rejectionReason != null ? p.rejectionReason.trim() : "";

                                dsMoi.add(new MatHangDuyet(
                                        id, maMatHang, tenMatHang, danhMuc, donVi, p.price,
                                        maSap, tenGianHang, "", tenChoHienTai, moTa,
                                        imageUrl, 0, trangThai, lyDo
                                ));
                            }
                        } else if (!response.isSuccessful()) {
                            Toast.makeText(appCtx,
                                    "Không tải được danh sách mặt hàng (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }

                        tatCaMatHang.clear();
                        tatCaMatHang.addAll(dsMoi);
                        apDungBoLoc();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        Toast.makeText(appCtx,
                                "Lỗi kết nối khi tải danh sách mặt hàng",
                                Toast.LENGTH_SHORT).show();
                        apDungBoLoc();
                    }
                });
    }

    private String chuanHoaTrangThaiSanPham(String status) {
        if (status == null) return "approved";
        switch (status.trim().toLowerCase(Locale.ROOT)) {
            case "pending":
                return "pending";
            case "rejected":
                return "rejected";
            case "locked":
                return "locked";
            case "hidden":
            case "inactive":
                return "hidden";
            case "approved":
            case "active":
            default:
                return "approved";
        }
    }

    private void capNhatTrangThaiSanPhamQuaApi(MatHangDuyet mh, String trangThaiMoi, @Nullable String lyDo) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null || TextUtils.isEmpty(mh.maDinhDanh)) {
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
            body.put("reason", lyDo);
        }

        ApiClient.get(appCtx).updateProductStatus(mh.maDinhDanh, body)
                .enqueue(new Callback<ApiModels.ItemResponse<ApiModels.Product>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.Product>> call,
                                           @NonNull Response<ApiModels.ItemResponse<ApiModels.Product>> response) {
                        dangCapNhat = false;
                        if (!isAdded()) return;
                        if (adapter != null) adapter.setActionEnabled(true);

                        if (response.isSuccessful()) {
                            Toast.makeText(appCtx,
                                    "Đã cập nhật " + layNhanTrangThaiTiengViet(trangThaiMoi) + " cho " + mh.maMatHang,
                                    Toast.LENGTH_SHORT).show();
                            taiDuLieuTheoCho(MarketRepository.currentMarketId);
                        } else {
                            Toast.makeText(appCtx,
                                    "Cập nhật mặt hàng thất bại (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.Product>> call,
                                          @NonNull Throwable t) {
                        dangCapNhat = false;
                        if (!isAdded()) return;
                        if (adapter != null) adapter.setActionEnabled(true);
                        Toast.makeText(appCtx,
                                "Lỗi kết nối khi cập nhật mặt hàng",
                                Toast.LENGTH_SHORT).show();
                    }
                });
    }

    private void thietLapBoLocVaTimKiem() {
        if (btnLocAllMH != null) btnLocAllMH.setOnClickListener(v -> chonTrangThaiLoc("all"));
        if (btnLocPendingMH != null) btnLocPendingMH.setOnClickListener(v -> chonTrangThaiLoc("pending"));
        if (btnLocApprovedMH != null) btnLocApprovedMH.setOnClickListener(v -> chonTrangThaiLoc("approved"));
        if (btnLocRejectedMH != null) btnLocRejectedMH.setOnClickListener(v -> chonTrangThaiLoc("rejected"));
        if (btnLocLockedMH != null) btnLocLockedMH.setOnClickListener(v -> chonTrangThaiLoc("hidden"));

        if (edtTimKiemMatHang != null) {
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
    }

    private void chonTrangThaiLoc(String trangThai) {
        trangThaiDangLoc = trangThai;
        capNhatMauNutLoc();
        apDungBoLoc();
    }

    private void capNhatMauNutLoc() {
        View[] views = {btnLocAllMH, btnLocPendingMH, btnLocApprovedMH, btnLocRejectedMH, btnLocLockedMH};
        String[] statuses = {"all", "pending", "approved", "rejected", "hidden"};

        int activeBg = Color.parseColor("#1B5E20");
        int inactiveBg = Color.parseColor("#E0E6E0");
        int activeText = Color.parseColor("#FFFFFF");
        int inactiveText = Color.parseColor("#212121");

        for (int i = 0; i < views.length; i++) {
            View v = views[i];
            if (v == null) continue;
            boolean active = statuses[i].equals(trangThaiDangLoc);

            if (v instanceof MaterialCardView) {
                ((MaterialCardView) v).setCardBackgroundColor(active ? activeBg : inactiveBg);
            } else {
                v.setBackgroundColor(active ? activeBg : inactiveBg);
            }

            if (v instanceof TextView) {
                ((TextView) v).setTextColor(active ? activeText : inactiveText);
            }
        }

        if (tvLabelPendingMH != null) {
            boolean pendingActive = "pending".equals(trangThaiDangLoc);
            tvLabelPendingMH.setTextColor(pendingActive ? activeText : inactiveText);
        }
    }

    private void capNhatTagChoDuyet(int soChoDuyet) {
        if (tvTagPendingMH == null || !isAdded()) return;
        int count = Math.max(soChoDuyet, 0);
        tvTagPendingMH.setText(String.valueOf(count));

        boolean coViec = count > 0;
        if (cardTagPendingMH != null) {
            cardTagPendingMH.setCardBackgroundColor(Color.parseColor(coViec ? "#DC2626" : "#FFFFFF"));
            cardTagPendingMH.setStrokeColor(Color.parseColor(coViec ? "#DC2626" : "#E2E8F0"));
            cardTagPendingMH.setStrokeWidth((int) (1 * getResources().getDisplayMetrics().density));
        }
        tvTagPendingMH.setTextColor(Color.parseColor(coViec ? "#FFFFFF" : "#64748B"));
    }

    private void thietLapRecyclerView() {
        adapter = new MatHangAdapter(danhSachHienThi, new MatHangAdapter.OnMatHangActionListener() {
            @Override
            public void onXemChiTiet(MatHangDuyet matHang) {
                hienDialogChiTiet(matHang);
            }

            @Override
            public void onDuyetHoacMoBan(MatHangDuyet matHang) {
                if (!dangCapNhat) {
                    xacNhanDuyetHoacMoBan(matHang);
                }
            }

            @Override
            public void onTuChoiHoacNgungBan(MatHangDuyet matHang) {
                if (dangCapNhat) return;
                if ("pending".equals(matHang.trangThai)) {
                    hienDialogNhapLyDoMatHang(matHang, "rejected", "Từ chối mặt hàng " + matHang.maMatHang);
                } else if ("approved".equals(matHang.trangThai)) {
                    hienDialogNhapLyDoMatHang(matHang, "hidden", "Ngừng bán mặt hàng " + matHang.maMatHang);
                }
            }
        });
        rvDuyetMatHang.setLayoutManager(new LinearLayoutManager(getContext()));
        rvDuyetMatHang.setAdapter(adapter);
        capNhatMauNutLoc();
    }

    private void apDungBoLoc() {
        if (!isAdded()) return;

        int soChoDuyet = 0;
        for (MatHangDuyet mh : tatCaMatHang) {
            if ("pending".equals(mh.trangThai)) soChoDuyet++;
        }
        if (tvThongKeMatHang != null) {
            tvThongKeMatHang.setText("Tổng: " + tatCaMatHang.size() + " · Chờ duyệt: " + soChoDuyet);
        }
        capNhatTagChoDuyet(soChoDuyet);

        danhSachHienThi.clear();
        for (MatHangDuyet mh : tatCaMatHang) {
            boolean hopTrangThai = "all".equals(trangThaiDangLoc) || trangThaiDangLoc.equals(mh.trangThai);
            boolean hopTuKhoa = TextUtils.isEmpty(tuKhoaTimKiem)
                    || mh.maMatHang.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || mh.tenMatHang.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || mh.maSap.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || mh.tenGianHang.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || mh.tenTieuThuong.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || mh.danhMuc.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem);

            if (hopTrangThai && hopTuKhoa) {
                danhSachHienThi.add(mh);
            }
        }

        if (adapter != null) {
            adapter.notifyDataSetChanged();
        }
        if (tvTrongMatHang != null) {
            tvTrongMatHang.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
        }
        if (rvDuyetMatHang != null) {
            rvDuyetMatHang.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
        }
    }

    private void hienDialogChiTiet(MatHangDuyet mh) {
        if (getContext() == null) return;
        String chiTiet = "Mã mặt hàng: " + mh.maMatHang
                + "\nTên mặt hàng: " + mh.tenMatHang
                + "\nDanh mục / Khu vực: " + mh.danhMuc
                + "\nGiá niêm yết: " + dinhDangTien(mh.giaBan) + " / " + mh.donViTinh
                + "\nGian hàng: " + mh.tenGianHang + " (" + mh.maSap + ")"
                + "\nChợ: " + mh.tenCho
                + "\nMô tả: " + mh.moTaSanPham
                + "\nTrạng thái kiểm duyệt: " + layNhanTrangThaiTiengViet(mh.trangThai)
                + (TextUtils.isEmpty(mh.lyDoHoacGhiChu) ? "" : "\nLý do / Ghi chú: " + mh.lyDoHoacGhiChu);

        ImageView imgPreview = new ImageView(getContext());
        imgPreview.setScaleType(ImageView.ScaleType.CENTER_CROP);
        imgPreview.setPadding(48, 24, 48, 0);
        imgPreview.setMinimumHeight(360);
        hienThiAnhSanPham(imgPreview, mh);

        new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết mặt hàng " + mh.maMatHang)
                .setView(imgPreview)
                .setMessage(chiTiet)
                .setPositiveButton("Đóng", null)
                .show();
    }

    private void xacNhanDuyetHoacMoBan(MatHangDuyet mh) {
        if (getContext() == null || dangCapNhat) return;
        String tieuDe = "hidden".equals(mh.trangThai)
                ? "Mở bán lại mặt hàng " + mh.maMatHang + "?"
                : "Duyệt mặt hàng " + mh.maMatHang + "?";

        xacNhanDoiTrangThai(mh, "approved", tieuDe);
    }

    private void xacNhanDoiTrangThai(MatHangDuyet mh, String trangThaiMoi, String tieuDe) {
        if (getContext() == null || dangCapNhat) return;
        new AlertDialog.Builder(getContext())
                .setTitle(tieuDe)
                .setMessage(mh.tenMatHang + " · " + mh.tenGianHang + " (" + mh.tenCho + ")")
                .setPositiveButton("Xác nhận", (dialog, which) -> capNhatTrangThaiSanPhamQuaApi(mh, trangThaiMoi, null))
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void hienDialogNhapLyDoMatHang(MatHangDuyet mh, String trangThaiMoi, String tieuDe) {
        if (getContext() == null || dangCapNhat) return;
        EditText edtLyDo = new EditText(getContext());
        edtLyDo.setHint("Nhập lý do (bắt buộc)");
        if (!TextUtils.isEmpty(mh.lyDoHoacGhiChu)) {
            edtLyDo.setText(mh.lyDoHoacGhiChu);
        }

        AlertDialog dialog = new AlertDialog.Builder(getContext())
                .setTitle(tieuDe)
                .setMessage(mh.tenMatHang + " · " + mh.tenGianHang + " (" + mh.tenCho + ")")
                .setView(edtLyDo)
                .setPositiveButton("Xác nhận", null)
                .setNegativeButton("Hủy", null)
                .create();

        dialog.setOnShowListener(d -> {
            Button btnOk = dialog.getButton(AlertDialog.BUTTON_POSITIVE);
            btnOk.setOnClickListener(v -> {
                String lyDo = edtLyDo.getText().toString().trim();
                if (TextUtils.isEmpty(lyDo)) {
                    edtLyDo.setError("Vui lòng nhập lý do");
                    edtLyDo.requestFocus();
                    return;
                }
                mh.lyDoHoacGhiChu = lyDo;
                dialog.dismiss();
                capNhatTrangThaiSanPhamQuaApi(mh, trangThaiMoi, lyDo);
            });
        });
        dialog.show();
    }

    private static class MatHangAdapter extends RecyclerView.Adapter<MatHangAdapter.MatHangViewHolder> {

        interface OnMatHangActionListener {
            void onXemChiTiet(MatHangDuyet matHang);
            void onDuyetHoacMoBan(MatHangDuyet matHang);
            void onTuChoiHoacNgungBan(MatHangDuyet matHang);
        }

        private final List<MatHangDuyet> danhSach;
        private final OnMatHangActionListener listener;
        private boolean actionEnabled = true;

        MatHangAdapter(List<MatHangDuyet> danhSach, OnMatHangActionListener listener) {
            this.danhSach = danhSach;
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
            MatHangDuyet mh = danhSach.get(position);
            hienThiAnhSanPham(holder.imgAnhMatHang, mh);
            holder.tvTieuDeMatHang.setText(mh.tenMatHang);
            holder.tvGiaVaTonKho.setText(dinhDangTien(mh.giaBan) + " / " + mh.donViTinh);
            holder.tvGianHangChuSap.setText("Gian hàng: " + mh.tenGianHang);
            if (holder.tvMoTaMatHang != null) {
                holder.tvMoTaMatHang.setVisibility(View.GONE);
            }

            holder.tvBadgeTrangThaiMH.setText(layNhanTrangThaiTiengViet(mh.trangThai));
            if ("approved".equals(mh.trangThai)) {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#E8F5E9"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#2E7D32"));
            } else if ("rejected".equals(mh.trangThai)) {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#FFEBEE"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#C62828"));
            } else if ("locked".equals(mh.trangThai)) {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#FEE2E2"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#991B1B"));
            } else if ("hidden".equals(mh.trangThai)) {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#ECEFF1"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#37474F"));
            } else {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#FFF3E0"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#EF6C00"));
            }

            if (!TextUtils.isEmpty(mh.lyDoHoacGhiChu)) {
                holder.tvLyDoMatHang.setVisibility(View.VISIBLE);
                holder.tvLyDoMatHang.setText("Lý do: " + mh.lyDoHoacGhiChu);
            } else {
                holder.tvLyDoMatHang.setVisibility(View.GONE);
            }

            holder.btnChiTietMH.setOnClickListener(v -> listener.onXemChiTiet(mh));

            holder.btnDuyetMH.setEnabled(actionEnabled);
            holder.btnTuChoiHoacNgungMH.setEnabled(actionEnabled);

            if ("pending".equals(mh.trangThai)) {
                holder.btnDuyetMH.setVisibility(View.VISIBLE);
                holder.btnDuyetMH.setText("Duyệt");
                holder.btnTuChoiHoacNgungMH.setVisibility(View.VISIBLE);
                holder.btnTuChoiHoacNgungMH.setText("Từ chối");
            } else if ("approved".equals(mh.trangThai)) {
                holder.btnDuyetMH.setVisibility(View.GONE);
                holder.btnTuChoiHoacNgungMH.setVisibility(View.VISIBLE);
                holder.btnTuChoiHoacNgungMH.setText("Ngừng bán");
            } else if ("hidden".equals(mh.trangThai)) {
                holder.btnDuyetMH.setVisibility(View.VISIBLE);
                holder.btnDuyetMH.setText("Mở bán lại");
                holder.btnTuChoiHoacNgungMH.setVisibility(View.GONE);
            } else {
                holder.btnDuyetMH.setVisibility(View.GONE);
                holder.btnTuChoiHoacNgungMH.setVisibility(View.GONE);
            }

            holder.btnDuyetMH.setOnClickListener(v -> listener.onDuyetHoacMoBan(mh));
            holder.btnTuChoiHoacNgungMH.setOnClickListener(v -> listener.onTuChoiHoacNgungBan(mh));
        }

        @Override
        public int getItemCount() {
            return danhSach.size();
        }

        static class MatHangViewHolder extends RecyclerView.ViewHolder {
            ImageView imgAnhMatHang;
            TextView tvTieuDeMatHang, tvBadgeTrangThaiMH, tvGiaVaTonKho, tvGianHangChuSap, tvMoTaMatHang, tvLyDoMatHang;
            TextView btnChiTietMH, btnDuyetMH, btnTuChoiHoacNgungMH;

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
                btnTuChoiHoacNgungMH = itemView.findViewById(R.id.btnTuChoiHoacCamMH);
            }
        }
    }
}
