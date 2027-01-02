package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.Editable;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.text.style.StyleSpan;
import android.view.Gravity;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.cardview.widget.CardView;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.google.android.material.button.MaterialButton;

import java.io.IOException;
import java.text.Normalizer;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Date;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TimeZone;
import java.util.regex.Pattern;

import okhttp3.ResponseBody;
import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.adapter.TieuThuongAdapter;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;
import vn.edu.vhu.ltdd.marketadmin.model.SapHang;
import vn.edu.vhu.ltdd.marketadmin.model.TieuThuong;

public class TieuThuongFragment extends Fragment {

    private RecyclerView rvTieuThuong;
    private TieuThuongAdapter adapter;

    private CardView cardStatTatCa, cardStatHoatDong, cardStatDaKhoa;
    private TextView tvStatTatCa, tvStatHoatDong, tvStatDaKhoa, tvKhongCoKetQuaTT;

    private Integer trangThaiLoc = null;
    private String tuKhoaHienTai = "";
    private boolean dangCapNhatTrangThai = false;
    private boolean dangTaiDuLieu = false;
    private int requestVersion = 0;

    @Nullable
    private AlertDialog dialogChiTietHienTai;
    @Nullable
    private AlertDialog dialogKhoaMoHienTai;
    @Nullable
    private String maTieuThuongDangMoDialog;

    private final List<TieuThuong> danhSachTieuThuongApi = new ArrayList<>();
    private final Map<String, List<SapHang>> sapTheoTieuThuong = new HashMap<>();
    private final Map<String, List<String>> lichSuViPhamTheoTT = new HashMap<>();

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuTuApi(marketId);

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_tieu_thuong, container, false);

        rvTieuThuong = view.findViewById(R.id.rvTieuThuong);
        EditText etTimKiem = view.findViewById(R.id.etTimKiemTieuThuong);
        ImageView btnXoaTimKiem = view.findViewById(R.id.btnXoaTimKiemTT);

        cardStatTatCa = view.findViewById(R.id.cardStatTatCa);
        cardStatHoatDong = view.findViewById(R.id.cardStatHoatDong);
        cardStatDaKhoa = view.findViewById(R.id.cardStatDaKhoa);

        tvStatTatCa = view.findViewById(R.id.tvStatTatCa);
        tvStatHoatDong = view.findViewById(R.id.tvStatHoatDong);
        tvStatDaKhoa = view.findViewById(R.id.tvStatDaKhoa);
        tvKhongCoKetQuaTT = view.findViewById(R.id.tvKhongCoKetQuaTT);

        rvTieuThuong.setLayoutManager(new LinearLayoutManager(getContext()));
        adapter = new TieuThuongAdapter(danhSachTieuThuongApi, this::hienDialogChiTietTieuThuong);
        rvTieuThuong.setAdapter(adapter);

        cardStatTatCa.setOnClickListener(v -> chonBoLocTrangThai(null));
        cardStatHoatDong.setOnClickListener(v -> chonBoLocTrangThai(1));
        cardStatDaKhoa.setOnClickListener(v -> chonBoLocTrangThai(-1));

        etTimKiem.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {
                tuKhoaHienTai = boDauTiengViet(s == null ? "" : s.toString().trim());
                btnXoaTimKiem.setVisibility(s != null && s.length() > 0 ? View.VISIBLE : View.GONE);
                locDanhSach();
            }

            @Override
            public void afterTextChanged(Editable s) {}
        });

        btnXoaTimKiem.setOnClickListener(v -> {
            etTimKiem.setText("");
            etTimKiem.clearFocus();
            anBanPhim(etTimKiem);
        });

        etTimKiem.setOnEditorActionListener((v, actionId, event) -> {
            if (actionId == EditorInfo.IME_ACTION_SEARCH) {
                anBanPhim(etTimKiem);
                etTimKiem.clearFocus();
                return true;
            }
            return false;
        });

        capNhatAlphaBoLoc();
        locDanhSach();
        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        taiDuLieuTuApi(MarketRepository.currentMarketId);
    }

    @Override
    public void onStop() {
        super.onStop();
        requestVersion++;
        dangTaiDuLieu = false;
        MarketRepository.removeMarketChangeListener(marketListener);
        dongTatCaDialog();
    }

    @Override
    public void onDestroyView() {
        super.onDestroyView();
        rvTieuThuong = null;
        adapter = null;
        cardStatTatCa = null;
        cardStatHoatDong = null;
        cardStatDaKhoa = null;
        tvStatTatCa = null;
        tvStatHoatDong = null;
        tvStatDaKhoa = null;
        tvKhongCoKetQuaTT = null;
    }

    private Map<String, String> taoBodyTrangThaiSap(String status, @Nullable String lyDo) {
        Map<String, String> body = new HashMap<>();
        body.put("status", status);
        String cleanReason = lyDo != null ? lyDo.trim() : "";
        if ("locked".equals(status) && !cleanReason.isEmpty()) {
            body.put("lockReason", cleanReason);
            body.put("rejectionReason", cleanReason);
        }
        return body;
    }

    private int quyDoiTrangThaiSap(@Nullable String status) {
        if (status == null) return 0;
        switch (status.trim().toLowerCase(Locale.ROOT)) {
            case "approved":
            case "active":
                return 2;
            case "pending":
                return 1;
            case "locked":
                return -2;
            case "rejected":
                return -1;
            default:
                return 0;
        }
    }

    private String docLoiServer(Response<?> response) {
        ResponseBody errorBody = response.errorBody();
        if (errorBody == null) return "";
        try {
            String raw = errorBody.string().trim();
            return raw.length() > 140 ? raw.substring(0, 140) + "..." : raw;
        } catch (IOException e) {
            return "";
        }
    }

    private void taiDuLieuTuApi(@Nullable String marketId) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null) return;
        final Context appCtx = ctx.getApplicationContext();
        final int currentVersion = ++requestVersion;
        final String targetMarketId = !TextUtils.isEmpty(marketId) ? marketId.trim() : null;

        dongDialogKhoaMo();
        dangTaiDuLieu = true;
        locDanhSach();

        ApiClient.get(appCtx).getStalls(targetMarketId, null, null)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Stall>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        dangTaiDuLieu = false;

                        if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                            Toast.makeText(appCtx,
                                    "Không tải được danh sách tiểu thương (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                            locDanhSach();
                            return;
                        }

                        sapTheoTieuThuong.clear();
                        Map<String, TieuThuong> mapTT = new LinkedHashMap<>();

                        for (ApiModels.Stall s : response.body().data) {
                            if (s == null) continue;
                            String itemMarketId = s.marketId != null ? s.marketId.trim() : "";
                            if (targetMarketId != null && !itemMarketId.isEmpty()
                                    && !targetMarketId.equals(itemMarketId)) {
                                continue;
                            }

                            String stallId = s.id != null ? s.id.trim() : "";
                            int trangThaiSap = quyDoiTrangThaiSap(s.status);
                            String lyDoServer = s.rejectionReason != null ? s.rejectionReason.trim() : "";

                            if (trangThaiSap == 2 && MarketRepository.vuaCapNhatKhoaGanDay(stallId, 10_000L)) {
                                trangThaiSap = -2;
                                if (lyDoServer.isEmpty()) {
                                    lyDoServer = MarketRepository.layLyDoKhoaCache(stallId);
                                }
                            }

                            if (trangThaiSap != 2 && trangThaiSap != -2) {
                                continue;
                            }

                            String maSap = !TextUtils.isEmpty(s.stallCode)
                                    ? s.stallCode.trim()
                                    : (s.name != null ? s.name.trim() : "SẠP");
                            String tenTT = !TextUtils.isEmpty(s.ownerName)
                                    ? s.ownerName.trim()
                                    : "Chưa gán chủ sạp";
                            String sdt = s.contactPhone != null ? s.contactPhone.trim() : "";

                            String ownerKey;
                            if (!TextUtils.isEmpty(s.ownerId)) {
                                ownerKey = s.ownerId.trim();
                            } else if (!TextUtils.isEmpty(s.ownerName) || !TextUtils.isEmpty(sdt)) {
                                ownerKey = (tenTT + "|" + sdt).toLowerCase(Locale.ROOT);
                            } else {
                                ownerKey = maSap;
                            }

                            TieuThuong tt = mapTT.get(ownerKey);
                            if (tt == null) {
                                String maHienThi = !TextUtils.isEmpty(s.ownerId)
                                        ? rutGonMa(s.ownerId.trim())
                                        : maSap;
                                tt = new TieuThuong(ownerKey, tenTT, sdt);
                                tt.maTT = ownerKey;
                                mapTT.put(ownerKey, tt);
                                if (TextUtils.isEmpty(s.ownerId) && TextUtils.isEmpty(s.ownerName)) {
                                    tt.hoTen = "Chưa gán chủ sạp (" + maHienThi + ")";
                                }
                            }

                            String khuVuc = MarketRepository.layTenKhuVuc(s.areaId);
                            String lyDo = (trangThaiSap == -2 && lyDoServer.isEmpty())
                                    ? MarketRepository.layLyDoKhoaCache(stallId)
                                    : (trangThaiSap == -2 ? lyDoServer : "");

                            SapHang sap = new SapHang(
                                    stallId,
                                    maSap,
                                    khuVuc,
                                    s.name != null ? s.name : "Sạp hàng",
                                    ownerKey,
                                    tenTT,
                                    sdt,
                                    s.createdAt != null ? s.createdAt : "",
                                    String.valueOf(s.mapX),
                                    String.valueOf(s.mapY),
                                    trangThaiSap,
                                    lyDo
                            );

                            MarketRepository.capNhatTrangThaiSapVaThongBao(
                                    sap.stallId,
                                    trangThaiSap == -2 ? -2 : 2,
                                    trangThaiSap == -2 ? lyDo : ""
                            );

                            if (trangThaiSap == -2 && !TextUtils.isEmpty(lyDo)) {
                                ghiViPhamNeuChuaCo(ownerKey, maSap + ": " + lyDo);
                            }

                            List<SapHang> ds = sapTheoTieuThuong.get(ownerKey);
                            if (ds == null) {
                                ds = new ArrayList<>();
                                sapTheoTieuThuong.put(ownerKey, ds);
                            }
                            ds.add(sap);
                        }

                        danhSachTieuThuongApi.clear();
                        danhSachTieuThuongApi.addAll(mapTT.values());
                        locDanhSach();
                        lamMoiDialogChiTietNeuDangMo();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        dangTaiDuLieu = false;
                        Toast.makeText(appCtx,
                                "Lỗi kết nối khi tải tiểu thương",
                                Toast.LENGTH_SHORT).show();
                        locDanhSach();
                    }
                });
    }

    private String rutGonMa(String raw) {
        if (TextUtils.isEmpty(raw)) return "";
        String s = raw.trim();
        return s.length() > 8 ? s.substring(0, 8).toUpperCase(Locale.ROOT) : s.toUpperCase(Locale.ROOT);
    }

    private void hienDialogChiTietTieuThuong(TieuThuong tt) {
        Context ctx = getContext();
        if (ctx == null) return;
        dongTatCaDialog();

        maTieuThuongDangMoDialog = tt.maTT;
        List<SapHang> dsSap = sapTheoTieuThuong.get(tt.maTT);
        if (dsSap == null) dsSap = Collections.emptyList();

        View dialogView = LayoutInflater.from(ctx)
                .inflate(R.layout.dialog_chi_tiet_tieu_thuong, null, false);

        TextView tvTieuDe = dialogView.findViewById(R.id.tvDialogTieuDe);
        ImageButton btnX = dialogView.findViewById(R.id.btnDongDialogX);
        TextView tvSdt = dialogView.findViewById(R.id.tvDialogSdt);
        LinearLayout containerSap = dialogView.findViewById(R.id.containerDanhSachSap);
        MaterialButton btnDong = dialogView.findViewById(R.id.btnDialogDong);
        MaterialButton btnViPham = dialogView.findViewById(R.id.btnDialogLichSuViPham);

        tvTieuDe.setText(TextUtils.isEmpty(tt.hoTen) ? "Chưa gán chủ sạp" : tt.hoTen);
        tvSdt.setText(TextUtils.isEmpty(tt.soDienThoai) ? "Chưa có" : tt.soDienThoai);

        float density = ctx.getResources().getDisplayMetrics().density;
        int pad = Math.round(10 * density);
        int radius = Math.round(8 * density);
        int stroke = Math.round(1 * density);

        containerSap.removeAllViews();
        if (dsSap.isEmpty()) {
            TextView tvEmpty = new TextView(ctx);
            tvEmpty.setText("Chưa có sạp hàng nào được duyệt/gán.");
            tvEmpty.setTextColor(Color.parseColor("#64748B"));
            tvEmpty.setTextSize(13.5f);
            containerSap.addView(tvEmpty);
        } else {
            for (int i = 0; i < dsSap.size(); i++) {
                SapHang sap = dsSap.get(i);
                boolean biKhoa = sap.trangThai == -2;

                GradientDrawable bg = new GradientDrawable();
                bg.setCornerRadius(radius);
                if (biKhoa) {
                    bg.setColor(Color.parseColor("#FEF2F2"));
                    bg.setStroke(stroke, Color.parseColor("#FECACA"));
                } else {
                    bg.setColor(Color.parseColor("#F0FDF4"));
                    bg.setStroke(stroke, Color.parseColor("#BBF7D0"));
                }

                TextView tvSap = new TextView(ctx);
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
                lp.bottomMargin = pad;
                tvSap.setLayoutParams(lp);
                tvSap.setBackground(bg);
                tvSap.setPadding(pad, pad, pad, pad);
                tvSap.setTextSize(13.5f);
                tvSap.setTextColor(Color.parseColor(biKhoa ? "#991B1B" : "#14532D"));

                String trangThai = biKhoa
                        ? ("Đã khóa" + (TextUtils.isEmpty(sap.lyDo) ? "" : " · " + sap.lyDo.trim()))
                        : "Đang hoạt động";
                String goiY = biKhoa ? "Chạm để mở khóa" : "Chạm để khóa";

                String dong1 = (i + 1) + ". " + sap.maSap + " - " + sap.tenGianHang;
                String dong2 = trangThai + " · " + goiY;
                SpannableString sbText = new SpannableString(dong1 + "\n" + dong2);
                sbText.setSpan(
                        new StyleSpan(Typeface.BOLD),
                        0,
                        dong1.length(),
                        Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
                );
                tvSap.setText(sbText);
                tvSap.setOnClickListener(v -> hienDialogKhoaMoGianHang(tt, sap));

                containerSap.addView(tvSap);
            }
        }

        List<String> lichSu = layLichSuViPham(tt.maTT);
        btnViPham.setText("Lịch sử vi phạm (" + lichSu.size() + ")");

        dialogChiTietHienTai = new AlertDialog.Builder(ctx)
                .setView(dialogView)
                .setOnDismissListener(d -> {
                    if (dialogChiTietHienTai == d) {
                        dialogChiTietHienTai = null;
                        maTieuThuongDangMoDialog = null;
                    }
                })
                .create();

        if (dialogChiTietHienTai.getWindow() != null) {
            dialogChiTietHienTai.getWindow().setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));
        }

        btnX.setOnClickListener(v -> dongTatCaDialog());
        btnDong.setOnClickListener(v -> dongTatCaDialog());
        btnViPham.setOnClickListener(v -> hienDialogLichSuViPham(tt));

        dialogChiTietHienTai.show();
    }

    private void dongDialogKhoaMo() {
        if (dialogKhoaMoHienTai != null && dialogKhoaMoHienTai.isShowing()) {
            dialogKhoaMoHienTai.dismiss();
        }
        dialogKhoaMoHienTai = null;
    }

    private void dongTatCaDialog() {
        dongDialogKhoaMo();
        if (dialogChiTietHienTai != null && dialogChiTietHienTai.isShowing()) {
            dialogChiTietHienTai.dismiss();
        }
        dialogChiTietHienTai = null;
        maTieuThuongDangMoDialog = null;
    }

    private void lamMoiDialogChiTietNeuDangMo() {
        if (TextUtils.isEmpty(maTieuThuongDangMoDialog) || dialogChiTietHienTai == null || !dialogChiTietHienTai.isShowing()) {
            return;
        }
        for (TieuThuong tt : danhSachTieuThuongApi) {
            if (maTieuThuongDangMoDialog.equals(tt.maTT)) {
                hienDialogChiTietTieuThuong(tt);
                return;
            }
        }
        dongTatCaDialog();
    }

    private void hienDialogKhoaMoGianHang(TieuThuong tt, SapHang sap) {
        if (getContext() == null || dangCapNhatTrangThai) return;
        dongDialogKhoaMo();
        boolean biKhoa = sap.trangThai == -2;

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
        tvTitle.setTextSize(17f);
        tvTitle.setTextColor(Color.parseColor("#0F172A"));
        tvTitle.getPaint().setFakeBoldText(true);
        root.addView(tvTitle);

        TextView tvSub = new TextView(getContext());
        tvSub.setTextSize(12.5f);
        tvSub.setTextColor(Color.parseColor("#64748B"));
        tvSub.setPadding(0, Math.round(4 * d), 0, Math.round(12 * d));
        root.addView(tvSub);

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
        GradientDrawable bgOk = new GradientDrawable();
        bgOk.setCornerRadius(999f * d);
        LinearLayout.LayoutParams okLp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.3f);
        btnXacNhan.setLayoutParams(okLp);

        if (biKhoa) {
            tvTitle.setText("Mở khóa sạp hàng " + sap.maSap);
            tvSub.setText("Xác nhận mở khóa hoạt động lại cho \"" + sap.tenGianHang + "\"?");
            btnXacNhan.setText("Mở khóa");
            bgOk.setColor(Color.parseColor("#15803D"));
            btnXacNhan.setBackground(bgOk);

            actionRow.addView(btnHuy);
            actionRow.addView(btnXacNhan);
            root.addView(actionRow);

            AlertDialog dialog = new AlertDialog.Builder(getContext())
                    .setView(root)
                    .setOnDismissListener(dObj -> {
                        if (dialogKhoaMoHienTai == dObj) dialogKhoaMoHienTai = null;
                    })
                    .create();
            dialogKhoaMoHienTai = dialog;
            if (dialog.getWindow() != null) {
                dialog.getWindow().setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));
            }

            btnHuy.setOnClickListener(v -> dongDialogKhoaMo());
            btnXacNhan.setOnClickListener(v -> {
                dongDialogKhoaMo();
                capNhatTrangThaiSapApi(tt.maTT, sap.stallId, sap.maSap, "approved", "");
            });
            dialog.show();
            return;
        }

        tvTitle.setText("Khóa sạp hàng " + sap.maSap);
        tvSub.setText("Vui lòng nhập lý do khóa sạp hàng này");

        EditText etLyDo = new EditText(getContext());
        etLyDo.setHint("Nhập lý do khóa sạp hàng...");
        etLyDo.setMinLines(2);
        etLyDo.setMaxLines(4);
        etLyDo.setGravity(Gravity.TOP | Gravity.START);
        etLyDo.setTextSize(13.5f);
        etLyDo.setTextColor(Color.parseColor("#0F172A"));
        etLyDo.setHintTextColor(Color.parseColor("#94A3B8"));
        etLyDo.setPadding(Math.round(12 * d), Math.round(10 * d), Math.round(12 * d), Math.round(10 * d));
        GradientDrawable bgEdt = new GradientDrawable();
        bgEdt.setColor(Color.parseColor("#F8FAFC"));
        bgEdt.setCornerRadius(12f * d);
        bgEdt.setStroke(Math.round(d), Color.parseColor("#CBD5E1"));
        etLyDo.setBackground(bgEdt);
        root.addView(etLyDo);

        btnXacNhan.setText("Xác nhận khóa");
        bgOk.setColor(Color.parseColor("#B91C1C"));
        btnXacNhan.setBackground(bgOk);

        actionRow.addView(btnHuy);
        actionRow.addView(btnXacNhan);
        root.addView(actionRow);

        AlertDialog dialog = new AlertDialog.Builder(getContext())
                .setView(root)
                .setOnDismissListener(dObj -> {
                    if (dialogKhoaMoHienTai == dObj) dialogKhoaMoHienTai = null;
                })
                .create();
        dialogKhoaMoHienTai = dialog;
        if (dialog.getWindow() != null) {
            dialog.getWindow().setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));
        }

        btnHuy.setOnClickListener(v -> dongDialogKhoaMo());
        btnXacNhan.setOnClickListener(v -> {
            String lyDo = etLyDo.getText().toString().trim();
            if (TextUtils.isEmpty(lyDo)) {
                etLyDo.setError("Vui lòng nhập lý do");
                etLyDo.requestFocus();
                return;
            }
            dongDialogKhoaMo();
            capNhatTrangThaiSapApi(tt.maTT, sap.stallId, sap.maSap, "locked", lyDo);
        });
        dialog.show();
    }

    private void capNhatTrangThaiSapApi(String ownerKey,
                                        String stallId,
                                        String maSap,
                                        String status,
                                        @Nullable String lyDo) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null || TextUtils.isEmpty(stallId) || dangCapNhatTrangThai) return;
        final Context appCtx = ctx.getApplicationContext();
        dangCapNhatTrangThai = true;

        Map<String, String> body = taoBodyTrangThaiSap(status, lyDo);

        ApiClient.get(appCtx).updateStallStatus(stallId, body)
                .enqueue(new Callback<ApiModels.ItemResponse<ApiModels.Stall>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ItemResponse<ApiModels.Stall>> response) {
                        dangCapNhatTrangThai = false;
                        if (!isAdded()) return;
                        if (response.isSuccessful()) {
                            int trangThaiSoMoi = "locked".equals(status) ? -2 : 2;
                            String lyDoMoi = ("locked".equals(status) && !TextUtils.isEmpty(lyDo))
                                    ? lyDo.trim() : "";

                            MarketRepository.capNhatTrangThaiSapVaThongBao(stallId, trangThaiSoMoi, lyDoMoi);

                            if ("locked".equals(status) && !TextUtils.isEmpty(lyDo)) {
                                ghiViPhamNeuChuaCo(ownerKey, maSap + ": " + lyDo.trim());
                            }
                            Toast.makeText(appCtx,
                                    "locked".equals(status) ? "Đã khóa sạp hàng" : "Đã mở khóa sạp hàng",
                                    Toast.LENGTH_SHORT).show();
                            taiDuLieuTuApi(MarketRepository.currentMarketId);
                        } else {
                            String chiTiet = docLoiServer(response);
                            Toast.makeText(appCtx,
                                    "Cập nhật trạng thái thất bại (" + response.code() + ")"
                                            + (TextUtils.isEmpty(chiTiet) ? "" : ": " + chiTiet),
                                    Toast.LENGTH_LONG).show();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        dangCapNhatTrangThai = false;
                        if (!isAdded()) return;
                        Toast.makeText(appCtx, "Lỗi kết nối khi cập nhật sạp hàng", Toast.LENGTH_SHORT).show();
                    }
                });
    }

    private List<String> layLichSuViPham(String maTT) {
        List<String> ds = lichSuViPhamTheoTT.get(maTT);
        return ds != null ? ds : Collections.emptyList();
    }

    private void ghiViPhamNeuChuaCo(String maTT, String noiDung) {
        List<String> ds = lichSuViPhamTheoTT.get(maTT);
        if (ds == null) {
            ds = new ArrayList<>();
            lichSuViPhamTheoTT.put(maTT, ds);
        }
        for (String item : ds) {
            if (item.endsWith(" - " + noiDung)) return;
        }
        SimpleDateFormat sdf = new SimpleDateFormat("dd/MM/yyyy", Locale.ROOT);
        sdf.setTimeZone(TimeZone.getTimeZone("Asia/Ho_Chi_Minh"));
        String ngay = sdf.format(new Date());
        ds.add(0, ngay + " - " + noiDung);
    }

    private void hienDialogLichSuViPham(TieuThuong tt) {
        if (getContext() == null) return;
        List<String> ds = layLichSuViPham(tt.maTT);
        StringBuilder sb = new StringBuilder();
        if (ds.isEmpty()) {
            sb.append("Chưa có ghi nhận vi phạm.");
        } else {
            for (int i = 0; i < ds.size(); i++) {
                sb.append(i + 1).append(". ").append(ds.get(i)).append("\n");
            }
        }
        new AlertDialog.Builder(getContext())
                .setTitle("Lịch sử vi phạm • " + tt.hoTen)
                .setMessage(sb.toString().trim())
                .setPositiveButton("Đóng", null)
                .show();
    }

    private void chonBoLocTrangThai(@Nullable Integer trangThai) {
        if (trangThai == null) {
            trangThaiLoc = null;
        } else {
            trangThaiLoc = (trangThaiLoc != null && trangThaiLoc.equals(trangThai)) ? null : trangThai;
        }
        capNhatAlphaBoLoc();
        locDanhSach();
    }

    private void capNhatAlphaBoLoc() {
        if (cardStatTatCa == null || cardStatHoatDong == null || cardStatDaKhoa == null) return;
        cardStatTatCa.setAlpha(trangThaiLoc == null ? 1.0f : 0.45f);
        cardStatHoatDong.setAlpha(trangThaiLoc == null || trangThaiLoc == 1 ? 1.0f : 0.45f);
        cardStatDaKhoa.setAlpha(trangThaiLoc == null || trangThaiLoc == -1 ? 1.0f : 0.45f);
    }

    private void locDanhSach() {
        if (!isAdded() || adapter == null) return;

        List<TieuThuong> ketQua = new ArrayList<>();
        int demHoatDong = 0, demBiKhoa = 0;

        for (TieuThuong tt : danhSachTieuThuongApi) {
            List<SapHang> dsSap = sapTheoTieuThuong.get(tt.maTT);
            if (dsSap == null) dsSap = Collections.emptyList();

            int soKhoa = 0;
            StringBuilder maSapText = new StringBuilder();
            for (SapHang s : dsSap) {
                if (s.trangThai == -2) soKhoa++;
                maSapText.append(s.maSap).append(" ");
            }

            boolean khopTuKhoa = TextUtils.isEmpty(tuKhoaHienTai)
                    || boDauTiengViet(tt.hoTen).contains(tuKhoaHienTai)
                    || boDauTiengViet(maSapText.toString()).contains(tuKhoaHienTai)
                    || boDauTiengViet(tt.soDienThoai).contains(tuKhoaHienTai);

            if (!khopTuKhoa) continue;

            int nhom = soKhoa > 0 ? -1 : 1;
            if (nhom == 1) demHoatDong++;
            else demBiKhoa++;

            if (trangThaiLoc == null || nhom == trangThaiLoc) {
                ketQua.add(tt);
            }
        }

        int tongHopLe = demHoatDong + demBiKhoa;
        if (tvStatTatCa != null) tvStatTatCa.setText(tongHopLe + " người");
        if (tvStatHoatDong != null) tvStatHoatDong.setText(demHoatDong + " người");
        if (tvStatDaKhoa != null) tvStatDaKhoa.setText(demBiKhoa + " người");

        if (tvKhongCoKetQuaTT != null) {
            if (dangTaiDuLieu && ketQua.isEmpty()) {
                tvKhongCoKetQuaTT.setText("Đang tải danh sách tiểu thương...");
                tvKhongCoKetQuaTT.setVisibility(View.VISIBLE);
            } else {
                tvKhongCoKetQuaTT.setText("Không có tiểu thương phù hợp.");
                tvKhongCoKetQuaTT.setVisibility(ketQua.isEmpty() ? View.VISIBLE : View.GONE);
            }
        }
        if (rvTieuThuong != null) {
            rvTieuThuong.setVisibility(ketQua.isEmpty() ? View.GONE : View.VISIBLE);
            rvTieuThuong.setAlpha(dangTaiDuLieu ? 0.5f : 1.0f);
        }

        adapter.updateData(ketQua, sapTheoTieuThuong, lichSuViPhamTheoTT);
    }

    private void anBanPhim(View view) {
        if (getContext() != null) {
            InputMethodManager imm = (InputMethodManager) getContext().getSystemService(Context.INPUT_METHOD_SERVICE);
            if (imm != null) {
                imm.hideSoftInputFromWindow(view.getWindowToken(), 0);
            }
        }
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
}
