package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Color;
import android.os.Bundle;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.ArrayAdapter;
import android.widget.EditText;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.cardview.widget.CardView;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.google.android.material.chip.ChipGroup;
import com.google.android.material.floatingactionbutton.FloatingActionButton;

import java.io.IOException;
import java.text.Normalizer;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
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

    private RecyclerView rvSoDoCho;
    private SapHangAdapter adapter;

    private CardView cardStatDaThue, cardStatSapTrong, cardStatTamKhoa;
    private TextView tvStatDaThue, tvStatSapTrong, tvStatTamKhoa, tvKhongCoKetQua;
    private Integer trangThaiLoc = null;

    private String khuVucHienTai = "Tất cả";
    private String tuKhoaHienTai = "";

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuSapTheoCho(marketId);

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater, @Nullable ViewGroup container, @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_so_do_cho, container, false);

        MarketRepository.khoiTaoDuLieu();

        rvSoDoCho = view.findViewById(R.id.rvSoDoSap);
        ChipGroup chipGroup = view.findViewById(R.id.chipGroupKhuVuc);
        EditText etTimKiem = view.findViewById(R.id.etTimKiemSap);
        ImageView btnXoaTimKiem = view.findViewById(R.id.btnXoaTimKiem);
        FloatingActionButton fabThemSap = view.findViewById(R.id.fabThemSap);

        cardStatDaThue = view.findViewById(R.id.cardStatDaThue);
        cardStatSapTrong = view.findViewById(R.id.cardStatTrong);
        cardStatTamKhoa = view.findViewById(R.id.cardStatKhoa);
        tvStatDaThue = view.findViewById(R.id.tvStatDaThue);
        tvStatSapTrong = view.findViewById(R.id.tvStatTrong);
        tvStatTamKhoa = view.findViewById(R.id.tvStatKhoa);
        tvKhongCoKetQua = view.findViewById(R.id.tvKhongCoKetQua);

        rvSoDoCho.setLayoutManager(new LinearLayoutManager(getContext()));
        adapter = new SapHangAdapter(new ArrayList<>(), this::hienDialogChiTietSap);
        rvSoDoCho.setAdapter(adapter);

        cardStatDaThue.setOnClickListener(v -> chonBoLocTrangThai(2));
        cardStatSapTrong.setOnClickListener(v -> chonBoLocTrangThai(0));
        cardStatTamKhoa.setOnClickListener(v -> chonBoLocTrangThai(-2));

        chipGroup.setOnCheckedStateChangeListener((group, checkedIds) -> {
            if (checkedIds.isEmpty()) {
                khuVucHienTai = "Tất cả";
                locDanhSach();
                return;
            }
            int id = checkedIds.get(0);

            if (id == R.id.chipTatCa) {
                khuVucHienTai = "Tất cả";
            } else if (id == R.id.chipRauCu) {
                khuVucHienTai = "Rau củ";
            } else if (id == R.id.chipThitCa) {
                khuVucHienTai = "Thịt cá";
            } else if (id == R.id.chipKho) {
                khuVucHienTai = "Khô";
            } else if (id == R.id.chipDoGiaDung) {
                khuVucHienTai = "Đồ gia dụng";
            } else {
                khuVucHienTai = "Tất cả";
            }

            locDanhSach();
        });

        etTimKiem.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {
                tuKhoaHienTai = boDauTiengViet(s.toString().trim());
                btnXoaTimKiem.setVisibility(s.length() > 0 ? View.VISIBLE : View.GONE);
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

        fabThemSap.setOnClickListener(v -> hienDialogThemSap());

        locDanhSach();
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
        locDanhSach();
    }

    private boolean khopBoLocKhuVuc(String tenKhuVucSap, String chipDangChon) {
        if (chipDangChon == null || chipDangChon.isEmpty() || "Tất cả".equals(chipDangChon)) {
            return true;
        }
        String kvChuan = boDauTiengViet(tenKhuVucSap);
        String chipChuan = boDauTiengViet(chipDangChon);

        if (kvChuan.contains(chipChuan)) {
            return true;
        }

        switch (chipChuan) {
            case "rau cu":
                return kvChuan.contains("rau")
                        || kvChuan.contains("cu")
                        || kvChuan.contains("nong san")
                        || kvChuan.contains("thuc pham");
            case "thit ca":
                return kvChuan.contains("thit")
                        || kvChuan.contains("ca")
                        || kvChuan.contains("hai san")
                        || kvChuan.contains("thuc pham");
            case "kho":
                return kvChuan.contains("kho")
                        || kvChuan.contains("gia vi")
                        || kvChuan.contains("tap hoa");
            case "do gia dung":
                return kvChuan.contains("gia dung")
                        || kvChuan.contains("tieu dung")
                        || kvChuan.contains("bep");
            default:
                return false;
        }
    }

    private void hienDialogThemSap() {
        if (getContext() == null) return;

        LinearLayout layout = new LinearLayout(getContext());
        layout.setOrientation(LinearLayout.VERTICAL);
        int pad = (int) (20 * getResources().getDisplayMetrics().density);
        layout.setPadding(pad, pad / 2, pad, 0);

        TextView tvKhuVuc = new TextView(getContext());
        tvKhuVuc.setText("Chọn khu vực quy hoạch:");
        tvKhuVuc.setTextColor(Color.parseColor("#334155"));
        tvKhuVuc.setTextSize(12f);
        layout.addView(tvKhuVuc);

        Spinner spKhuVuc = new Spinner(getContext());
        String[] dsKhuVuc = {"Rau củ", "Thịt cá", "Khô", "Đồ gia dụng"};
        spKhuVuc.setAdapter(new ArrayAdapter<>(getContext(), android.R.layout.simple_spinner_dropdown_item, dsKhuVuc));
        layout.addView(spKhuVuc);

        EditText etMaSap = new EditText(getContext());
        etMaSap.setHint("Mã sạp trống mới (VD: RC-05, TC-04...)");
        etMaSap.setSingleLine(true);
        layout.addView(etMaSap);

        AlertDialog dialog = new AlertDialog.Builder(getContext())
                .setTitle("Tạo vị trí sạp trống mới")
                .setView(layout)
                .setPositiveButton("Tạo sạp", null)
                .setNegativeButton("Hủy", null)
                .create();

        dialog.setOnShowListener(d -> dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String maSap = etMaSap.getText().toString().trim().toUpperCase(Locale.ROOT);
            String khuVuc = spKhuVuc.getSelectedItem().toString();

            if (maSap.isEmpty()) {
                etMaSap.setError("Vui lòng nhập mã sạp");
                return;
            }
            for (SapHang s : MarketRepository.dsSap) {
                if (s.maSap != null && s.maSap.equalsIgnoreCase(maSap)) {
                    etMaSap.setError("Mã sạp " + maSap + " đã tồn tại trong danh sách hiện tại");
                    return;
                }
            }

            MarketRepository.dsSap.add(0, new SapHang(maSap, khuVuc, "", "", "", "", "", 0, ""));
            locDanhSach();
            rvSoDoCho.scrollToPosition(0);
            Toast.makeText(getContext(), "Đã thêm tạm sạp trống " + maSap + " (chưa lưu lên server)", Toast.LENGTH_SHORT).show();
            dialog.dismiss();
        }));

        dialog.show();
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
                || (sap.trangThai == -2 && sap.tenTieuThuong != null && !sap.tenTieuThuong.isEmpty())) {
            thongTin.append("Tên gian hàng: ").append(sap.tenGianHang).append("\n");
            thongTin.append("Chủ sạp: ").append(sap.tenTieuThuong).append(" (").append(sap.maTT).append(")\n");
            thongTin.append("SĐT liên hệ: ").append(sap.soDienThoai);
        } else {
            thongTin.append("Chủ sạp: Chưa có tiểu thương đăng ký");
        }

        if (sap.lyDo != null && !sap.lyDo.isEmpty()) {
            thongTin.append("\nLý do: ").append(sap.lyDo);
        }

        String nutKhoa = (sap.trangThai == -2) ? "Mở khóa sạp" : "Khóa sạp";

        AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết Sạp " + sap.maSap)
                .setMessage(thongTin.toString())
                .setNegativeButton("Đóng", null);

        if (sap.trangThai == 2 || sap.trangThai == -2) {
            builder.setPositiveButton(nutKhoa, (dialog, which) -> {
                if (sap.trangThai == -2) {
                    capNhatTrangThaiSapQuaApi(sap, "approved", "");
                } else {
                    hienDialogNhapLyDoKhoaSap(sap);
                }
            });
        }

        if (sap.trangThai == 0) {
            builder.setNeutralButton("Xóa sạp tạm", (dialog, which) -> xacNhanXoaSap(sap));
        }

        AlertDialog dialog = builder.create();
        dialog.setOnShowListener(d -> {
            if (dialog.getButton(AlertDialog.BUTTON_NEUTRAL) != null) {
                dialog.getButton(AlertDialog.BUTTON_NEUTRAL).setTextColor(Color.parseColor("#DC2626"));
            }
        });
        dialog.show();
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

    private void xacNhanXoaSap(SapHang sap) {
        if (getContext() == null) return;

        new AlertDialog.Builder(getContext())
                .setTitle("Xóa vị trí sạp tạm")
                .setMessage("Xóa Sạp " + sap.maSap + " (" + sap.khuVuc + ") khỏi danh sách sơ đồ hiện tại?")
                .setPositiveButton("Xóa", (dialog, which) -> {
                    MarketRepository.dsSap.remove(sap);
                    locDanhSach();
                    Toast.makeText(getContext(), "Đã xóa Sạp " + sap.maSap, Toast.LENGTH_SHORT).show();
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void chonBoLocTrangThai(int trangThai) {
        if (trangThaiLoc != null && trangThaiLoc == trangThai) {
            trangThaiLoc = null;
        } else {
            trangThaiLoc = trangThai;
        }
        cardStatDaThue.setCardElevation(trangThaiLoc != null && trangThaiLoc == 2 ? 8f : 0f);
        cardStatSapTrong.setCardElevation(trangThaiLoc != null && trangThaiLoc == 0 ? 8f : 0f);
        cardStatTamKhoa.setCardElevation(trangThaiLoc != null && trangThaiLoc == -2 ? 8f : 0f);

        cardStatDaThue.setAlpha(trangThaiLoc == null || trangThaiLoc == 2 ? 1.0f : 0.45f);
        cardStatSapTrong.setAlpha(trangThaiLoc == null || trangThaiLoc == 0 ? 1.0f : 0.45f);
        cardStatTamKhoa.setAlpha(trangThaiLoc == null || trangThaiLoc == -2 ? 1.0f : 0.45f);
        locDanhSach();
    }

    private void locDanhSach() {
        List<SapHang> ketQua = new ArrayList<>();
        int demDaThue = 0, demSapTrong = 0, demTamKhoa = 0;

        for (SapHang sap : MarketRepository.dsSap) {
            int trangThaiHienThi = sap.trangThai;

            boolean khopKhuVuc = khopBoLocKhuVuc(sap.khuVuc, khuVucHienTai);
            boolean khopTuKhoa = tuKhoaHienTai.isEmpty()
                    || boDauTiengViet(sap.maSap).contains(tuKhoaHienTai)
                    || boDauTiengViet(sap.tenTieuThuong).contains(tuKhoaHienTai)
                    || boDauTiengViet(sap.tenGianHang).contains(tuKhoaHienTai)
                    || boDauTiengViet(sap.khuVuc).contains(tuKhoaHienTai)
                    || boDauTiengViet(sap.soDienThoai).contains(tuKhoaHienTai);

            if (khopKhuVuc && khopTuKhoa) {
                if (trangThaiHienThi == 2) demDaThue++;
                else if (trangThaiHienThi == 0) demSapTrong++;
                else if (trangThaiHienThi == -2) demTamKhoa++;

                if (trangThaiLoc == null || trangThaiHienThi == trangThaiLoc) {
                    ketQua.add(sap);
                }
            }
        }

        tvStatDaThue.setText(demDaThue + " sạp");
        tvStatSapTrong.setText(demSapTrong + " sạp");
        tvStatTamKhoa.setText(demTamKhoa + " sạp");

        tvKhongCoKetQua.setVisibility(ketQua.isEmpty() ? View.VISIBLE : View.GONE);
        rvSoDoCho.setVisibility(ketQua.isEmpty() ? View.GONE : View.VISIBLE);

        adapter.updateData(ketQua);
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

    private void taiDuLieuSapTheoCho(String marketId) {
        if (getContext() == null || marketId == null || marketId.trim().isEmpty()) {
            locDanhSach();
            return;
        }

        String targetMarketId = marketId.trim();

        ApiClient.get(getContext()).getAreasByMarket(targetMarketId).enqueue(new Callback<ApiModels.ListResponse<ApiModels.Area>>() {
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
            public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Area>> call, @NonNull Throwable t) {
                if (!isAdded()) return;
                taiDanhSachSap(targetMarketId);
            }
        });
    }

    private void taiDanhSachSap(String targetMarketId) {
        if (getContext() == null) return;

        ApiClient.get(getContext()).getStalls(targetMarketId, null, null).enqueue(new Callback<ApiModels.ListResponse<ApiModels.Stall>>() {
            @Override
            public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                   @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                if (!isAdded()) return;

                if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                    List<SapHang> danhSachMoi = new ArrayList<>();
                    for (ApiModels.Stall st : response.body().data) {
                        String itemMarketId = st.marketId != null ? st.marketId.trim() : "";
                        if (!targetMarketId.equals(itemMarketId)) {
                            continue;
                        }
                        int trangThaiSo = quyDoiTrangThaiSap(st.status);
                        String stallId = st.id != null ? st.id.trim() : "";
                        String maSap = (st.stallCode != null && !st.stallCode.trim().isEmpty()) ? st.stallCode.trim() : stallId;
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
                }
                locDanhSach();
            }

            @Override
            public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call, @NonNull Throwable t) {
                if (!isAdded()) return;
                locDanhSach();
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