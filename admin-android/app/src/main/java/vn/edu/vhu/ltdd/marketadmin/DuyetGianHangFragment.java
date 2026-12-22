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
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.google.android.material.card.MaterialCardView;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.R;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class DuyetGianHangFragment extends Fragment {

    private static final String ARG_INITIAL_FILTER = "INITIAL_FILTER";

    private RecyclerView rvDuyetGianHang;
    private TextView tvThongKeHoSo;
    private TextView tvTrongHoSo;
    private EditText edtTimKiemHoSo;
    private Button btnLocAll, btnLocApproved, btnLocRejected, btnLocLocked;
    private MaterialCardView btnLocPending;
    private TextView tvLabelPending;
    private MaterialCardView cardTagPending;
    private TextView tvTagPending;

    private final List<vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang> tatCaHoSo = new ArrayList<>();
    private final List<vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang> danhSachHienThi = new ArrayList<>();
    private vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoAdapter adapter;

    private String trangThaiDangLoc = "pending";
    private String tuKhoaTimKiem = "";

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuTheoCho(marketId);

    public static vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment newInstance(String initialFilter) {
        vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment fragment = new vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment();
        Bundle args = new Bundle();
        args.putString(ARG_INITIAL_FILTER, initialFilter != null ? initialFilter : "pending");
        fragment.setArguments(args);
        return fragment;
    }

    public static class HoSoGianHang {
        public final String maDinhDanh;
        public final String maHoSo;
        public final String maSap;
        public final String tenGianHang;
        public final String tenTieuThuong;
        public final String soDienThoai;
        public final String tenCho;
        public final String tenKhuVuc;
        public final String moTaKinhDoanh;
        public String trangThai;
        public String lyDoHoacGhiChu;

        public HoSoGianHang(String maDinhDanh, String maHoSo, String maSap, String tenGianHang,
                            String tenTieuThuong, String soDienThoai, String tenCho, String tenKhuVuc,
                            String moTaKinhDoanh, String trangThai, String lyDoHoacGhiChu) {
            this.maDinhDanh = maDinhDanh;
            this.maHoSo = maHoSo;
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
    }

    private static String layNhanTrangThaiTiengViet(String trangThai) {
        if ("approved".equals(trangThai)) return "Đã duyệt";
        if ("rejected".equals(trangThai)) return "Từ chối";
        if ("locked".equals(trangThai)) return "Đã khóa";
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
        btnLocLocked = view.findViewById(R.id.btnLocLocked);

        if (tvLabelPending != null) tvLabelPending.setText("Chờ duyệt");
        btnLocApproved.setText("Đã duyệt");
        btnLocRejected.setText("Từ chối");
        btnLocLocked.setText("Đã khóa");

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
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    private void taiDuLieuTheoCho(String marketId) {
        tatCaHoSo.clear();
        apDungBoLoc();

        if (getContext() == null || marketId == null || marketId.trim().isEmpty()) {
            return;
        }

        String targetMarketId = marketId.trim();

        ApiClient.get(getContext()).getAreasByMarket(targetMarketId)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Area>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Area>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Area>> response) {
                        if (!isAdded()) return;
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            MarketRepository.capNhatDanhSachKhuVuc(response.body().data);
                        }
                        taiDanhSachStall(targetMarketId);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Area>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        taiDanhSachStall(targetMarketId);
                    }
                });
    }

    private void taiDanhSachStall(String targetMarketId) {
        if (getContext() == null) return;

        ApiClient.get(getContext()).getStalls(targetMarketId, null, null)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Stall>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                        if (!isAdded()) return;

                        tatCaHoSo.clear();
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            String tenChoHienTai = (MarketRepository.currentMarketName != null
                                    && !MarketRepository.currentMarketName.trim().isEmpty())
                                    ? MarketRepository.currentMarketName.trim()
                                    : targetMarketId;

                            int index = 1;
                            for (ApiModels.Stall st : response.body().data) {
                                String itemMarketId = st.marketId != null ? st.marketId.trim() : "";
                                if (!targetMarketId.equals(itemMarketId)) {
                                    continue;
                                }

                                String ownerId = st.ownerId != null ? st.ownerId.trim() : "";
                                String ownerName = st.ownerName != null ? st.ownerName.trim() : "";
                                String trangThai = chuanHoaTrangThaiHoSo(st.status);

                                boolean coThongTinDangKy = !ownerId.isEmpty() || !ownerName.isEmpty();
                                if (!coThongTinDangKy && trangThai == null) {
                                    continue;
                                }
                                if (trangThai == null) {
                                    trangThai = "pending";
                                }

                                String id = st.id != null ? st.id.trim() : "";
                                String maSap = (st.stallCode != null && !st.stallCode.trim().isEmpty())
                                        ? st.stallCode.trim()
                                        : id;
                                String maHoSo = "HS-" + String.format(Locale.ROOT, "%03d", index++);
                                String tenGianHang = (st.name != null && !st.name.trim().isEmpty())
                                        ? st.name.trim()
                                        : "Gian hàng chưa đặt tên";
                                String tenTieuThuong = !ownerName.isEmpty()
                                        ? ownerName
                                        : (!ownerId.isEmpty() ? ownerId : "Chưa có tiểu thương đăng ký");
                                String soDienThoai = st.contactPhone != null ? st.contactPhone.trim() : "";
                                String tenKhuVuc = MarketRepository.layTenKhuVuc(st.areaId);
                                String moTa = (st.description != null && !st.description.trim().isEmpty())
                                        ? st.description.trim()
                                        : "Không có mô tả kinh doanh";
                                String lyDo = st.rejectionReason != null ? st.rejectionReason.trim() : "";

                                tatCaHoSo.add(new vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang(
                                        id,
                                        maHoSo,
                                        maSap,
                                        tenGianHang,
                                        tenTieuThuong,
                                        soDienThoai,
                                        tenChoHienTai,
                                        tenKhuVuc,
                                        moTa,
                                        trangThai,
                                        lyDo
                                ));
                            }
                        } else if (!response.isSuccessful()) {
                            Toast.makeText(getContext(),
                                    "Không tải được danh sách hồ sơ gian hàng (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }
                        apDungBoLoc();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        Toast.makeText(getContext(),
                                "Lỗi kết nối khi tải danh sách hồ sơ gian hàng",
                                Toast.LENGTH_SHORT).show();
                        apDungBoLoc();
                    }
                });
    }

    @Nullable
    private String chuanHoaTrangThaiHoSo(String status) {
        if (status == null) return null;
        switch (status.trim().toLowerCase(Locale.ROOT)) {
            case "approved":
            case "active":
                return "approved";
            case "rejected":
                return "rejected";
            case "locked":
                return "locked";
            case "pending":
                return "pending";
            default:
                return null;
        }
    }

    private void capNhatTrangThaiQuaApi(vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo, String trangThaiMoi, String lyDo) {
        if (getContext() == null || TextUtils.isEmpty(hoSo.maDinhDanh)) {
            Toast.makeText(getContext(), "Thiếu mã định danh gian hàng", Toast.LENGTH_SHORT).show();
            return;
        }

        Map<String, String> body = new HashMap<>();
        body.put("status", trangThaiMoi);
        if (!TextUtils.isEmpty(lyDo)) {
            body.put("rejection_reason", lyDo);
        }

        ApiClient.get(getContext()).updateStallStatus(hoSo.maDinhDanh, body)
                .enqueue(new Callback<ApiModels.ItemResponse<ApiModels.Stall>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ItemResponse<ApiModels.Stall>> response) {
                        if (!isAdded()) return;
                        if (response.isSuccessful()) {
                            Toast.makeText(getContext(),
                                    "Đã cập nhật " + layNhanTrangThaiTiengViet(trangThaiMoi) + " cho " + hoSo.maHoSo,
                                    Toast.LENGTH_SHORT).show();
                            taiDuLieuTheoCho(MarketRepository.currentMarketId);
                        } else {
                            Toast.makeText(getContext(),
                                    "Cập nhật hồ sơ thất bại (" + response.code() + ")",
                                    Toast.LENGTH_SHORT).show();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        Toast.makeText(getContext(),
                                "Lỗi kết nối khi cập nhật hồ sơ",
                                Toast.LENGTH_SHORT).show();
                    }
                });
    }

    private void thietLapBoLocVaTimKiem() {
        btnLocAll.setOnClickListener(v -> chonTrangThaiLoc("all"));
        if (btnLocPending != null) {
            btnLocPending.setOnClickListener(v -> chonTrangThaiLoc("pending"));
        }
        btnLocApproved.setOnClickListener(v -> chonTrangThaiLoc("approved"));
        btnLocRejected.setOnClickListener(v -> chonTrangThaiLoc("rejected"));
        btnLocLocked.setOnClickListener(v -> chonTrangThaiLoc("locked"));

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
        Button[] buttons = {btnLocAll, btnLocApproved, btnLocRejected, btnLocLocked};
        String[] statuses = {"all", "approved", "rejected", "locked"};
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
        if (tvTagPending == null) return;
        tvTagPending.setText(String.valueOf(Math.max(soChoDuyet, 0)));
        boolean coViec = soChoDuyet > 0;
        if (cardTagPending != null && isAdded()) {
            cardTagPending.setCardBackgroundColor(Color.parseColor(coViec ? "#DC2626" : "#FFFFFF"));
            cardTagPending.setStrokeColor(Color.parseColor(coViec ? "#DC2626" : "#E2E8F0"));
            cardTagPending.setStrokeWidth((int) (1 * getResources().getDisplayMetrics().density));
        }
        tvTagPending.setTextColor(Color.parseColor(coViec ? "#FFFFFF" : "#64748B"));
    }

    private void thietLapRecyclerView() {
        adapter = new vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoAdapter(danhSachHienThi, new vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoAdapter.OnHoSoActionListener() {
            @Override
            public void onXemChiTiet(vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo) {
                hienDialogChiTiet(hoSo);
            }

            @Override
            public void onDuyetHoSo(vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo) {
                if ("pending".equals(hoSo.trangThai)) {
                    xacNhanDuyetHoSo(hoSo);
                }
            }

            @Override
            public void onTuChoiHoSo(vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo) {
                if ("pending".equals(hoSo.trangThai)) {
                    hienDialogNhapLyDoTuChoi(hoSo);
                }
            }
        });
        rvDuyetGianHang.setLayoutManager(new LinearLayoutManager(getContext()));
        rvDuyetGianHang.setAdapter(adapter);
        capNhatMauNutLoc();
    }

    private void apDungBoLoc() {
        int soChoDuyet = 0;
        int soDaDuyet = 0;
        for (vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo : tatCaHoSo) {
            if ("pending".equals(hoSo.trangThai)) soChoDuyet++;
            if ("approved".equals(hoSo.trangThai)) soDaDuyet++;
        }
        tvThongKeHoSo.setText("Tổng: " + tatCaHoSo.size()
                + " · Chờ duyệt: " + soChoDuyet
                + " · Đã duyệt: " + soDaDuyet);
        capNhatTagChoDuyet(soChoDuyet);

        danhSachHienThi.clear();
        for (vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo : tatCaHoSo) {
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
        tvTrongHoSo.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
        rvDuyetGianHang.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private void hienDialogChiTiet(vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo) {
        if (getContext() == null) return;
        String thongTinSdt = TextUtils.isEmpty(hoSo.soDienThoai) ? "" : " (" + hoSo.soDienThoai + ")";
        String chiTiet = "Mã hồ sơ: " + hoSo.maHoSo
                + "\nMã sạp đăng ký: " + hoSo.maSap
                + "\nTên gian hàng: " + hoSo.tenGianHang
                + "\nChủ sạp: " + hoSo.tenTieuThuong + thongTinSdt
                + "\nChợ & Khu vực: " + hoSo.tenCho + " · " + hoSo.tenKhuVuc
                + "\nMô tả kinh doanh: " + hoSo.moTaKinhDoanh
                + "\nTrạng thái hiện tại: " + layNhanTrangThaiTiengViet(hoSo.trangThai)
                + (TextUtils.isEmpty(hoSo.lyDoHoacGhiChu) ? "" : "\nLý do: " + hoSo.lyDoHoacGhiChu);

        new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết hồ sơ " + hoSo.maHoSo)
                .setMessage(chiTiet)
                .setPositiveButton("Đóng", null)
                .show();
    }

    private void xacNhanDuyetHoSo(vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo) {
        if (getContext() == null) return;

        new AlertDialog.Builder(getContext())
                .setTitle("Duyệt hồ sơ " + hoSo.maHoSo + "?")
                .setMessage(hoSo.tenGianHang + " · Sạp " + hoSo.maSap + " (" + hoSo.tenCho + ")")
                .setPositiveButton("Duyệt", (dialog, which) -> capNhatTrangThaiQuaApi(hoSo, "approved", ""))
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void hienDialogNhapLyDoTuChoi(vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo) {
        if (getContext() == null) return;
        EditText edtLyDo = new EditText(getContext());
        edtLyDo.setHint("Nhập lý do từ chối hồ sơ (bắt buộc)");
        if (!TextUtils.isEmpty(hoSo.lyDoHoacGhiChu)) {
            edtLyDo.setText(hoSo.lyDoHoacGhiChu);
        }

        new AlertDialog.Builder(getContext())
                .setTitle("Từ chối hồ sơ · " + hoSo.maHoSo)
                .setView(edtLyDo)
                .setPositiveButton("Xác nhận từ chối", (dialog, which) -> {
                    String lyDo = edtLyDo.getText().toString().trim();
                    if (TextUtils.isEmpty(lyDo)) {
                        Toast.makeText(getContext(), "Vui lòng nhập lý do từ chối", Toast.LENGTH_SHORT).show();
                        return;
                    }
                    capNhatTrangThaiQuaApi(hoSo, "rejected", lyDo);
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private static class HoSoAdapter extends RecyclerView.Adapter<vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoAdapter.HoSoViewHolder> {

        interface OnHoSoActionListener {
            void onXemChiTiet(vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo);
            void onDuyetHoSo(vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo);
            void onTuChoiHoSo(vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo);
        }

        private final List<vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang> danhSach;
        private final vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoAdapter.OnHoSoActionListener listener;

        HoSoAdapter(List<vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang> danhSach, vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoAdapter.OnHoSoActionListener listener) {
            this.danhSach = danhSach;
            this.listener = listener;
        }

        @NonNull
        @Override
        public vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoAdapter.HoSoViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
            View v = LayoutInflater.from(parent.getContext())
                    .inflate(R.layout.item_duyet_gian_hang, parent, false);
            return new vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoAdapter.HoSoViewHolder(v);
        }

        @Override
        public void onBindViewHolder(@NonNull vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoAdapter.HoSoViewHolder holder, int position) {
            vn.edu.vhu.ltdd.marketadmin.DuyetGianHangFragment.HoSoGianHang hoSo = danhSach.get(position);
            holder.tvTieuDeSap.setText(hoSo.maHoSo + " · " + hoSo.tenGianHang + " (" + hoSo.maSap + ")");
            holder.tvTieuThuongCho.setText("Chủ sạp: " + hoSo.tenTieuThuong + " · " + hoSo.tenCho + " (" + hoSo.tenKhuVuc + ")");
            holder.tvMoTaHoSo.setText(hoSo.moTaKinhDoanh);

            holder.tvBadgeStatus.setText(layNhanTrangThaiTiengViet(hoSo.trangThai));
            if ("approved".equals(hoSo.trangThai)) {
                holder.tvBadgeStatus.setBackgroundColor(Color.parseColor("#E8F5E9"));
                holder.tvBadgeStatus.setTextColor(Color.parseColor("#2E7D32"));
            } else if ("rejected".equals(hoSo.trangThai)) {
                holder.tvBadgeStatus.setBackgroundColor(Color.parseColor("#FFEBEE"));
                holder.tvBadgeStatus.setTextColor(Color.parseColor("#C62828"));
            } else if ("locked".equals(hoSo.trangThai)) {
                holder.tvBadgeStatus.setBackgroundColor(Color.parseColor("#ECEFF1"));
                holder.tvBadgeStatus.setTextColor(Color.parseColor("#37474F"));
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
                holder.btnDuyet.setText("Duyệt");
                holder.btnTuChoiHoacKhoa.setVisibility(View.VISIBLE);
                holder.btnTuChoiHoacKhoa.setText("Từ chối");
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
