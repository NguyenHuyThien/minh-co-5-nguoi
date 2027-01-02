package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.util.Base64;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.EditText;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.Spinner;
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
import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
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
    private static final String ARG_INITIAL_STALL_ID = "INITIAL_STALL_ID";

    private RecyclerView rvMatHang;
    private TextView tvThongKeMatHang;
    private TextView tvTrongMatHang;
    private EditText edtTimKiemMatHang;
    private Spinner spnLocSapMH;

    private Button btnAll, btnApproved, btnRejected, btnLocked;
    private MaterialCardView btnPending;
    private TextView tvLabelPending;
    private MaterialCardView cardTagPending;
    private TextView tvTagPending;

    private final List<MatHangItem> tatCaMatHang = new ArrayList<>();
    private final List<MatHangItem> danhSachHienThi = new ArrayList<>();
    private final Map<String, StallInfo> sapTheoId = new HashMap<>();
    private final List<SapOption> dsSapOption = new ArrayList<>();

    private MatHangAdapter adapter;
    private String trangThaiLoc = "pending";
    private String sapIdDangLoc = "";
    private String tuKhoa = "";
    private int requestVersion = 0;
    private boolean dangCapNhat = false;
    private boolean dangGanSpinner = false;

    private static final ExecutorService IMAGE_EXECUTOR = Executors.newFixedThreadPool(3);
    private static final Map<String, Bitmap> BITMAP_CACHE = new HashMap<>();

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuTheoCho(marketId);

    public static DuyetMatHangFragment newInstance(@Nullable String initialFilter) {
        return newInstance(initialFilter, null);
    }

    public static DuyetMatHangFragment newInstance(@Nullable String initialFilter,
                                                   @Nullable String initialStallId) {
        DuyetMatHangFragment fragment = new DuyetMatHangFragment();
        Bundle args = new Bundle();
        args.putString(ARG_INITIAL_FILTER,
                !TextUtils.isEmpty(initialFilter) ? initialFilter.trim() : "pending");
        if (!TextUtils.isEmpty(initialStallId)) {
            args.putString(ARG_INITIAL_STALL_ID, initialStallId.trim());
        }
        fragment.setArguments(args);
        return fragment;
    }

    private static class StallInfo {
        final String code;
        final String name;
        final String ownerName;

        StallInfo(String code, String name, String ownerName) {
            this.code = code;
            this.name = name;
            this.ownerName = ownerName;
        }
    }

    private static class SapOption {
        final String id;
        final String label;

        SapOption(String id, String label) {
            this.id = id;
            this.label = label;
        }

        @NonNull
        @Override
        public String toString() {
            return label;
        }
    }

    public static class MatHangItem {
        public final String id;
        public final String stallId;
        public final String maSap;
        public final String tenGianHang;
        public final String tenChuSap;
        public final String tenMatHang;
        public final String moTa;
        public final long gia;
        public final String donVi;
        public final int tonKho;
        public final boolean conHang;
        public final String imageUrl;
        public String trangThai;
        public String lyDo;

        public MatHangItem(String id, String stallId, String maSap, String tenGianHang,
                           String tenChuSap, String tenMatHang, String moTa, long gia,
                           String donVi, int tonKho, boolean conHang, String imageUrl,
                           String trangThai, String lyDo) {
            this.id = id;
            this.stallId = stallId;
            this.maSap = maSap;
            this.tenGianHang = tenGianHang;
            this.tenChuSap = tenChuSap;
            this.tenMatHang = tenMatHang;
            this.moTa = moTa;
            this.gia = gia;
            this.donVi = donVi;
            this.tonKho = tonKho;
            this.conHang = conHang;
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
            if (!TextUtils.isEmpty(filterArg)) {
                trangThaiLoc = filterArg.trim().toLowerCase(Locale.ROOT);
            }
            String stallArg = getArguments().getString(ARG_INITIAL_STALL_ID);
            if (!TextUtils.isEmpty(stallArg)) {
                sapIdDangLoc = stallArg.trim();
                trangThaiLoc = "all";
            }
        }

        rvMatHang = view.findViewById(R.id.rvDuyetMatHang);
        tvThongKeMatHang = view.findViewById(R.id.tvThongKeMatHang);
        tvTrongMatHang = view.findViewById(R.id.tvTrongMatHang);
        edtTimKiemMatHang = view.findViewById(R.id.edtTimKiemMatHang);

        btnAll = view.findViewById(R.id.btnLocAllMH);
        btnPending = view.findViewById(R.id.btnLocPendingMH);
        tvLabelPending = view.findViewById(R.id.tvLabelPendingMH);
        cardTagPending = view.findViewById(R.id.cardTagPendingMH);
        tvTagPending = view.findViewById(R.id.tvTagPendingMH);
        btnApproved = view.findViewById(R.id.btnLocApprovedMH);
        btnRejected = view.findViewById(R.id.btnLocRejectedMH);
        btnLocked = view.findViewById(R.id.btnLocLockedMH);

        if (view instanceof ViewGroup) {
            spnLocSapMH = new Spinner(view.getContext());
            LinearLayout.LayoutParams spnLp = new LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    Math.round(44 * getResources().getDisplayMetrics().density)
            );
            spnLp.topMargin = Math.round(8 * getResources().getDisplayMetrics().density);
            spnLocSapMH.setLayoutParams(spnLp);
            spnLocSapMH.setBackgroundColor(Color.WHITE);
            ((ViewGroup) view).addView(spnLocSapMH, 3);
        }

        thietLapBoLoc();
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
        if (rvMatHang != null) rvMatHang.setAdapter(null);
        adapter = null;
        rvMatHang = null;
        tvThongKeMatHang = null;
        tvTrongMatHang = null;
        edtTimKiemMatHang = null;
        spnLocSapMH = null;
        btnAll = null;
        btnPending = null;
        tvLabelPending = null;
        cardTagPending = null;
        tvTagPending = null;
        btnApproved = null;
        btnRejected = null;
        btnLocked = null;
    }

    private void thietLapBoLoc() {
        if (btnAll != null) btnAll.setOnClickListener(v -> chonTrangThai("all"));
        if (btnPending != null) btnPending.setOnClickListener(v -> chonTrangThai("pending"));
        if (btnApproved != null) btnApproved.setOnClickListener(v -> chonTrangThai("approved"));
        if (btnRejected != null) btnRejected.setOnClickListener(v -> chonTrangThai("rejected"));
        if (btnLocked != null) btnLocked.setOnClickListener(v -> chonTrangThai("locked"));

        if (edtTimKiemMatHang != null) {
            edtTimKiemMatHang.addTextChangedListener(new TextWatcher() {
                @Override
                public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

                @Override
                public void onTextChanged(CharSequence s, int start, int before, int count) {
                    tuKhoa = s == null ? "" : s.toString().trim().toLowerCase(Locale.ROOT);
                    apDungBoLoc();
                }

                @Override
                public void afterTextChanged(Editable s) {}
            });
        }

        if (spnLocSapMH != null) {
            spnLocSapMH.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
                @Override
                public void onItemSelected(AdapterView<?> parent, View view, int position, long id) {
                    if (dangGanSpinner || position < 0 || position >= dsSapOption.size()) return;
                    sapIdDangLoc = dsSapOption.get(position).id;
                    if (!TextUtils.isEmpty(sapIdDangLoc)) {
                        trangThaiLoc = "all";
                        capNhatMauNut();
                    }
                    apDungBoLoc();
                }

                @Override
                public void onNothingSelected(AdapterView<?> parent) {}
            });
        }
    }

    private void chonTrangThai(String trangThai) {
        trangThaiLoc = trangThai;
        capNhatMauNut();
        apDungBoLoc();
    }

    private void capNhatMauNut() {
        Button[] btns = {btnAll, btnApproved, btnRejected, btnLocked};
        String[] keys = {"all", "approved", "rejected", "locked"};
        for (int i = 0; i < btns.length; i++) {
            Button b = btns[i];
            if (b == null) continue;
            boolean active = keys[i].equals(trangThaiLoc);
            b.setBackgroundColor(Color.parseColor(active ? "#166534" : "#E0E6E0"));
            b.setTextColor(Color.parseColor(active ? "#FFFFFF" : "#212121"));
        }

        boolean pendingActive = "pending".equals(trangThaiLoc);
        if (btnPending != null) {
            btnPending.setCardBackgroundColor(Color.parseColor(pendingActive ? "#166534" : "#E0E6E0"));
        }
        if (tvLabelPending != null) {
            tvLabelPending.setTextColor(Color.parseColor(pendingActive ? "#FFFFFF" : "#212121"));
        }
    }

    private void capNhatTagChoDuyet(int soChoDuyet) {
        if (tvTagPending == null || !isAdded()) return;
        tvTagPending.setText(String.valueOf(Math.max(soChoDuyet, 0)));
        boolean coViec = soChoDuyet > 0;
        if (cardTagPending != null) {
            cardTagPending.setCardBackgroundColor(Color.parseColor(coViec ? "#DC2626" : "#FFFFFF"));
            cardTagPending.setStrokeColor(Color.parseColor(coViec ? "#DC2626" : "#E2E8F0"));
            cardTagPending.setStrokeWidth((int) (1 * getResources().getDisplayMetrics().density));
        }
        tvTagPending.setTextColor(Color.parseColor(coViec ? "#FFFFFF" : "#64748B"));
    }

    private void thietLapRecyclerView() {
        adapter = new MatHangAdapter(danhSachHienThi, new MatHangAdapter.OnActionListener() {
            @Override
            public void onXemChiTiet(MatHangItem item) {
                hienDialogChiTiet(item);
            }

            @Override
            public void onDuyet(MatHangItem item) {
                capNhatTrangThaiMatHang(item, "approved", "");
            }

            @Override
            public void onTuChoi(MatHangItem item) {
                hienDialogTuChoi(item);
            }
        });
        rvMatHang.setLayoutManager(new LinearLayoutManager(getContext()));
        rvMatHang.setAdapter(adapter);
        capNhatMauNut();
    }

    private void taiDuLieuTheoCho(@Nullable String marketId) {
        final int ver = ++requestVersion;
        tatCaMatHang.clear();
        sapTheoId.clear();
        apDungBoLoc();

        Context ctx = getContext();
        if (!isAdded() || ctx == null || TextUtils.isEmpty(marketId)) return;
        final Context appCtx = ctx.getApplicationContext();
        final String targetMarketId = marketId.trim();

        ApiClient.get(appCtx).getStalls(targetMarketId, null, null)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                        if (!isAdded() || ver != requestVersion) return;
                        Map<String, StallInfo> map = new LinkedHashMap<>();
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            for (ApiModels.Stall st : response.body().data) {
                                if (st == null || TextUtils.isEmpty(st.id)) continue;
                                String code = !TextUtils.isEmpty(st.stallCode) ? st.stallCode.trim() : st.id.trim();
                                String name = !TextUtils.isEmpty(st.name) ? st.name.trim() : code;
                                String owner = !TextUtils.isEmpty(st.ownerName) ? st.ownerName.trim() : "";
                                map.put(st.id.trim(), new StallInfo(code, name, owner));
                            }
                        }
                        sapTheoId.clear();
                        sapTheoId.putAll(map);
                        capNhatSpinnerSap();
                        taiDanhSachMatHang(appCtx, targetMarketId, ver);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || ver != requestVersion) return;
                        capNhatSpinnerSap();
                        taiDanhSachMatHang(appCtx, targetMarketId, ver);
                    }
                });
    }

    private void capNhatSpinnerSap() {
        Context ctx = getContext();
        if (!isAdded() || ctx == null || spnLocSapMH == null) return;

        String prevId = sapIdDangLoc;
        dsSapOption.clear();
        dsSapOption.add(new SapOption("", "Tất cả sạp"));
        for (Map.Entry<String, StallInfo> e : sapTheoId.entrySet()) {
            StallInfo info = e.getValue();
            dsSapOption.add(new SapOption(e.getKey(), "Sạp " + info.code + " · " + info.name));
        }

        ArrayAdapter<SapOption> spnAdapter = new ArrayAdapter<>(
                ctx, android.R.layout.simple_spinner_item, dsSapOption);
        spnAdapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item);

        dangGanSpinner = true;
        spnLocSapMH.setAdapter(spnAdapter);
        int idx = 0;
        for (int i = 0; i < dsSapOption.size(); i++) {
            if (dsSapOption.get(i).id.equals(prevId)) {
                idx = i;
                break;
            }
        }
        sapIdDangLoc = dsSapOption.get(idx).id;
        spnLocSapMH.setSelection(idx, false);
        dangGanSpinner = false;
    }

    private void taiDanhSachMatHang(@NonNull Context appCtx, String targetMarketId, int ver) {
        ApiClient.get(appCtx).getProducts(null, targetMarketId, null, null, 1, 200)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Product>> response) {
                        if (!isAdded() || ver != requestVersion) return;

                        List<MatHangItem> dsMoi = new ArrayList<>();
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            for (ApiModels.Product p : response.body().data) {
                                if (p == null) continue;
                                String id = p.id != null ? p.id.trim() : "";
                                String stallId = p.stallId != null ? p.stallId.trim() : "";
                                StallInfo info = sapTheoId.get(stallId);

                                String maSap = info != null
                                        ? info.code
                                        : (TextUtils.isEmpty(stallId) ? "Chưa rõ" : stallId);
                                String tenGianHang = !TextUtils.isEmpty(p.stallName)
                                        ? p.stallName.trim()
                                        : (info != null ? info.name : "Gian hàng");
                                String tenChuSap = info != null ? info.ownerName : "";

                                String ten = !TextUtils.isEmpty(p.name) ? p.name.trim() : "Mặt hàng chưa đặt tên";
                                String moTa = !TextUtils.isEmpty(p.description) ? p.description.trim() : "";
                                String donVi = !TextUtils.isEmpty(p.unit) ? p.unit.trim() : "phần";
                                String img = p.imageUrl != null ? p.imageUrl.trim() : "";
                                String status = chuanHoaTrangThai(p.status);
                                String lyDo = p.rejectionReason != null ? p.rejectionReason.trim() : "";

                                dsMoi.add(new MatHangItem(
                                        id, stallId, maSap, tenGianHang, tenChuSap,
                                        ten, moTa, p.price, donVi, p.stockQuantity, p.isInStock,
                                        img, status, lyDo
                                ));
                            }
                        } else if (!response.isSuccessful()) {
                            Toast.makeText(appCtx,
                                    "Không tải được mặt hàng (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }

                        tatCaMatHang.clear();
                        tatCaMatHang.addAll(dsMoi);
                        apDungBoLoc();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || ver != requestVersion) return;
                        Toast.makeText(appCtx, "Lỗi kết nối khi tải mặt hàng", Toast.LENGTH_SHORT).show();
                        apDungBoLoc();
                    }
                });
    }

    private static String chuanHoaTrangThai(@Nullable String status) {
        if (status == null) return "pending";
        switch (status.trim().toLowerCase(Locale.ROOT)) {
            case "approved":
            case "active":
                return "approved";
            case "rejected":
                return "rejected";
            case "locked":
            case "disabled":
            case "inactive":
                return "locked";
            default:
                return "pending";
        }
    }

    private static String nhanTrangThai(String status) {
        if ("approved".equals(status)) return "Đã duyệt";
        if ("rejected".equals(status)) return "Từ chối";
        if ("locked".equals(status)) return "Ngừng bán";
        return "Chờ duyệt";
    }

    private static String dinhDangGia(long gia, String donVi) {
        NumberFormat nf = NumberFormat.getInstance(new Locale("vi", "VN"));
        return nf.format(gia) + " đ / " + (TextUtils.isEmpty(donVi) ? "phần" : donVi);
    }

    private void apDungBoLoc() {
        if (!isAdded() || tvThongKeMatHang == null || adapter == null) return;

        int choDuyet = 0;
        int daDuyet = 0;
        for (MatHangItem item : tatCaMatHang) {
            if ("pending".equals(item.trangThai)) choDuyet++;
            if ("approved".equals(item.trangThai)) daDuyet++;
        }
        tvThongKeMatHang.setText("Tổng: " + tatCaMatHang.size()
                + " · Chờ duyệt: " + choDuyet
                + " · Đã duyệt: " + daDuyet);
        capNhatTagChoDuyet(choDuyet);

        danhSachHienThi.clear();
        for (MatHangItem item : tatCaMatHang) {
            boolean hopSap = TextUtils.isEmpty(sapIdDangLoc) || sapIdDangLoc.equals(item.stallId);
            boolean hopTrangThai = "all".equals(trangThaiLoc) || trangThaiLoc.equals(item.trangThai);
            boolean hopTuKhoa = TextUtils.isEmpty(tuKhoa)
                    || item.id.toLowerCase(Locale.ROOT).contains(tuKhoa)
                    || item.tenMatHang.toLowerCase(Locale.ROOT).contains(tuKhoa)
                    || item.maSap.toLowerCase(Locale.ROOT).contains(tuKhoa)
                    || item.tenGianHang.toLowerCase(Locale.ROOT).contains(tuKhoa)
                    || item.moTa.toLowerCase(Locale.ROOT).contains(tuKhoa);
            if (hopSap && hopTrangThai && hopTuKhoa) {
                danhSachHienThi.add(item);
            }
        }

        adapter.notifyDataSetChanged();
        if (tvTrongMatHang != null) {
            tvTrongMatHang.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
        }
        if (rvMatHang != null) {
            rvMatHang.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
        }
    }

    private void hienDialogTuChoi(MatHangItem item) {
        if (getContext() == null || dangCapNhat) return;
        EditText edt = new EditText(getContext());
        edt.setHint("Nhập lý do từ chối...");
        new AlertDialog.Builder(getContext())
                .setTitle("Từ chối " + item.tenMatHang)
                .setView(edt)
                .setPositiveButton("Xác nhận", (d, w) -> {
                    String lyDo = edt.getText().toString().trim();
                    if (TextUtils.isEmpty(lyDo)) {
                        Toast.makeText(getContext(), "Vui lòng nhập lý do", Toast.LENGTH_SHORT).show();
                        return;
                    }
                    capNhatTrangThaiMatHang(item, "rejected", lyDo);
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void capNhatTrangThaiMatHang(MatHangItem item, String statusMoi, String lyDo) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null || TextUtils.isEmpty(item.id) || dangCapNhat) return;
        final Context appCtx = ctx.getApplicationContext();

        dangCapNhat = true;
        if (adapter != null) adapter.setEnabled(false);

        Map<String, String> body = new HashMap<>();
        body.put("status", statusMoi);
        if (!TextUtils.isEmpty(lyDo)) {
            body.put("rejectionReason", lyDo);
        }

        ApiClient.get(appCtx).updateProductStatus(item.id, body)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.Product>> call,
                                           @NonNull Response<ApiModels.ItemResponse<ApiModels.Product>> response) {
                        dangCapNhat = false;
                        if (!isAdded()) return;
                        if (adapter != null) adapter.setEnabled(true);

                        if (response.isSuccessful()) {
                            item.trangThai = statusMoi;
                            item.lyDo = lyDo;
                            if ("approved".equals(statusMoi)) {
                                trangThaiLoc = "approved";
                                capNhatMauNut();
                            }
                            Toast.makeText(appCtx,
                                    nhanTrangThai(statusMoi) + ": " + item.tenMatHang + " · Sạp " + item.maSap,
                                    Toast.LENGTH_SHORT).show();
                            apDungBoLoc();
                            taiDuLieuTheoCho(MarketRepository.currentMarketId);
                        } else {
                            String err = docLoi(response);
                            Toast.makeText(appCtx,
                                    "Cập nhật thất bại (" + response.code() + ")"
                                            + (TextUtils.isEmpty(err) ? "" : ": " + err),
                                    Toast.LENGTH_LONG).show();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.Product>> call,
                                          @NonNull Throwable t) {
                        dangCapNhat = false;
                        if (!isAdded()) return;
                        if (adapter != null) adapter.setEnabled(true);
                        Toast.makeText(appCtx, "Lỗi kết nối khi cập nhật mặt hàng", Toast.LENGTH_SHORT).show();
                    }
                });
    }

    private void hienDialogChiTiet(MatHangItem item) {
        if (getContext() == null) return;
        Context ctx = getContext();
        float d = getResources().getDisplayMetrics().density;
        int pad = Math.round(16 * d);

        LinearLayout root = new LinearLayout(ctx);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(pad, pad, pad, Math.round(8 * d));

        ImageView img = new ImageView(ctx);
        LinearLayout.LayoutParams imgLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, Math.round(200 * d));
        img.setLayoutParams(imgLp);
        img.setScaleType(ImageView.ScaleType.CENTER_CROP);
        img.setBackgroundColor(Color.parseColor("#E8ECE8"));
        root.addView(img);
        taiAnhVaoView(img, item.imageUrl);

        TextView tvInfo = new TextView(ctx);
        tvInfo.setPadding(0, Math.round(12 * d), 0, 0);
        tvInfo.setTextColor(Color.parseColor("#212121"));
        tvInfo.setTextSize(13.5f);

        String chuSap = TextUtils.isEmpty(item.tenChuSap) ? "" : "\nChủ sạp: " + item.tenChuSap;
        String ton = "\nTồn kho: " + item.tonKho + " · " + (item.conHang ? "Còn hàng" : "Hết hàng");
        String lyDo = TextUtils.isEmpty(item.lyDo) ? "" : "\nLý do: " + item.lyDo;
        String moTa = "\nMô tả: " + (TextUtils.isEmpty(item.moTa) ? "Không có" : item.moTa);

        tvInfo.setText("Tên món: " + item.tenMatHang
                + "\nSạp: " + item.maSap + " · " + item.tenGianHang + chuSap
                + "\nGiá: " + dinhDangGia(item.gia, item.donVi)
                + "\nTrạng thái: " + nhanTrangThai(item.trangThai)
                + ton + lyDo + moTa);
        root.addView(tvInfo);

        AlertDialog.Builder builder = new AlertDialog.Builder(ctx)
                .setTitle("Chi tiết mặt hàng")
                .setView(root)
                .setPositiveButton("Đóng", null);

        if ("pending".equals(item.trangThai)) {
            builder.setNeutralButton("Duyệt", (dObj, w) -> capNhatTrangThaiMatHang(item, "approved", ""));
            builder.setNegativeButton("Từ chối", (dObj, w) -> hienDialogTuChoi(item));
        }
        builder.show();
    }

    private String docLoi(Response<?> response) {
        ResponseBody body = response.errorBody();
        if (body == null) return "";
        try {
            String raw = body.string().trim();
            return raw.length() > 160 ? raw.substring(0, 160) + "..." : raw;
        } catch (IOException e) {
            return "";
        }
    }

    private static void taiAnhVaoView(ImageView iv, @Nullable String source) {
        if (iv == null) return;
        iv.setImageResource(android.R.drawable.ic_menu_gallery);
        if (TextUtils.isEmpty(source)) return;

        Bitmap cached = BITMAP_CACHE.get(source);
        if (cached != null) {
            iv.setImageBitmap(cached);
            return;
        }

        if (source.startsWith("data:image")) {
            int comma = source.indexOf(',');
            if (comma > 0) {
                byte[] bytes = Base64.decode(source.substring(comma + 1), Base64.DEFAULT);
                Bitmap bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.length);
                if (bmp != null) {
                    BITMAP_CACHE.put(source, bmp);
                    iv.setImageBitmap(bmp);
                }
            }
            return;
        }

        iv.setTag(source);
        IMAGE_EXECUTOR.execute(() -> {
            HttpURLConnection conn = null;
            try {
                URL url = new URL(source);
                conn = (HttpURLConnection) url.openConnection();
                conn.setConnectTimeout(10000);
                conn.setReadTimeout(15000);
                try (InputStream is = conn.getInputStream()) {
                    Bitmap bmp = BitmapFactory.decodeStream(is);
                    if (bmp != null) {
                        BITMAP_CACHE.put(source, bmp);
                        iv.post(() -> {
                            if (source.equals(iv.getTag())) {
                                iv.setImageBitmap(bmp);
                            }
                        });
                    }
                }
            } catch (Exception ignored) {
            } finally {
                if (conn != null) conn.disconnect();
            }
        });
    }

    private static class MatHangAdapter extends RecyclerView.Adapter<MatHangAdapter.VH> {
        interface OnActionListener {
            void onXemChiTiet(MatHangItem item);
            void onDuyet(MatHangItem item);
            void onTuChoi(MatHangItem item);
        }

        private final List<MatHangItem> list;
        private final OnActionListener listener;
        private boolean enabled = true;

        MatHangAdapter(List<MatHangItem> list, OnActionListener listener) {
            this.list = list;
            this.listener = listener;
        }

        void setEnabled(boolean enabled) {
            this.enabled = enabled;
            notifyDataSetChanged();
        }

        @NonNull
        @Override
        public VH onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
            View v = LayoutInflater.from(parent.getContext())
                    .inflate(R.layout.item_duyet_mat_hang, parent, false);
            return new VH(v);
        }

        @Override
        public void onBindViewHolder(@NonNull VH h, int position) {
            MatHangItem item = list.get(position);
            h.tvTieuDe.setText(item.tenMatHang);
            h.tvGiaVaTonKho.setText(dinhDangGia(item.gia, item.donVi) + " · SL: " + item.tonKho);
            h.tvGianHangChuSap.setText("Sạp " + item.maSap + " · " + item.tenGianHang
                    + (TextUtils.isEmpty(item.tenChuSap) ? "" : " (" + item.tenChuSap + ")"));
            h.tvMoTa.setText(TextUtils.isEmpty(item.moTa) ? "Không có mô tả" : item.moTa);

            h.tvBadge.setText(nhanTrangThai(item.trangThai));
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(24f);
            if ("approved".equals(item.trangThai)) {
                bg.setColor(Color.parseColor("#E8F5E9"));
                h.tvBadge.setTextColor(Color.parseColor("#2E7D32"));
            } else if ("rejected".equals(item.trangThai)) {
                bg.setColor(Color.parseColor("#FFEBEE"));
                h.tvBadge.setTextColor(Color.parseColor("#C62828"));
            } else if ("locked".equals(item.trangThai)) {
                bg.setColor(Color.parseColor("#ECEFF1"));
                h.tvBadge.setTextColor(Color.parseColor("#37474F"));
            } else {
                bg.setColor(Color.parseColor("#FFF3E0"));
                h.tvBadge.setTextColor(Color.parseColor("#EF6C00"));
            }
            h.tvBadge.setBackground(bg);

            if (!TextUtils.isEmpty(item.lyDo)) {
                h.tvLyDo.setVisibility(View.VISIBLE);
                h.tvLyDo.setText("Lý do: " + item.lyDo);
            } else {
                h.tvLyDo.setVisibility(View.GONE);
            }

            taiAnhVaoView(h.imgAnh, item.imageUrl);

            h.btnChiTiet.setEnabled(enabled);
            h.btnDuyet.setEnabled(enabled);
            h.btnTuChoi.setEnabled(enabled);

            h.btnChiTiet.setOnClickListener(v -> listener.onXemChiTiet(item));
            boolean isPending = "pending".equals(item.trangThai);
            h.btnDuyet.setVisibility(isPending ? View.VISIBLE : View.GONE);
            h.btnTuChoi.setVisibility(isPending ? View.VISIBLE : View.GONE);
            h.btnDuyet.setOnClickListener(v -> listener.onDuyet(item));
            h.btnTuChoi.setOnClickListener(v -> listener.onTuChoi(item));
        }

        @Override
        public int getItemCount() {
            return list.size();
        }

        static class VH extends RecyclerView.ViewHolder {
            ImageView imgAnh;
            TextView tvTieuDe, tvBadge, tvGiaVaTonKho, tvGianHangChuSap, tvMoTa, tvLyDo;
            Button btnChiTiet, btnDuyet, btnTuChoi;

            VH(@NonNull View itemView) {
                super(itemView);
                imgAnh = itemView.findViewById(R.id.imgAnhMatHang);
                tvTieuDe = itemView.findViewById(R.id.tvTieuDeMatHang);
                tvBadge = itemView.findViewById(R.id.tvBadgeTrangThaiMH);
                tvGiaVaTonKho = itemView.findViewById(R.id.tvGiaVaTonKho);
                tvGianHangChuSap = itemView.findViewById(R.id.tvGianHangChuSap);
                tvMoTa = itemView.findViewById(R.id.tvMoTaMatHang);
                tvLyDo = itemView.findViewById(R.id.tvLyDoMatHang);
                btnChiTiet = itemView.findViewById(R.id.btnChiTietMH);
                btnDuyet = itemView.findViewById(R.id.btnDuyetMH);
                btnTuChoi = itemView.findViewById(R.id.btnTuChoiHoacCamMH);
            }
        }
    }
}