package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.os.Bundle;
import android.text.TextUtils;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.GridLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import java.io.IOException;
import java.text.Normalizer;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

import okhttp3.ResponseBody;
import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.adapter.SapHangAdapter;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;
import vn.edu.vhu.ltdd.marketadmin.model.SapHang;

public class SoDoChoFragment extends Fragment {

    private RecyclerView rvSoDoSap;
    private SapHangAdapter adapter;
    private Spinner spChonKhuVuc;
    private TextView tvBadgeKiemDuyetCho;

    private String khuVucHienTai = "Tất cả";
    private boolean dangCapNhatSpinner = false;

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuSapTheoCho(marketId);

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_so_do_cho, container, false);

        MarketRepository.khoiTaoDuLieu();

        View cardMoKiemDuyet = view.findViewById(R.id.cardMoKiemDuyet);
        tvBadgeKiemDuyetCho = view.findViewById(R.id.tvBadgeKiemDuyetCho);
        spChonKhuVuc = view.findViewById(R.id.spChonKhuVuc);
        rvSoDoSap = view.findViewById(R.id.rvSoDoSap);

        rvSoDoSap.setLayoutManager(new GridLayoutManager(getContext(), 4));
        adapter = new SapHangAdapter(
                new ArrayList<>(),
                this::hienDialogChiTietSap,
                SapHangAdapter.MODE_GRID
        );
        rvSoDoSap.setAdapter(adapter);

        if (cardMoKiemDuyet != null) {
            cardMoKiemDuyet.setOnClickListener(v -> {
                if (getActivity() instanceof MainActivity) {
                    ((MainActivity) getActivity()).moFragmentCon(
                            KiemDuyetFragment.newInstance(0),
                            "Kiểm duyệt"
                    );
                }
            });
        }

        capNhatSpinnerKhuVuc();
        locVaHienThiDanhSach();
        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        taiDuLieuSapTheoCho(MarketRepository.currentMarketId);
    }

    @Override
    public void onStop() {
        super.onStop();
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    @Override
    public void onResume() {
        super.onResume();
        capNhatSpinnerKhuVuc();
        locVaHienThiDanhSach();
    }

    private void capNhatSpinnerKhuVuc() {
        if (getContext() == null || spChonKhuVuc == null) return;

        Set<String> khuVucSet = new LinkedHashSet<>();
        khuVucSet.add("Tất cả");

        for (SapHang s : MarketRepository.dsSap) {
            if (s != null && !TextUtils.isEmpty(s.khuVuc)) {
                khuVucSet.add(s.khuVuc.trim());
            }
        }

        List<String> dsKhuVuc = new ArrayList<>(khuVucSet);
        ArrayAdapter<String> spinnerAdapter = new ArrayAdapter<>(
                getContext(),
                android.R.layout.simple_spinner_item,
                dsKhuVuc
        );
        spinnerAdapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item);

        dangCapNhatSpinner = true;
        spChonKhuVuc.setAdapter(spinnerAdapter);
        int idx = dsKhuVuc.indexOf(khuVucHienTai);
        spChonKhuVuc.setSelection(Math.max(idx, 0), false);
        dangCapNhatSpinner = false;

        spChonKhuVuc.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
            @Override
            public void onItemSelected(AdapterView<?> parent, View v, int position, long id) {
                if (dangCapNhatSpinner || position < 0 || position >= dsKhuVuc.size()) return;
                khuVucHienTai = dsKhuVuc.get(position);
                locVaHienThiDanhSach();
            }

            @Override
            public void onNothingSelected(AdapterView<?> parent) {}
        });
    }

    private void locVaHienThiDanhSach() {
        List<SapHang> ketQua = new ArrayList<>();
        int demChoDuyet = 0;

        for (SapHang sap : MarketRepository.dsSap) {
            if (sap == null) continue;
            if (sap.trangThai == 1) {
                demChoDuyet++;
            }
            if ("Tất cả".equals(khuVucHienTai)
                    || boDauTiengViet(sap.khuVuc).equals(boDauTiengViet(khuVucHienTai))) {
                ketQua.add(sap);
            }
        }

        if (tvBadgeKiemDuyetCho != null) {
            tvBadgeKiemDuyetCho.setText(demChoDuyet + " chờ duyệt");
        }

        adapter.setData(ketQua);
    }

    private void hienDialogChiTietSap(SapHang sap) {
        if (getContext() == null) return;

        String tenTrangThai;
        if (sap.trangThai == 2) tenTrangThai = "Đã duyệt / Đang hoạt động";
        else if (sap.trangThai == 1) tenTrangThai = "Đang có hồ sơ chờ duyệt";
        else if (sap.trangThai == -1) tenTrangThai = "Hồ sơ bị từ chối";
        else if (sap.trangThai == -2) tenTrangThai = "Đang tạm khóa";
        else tenTrangThai = "Sạp trống";

        StringBuilder thongTin = new StringBuilder();
        thongTin.append("Khu vực: ").append(sap.khuVuc).append("\n");
        if (!TextUtils.isEmpty(sap.toaDoX) || !TextUtils.isEmpty(sap.toaDoY)) {
            thongTin.append("Vị trí sơ đồ (X, Y): ")
                    .append(!TextUtils.isEmpty(sap.toaDoX) ? sap.toaDoX : "-")
                    .append(", ")
                    .append(!TextUtils.isEmpty(sap.toaDoY) ? sap.toaDoY : "-")
                    .append("\n");
        }
        thongTin.append("Trạng thái: ").append(tenTrangThai).append("\n");

        if (sap.trangThai == 2 || sap.trangThai == 1 || sap.trangThai == -1
                || (sap.trangThai == -2 && !TextUtils.isEmpty(sap.tenTieuThuong))) {
            thongTin.append("Tên gian hàng: ").append(sap.tenGianHang).append("\n");
            thongTin.append("Chủ sạp: ").append(sap.tenTieuThuong).append(" (").append(sap.maTT).append(")\n");
            thongTin.append("SĐT liên hệ: ").append(sap.soDienThoai);
        } else {
            thongTin.append("Chủ sạp: Chưa có tiểu thương đăng ký");
        }

        if (!TextUtils.isEmpty(sap.lyDo)) {
            thongTin.append("\nLý do: ").append(sap.lyDo);
        }

        AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết Sạp " + sap.maSap)
                .setMessage(thongTin.toString())
                .setNegativeButton("Đóng", null);

        if (sap.trangThai == 1) {
            builder.setPositiveButton("Mở kiểm duyệt", (dialog, which) -> {
                if (getActivity() instanceof MainActivity) {
                    ((MainActivity) getActivity()).moFragmentCon(
                            KiemDuyetFragment.newInstance(0),
                            "Kiểm duyệt"
                    );
                }
            });
        } else if (sap.trangThai == 2 || sap.trangThai == -2) {
            String nutKhoa = (sap.trangThai == -2) ? "Mở khóa sạp" : "Khóa sạp";
            builder.setPositiveButton(nutKhoa, (dialog, which) -> {
                if (sap.trangThai == -2) {
                    capNhatTrangThaiSapQuaApi(sap, "approved", "");
                } else {
                    hienDialogNhapLyDoKhoaSap(sap);
                }
            });
        }

        builder.show();
    }

    private void hienDialogNhapLyDoKhoaSap(SapHang sap) {
        if (getContext() == null) return;

        LinearLayout layout = new LinearLayout(getContext());
        layout.setOrientation(LinearLayout.VERTICAL);
        int pad = (int) (20 * getResources().getDisplayMetrics().density);
        layout.setPadding(pad, pad / 2, pad, 0);

        EditText etLyDoKhoa = new EditText(getContext());
        etLyDoKhoa.setHint("Nhập lý do khóa sạp / gian hàng...");
        etLyDoKhoa.setSingleLine(true);
        layout.addView(etLyDoKhoa);

        AlertDialog dialog = new AlertDialog.Builder(getContext())
                .setTitle("Khóa Sạp " + sap.maSap)
                .setView(layout)
                .setPositiveButton("Xác nhận khóa", null)
                .setNegativeButton("Hủy", null)
                .create();

        dialog.setOnShowListener(d -> dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String lyDo = etLyDoKhoa.getText().toString().trim();
            if (lyDo.isEmpty()) {
                etLyDoKhoa.setError("Vui lòng nhập lý do khóa");
                return;
            }
            dialog.dismiss();
            capNhatTrangThaiSapQuaApi(sap, "locked", lyDo);
        }));

        dialog.show();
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

    private void capNhatTrangThaiSapQuaApi(SapHang sap, String trangThaiMoi, String lyDo) {
        if (getContext() == null) return;
        String stallId = !TextUtils.isEmpty(sap.stallId) ? sap.stallId.trim() : sap.maSap;
        if (TextUtils.isEmpty(stallId)) {
            Toast.makeText(getContext(), "Thiếu mã định danh sạp", Toast.LENGTH_SHORT).show();
            return;
        }

        Map<String, String> body = new HashMap<>();
        body.put("status", trangThaiMoi);
        if (!TextUtils.isEmpty(lyDo)) {
            body.put("rejection_reason", lyDo);
        }

        ApiClient.get(getContext()).updateStallStatus(stallId, body)
                .enqueue(new Callback<ApiModels.ItemResponse<ApiModels.Stall>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ItemResponse<ApiModels.Stall>> response) {
                        if (!isAdded()) return;
                        if (response.isSuccessful()) {
                            String thongBao = "locked".equals(trangThaiMoi)
                                    ? "Đã khóa sạp " + sap.maSap
                                    : "Đã mở khóa sạp " + sap.maSap;
                            Toast.makeText(getContext(), thongBao, Toast.LENGTH_SHORT).show();
                            taiDuLieuSapTheoCho(MarketRepository.currentMarketId);
                        } else {
                            String chiTietLoi = docLoiServer(response);
                            String msg = "Cập nhật trạng thái sạp thất bại (" + response.code() + ")"
                                    + (TextUtils.isEmpty(chiTietLoi) ? "" : ": " + chiTietLoi);
                            Toast.makeText(getContext(), msg, Toast.LENGTH_LONG).show();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        Toast.makeText(getContext(),
                                "Lỗi kết nối khi cập nhật trạng thái sạp",
                                Toast.LENGTH_SHORT).show();
                    }
                });
    }

    private String boDauTiengViet(String text) {
        if (text == null) return "";
        String temp = Normalizer.normalize(text, Normalizer.Form.NFD);
        Pattern pattern = Pattern.compile("\\p{InCombiningDiacriticalMarks}+");
        return pattern.matcher(temp).replaceAll("")
                .replace('đ', 'd')
                .replace('Đ', 'D')
                .toLowerCase(Locale.ROOT)
                .trim();
    }

    private void taiDuLieuSapTheoCho(String marketId) {
        if (getContext() == null || marketId == null || marketId.trim().isEmpty()) {
            capNhatSpinnerKhuVuc();
            locVaHienThiDanhSach();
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
                        taiDanhSachSap(targetMarketId);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Area>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        taiDanhSachSap(targetMarketId);
                    }
                });
    }

    private void taiDanhSachSap(String targetMarketId) {
        if (getContext() == null) return;

        ApiClient.get(getContext()).getStalls(targetMarketId, null, null)
                .enqueue(new Callback<ApiModels.ListResponse<ApiModels.Stall>>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                        if (!isAdded()) return;

                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            List<SapHang> danhSachMoi = new ArrayList<>();
                            for (ApiModels.Stall st : response.body().data) {
                                String itemMarketId = st.marketId != null ? st.marketId.trim() : "";
                                if (!targetMarketId.equals(itemMarketId)) continue;

                                int trangThaiSo = quyDoiTrangThaiSap(st.status);
                                String stallId = st.id != null ? st.id.trim() : "";
                                String maSap = (st.stallCode != null && !st.stallCode.trim().isEmpty())
                                        ? st.stallCode.trim() : stallId;
                                String khuVuc = MarketRepository.layTenKhuVuc(st.areaId);

                                String ownerId = st.ownerId != null ? st.ownerId.trim() : "";
                                String ownerName = st.ownerName != null ? st.ownerName.trim() : "";
                                String phone = st.contactPhone != null ? st.contactPhone.trim() : "";
                                String mapX = (st.mapX == 0.0) ? "" : String.valueOf(st.mapX);
                                String mapY = (st.mapY == 0.0) ? "" : String.valueOf(st.mapY);

                                if (!ownerId.isEmpty() && !ownerName.isEmpty()
                                        && MarketRepository.timTieuThuongTheoMa(ownerId) == null) {
                                    MarketRepository.dsTieuThuong.add(
                                            new vn.edu.vhu.ltdd.marketadmin.model.TieuThuong(ownerId, ownerName, phone));
                                }

                                danhSachMoi.add(new SapHang(
                                        stallId,
                                        maSap,
                                        khuVuc,
                                        st.name != null ? st.name : "",
                                        ownerId,
                                        ownerName,
                                        phone,
                                        st.createdAt != null ? st.createdAt : "",
                                        mapX,
                                        mapY,
                                        trangThaiSo,
                                        st.rejectionReason != null ? st.rejectionReason : ""
                                ));
                            }
                            MarketRepository.dsSap.clear();
                            MarketRepository.dsSap.addAll(danhSachMoi);
                        } else if (!response.isSuccessful()) {
                            String chiTietLoi = docLoiServer(response);
                            Toast.makeText(getContext(),
                                    "Không tải được danh sách sạp (" + response.code() + ")"
                                            + (TextUtils.isEmpty(chiTietLoi) ? "" : ": " + chiTietLoi),
                                    Toast.LENGTH_SHORT).show();
                        }
                        capNhatSpinnerKhuVuc();
                        locVaHienThiDanhSach();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded()) return;
                        Toast.makeText(getContext(),
                                "Lỗi kết nối khi tải sơ đồ sạp",
                                Toast.LENGTH_SHORT).show();
                        capNhatSpinnerKhuVuc();
                        locVaHienThiDanhSach();
                    }
                });
    }

    private int quyDoiTrangThaiSap(String status) {
        if (status == null) return 0;
        switch (status.toLowerCase(Locale.ROOT)) {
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
}
