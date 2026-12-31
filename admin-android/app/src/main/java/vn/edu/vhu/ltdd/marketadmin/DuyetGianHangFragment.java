package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.Editable;
import android.text.InputFilter;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.GridLayoutManager;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.google.android.material.card.MaterialCardView;

import java.io.IOException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

import okhttp3.ResponseBody;
import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.api.ApiService;
import vn.edu.vhu.ltdd.marketadmin.api.StallApplicationLoader;
import vn.edu.vhu.ltdd.marketadmin.api.StallPositionSelectionHelper;
import vn.edu.vhu.ltdd.marketadmin.api.StallPositionSelectionHelper.MapGridResult;
import vn.edu.vhu.ltdd.marketadmin.api.StallPositionSelectionHelper.MapSlotItem;
import vn.edu.vhu.ltdd.marketadmin.api.StallPositionSelectionHelper.SlotState;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class DuyetGianHangFragment extends Fragment {

    private static final String ARG_INITIAL_FILTER = "INITIAL_FILTER";

    private RecyclerView rvDuyetGianHang;
    private TextView tvThongKeHoSo;
    private TextView tvTrongHoSo;
    private EditText edtTimKiemHoSo;
    private Button btnLocAll, btnLocApproved, btnLocRejected;
    private MaterialCardView btnLocPending;
    private TextView tvLabelPending;
    private MaterialCardView cardTagPending;
    private TextView tvTagPending;

    private final List<HoSoGianHang> tatCaHoSo = new ArrayList<>();
    private final List<HoSoGianHang> danhSachHienThi = new ArrayList<>();
    private HoSoAdapter adapter;

    private String trangThaiDangLoc = "pending";
    private String tuKhoaTimKiem = "";
    private int requestVersion = 0;
    private boolean dangCapNhat = false;
    private String thongBaoTaiHoSo;
    private Call<ApiModels.ItemResponse<ApiModels.StallApplication>> capNhatDangChay;

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuTheoCho(marketId);

    public static DuyetGianHangFragment newInstance(String initialFilter) {
        DuyetGianHangFragment fragment = new DuyetGianHangFragment();
        Bundle args = new Bundle();
        args.putString(ARG_INITIAL_FILTER, initialFilter != null ? initialFilter : "pending");
        fragment.setArguments(args);
        return fragment;
    }

    public static class HoSoGianHang {
        public final String maDinhDanh;
        public final String maHoSo;
        public final String marketId;
        public final String areaId;
        @Nullable
        public final String stallId;
        public final String maSap;
        public final String tenGianHang;
        public final String tenTieuThuong;
        public final String soDienThoai;
        public final String tenCho;
        public final String tenKhuVuc;
        public final String moTaKinhDoanh;
        public String trangThai;
        public String lyDoHoacGhiChu;

        public HoSoGianHang(String maDinhDanh, String maHoSo, String marketId, String areaId,
                            @Nullable String stallId, String maSap, String tenGianHang,
                            String tenTieuThuong, String soDienThoai, String tenCho, String tenKhuVuc,
                            String moTaKinhDoanh, String trangThai, String lyDoHoacGhiChu) {
            this.maDinhDanh = maDinhDanh;
            this.maHoSo = maHoSo;
            this.marketId = marketId;
            this.areaId = areaId;
            this.stallId = stallId;
            this.maSap = maSap;
            this.tenGianHang = tenGianHang;
            this.tenTieuThuong = tenTieuThuong;
            this.soDienThoai = soDienThoai;
            this.tenCho = tenCho;
            this.tenKhuVuc = tenKhuVuc;
            this.moTaKinhDoanh = moTaKinhDoanh;
            this.trangThai = trangThai;
            this.lyDoHoacGhiChu = lyDoHoacGhiChu;
        }

        public boolean coSanViTriSap() {
            return !StallPositionSelectionHelper.isBlank(stallId);
        }
    }

    private static String layNhanTrangThaiTiengViet(String trangThai) {
        if ("approved".equals(trangThai)) return "Đã duyệt";
        if ("rejected".equals(trangThai)) return "Từ chối";
        return "Chờ duyệt";
    }

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_duyet_gian_hang, container, false);

        if (getArguments() != null) {
            String filterArg = getArguments().getString(ARG_INITIAL_FILTER);
            if (filterArg != null && !filterArg.trim().isEmpty()) {
                trangThaiDangLoc = filterArg.trim().toLowerCase(Locale.ROOT);
            }
        }

        rvDuyetGianHang = view.findViewById(R.id.rvDuyetGianHang);
        tvThongKeHoSo = view.findViewById(R.id.tvThongKeHoSo);
        tvTrongHoSo = view.findViewById(R.id.tvTrongHoSo);
        edtTimKiemHoSo = view.findViewById(R.id.edtTimKiemHoSo);

        btnLocAll = view.findViewById(R.id.btnLocAll);
        btnLocPending = view.findViewById(R.id.btnLocPending);
        tvLabelPending = view.findViewById(R.id.tvLabelPending);
        cardTagPending = view.findViewById(R.id.cardTagPending);
        tvTagPending = view.findViewById(R.id.tvTagPending);
        btnLocApproved = view.findViewById(R.id.btnLocApproved);
        btnLocRejected = view.findViewById(R.id.btnLocRejected);

        if (tvLabelPending != null) tvLabelPending.setText("Chờ duyệt");
        btnLocApproved.setText("Đã duyệt");
        btnLocRejected.setText("Từ chối");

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
        capNhatDangChay = null;
        dangCapNhat = false;
        if (rvDuyetGianHang != null) rvDuyetGianHang.setAdapter(null);
        adapter = null;
        rvDuyetGianHang = null;
        tvThongKeHoSo = null;
        tvTrongHoSo = null;
        edtTimKiemHoSo = null;
        btnLocAll = null;
        btnLocPending = null;
        tvLabelPending = null;
        cardTagPending = null;
        tvTagPending = null;
        btnLocApproved = null;
        btnLocRejected = null;
    }

    private void taiDuLieuTheoCho(String marketId) {
        final int currentVersion = ++requestVersion;
        tatCaHoSo.clear();
        thongBaoTaiHoSo = "Đang tải hồ sơ gian hàng…";
        apDungBoLoc();

        Context ctx = getContext();
        if (ctx == null || TextUtils.isEmpty(marketId)) {
            thongBaoTaiHoSo = "Chưa chọn chợ";
            apDungBoLoc();
            return;
        }

        final String targetMarketId = marketId.trim();
        StallApplicationLoader.load(ApiClient.get(ctx), targetMarketId, null,
                () -> isAdded() && currentVersion == requestVersion,
                applications -> {
                    for (ApiModels.StallApplication item : applications) {
                        if (item == null || TextUtils.isEmpty(item.id)) continue;
                        String itemMarketId = !TextUtils.isEmpty(item.marketId)
                                ? item.marketId.trim() : targetMarketId;
                        String itemAreaId = item.areaId != null ? item.areaId.trim() : "";
                        String itemStallId = !TextUtils.isEmpty(item.stallId)
                                ? item.stallId.trim() : null;
                        tatCaHoSo.add(new HoSoGianHang(
                                item.id,
                                "HS-" + item.id.substring(Math.max(0, item.id.length() - 8)),
                                itemMarketId,
                                itemAreaId,
                                itemStallId,
                                hienThiHoacMacDinh(item.stallCode, "Chưa gán sạp"),
                                hienThiHoacMacDinh(item.requestedStallName, "Gian hàng chưa đặt tên"),
                                hienThiHoacMacDinh(item.applicantName, "Chưa có tên người đăng ký"),
                                item.contactPhone,
                                hienThiHoacMacDinh(item.marketName, MarketRepository.currentMarketName),
                                hienThiHoacMacDinh(item.areaName, "Chưa có khu vực"),
                                hienThiHoacMacDinh(item.businessDescription, "Không có mô tả kinh doanh"),
                                item.status,
                                item.adminNote
                        ));
                    }
                    thongBaoTaiHoSo = null;
                    apDungBoLoc();
                },
                message -> {
                    thongBaoTaiHoSo = message;
                    apDungBoLoc();
                });
    }

    private static String hienThiHoacMacDinh(String value, String macDinh) {
        if (value != null && !value.trim().isEmpty()) return value.trim();
        return macDinh != null ? macDinh : "";
    }

    private static String docRawErrorBody(Response<?> response) {
        ResponseBody errorBody = response.errorBody();
        if (errorBody == null) return "";
        try {
            return errorBody.string().trim();
        } catch (IOException e) {
            return "";
        }
    }

    private void duyetHoSoCoSanViTri(HoSoGianHang hoSo) {
        Context ctx = getContext();
        if (ctx == null || adapter == null || dangCapNhat) return;

        Map<String, String> body = StallPositionSelectionHelper.buildApproveBody(hoSo.stallId, null);
        ApiService api = ApiClient.get(ctx);
        Call<ApiModels.ItemResponse<ApiModels.StallApplication>> request =
                api.approveStallApplication(hoSo.maDinhDanh, body);
        capNhatDangChay = request;
        dangCapNhat = true;
        adapter.setActionEnabled(false);

        request.enqueue(new Callback<>() {
            @Override
            public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.StallApplication>> call,
                                   @NonNull Response<ApiModels.ItemResponse<ApiModels.StallApplication>> response) {
                if (!ketThucCapNhat(call)) return;
                if (response.isSuccessful()) {
                    String maSapGan = hoSo.maSap;
                    if (response.body() != null && response.body().data != null
                            && !TextUtils.isEmpty(response.body().data.stallCode)) {
                        maSapGan = response.body().data.stallCode.trim();
                    }
                    Toast.makeText(ctx, "Đã duyệt hồ sơ · Sạp " + maSapGan, Toast.LENGTH_SHORT).show();
                    MarketRepository.thongBaoCapNhatSoDo();
                    taiDuLieuTheoCho(MarketRepository.currentMarketId);
                } else {
                    String raw = docRawErrorBody(response);
                    Toast.makeText(ctx,
                            StallPositionSelectionHelper.parseApproveErrorMessage(response.code(), raw),
                            Toast.LENGTH_LONG).show();
                    if (StallPositionSelectionHelper.shouldRefreshAfterApproveFailure(response.code())) {
                        MarketRepository.thongBaoCapNhatSoDo();
                        taiDuLieuTheoCho(MarketRepository.currentMarketId);
                    }
                }
            }

            @Override
            public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.StallApplication>> call,
                                  @NonNull Throwable error) {
                if (!ketThucCapNhat(call)) return;
                Toast.makeText(ctx, "Lỗi kết nối khi duyệt hồ sơ", Toast.LENGTH_SHORT).show();
                taiDuLieuTheoCho(MarketRepository.currentMarketId);
            }
        });
    }

    private void tuChoiHoSoQuaApi(HoSoGianHang hoSo, String lyDoTuChoi) {
        Context ctx = getContext();
        if (ctx == null || adapter == null || dangCapNhat) return;

        ApiService api = ApiClient.get(ctx);
        Call<ApiModels.ItemResponse<ApiModels.StallApplication>> request =
                api.rejectStallApplication(hoSo.maDinhDanh, Collections.singletonMap("reason", lyDoTuChoi));
        capNhatDangChay = request;
        dangCapNhat = true;
        adapter.setActionEnabled(false);

        request.enqueue(new Callback<>() {
            @Override
            public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.StallApplication>> call,
                                   @NonNull Response<ApiModels.ItemResponse<ApiModels.StallApplication>> response) {
                if (!ketThucCapNhat(call)) return;
                if (response.isSuccessful()) {
                    Toast.makeText(ctx, "Đã từ chối hồ sơ", Toast.LENGTH_SHORT).show();
                    MarketRepository.thongBaoCapNhatSoDo();
                    taiDuLieuTheoCho(MarketRepository.currentMarketId);
                } else {
                    Toast.makeText(ctx, "Từ chối hồ sơ thất bại (" + response.code() + ")",
                            Toast.LENGTH_LONG).show();
                    if (response.code() == 409 || response.code() == 404) {
                        MarketRepository.thongBaoCapNhatSoDo();
                        taiDuLieuTheoCho(MarketRepository.currentMarketId);
                    }
                }
            }

            @Override
            public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.StallApplication>> call,
                                  @NonNull Throwable error) {
                if (!ketThucCapNhat(call)) return;
                Toast.makeText(ctx, "Lỗi kết nối khi cập nhật hồ sơ", Toast.LENGTH_SHORT).show();
                taiDuLieuTheoCho(MarketRepository.currentMarketId);
            }
        });
    }

    /**
     * Mở sơ đồ chọn ô sạp trống theo đúng chợ và khu vực của hồ sơ chưa gán vị trí.
     * Chỉ các ô trống (owner_id = null, status = pending, chưa thuộc hồ sơ chờ duyệt khác)
     * trong đúng khu vực mới chọn được; ô đã thuê/khóa/khác khu đều bị vô hiệu hóa.
     */
    private void hienDialogChonViTriSapTrenSoDo(HoSoGianHang hoSo) {
        Context ctx = getContext();
        if (ctx == null || dangCapNhat) return;

        View dialogView = LayoutInflater.from(ctx).inflate(R.layout.dialog_chon_vi_tri_sap, null);
        TextView tvTieuDe = dialogView.findViewById(R.id.tvChonSapTieuDe);
        TextView tvThongTin = dialogView.findViewById(R.id.tvChonSapThongTinHoSo);
        TextView tvThongBao = dialogView.findViewById(R.id.tvChonSapThongBao);
        TextView tvCotA = dialogView.findViewById(R.id.tvChonCotA);
        TextView tvCotB = dialogView.findViewById(R.id.tvChonCotB);
        TextView tvCotC = dialogView.findViewById(R.id.tvChonCotC);
        TextView tvCotD = dialogView.findViewById(R.id.tvChonCotD);
        ProgressBar pbLoading = dialogView.findViewById(R.id.pbChonSoDoSap);
        RecyclerView rvMap = dialogView.findViewById(R.id.rvChonSoDoSap);
        TextView tvDaChon = dialogView.findViewById(R.id.tvChonSapDaChon);
        Button btnLamMoi = dialogView.findViewById(R.id.btnLamMoiSoDoChon);
        Button btnHuy = dialogView.findViewById(R.id.btnHuyChonSap);
        Button btnXacNhan = dialogView.findViewById(R.id.btnXacNhanChonSap);

        tvTieuDe.setText("Chọn ô sạp trống cho " + hoSo.maHoSo);
        tvThongTin.setText(hoSo.tenGianHang + " · " + hoSo.tenTieuThuong
                + "\n" + hoSo.tenCho + " · Khu vực bắt buộc: " + hoSo.tenKhuVuc);

        final AtomicBoolean dialogDangMo = new AtomicBoolean(true);
        final AtomicBoolean dangDuyetTrongDialog = new AtomicBoolean(false);
        final AtomicInteger mapVersion = new AtomicInteger(0);
        final ApiModels.Stall[] sapDangChon = new ApiModels.Stall[]{null};

        final ChonViTriSapAdapter mapAdapter = new ChonViTriSapAdapter(slot -> {
            if (dangDuyetTrongDialog.get() || slot == null || !slot.selectable || slot.stall == null) {
                return;
            }
            sapDangChon[0] = slot.stall;
            btnXacNhan.setEnabled(true);
            String viTriToaDo = (slot.stall.mapX != 0.0 || slot.stall.mapY != 0.0)
                    ? " (X: " + slot.stall.mapX + ", Y: " + slot.stall.mapY + ")"
                    : "";
            String khuText = !TextUtils.isEmpty(slot.areaName) ? slot.areaName : hoSo.tenKhuVuc;
            tvDaChon.setText("Đã chọn ô " + slot.code + " · " + khuText + viTriToaDo);
            tvThongBao.setVisibility(View.GONE);
        });

        rvMap.setLayoutManager(new GridLayoutManager(ctx, 4));
        rvMap.setAdapter(mapAdapter);

        AlertDialog dialog = new AlertDialog.Builder(ctx)
                .setView(dialogView)
                .create();
        dialog.setOnDismissListener(d -> {
            dialogDangMo.set(false);
            mapVersion.incrementAndGet();
        });

        final Runnable taiLaiSoDoTrongDialog = new Runnable() {
            @Override
            public void run() {
                if (!dialogDangMo.get() || !isAdded()) return;
                final int ver = mapVersion.incrementAndGet();
                sapDangChon[0] = null;
                mapAdapter.setSelection(null);
                btnXacNhan.setEnabled(false);
                tvDaChon.setText("Chưa chọn ô sạp trống");
                pbLoading.setVisibility(View.VISIBLE);
                rvMap.setVisibility(View.GONE);

                ApiService api = ApiClient.get(ctx);
                api.getAreasByMarket(hoSo.marketId).enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Area>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Area>> response) {
                        if (!dialogDangMo.get() || !isAdded() || ver != mapVersion.get()) return;
                        Map<String, String> areaMap = new HashMap<>(MarketRepository.layBanDoTenKhuVuc());
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            MarketRepository.capNhatDanhSachKhuVuc(response.body().data);
                            for (ApiModels.Area area : response.body().data) {
                                if (area != null && !TextUtils.isEmpty(area.id) && !TextUtils.isEmpty(area.name)) {
                                    areaMap.put(area.id.trim(), area.name.trim());
                                }
                            }
                        }
                        taiHoSoChoVaSapChoDialog(api, hoSo, areaMap, ver, dialogDangMo, mapVersion,
                                pbLoading, rvMap, tvThongBao, tvCotA, tvCotB, tvCotC, tvCotD, mapAdapter);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Area>> call,
                                          @NonNull Throwable t) {
                        if (!dialogDangMo.get() || !isAdded() || ver != mapVersion.get()) return;
                        taiHoSoChoVaSapChoDialog(api, hoSo, MarketRepository.layBanDoTenKhuVuc(), ver,
                                dialogDangMo, mapVersion, pbLoading, rvMap, tvThongBao,
                                tvCotA, tvCotB, tvCotC, tvCotD, mapAdapter);
                    }
                });
            }
        };

        btnLamMoi.setOnClickListener(v -> {
            if (dangDuyetTrongDialog.get()) return;
            tvThongBao.setVisibility(View.GONE);
            taiLaiSoDoTrongDialog.run();
        });
        btnHuy.setOnClickListener(v -> {
            if (!dangDuyetTrongDialog.get()) dialog.dismiss();
        });
        btnXacNhan.setOnClickListener(v -> {
            if (dangDuyetTrongDialog.get() || sapDangChon[0] == null || adapter == null) return;
            ApiModels.Stall chosen = sapDangChon[0];
            Map<String, String> body = StallPositionSelectionHelper.buildApproveBody(hoSo.stallId, chosen.id);

            dangDuyetTrongDialog.set(true);
            dangCapNhat = true;
            adapter.setActionEnabled(false);
            mapAdapter.setInteractive(false);
            btnXacNhan.setEnabled(false);
            btnXacNhan.setText("Đang duyệt…");
            btnLamMoi.setEnabled(false);
            btnHuy.setEnabled(false);
            tvThongBao.setVisibility(View.GONE);

            Call<ApiModels.ItemResponse<ApiModels.StallApplication>> request =
                    ApiClient.get(ctx).approveStallApplication(hoSo.maDinhDanh, body);
            capNhatDangChay = request;
            request.enqueue(new Callback<>() {
                @Override
                public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.StallApplication>> call,
                                       @NonNull Response<ApiModels.ItemResponse<ApiModels.StallApplication>> response) {
                    dangDuyetTrongDialog.set(false);
                    if (!ketThucCapNhat(call)) return;

                    if (response.isSuccessful()) {
                        String maSapDaGan = !TextUtils.isEmpty(chosen.stallCode) ? chosen.stallCode.trim() : chosen.id;
                        if (response.body() != null && response.body().data != null
                                && !TextUtils.isEmpty(response.body().data.stallCode)) {
                            maSapDaGan = response.body().data.stallCode.trim();
                        }
                        if (dialogDangMo.get()) dialog.dismiss();
                        Toast.makeText(ctx,
                                "Đã duyệt hồ sơ và gán vào sạp " + maSapDaGan,
                                Toast.LENGTH_SHORT).show();
                        MarketRepository.thongBaoCapNhatSoDo();
                        taiDuLieuTheoCho(MarketRepository.currentMarketId);
                        return;
                    }

                    String rawError = docRawErrorBody(response);
                    String thongDiepLoi = StallPositionSelectionHelper.parseApproveErrorMessage(
                            response.code(), rawError);
                    Toast.makeText(ctx, thongDiepLoi, Toast.LENGTH_LONG).show();

                    if (StallPositionSelectionHelper.shouldRefreshAfterApproveFailure(response.code())) {
                        MarketRepository.thongBaoCapNhatSoDo();
                        taiDuLieuTheoCho(MarketRepository.currentMarketId);
                    }

                    if (!dialogDangMo.get()) return;
                    if (StallPositionSelectionHelper.isApplicationAlreadyProcessed(response.code(), rawError)
                            || response.code() == 404) {
                        dialog.dismiss();
                        return;
                    }

                    mapAdapter.setInteractive(true);
                    btnXacNhan.setText("Duyệt & Gán ô");
                    btnLamMoi.setEnabled(true);
                    btnHuy.setEnabled(true);
                    tvThongBao.setText(thongDiepLoi);
                    tvThongBao.setVisibility(View.VISIBLE);
                    if (StallPositionSelectionHelper.shouldRefreshAfterApproveFailure(response.code())) {
                        taiLaiSoDoTrongDialog.run();
                    } else {
                        btnXacNhan.setEnabled(sapDangChon[0] != null);
                    }
                }

                @Override
                public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.StallApplication>> call,
                                      @NonNull Throwable error) {
                    dangDuyetTrongDialog.set(false);
                    if (!ketThucCapNhat(call)) return;
                    Toast.makeText(ctx, "Lỗi kết nối khi duyệt và gán ô sạp", Toast.LENGTH_SHORT).show();
                    if (!dialogDangMo.get()) return;
                    mapAdapter.setInteractive(true);
                    btnXacNhan.setText("Duyệt & Gán ô");
                    btnXacNhan.setEnabled(sapDangChon[0] != null);
                    btnLamMoi.setEnabled(true);
                    btnHuy.setEnabled(true);
                    tvThongBao.setText("Lỗi kết nối khi duyệt hồ sơ. Nhấn Làm mới để kiểm tra trạng thái mới nhất.");
                    tvThongBao.setVisibility(View.VISIBLE);
                }
            });
        });

        dialog.show();
        taiLaiSoDoTrongDialog.run();
    }

    private void taiHoSoChoVaSapChoDialog(ApiService api,
                                          HoSoGianHang hoSo,
                                          Map<String, String> areaMap,
                                          int ver,
                                          AtomicBoolean dialogDangMo,
                                          AtomicInteger mapVersion,
                                          ProgressBar pbLoading,
                                          RecyclerView rvMap,
                                          TextView tvThongBao,
                                          TextView tvCotA,
                                          TextView tvCotB,
                                          TextView tvCotC,
                                          TextView tvCotD,
                                          ChonViTriSapAdapter mapAdapter) {
        StallApplicationLoader.load(api, hoSo.marketId, "pending",
                () -> dialogDangMo.get() && isAdded() && ver == mapVersion.get(),
                pendingApps -> {
                    Set<String> reservedByOthers = StallPositionSelectionHelper.collectPendingStallIds(
                            pendingApps, hoSo.maDinhDanh);
                    taiSapChoDialog(api, hoSo, areaMap, reservedByOthers, ver, dialogDangMo, mapVersion,
                            pbLoading, rvMap, tvThongBao, tvCotA, tvCotB, tvCotC, tvCotD, mapAdapter);
                },
                errorMessage -> {
                    if (!dialogDangMo.get() || !isAdded() || ver != mapVersion.get()) return;
                    pbLoading.setVisibility(View.GONE);
                    tvThongBao.setText(errorMessage);
                    tvThongBao.setVisibility(View.VISIBLE);
                });
    }

    private void taiSapChoDialog(ApiService api,
                                 HoSoGianHang hoSo,
                                 Map<String, String> areaMap,
                                 Set<String> reservedByOthers,
                                 int ver,
                                 AtomicBoolean dialogDangMo,
                                 AtomicInteger mapVersion,
                                 ProgressBar pbLoading,
                                 RecyclerView rvMap,
                                 TextView tvThongBao,
                                 TextView tvCotA,
                                 TextView tvCotB,
                                 TextView tvCotC,
                                 TextView tvCotD,
                                 ChonViTriSapAdapter mapAdapter) {
        api.getStalls(hoSo.marketId, null, null).enqueue(new Callback<>() {
            @Override
            public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                   @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                if (!dialogDangMo.get() || !isAdded() || ver != mapVersion.get()) return;
                pbLoading.setVisibility(View.GONE);

                if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                    tvThongBao.setText("Không tải được sơ đồ sạp (" + response.code() + "). Nhấn Làm mới để thử lại.");
                    tvThongBao.setVisibility(View.VISIBLE);
                    return;
                }

                MapGridResult grid = StallPositionSelectionHelper.buildMapGrid(
                        response.body().data,
                        areaMap,
                        hoSo.marketId,
                        hoSo.areaId,
                        reservedByOthers
                );

                ganNhanCotDialog(tvCotA, "A", grid.columnAreaNames.get("A"));
                ganNhanCotDialog(tvCotB, "B", grid.columnAreaNames.get("B"));
                ganNhanCotDialog(tvCotC, "C", grid.columnAreaNames.get("C"));
                ganNhanCotDialog(tvCotD, "D", grid.columnAreaNames.get("D"));

                if (rvMap.getLayoutManager() instanceof GridLayoutManager) {
                    GridLayoutManager glm = (GridLayoutManager) rvMap.getLayoutManager();
                    if (glm.getSpanCount() != grid.columnCount) {
                        rvMap.setLayoutManager(new GridLayoutManager(requireContext(), grid.columnCount));
                    }
                }
                mapAdapter.setCells(grid.cells);
                rvMap.setVisibility(View.VISIBLE);

                if (grid.selectableCount == 0) {
                    tvThongBao.setText("Khu vực " + hoSo.tenKhuVuc
                            + " hiện không còn ô sạp trống có sẵn. Vui lòng từ chối hồ sơ hoặc chờ ô trống.");
                    tvThongBao.setVisibility(View.VISIBLE);
                }
            }

            @Override
            public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                  @NonNull Throwable t) {
                if (!dialogDangMo.get() || !isAdded() || ver != mapVersion.get()) return;
                pbLoading.setVisibility(View.GONE);
                tvThongBao.setText("Lỗi kết nối khi tải sơ đồ sạp. Nhấn Làm mới để thử lại.");
                tvThongBao.setVisibility(View.VISIBLE);
            }
        });
    }

    private static void ganNhanCotDialog(TextView tv, String col, @Nullable String areaName) {
        if (tv == null) return;
        if (!TextUtils.isEmpty(areaName)) {
            tv.setText(col + " · " + areaName);
        } else {
            tv.setText(col);
        }
    }

    private boolean ketThucCapNhat(Call<ApiModels.ItemResponse<ApiModels.StallApplication>> call) {
        if (call != capNhatDangChay) return false;
        capNhatDangChay = null;
        dangCapNhat = false;
        if (!isAdded() || adapter == null) return false;
        adapter.setActionEnabled(true);
        return true;
    }

    private void thietLapBoLocVaTimKiem() {
        btnLocAll.setOnClickListener(v -> chonTrangThaiLoc("all"));
        if (btnLocPending != null) {
            btnLocPending.setOnClickListener(v -> chonTrangThaiLoc("pending"));
        }
        btnLocApproved.setOnClickListener(v -> chonTrangThaiLoc("approved"));
        btnLocRejected.setOnClickListener(v -> chonTrangThaiLoc("rejected"));

        edtTimKiemHoSo.addTextChangedListener(new TextWatcher() {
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
        if (btnLocAll == null) return;
        Button[] buttons = {btnLocAll, btnLocApproved, btnLocRejected};
        String[] statuses = {"all", "approved", "rejected"};
        for (int i = 0; i < buttons.length; i++) {
            boolean active = statuses[i].equals(trangThaiDangLoc);
            buttons[i].setBackgroundColor(Color.parseColor(active ? "#1B5E20" : "#E0E6E0"));
            buttons[i].setTextColor(Color.parseColor(active ? "#FFFFFF" : "#212121"));
        }

        boolean pendingActive = "pending".equals(trangThaiDangLoc);
        if (btnLocPending != null) {
            btnLocPending.setCardBackgroundColor(Color.parseColor(pendingActive ? "#1B5E20" : "#E0E6E0"));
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
        adapter = new HoSoAdapter(danhSachHienThi, new HoSoAdapter.OnHoSoActionListener() {
            @Override
            public void onXemChiTiet(HoSoGianHang hoSo) {
                hienDialogChiTiet(hoSo);
            }

            @Override
            public void onDuyetHoSo(HoSoGianHang hoSo) {
                if ("pending".equals(hoSo.trangThai) && !dangCapNhat) {
                    if (hoSo.coSanViTriSap()) {
                        xacNhanDuyetHoSoCu(hoSo);
                    } else {
                        hienDialogChonViTriSapTrenSoDo(hoSo);
                    }
                }
            }

            @Override
            public void onTuChoiHoSo(HoSoGianHang hoSo) {
                if ("pending".equals(hoSo.trangThai) && !dangCapNhat) {
                    hienDialogNhapLyDoTuChoi(hoSo);
                }
            }
        });
        rvDuyetGianHang.setLayoutManager(new LinearLayoutManager(getContext()));
        rvDuyetGianHang.setAdapter(adapter);
        capNhatMauNutLoc();
    }

    private void apDungBoLoc() {
        if (!isAdded() || tvThongKeHoSo == null || adapter == null) return;

        int soChoDuyet = 0;
        int soDaDuyet = 0;
        for (HoSoGianHang hoSo : tatCaHoSo) {
            if ("pending".equals(hoSo.trangThai)) soChoDuyet++;
            if ("approved".equals(hoSo.trangThai)) soDaDuyet++;
        }
        tvThongKeHoSo.setText(thongBaoTaiHoSo != null ? "" : "Tổng: " + tatCaHoSo.size()
                + " · Chờ duyệt: " + soChoDuyet
                + " · Đã duyệt: " + soDaDuyet);
        capNhatTagChoDuyet(soChoDuyet);
        if (cardTagPending != null) {
            cardTagPending.setVisibility(thongBaoTaiHoSo == null ? View.VISIBLE : View.GONE);
        }

        danhSachHienThi.clear();
        for (HoSoGianHang hoSo : tatCaHoSo) {
            boolean hopTrangThai = "all".equals(trangThaiDangLoc) || trangThaiDangLoc.equals(hoSo.trangThai);
            boolean hopTuKhoa = TextUtils.isEmpty(tuKhoaTimKiem)
                    || hoSo.maHoSo.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || hoSo.maSap.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || hoSo.tenGianHang.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || hoSo.tenTieuThuong.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || hoSo.tenCho.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem)
                    || hoSo.tenKhuVuc.toLowerCase(Locale.ROOT).contains(tuKhoaTimKiem);

            if (hopTrangThai && hopTuKhoa) {
                danhSachHienThi.add(hoSo);
            }
        }

        adapter.notifyDataSetChanged();
        if (tvTrongHoSo != null) {
            tvTrongHoSo.setText(thongBaoTaiHoSo != null ? thongBaoTaiHoSo
                    : "Không có hồ sơ gian hàng phù hợp");
            tvTrongHoSo.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
        }
        if (rvDuyetGianHang != null) {
            rvDuyetGianHang.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
        }
    }

    private void hienDialogChiTiet(HoSoGianHang hoSo) {
        if (getContext() == null) return;
        String thongTinSdt = TextUtils.isEmpty(hoSo.soDienThoai) ? "" : " (" + hoSo.soDienThoai + ")";
        String chiTiet = "Mã hồ sơ: " + hoSo.maHoSo
                + "\nVị trí sạp: " + hoSo.maSap
                + "\nTên gian hàng: " + hoSo.tenGianHang
                + "\nNgười đăng ký: " + hoSo.tenTieuThuong + thongTinSdt
                + "\nChợ & Khu vực: " + hoSo.tenCho + " · " + hoSo.tenKhuVuc
                + "\nMô tả kinh doanh: " + hoSo.moTaKinhDoanh
                + "\nTrạng thái hiện tại: " + layNhanTrangThaiTiengViet(hoSo.trangThai)
                + (TextUtils.isEmpty(hoSo.lyDoHoacGhiChu) ? "" : "\nLý do: " + hoSo.lyDoHoacGhiChu);

        AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết hồ sơ " + hoSo.maHoSo)
                .setMessage(chiTiet)
                .setNegativeButton("Đóng", null);
        if ("pending".equals(hoSo.trangThai) && !dangCapNhat) {
            builder.setPositiveButton(
                    hoSo.coSanViTriSap() ? "Duyệt" : "Chọn sạp trên sơ đồ",
                    (dialog, which) -> {
                        if (hoSo.coSanViTriSap()) {
                            xacNhanDuyetHoSoCu(hoSo);
                        } else {
                            hienDialogChonViTriSapTrenSoDo(hoSo);
                        }
                    }
            );
        }
        builder.show();
    }

    private void xacNhanDuyetHoSoCu(HoSoGianHang hoSo) {
        if (getContext() == null || dangCapNhat) return;

        new AlertDialog.Builder(getContext())
                .setTitle("Duyệt hồ sơ " + hoSo.maHoSo + "?")
                .setMessage(hoSo.tenGianHang + " · Sạp " + hoSo.maSap + " (" + hoSo.tenCho + ")")
                .setPositiveButton("Duyệt", (dialog, which) -> duyetHoSoCoSanViTri(hoSo))
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void hienDialogNhapLyDoTuChoi(HoSoGianHang hoSo) {
        if (getContext() == null || dangCapNhat) return;

        EditText edtLyDo = new EditText(requireContext());
        edtLyDo.setHint("Nhập lý do từ chối");
        edtLyDo.setFilters(new InputFilter[]{new InputFilter.LengthFilter(2000)});
        AlertDialog dialog = new AlertDialog.Builder(requireContext())
                .setTitle("Từ chối hồ sơ " + hoSo.maHoSo)
                .setView(edtLyDo)
                .setNegativeButton("Hủy", null)
                .setPositiveButton("Từ chối", null)
                .create();
        dialog.show();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String lyDo = edtLyDo.getText().toString().trim();
            if (lyDo.isEmpty()) {
                edtLyDo.setError("Vui lòng nhập lý do từ chối");
                return;
            }
            dialog.dismiss();
            tuChoiHoSoQuaApi(hoSo, lyDo);
        });
    }

    private static class ChonViTriSapAdapter extends RecyclerView.Adapter<ChonViTriSapAdapter.SlotVH> {

        interface OnSlotSelectedListener {
            void onSlotSelected(MapSlotItem slot);
        }

        private final List<MapSlotItem> cells = new ArrayList<>();
        private final OnSlotSelectedListener listener;
        @Nullable
        private String selectedStallId;
        private boolean interactive = true;

        ChonViTriSapAdapter(OnSlotSelectedListener listener) {
            this.listener = listener;
        }

        void setCells(List<MapSlotItem> newCells) {
            cells.clear();
            if (newCells != null) cells.addAll(newCells);
            notifyDataSetChanged();
        }

        void setSelection(@Nullable String stallId) {
            this.selectedStallId = stallId;
            notifyDataSetChanged();
        }

        void setInteractive(boolean interactive) {
            this.interactive = interactive;
            notifyDataSetChanged();
        }

        @NonNull
        @Override
        public SlotVH onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
            View v = LayoutInflater.from(parent.getContext())
                    .inflate(R.layout.item_sap_hang, parent, false);
            return new SlotVH(v);
        }

        @Override
        public void onBindViewHolder(@NonNull SlotVH holder, int position) {
            MapSlotItem item = cells.get(position);
            if (item.state == SlotState.PLACEHOLDER || item.stall == null) {
                holder.itemView.setVisibility(View.INVISIBLE);
                holder.itemView.setEnabled(false);
                holder.itemView.setClickable(false);
                holder.itemView.setOnClickListener(null);
                return;
            }

            holder.itemView.setVisibility(View.VISIBLE);
            holder.tvMaSap.setText(item.code);
            holder.tvTagKhoa.setVisibility(View.GONE);

            float d = holder.itemView.getResources().getDisplayMetrics().density;
            boolean isSelected = item.selectable
                    && selectedStallId != null
                    && selectedStallId.equalsIgnoreCase(item.stall.id);

            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(10f * d);

            if (isSelected) {
                bg.setColor(Color.parseColor("#DCFCE7"));
                bg.setStroke(Math.max(2, Math.round(2 * d)), Color.parseColor("#15803D"));
                holder.layout.setBackground(bg);
                holder.tvDot.setText("✓");
                holder.tvDot.setTextColor(Color.parseColor("#15803D"));
                holder.tvTenChuSap.setText("Đang chọn");
                holder.tvTenChuSap.setTextColor(Color.parseColor("#14532D"));
                holder.itemView.setAlpha(1f);
            } else if (item.selectable) {
                bg.setColor(Color.parseColor("#EFF6FF"));
                bg.setStroke(Math.max(1, Math.round(1.5f * d)), Color.parseColor("#2563EB"));
                holder.layout.setBackground(bg);
                holder.tvDot.setText("○");
                holder.tvDot.setTextColor(Color.parseColor("#2563EB"));
                holder.tvTenChuSap.setText("Trống");
                holder.tvTenChuSap.setTextColor(Color.parseColor("#1D4ED8"));
                holder.itemView.setAlpha(1f);
            } else {
                if (item.state == SlotState.LOCKED) {
                    bg.setColor(Color.parseColor("#FEF2F2"));
                    bg.setStroke(Math.max(1, Math.round(d)), Color.parseColor("#FCA5A5"));
                    holder.tvDot.setText("●");
                    holder.tvDot.setTextColor(Color.parseColor("#DC2626"));
                    holder.tvTenChuSap.setTextColor(Color.parseColor("#991B1B"));
                    holder.tvTagKhoa.setVisibility(View.VISIBLE);
                    GradientDrawable tagBg = new GradientDrawable();
                    tagBg.setShape(GradientDrawable.OVAL);
                    tagBg.setColor(Color.parseColor("#DC2626"));
                    holder.tvTagKhoa.setBackground(tagBg);
                } else {
                    bg.setColor(Color.parseColor("#F1F5F9"));
                    bg.setStroke(Math.max(1, Math.round(d)), Color.parseColor("#CBD5E1"));
                    holder.tvDot.setText("●");
                    holder.tvDot.setTextColor(Color.parseColor("#94A3B8"));
                    holder.tvTenChuSap.setTextColor(Color.parseColor("#64748B"));
                }
                holder.layout.setBackground(bg);
                holder.tvTenChuSap.setText(item.subtitle);
                holder.itemView.setAlpha(0.45f);
            }

            boolean canClick = interactive && item.selectable;
            holder.itemView.setEnabled(canClick);
            holder.itemView.setClickable(canClick);
            holder.itemView.setFocusable(canClick);
            holder.itemView.setOnClickListener(canClick ? v -> {
                selectedStallId = item.stall.id;
                notifyDataSetChanged();
                listener.onSlotSelected(item);
            } : null);
        }

        @Override
        public int getItemCount() {
            return cells.size();
        }

        static class SlotVH extends RecyclerView.ViewHolder {
            LinearLayout layout;
            TextView tvMaSap, tvDot, tvTenChuSap, tvTagKhoa;

            SlotVH(@NonNull View itemView) {
                super(itemView);
                layout = itemView.findViewById(R.id.layoutStallItem);
                tvMaSap = itemView.findViewById(R.id.tvMaSap);
                tvDot = itemView.findViewById(R.id.tvDotTrangThai);
                tvTenChuSap = itemView.findViewById(R.id.tvTenChuSap);
                tvTagKhoa = itemView.findViewById(R.id.tvTagKhoaSap);
            }
        }
    }

    private static class HoSoAdapter extends RecyclerView.Adapter<HoSoAdapter.HoSoViewHolder> {

        interface OnHoSoActionListener {
            void onXemChiTiet(HoSoGianHang hoSo);
            void onDuyetHoSo(HoSoGianHang hoSo);
            void onTuChoiHoSo(HoSoGianHang hoSo);
        }

        private final List<HoSoGianHang> danhSach;
        private final OnHoSoActionListener listener;
        private boolean actionEnabled = true;

        HoSoAdapter(List<HoSoGianHang> danhSach, OnHoSoActionListener listener) {
            this.danhSach = danhSach;
            this.listener = listener;
        }

        void setActionEnabled(boolean enabled) {
            this.actionEnabled = enabled;
            notifyDataSetChanged();
        }

        @NonNull
        @Override
        public HoSoViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
            View v = LayoutInflater.from(parent.getContext())
                    .inflate(R.layout.item_duyet_gian_hang, parent, false);
            return new HoSoViewHolder(v);
        }

        @Override
        public void onBindViewHolder(@NonNull HoSoViewHolder holder, int position) {
            HoSoGianHang hoSo = danhSach.get(position);
            holder.tvTieuDeSap.setText(hoSo.maHoSo + " · " + hoSo.tenGianHang + " (" + hoSo.maSap + ")");
            holder.tvTieuThuongCho.setText("Người đăng ký: " + hoSo.tenTieuThuong + " · " + hoSo.tenCho + " (" + hoSo.tenKhuVuc + ")");
            holder.tvMoTaHoSo.setText(hoSo.moTaKinhDoanh);

            holder.tvBadgeStatus.setText(layNhanTrangThaiTiengViet(hoSo.trangThai));
            if ("approved".equals(hoSo.trangThai)) {
                holder.tvBadgeStatus.setBackgroundColor(Color.parseColor("#E8F5E9"));
                holder.tvBadgeStatus.setTextColor(Color.parseColor("#2E7D32"));
            } else if ("rejected".equals(hoSo.trangThai)) {
                holder.tvBadgeStatus.setBackgroundColor(Color.parseColor("#FFEBEE"));
                holder.tvBadgeStatus.setTextColor(Color.parseColor("#C62828"));
            } else {
                holder.tvBadgeStatus.setBackgroundColor(Color.parseColor("#FFF3E0"));
                holder.tvBadgeStatus.setTextColor(Color.parseColor("#EF6C00"));
            }

            if (!TextUtils.isEmpty(hoSo.lyDoHoacGhiChu)) {
                holder.tvLyDoHoSo.setVisibility(View.VISIBLE);
                holder.tvLyDoHoSo.setText("Lý do: " + hoSo.lyDoHoacGhiChu);
            } else {
                holder.tvLyDoHoSo.setVisibility(View.GONE);
            }

            holder.btnChiTiet.setOnClickListener(v -> listener.onXemChiTiet(hoSo));

            if ("pending".equals(hoSo.trangThai)) {
                holder.btnDuyet.setVisibility(View.VISIBLE);
                holder.btnDuyet.setText(hoSo.coSanViTriSap() ? "Duyệt" : "Chọn sạp");
                holder.btnDuyet.setEnabled(actionEnabled);
                holder.btnTuChoiHoacKhoa.setVisibility(View.VISIBLE);
                holder.btnTuChoiHoacKhoa.setText("Từ chối");
                holder.btnTuChoiHoacKhoa.setEnabled(actionEnabled);
            } else {
                holder.btnDuyet.setVisibility(View.GONE);
                holder.btnTuChoiHoacKhoa.setVisibility(View.GONE);
            }

            holder.btnDuyet.setOnClickListener(v -> listener.onDuyetHoSo(hoSo));
            holder.btnTuChoiHoacKhoa.setOnClickListener(v -> listener.onTuChoiHoSo(hoSo));
        }

        @Override
        public int getItemCount() {
            return danhSach.size();
        }

        static class HoSoViewHolder extends RecyclerView.ViewHolder {
            TextView tvTieuDeSap, tvBadgeStatus, tvTieuThuongCho, tvMoTaHoSo, tvLyDoHoSo;
            Button btnChiTiet, btnDuyet, btnTuChoiHoacKhoa;

            HoSoViewHolder(@NonNull View itemView) {
                super(itemView);
                tvTieuDeSap = itemView.findViewById(R.id.tvTieuDeSap);
                tvBadgeStatus = itemView.findViewById(R.id.tvBadgeStatus);
                tvTieuThuongCho = itemView.findViewById(R.id.tvTieuThuongCho);
                tvMoTaHoSo = itemView.findViewById(R.id.tvMoTaHoSo);
                tvLyDoHoSo = itemView.findViewById(R.id.tvLyDoHoSo);
                btnChiTiet = itemView.findViewById(R.id.btnChiTiet);
                btnDuyet = itemView.findViewById(R.id.btnDuyet);
                btnTuChoiHoacKhoa = itemView.findViewById(R.id.btnTuChoiHoacKhoa);
            }
        }
    }
}
