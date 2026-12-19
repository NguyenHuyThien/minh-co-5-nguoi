package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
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
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.RadioButton;
import android.widget.RadioGroup;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import java.text.Normalizer;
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

public class KhieuNaiFragment extends Fragment {

    private RecyclerView rvKhieuNai;
    private TextView tvThongKeKhieuNai;
    private TextView tvTrongKhieuNai;
    private EditText edtTimKiemKhieuNai;
    private Button btnLocKnAll, btnLocKnPending, btnLocKnResolved;

    public static final List<KhieuNai> tatCaKhieuNai = new ArrayList<>();
    /** Cache liên kết orderId -> marketId để DonDiChoFragment cập nhật sau khi nối đơn. */
    public static final Map<String, String> orderMarketMap = new HashMap<>();

    private final List<KhieuNai> danhSachHienThi = new ArrayList<>();
    private KhieuNaiAdapter adapter;

    // "all" | "open" (pending + processing) | "closed" (resolved + rejected)
    private String trangThaiLoc = "all";
    private String tuKhoa = "";

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> apDungBoLoc();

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

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_khieu_nai, container, false);

        rvKhieuNai = view.findViewById(R.id.rvKhieuNai);
        tvThongKeKhieuNai = view.findViewById(R.id.tvThongKeKhieuNai);
        tvTrongKhieuNai = view.findViewById(R.id.tvTrongKhieuNai);
        edtTimKiemKhieuNai = view.findViewById(R.id.edtTimKiemKhieuNai);

        btnLocKnAll = view.findViewById(R.id.btnLocKnAll);
        btnLocKnPending = view.findViewById(R.id.btnLocKnPending);
        btnLocKnResolved = view.findViewById(R.id.btnLocKnResolved);

        if (btnLocKnPending != null) btnLocKnPending.setText("Cần xử lý");
        if (btnLocKnResolved != null) btnLocKnResolved.setText("Đã đóng");

        thietLapBoLocVaTimKiem();
        thietLapRecyclerView();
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
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    private void taiKhieuNai() {
        if (getContext() == null) return;

        ApiClient.get(getContext()).getComplaints(null, null, null)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Complaint>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Complaint>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Complaint>> response) {
                        if (!isAdded()) return;

                        if (response.isSuccessful() && response.body() != null) {
                            List<ApiModels.Complaint> items = response.body().data;
                            tatCaKhieuNai.clear();

                            if (items != null && !items.isEmpty()) {
                                String currentMarketName = !TextUtils.isEmpty(MarketRepository.currentMarketName)
                                        ? MarketRepository.currentMarketName : "Chợ";
                                String currentMarketId = MarketRepository.currentMarketId != null
                                        ? MarketRepository.currentMarketId : "";

                                int idx = 1;
                                for (ApiModels.Complaint c : items) {
                                    String orderId = c.orderId != null ? c.orderId.trim() : "";
                                    DonDiChoFragment.DonDiCho donKhop = timDonTheoId(orderId);

                                    String mappedMarketId = donKhop != null && !TextUtils.isEmpty(donKhop.marketId)
                                            ? donKhop.marketId
                                            : (!TextUtils.isEmpty(orderId) ? orderMarketMap.get(orderId) : null);
                                    String marketIdItem = !TextUtils.isEmpty(mappedMarketId)
                                            ? mappedMarketId : currentMarketId;
                                    String tenChoItem = donKhop != null && !TextUtils.isEmpty(donKhop.tenCho)
                                            ? donKhop.tenCho : currentMarketName;

                                    String maKn = (c.id != null && c.id.length() > 8)
                                            ? "KN-" + c.id.substring(0, 6).toUpperCase(Locale.ROOT)
                                            : "KN-" + String.format(Locale.ROOT, "%03d", idx++);
                                    String maDon = (donKhop != null && !TextUtils.isEmpty(donKhop.maDon))
                                            ? donKhop.maDon
                                            : ((!TextUtils.isEmpty(orderId) && orderId.length() > 8)
                                               ? "#" + orderId.substring(0, 8).toUpperCase(Locale.ROOT)
                                               : orderId);
                                    String noiDung = !TextUtils.isEmpty(c.content)
                                            ? c.content : (c.title != null ? c.title : "");
                                    String anhUrl = (c.images != null && !c.images.isEmpty()
                                            && c.images.get(0).imageUrl != null)
                                            ? c.images.get(0).imageUrl : "";

                                    tatCaKhieuNai.add(new KhieuNai(
                                            c.id != null ? c.id : "",
                                            maKn,
                                            orderId,
                                            maDon,
                                            marketIdItem,
                                            tenChoItem,
                                            "",
                                            !TextUtils.isEmpty(c.customerId) ? c.customerId : "Khách hàng",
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
                        } else if (response.isSuccessful()) {
                            Toast.makeText(getContext(),
                                    "Dữ liệu khiếu nại rỗng hoặc lệch cấu trúc JSON",
                                    Toast.LENGTH_SHORT).show();
                        } else {
                            Toast.makeText(getContext(),
                                    "Không tải được danh sách khiếu nại (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }
                        apDungBoLoc();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Complaint>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        Toast.makeText(getContext(),
                                "Lỗi kết nối khi tải danh sách khiếu nại",
                                Toast.LENGTH_SHORT).show();
                        apDungBoLoc();
                    }
                });
    }

    private DonDiChoFragment.DonDiCho timDonTheoId(String orderId) {
        if (TextUtils.isEmpty(orderId)) return null;
        for (DonDiChoFragment.DonDiCho don : DonDiChoFragment.tatCaDonDiCho) {
            if (orderId.equals(don.id)) return don;
        }
        return null;
    }

    private void capNhatKhiieuNaiQuaApi(KhieuNai kn, String trangThaiMoi, String adminResponse) {
        if (getContext() == null || TextUtils.isEmpty(kn.id)) return;

        ApiClient.get(getContext())
                .updateComplaintStatus(kn.id,
                        new ApiModels.UpdateComplaintStatusRequest(trangThaiMoi, adminResponse))
                .enqueue(new Callback<ApiModels.ComplaintActionResponse>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ComplaintActionResponse> call,
                                           @NonNull Response<ApiModels.ComplaintActionResponse> response) {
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
                            Toast.makeText(getContext(),
                                    kn.maKhieuNai + " -> " + layNhanTrangThaiKn(trangThaiMoi),
                                    Toast.LENGTH_SHORT).show();
                        } else {
                            Toast.makeText(getContext(),
                                    "Cập nhật khiếu nại thất bại (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ComplaintActionResponse> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        Toast.makeText(getContext(),
                                "Lỗi kết nối khi cập nhật khiếu nại",
                                Toast.LENGTH_SHORT).show();
                    }
                });
    }

    private void thietLapBoLocVaTimKiem() {
        btnLocKnAll.setOnClickListener(v -> chonTrangThai("all"));
        btnLocKnPending.setOnClickListener(v -> chonTrangThai("open"));
        btnLocKnResolved.setOnClickListener(v -> chonTrangThai("closed"));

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
        Button[] buttons = {btnLocKnAll, btnLocKnPending, btnLocKnResolved};
        String[] keys = {"all", "open", "closed"};
        for (int i = 0; i < buttons.length; i++) {
            boolean active = keys[i].equals(trangThaiLoc);
            buttons[i].setBackgroundColor(Color.parseColor(active ? "#15803D" : "#E2E8F0"));
            buttons[i].setTextColor(Color.parseColor(active ? "#FFFFFF" : "#1E293B"));
        }
    }

    private void thietLapRecyclerView() {
        adapter = new KhieuNaiAdapter(danhSachHienThi, new KhieuNaiAdapter.OnKhieuNaiActionListener() {
            @Override
            public void onXemChiTiet(KhieuNai kn) {
                hienDialogChiTiet(kn);
            }

            @Override
            public void onXacMinhTrangThai(KhieuNai kn) {
                hienDialogChonTrangThai(kn);
            }

            @Override
            public void onKetLuanXuLy(KhieuNai kn) {
                hienDialogKetLuanXuLy(kn);
            }
        });
        rvKhieuNai.setLayoutManager(new LinearLayoutManager(getContext()));
        rvKhieuNai.setAdapter(adapter);
        capNhatMauNut();
    }

    private void apDungBoLoc() {
        int tong = tatCaKhieuNai.size();
        int choXuLy = 0;
        int daGiaiQuyet = 0;
        int tuChoi = 0;

        danhSachHienThi.clear();
        for (KhieuNai kn : tatCaKhieuNai) {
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

        tvThongKeKhieuNai.setText("Tổng: " + tong
                + " • Cần xử lý: " + choXuLy
                + " • Đã giải quyết: " + daGiaiQuyet
                + " • Từ chối: " + tuChoi);

        adapter.notifyDataSetChanged();
        tvTrongKhieuNai.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
        rvKhieuNai.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private void hienDialogChiTiet(KhieuNai kn) {
        if (getContext() == null) return;
        String chiTiet = "Mã khiếu nại: " + kn.maKhieuNai
                + "\nĐơn hàng: " + (TextUtils.isEmpty(kn.maDon) ? kn.donId : kn.maDon)
                + "\nChợ: " + kn.tenCho
                + (TextUtils.isEmpty(kn.tenSap) ? "" : "\nGian hàng liên quan: " + kn.tenSap)
                + "\nKhách hàng: " + kn.tenKhachHang
                + (TextUtils.isEmpty(kn.sdtKhachHang) ? "" : " (" + kn.sdtKhachHang + ")")
                + (TextUtils.isEmpty(kn.thoiGianGui) ? "" : "\nThời gian gửi: " + kn.thoiGianGui)
                + "\nTiêu đề: " + (TextUtils.isEmpty(kn.phanLoai) ? "Chưa có tiêu đề" : kn.phanLoai)
                + "\nNội dung khiếu nại:\n" + kn.noiDung
                + (TextUtils.isEmpty(kn.anhUrl) ? "" : "\nẢnh minh chứng: " + kn.anhUrl)
                + "\nTrạng thái: " + layNhanTrangThaiKn(kn.trangThai)
                + (TextUtils.isEmpty(kn.huongXuLy) ? "" : "\nPhản hồi / Kết luận: " + kn.huongXuLy)
                + (TextUtils.isEmpty(kn.xuLyBoi) ? "" : "\nNgười xử lý: " + kn.xuLyBoi);

        AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết khiếu nại " + kn.maKhieuNai)
                .setMessage(chiTiet)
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
                    + "\nKhách hàng: " + don.tenKhachHang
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
        if ("resolved".equals(status)) return "Đã giải quyết";
        if ("rejected".equals(status)) return "Từ chối";
        if ("processing".equals(status)) return "Đang xác minh";
        return "Chờ xử lý";
    }

    private void hienDialogChonTrangThai(KhieuNai kn) {
        if (getContext() == null) return;

        float density = getResources().getDisplayMetrics().density;
        int padH = Math.round(22 * density);
        int padTop = Math.round(8 * density);

        LinearLayout container = new LinearLayout(getContext());
        container.setOrientation(LinearLayout.VERTICAL);
        container.setPadding(padH, padTop, padH, 0);

        TextView tvMoTa = new TextView(getContext());
        tvMoTa.setText("Chờ xử lý: chưa đối chiếu • Đang xác minh: đang làm việc với sạp/người đi chợ.");
        tvMoTa.setTextSize(12.5f);
        tvMoTa.setTextColor(Color.parseColor("#64748B"));
        tvMoTa.setPadding(0, 0, 0, Math.round(10 * density));
        container.addView(tvMoTa);

        RadioGroup radioGroup = new RadioGroup(getContext());
        radioGroup.setOrientation(RadioGroup.VERTICAL);

        RadioButton rbPending = new RadioButton(getContext());
        rbPending.setText("Chờ xử lý");
        rbPending.setTextSize(15f);
        rbPending.setPadding(Math.round(6 * density), Math.round(8 * density), 0, Math.round(8 * density));

        RadioButton rbProcessing = new RadioButton(getContext());
        rbProcessing.setText("Đang xác minh");
        rbProcessing.setTextSize(15f);
        rbProcessing.setPadding(Math.round(6 * density), Math.round(8 * density), 0, Math.round(8 * density));

        radioGroup.addView(rbPending);
        radioGroup.addView(rbProcessing);
        container.addView(radioGroup);

        boolean dangXacMinh = "processing".equals(kn.trangThai);
        if (dangXacMinh) {
            rbProcessing.setChecked(true);
        } else {
            rbPending.setChecked(true);
        }

        final String[] trangThaiChon = {dangXacMinh ? "processing" : "pending"};

        AlertDialog dialog = new AlertDialog.Builder(getContext())
                .setTitle("Xác minh • " + kn.maKhieuNai)
                .setView(container)
                .setPositiveButton("Lưu", (d, which) ->
                        capNhatKhiieuNaiQuaApi(kn, trangThaiChon[0], kn.huongXuLy))
                .setNegativeButton("Hủy", null)
                .create();

        dialog.setOnShowListener(d -> {
            Button btnSave = dialog.getButton(AlertDialog.BUTTON_POSITIVE);
            if (btnSave != null) {
                btnSave.setEnabled(false);
            }
            radioGroup.setOnCheckedChangeListener((group, checkedId) -> {
                String moi = (checkedId == rbProcessing.getId()) ? "processing" : "pending";
                trangThaiChon[0] = moi;
                if (btnSave != null) {
                    btnSave.setEnabled(!moi.equals(kn.trangThai));
                }
            });
        });

        dialog.show();
    }

    private void hienDialogKetLuanXuLy(KhieuNai kn) {
        if (getContext() == null) return;

        float density = getResources().getDisplayMetrics().density;
        int padH = Math.round(20 * density);
        int padV = Math.round(12 * density);
        int gap = Math.round(8 * density);

        LinearLayout layout = new LinearLayout(getContext());
        layout.setOrientation(LinearLayout.VERTICAL);
        layout.setPadding(padH, padV, padH, Math.round(4 * density));

        String[] goiYResolved = {
                "Hoàn tiền 100%",
                "Giao bù / Đổi món",
                "Nhắc nhở sạp",
                "Nhắc người đi chợ"
        };
        String[] goiYRejected = {
                "Không đủ minh chứng",
                "Đơn đã giao đúng hẹn",
                "Khiếu nại trùng / sai đơn"
        };

        TextView tvChonHuong = new TextView(getContext());
        tvChonHuong.setText("Chọn hướng kết luận");
        tvChonHuong.setTextSize(12.5f);
        tvChonHuong.setTextColor(Color.parseColor("#64748B"));
        layout.addView(tvChonHuong);

        LinearLayout modeRow = new LinearLayout(getContext());
        modeRow.setOrientation(LinearLayout.HORIZONTAL);
        modeRow.setPadding(0, Math.round(6 * density), 0, Math.round(12 * density));

        Button btnModeResolved = new Button(getContext());
        btnModeResolved.setText("Giải quyết");
        btnModeResolved.setAllCaps(false);
        btnModeResolved.setTextSize(13f);

        Button btnModeRejected = new Button(getContext());
        btnModeRejected.setText("Từ chối");
        btnModeRejected.setAllCaps(false);
        btnModeRejected.setTextSize(13f);

        LinearLayout.LayoutParams modeLpLeft = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        modeLpLeft.setMarginEnd(gap);
        btnModeResolved.setLayoutParams(modeLpLeft);

        LinearLayout.LayoutParams modeLpRight = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        btnModeRejected.setLayoutParams(modeLpRight);

        modeRow.addView(btnModeResolved);
        modeRow.addView(btnModeRejected);
        layout.addView(modeRow);

        LinearLayout panelChiTiet = new LinearLayout(getContext());
        panelChiTiet.setOrientation(LinearLayout.VERTICAL);
        panelChiTiet.setVisibility(View.GONE);

        TextView tvLabelGoiY = new TextView(getContext());
        tvLabelGoiY.setTextSize(12.5f);
        panelChiTiet.addView(tvLabelGoiY);

        HorizontalScrollView hsvResolved = taoHangGoiY(goiYResolved, density, gap, "#DCFCE7", "#15803D");
        HorizontalScrollView hsvRejected = taoHangGoiY(goiYRejected, density, gap, "#FEE2E2", "#B91C1C");
        panelChiTiet.addView(hsvResolved);
        panelChiTiet.addView(hsvRejected);

        EditText edtNoiDung = new EditText(getContext());
        edtNoiDung.setMinLines(2);
        edtNoiDung.setMaxLines(4);
        edtNoiDung.setTextSize(14f);
        panelChiTiet.addView(edtNoiDung);

        layout.addView(panelChiTiet);

        final String[] draftResolved = {"resolved".equals(kn.trangThai) ? kn.huongXuLy : ""};
        final String[] draftRejected = {"rejected".equals(kn.trangThai) ? kn.huongXuLy : ""};
        final String[] selectedMode = {
                "rejected".equals(kn.trangThai) ? "rejected"
                        : ("resolved".equals(kn.trangThai) ? "resolved" : "")
        };

        ganClickChip(hsvResolved, edtNoiDung, draftResolved);
        ganClickChip(hsvRejected, edtNoiDung, draftRejected);

        AlertDialog dialog = new AlertDialog.Builder(getContext())
                .setTitle("Kết luận • " + kn.maKhieuNai)
                .setView(layout)
                .setPositiveButton("Xác nhận", null)
                .setNegativeButton("Hủy", null)
                .create();

        Runnable capNhatGiaoDienCheo = () -> {
            boolean isResolved = "resolved".equals(selectedMode[0]);
            boolean isRejected = "rejected".equals(selectedMode[0]);
            boolean daChon = isResolved || isRejected;

            btnModeResolved.setBackgroundColor(Color.parseColor(isResolved ? "#15803D" : "#E2E8F0"));
            btnModeResolved.setTextColor(Color.parseColor(isResolved ? "#FFFFFF" : "#1E293B"));

            btnModeRejected.setBackgroundColor(Color.parseColor(isRejected ? "#B91C1C" : "#E2E8F0"));
            btnModeRejected.setTextColor(Color.parseColor(isRejected ? "#FFFFFF" : "#1E293B"));

            panelChiTiet.setVisibility(daChon ? View.VISIBLE : View.GONE);
            if (!daChon) return;

            hsvResolved.setVisibility(isResolved ? View.VISIBLE : View.GONE);
            hsvRejected.setVisibility(isRejected ? View.VISIBLE : View.GONE);

            if (isResolved) {
                tvLabelGoiY.setText("Hướng giải quyết");
                tvLabelGoiY.setTextColor(Color.parseColor("#15803D"));
                edtNoiDung.setHint("VD: Hoàn tiền 100%, giao bù...");
                edtNoiDung.setText(draftResolved[0]);
            } else {
                tvLabelGoiY.setText("Lý do từ chối");
                tvLabelGoiY.setTextColor(Color.parseColor("#B91C1C"));
                edtNoiDung.setHint("VD: Không đủ minh chứng, sai đơn...");
                edtNoiDung.setText(draftRejected[0]);
            }
            edtNoiDung.setSelection(edtNoiDung.getText().length());
            edtNoiDung.setError(null);

            Button btnOk = dialog.getButton(AlertDialog.BUTTON_POSITIVE);
            if (btnOk != null) {
                btnOk.setEnabled(true);
                btnOk.setText(isResolved ? "Giải quyết" : "Từ chối");
                btnOk.setTextColor(Color.parseColor(isResolved ? "#15803D" : "#B91C1C"));
            }
        };

        edtNoiDung.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {
                String val = s == null ? "" : s.toString();
                if ("resolved".equals(selectedMode[0])) draftResolved[0] = val;
                else if ("rejected".equals(selectedMode[0])) draftRejected[0] = val;
            }

            @Override
            public void afterTextChanged(Editable s) {}
        });

        btnModeResolved.setOnClickListener(v -> {
            selectedMode[0] = "resolved";
            capNhatGiaoDienCheo.run();
        });

        btnModeRejected.setOnClickListener(v -> {
            selectedMode[0] = "rejected";
            capNhatGiaoDienCheo.run();
        });

        dialog.setOnShowListener(d -> {
            Button btnOk = dialog.getButton(AlertDialog.BUTTON_POSITIVE);
            if (TextUtils.isEmpty(selectedMode[0])) {
                btnOk.setEnabled(false);
            }
            capNhatGiaoDienCheo.run();

            btnOk.setOnClickListener(v -> {
                if (TextUtils.isEmpty(selectedMode[0])) {
                    Toast.makeText(getContext(), "Vui lòng chọn Giải quyết hoặc Từ chối", Toast.LENGTH_SHORT).show();
                    return;
                }
                String noiDung = edtNoiDung.getText().toString().trim();
                if (TextUtils.isEmpty(noiDung)) {
                    edtNoiDung.setError("resolved".equals(selectedMode[0])
                            ? "Vui lòng nhập hướng giải quyết"
                            : "Vui lòng nhập lý do từ chối");
                    edtNoiDung.requestFocus();
                    return;
                }
                capNhatKhiieuNaiQuaApi(kn, selectedMode[0], noiDung);
                dialog.dismiss();
            });
        });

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

    private HorizontalScrollView taoHangGoiY(String[] items,
                                             float density,
                                             int gap,
                                             String bgHex,
                                             String textHex) {
        HorizontalScrollView hsv = new HorizontalScrollView(getContext());
        hsv.setHorizontalScrollBarEnabled(false);
        hsv.setPadding(0, Math.round(6 * density), 0, Math.round(8 * density));

        LinearLayout row = new LinearLayout(getContext());
        row.setOrientation(LinearLayout.HORIZONTAL);

        for (int i = 0; i < items.length; i++) {
            String label = items[i];
            TextView chip = new TextView(getContext());
            chip.setText(label);
            chip.setTextSize(12.5f);
            chip.setAllCaps(false);
            chip.setBackgroundColor(Color.parseColor(bgHex));
            chip.setTextColor(Color.parseColor(textHex));
            chip.setPadding(
                    Math.round(12 * density),
                    Math.round(6 * density),
                    Math.round(12 * density),
                    Math.round(6 * density)
            );

            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
            );
            if (i < items.length - 1) {
                lp.setMarginEnd(gap);
            }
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
            void onXacMinhTrangThai(KhieuNai kn);
            void onKetLuanXuLy(KhieuNai kn);
        }

        private final List<KhieuNai> danhSach;
        private final OnKhieuNaiActionListener listener;

        KhieuNaiAdapter(List<KhieuNai> danhSach, OnKhieuNaiActionListener listener) {
            this.danhSach = danhSach;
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
            boolean isResolved = "resolved".equals(kn.trangThai);
            boolean isRejected = "rejected".equals(kn.trangThai);
            boolean isProcessing = "processing".equals(kn.trangThai);
            boolean daDong = isResolved || isRejected;

            holder.tvMaKhieuNai.setText(kn.maKhieuNai
                    + (TextUtils.isEmpty(kn.maDon) ? "" : " · Đơn " + kn.maDon));

            holder.tvBadgeTrangThaiKn.setText(layNhanTrangThaiKn(kn.trangThai));
            if (isResolved) {
                holder.tvBadgeTrangThaiKn.setBackgroundColor(Color.parseColor("#DCFCE7"));
                holder.tvBadgeTrangThaiKn.setTextColor(Color.parseColor("#15803D"));
            } else if (isRejected) {
                holder.tvBadgeTrangThaiKn.setBackgroundColor(Color.parseColor("#FEE2E2"));
                holder.tvBadgeTrangThaiKn.setTextColor(Color.parseColor("#B91C1C"));
            } else if (isProcessing) {
                holder.tvBadgeTrangThaiKn.setBackgroundColor(Color.parseColor("#E0F2FE"));
                holder.tvBadgeTrangThaiKn.setTextColor(Color.parseColor("#0369A1"));
            } else {
                holder.tvBadgeTrangThaiKn.setBackgroundColor(Color.parseColor("#FEF3C7"));
                holder.tvBadgeTrangThaiKn.setTextColor(Color.parseColor("#B45309"));
            }

            holder.tvPhanLoaiKhieuNai.setText("Tiêu đề: "
                    + (TextUtils.isEmpty(kn.phanLoai) ? "Chưa có tiêu đề" : kn.phanLoai));

            String lienQuan = "Khách: " + kn.tenKhachHang
                    + (TextUtils.isEmpty(kn.tenSap) ? "" : " • Sạp: " + kn.tenSap);
            holder.tvThongTinLienQuanKn.setText(lienQuan);
            holder.tvNoiDungKhieuNai.setText("Nội dung: " + kn.noiDung);

            if (!TextUtils.isEmpty(kn.huongXuLy)) {
                holder.tvHuongXuLyKn.setVisibility(View.VISIBLE);
                String prefix = isRejected ? "Lý do từ chối: " : "Kết luận: ";
                holder.tvHuongXuLyKn.setText(prefix + kn.huongXuLy);
            } else {
                holder.tvHuongXuLyKn.setVisibility(View.GONE);
            }

            holder.btnPhanLoaiKn.setText("Xác minh");
            holder.btnPhanLoaiKn.setVisibility(daDong ? View.GONE : View.VISIBLE);
            holder.btnXuLyDongKn.setText(daDong ? "Sửa kết luận" : "Kết luận");

            holder.btnChiTietKn.setOnClickListener(v -> listener.onXemChiTiet(kn));
            holder.btnPhanLoaiKn.setOnClickListener(v -> listener.onXacMinhTrangThai(kn));
            holder.btnXuLyDongKn.setOnClickListener(v -> listener.onKetLuanXuLy(kn));
        }

        @Override
        public int getItemCount() {
            return danhSach.size();
        }

        static class KnViewHolder extends RecyclerView.ViewHolder {
            TextView tvMaKhieuNai, tvBadgeTrangThaiKn, tvPhanLoaiKhieuNai,
                    tvThongTinLienQuanKn, tvNoiDungKhieuNai, tvHuongXuLyKn;
            Button btnChiTietKn, btnPhanLoaiKn, btnXuLyDongKn;

            KnViewHolder(@NonNull View itemView) {
                super(itemView);
                tvMaKhieuNai = itemView.findViewById(R.id.tvMaKhieuNai);
                tvBadgeTrangThaiKn = itemView.findViewById(R.id.tvBadgeTrangThaiKn);
                tvPhanLoaiKhieuNai = itemView.findViewById(R.id.tvPhanLoaiKhieuNai);
                tvThongTinLienQuanKn = itemView.findViewById(R.id.tvThongTinLienQuanKn);
                tvNoiDungKhieuNai = itemView.findViewById(R.id.tvNoiDungKhieuNai);
                tvHuongXuLyKn = itemView.findViewById(R.id.tvHuongXuLyKn);
                btnChiTietKn = itemView.findViewById(R.id.btnChiTietKn);
                btnPhanLoaiKn = itemView.findViewById(R.id.btnPhanLoaiKn);
                btnXuLyDongKn = itemView.findViewById(R.id.btnXuLyDongKn);
            }
        }
    }
}