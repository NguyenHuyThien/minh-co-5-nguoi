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

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

public class DuyetGianHangFragment extends Fragment {

    private RecyclerView rvDuyetGianHang;
    private TextView tvThongKeHoSo;
    private TextView tvTrongHoSo;
    private EditText edtTimKiemHoSo;
    private Button btnLocAll, btnLocPending, btnLocApproved, btnLocRejected, btnLocLocked;

    private final List<HoSoGianHang> tatCaHoSo = new ArrayList<>();
    private final List<HoSoGianHang> danhSachHienThi = new ArrayList<>();
    private HoSoAdapter adapter;

    private String trangThaiDangLoc = "all";
    private String tuKhoaTimKiem = "";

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

        rvDuyetGianHang = view.findViewById(R.id.rvDuyetGianHang);
        tvThongKeHoSo = view.findViewById(R.id.tvThongKeHoSo);
        tvTrongHoSo = view.findViewById(R.id.tvTrongHoSo);
        edtTimKiemHoSo = view.findViewById(R.id.edtTimKiemHoSo);

        btnLocAll = view.findViewById(R.id.btnLocAll);
        btnLocPending = view.findViewById(R.id.btnLocPending);
        btnLocApproved = view.findViewById(R.id.btnLocApproved);
        btnLocRejected = view.findViewById(R.id.btnLocRejected);
        btnLocLocked = view.findViewById(R.id.btnLocLocked);

        btnLocPending.setText("Chờ duyệt");
        btnLocApproved.setText("Đã duyệt");
        btnLocRejected.setText("Từ chối");
        btnLocLocked.setText("Đã khóa");

        khoiTaoDuLieuMau();
        thietLapBoLocVaTimKiem();
        thietLapRecyclerView();
        apDungBoLoc();

        return view;
    }

    private void khoiTaoDuLieuMau() {
        tatCaHoSo.clear();
        tatCaHoSo.add(new HoSoGianHang("1", "HS1", "R01", "Sạp Rau Sạch Cô Ba", "Nguyễn Thị Ba",
                "0901234567", "Chợ Bà Chiểu", "Khu Rau củ",
                "Rau củ Đà Lạt, có chứng nhận VietGAP", "pending", ""));
        tatCaHoSo.add(new HoSoGianHang("2", "HS2", "T04", "Sạp Thịt Heo Tươi Anh Nam", "Trần Văn Nam",
                "0908765432", "Chợ Bà Chiểu", "Khu Thịt cá",
                "Thịt heo nóng sáng, đủ giấy kiểm dịch", "pending", ""));
        tatCaHoSo.add(new HoSoGianHang("3", "HS3", "K02", "Sạp Khô & Gia Vị Dì Tư", "Lê Thị Tư",
                "0912345678", "Chợ Tân Định", "Khu Hàng khô",
                "Tôm khô, cá khô, mắm và gia vị truyền thống", "approved", ""));
        tatCaHoSo.add(new HoSoGianHang("4", "HS4", "G07", "Sạp Gia Dụng Thanh Bình", "Phạm Minh Bình",
                "0933445566", "Chợ Bà Chiểu", "Khu Gia dụng",
                "Đồ gia dụng inox, nhựa, dụng cụ bếp", "rejected", "Thiếu bản sao giấy đăng ký kinh doanh"));
        tatCaHoSo.add(new HoSoGianHang("5", "HS5", "T09", "Sạp Hải Sản Tươi Sống", "Đỗ Hoàng Long",
                "0988776655", "Chợ Tân Định", "Khu Thịt cá",
                "Cua, ghẹ, cá biển nhập mỗi ngày", "locked", "Tạm khóa do vi phạm niêm yết giá"));
    }

    private void thietLapBoLocVaTimKiem() {
        btnLocAll.setOnClickListener(v -> chonTrangThaiLoc("all"));
        btnLocPending.setOnClickListener(v -> chonTrangThaiLoc("pending"));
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
        Button[] buttons = {btnLocAll, btnLocPending, btnLocApproved, btnLocRejected, btnLocLocked};
        String[] statuses = {"all", "pending", "approved", "rejected", "locked"};
        for (int i = 0; i < buttons.length; i++) {
            boolean active = statuses[i].equals(trangThaiDangLoc);
            buttons[i].setBackgroundColor(Color.parseColor(active ? "#1B5E20" : "#E0E6E0"));
            buttons[i].setTextColor(Color.parseColor(active ? "#FFFFFF" : "#212121"));
        }
    }

    private void thietLapRecyclerView() {
        adapter = new HoSoAdapter(danhSachHienThi, new HoSoAdapter.OnHoSoActionListener() {
            @Override
            public void onXemChiTiet(HoSoGianHang hoSo) {
                hienDialogChiTiet(hoSo);
            }

            @Override
            public void onDuyetHoacMoKhoa(HoSoGianHang hoSo) {
                xacNhanDuyetHoacMoKhoa(hoSo);
            }

            @Override
            public void onTuChoiHoacKhoa(HoSoGianHang hoSo) {
                if ("pending".equals(hoSo.trangThai)) {
                    hienDialogNhapLyDo(hoSo, "rejected", "Từ chối hồ sơ");
                } else if ("approved".equals(hoSo.trangThai)) {
                    hienDialogNhapLyDo(hoSo, "locked", "Khóa gian hàng");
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
        for (HoSoGianHang hoSo : tatCaHoSo) {
            if ("pending".equals(hoSo.trangThai)) soChoDuyet++;
            if ("approved".equals(hoSo.trangThai)) soDaDuyet++;
        }
        tvThongKeHoSo.setText("Tổng: " + tatCaHoSo.size()
                + " · Chờ duyệt: " + soChoDuyet
                + " · Đã duyệt: " + soDaDuyet);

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
        tvTrongHoSo.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
        rvDuyetGianHang.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private void hienDialogChiTiet(HoSoGianHang hoSo) {
        if (getContext() == null) return;
        String chiTiet = "Mã hồ sơ: " + hoSo.maHoSo
                + "\nMã sạp đăng ký: " + hoSo.maSap
                + "\nTên gian hàng: " + hoSo.tenGianHang
                + "\nTiểu thương: " + hoSo.tenTieuThuong + " (" + hoSo.soDienThoai + ")"
                + "\nChợ & Khu vực: " + hoSo.tenCho + " · " + hoSo.tenKhuVuc
                + "\nMô tả kinh doanh: " + hoSo.moTaKinhDoanh
                + "\nTrạng thái hiện tại: " + layNhanTrangThaiTiengViet(hoSo.trangThai)
                + (TextUtils.isEmpty(hoSo.lyDoHoacGhiChu) ? "" : "\nGhi chú / Lý do: " + hoSo.lyDoHoacGhiChu);

        new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết hồ sơ " + hoSo.maHoSo)
                .setMessage(chiTiet)
                .setPositiveButton("Đóng", null)
                .show();
    }

    private void xacNhanDuyetHoacMoKhoa(HoSoGianHang hoSo) {
        if (getContext() == null) return;
        String tieuDe = "locked".equals(hoSo.trangThai)
                ? "Mở khóa gian hàng " + hoSo.maSap + " (" + hoSo.maHoSo + ")?"
                : "Duyệt hồ sơ " + hoSo.maHoSo + "?";

        new AlertDialog.Builder(getContext())
                .setTitle(tieuDe)
                .setMessage(hoSo.tenGianHang + " · Sạp " + hoSo.maSap + " (" + hoSo.tenCho + ")")
                .setPositiveButton("Xác nhận", (dialog, which) -> {
                    hoSo.trangThai = "approved";
                    hoSo.lyDoHoacGhiChu = "";
                    apDungBoLoc();
                    Toast.makeText(getContext(), "Đã duyệt hồ sơ " + hoSo.maHoSo, Toast.LENGTH_SHORT).show();
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void hienDialogNhapLyDo(HoSoGianHang hoSo, String trangThaiMoi, String tieuDePrefix) {
        if (getContext() == null) return;
        EditText edtLyDo = new EditText(getContext());
        edtLyDo.setHint("Nhập lý do (bắt buộc)");
        if (!TextUtils.isEmpty(hoSo.lyDoHoacGhiChu)) {
            edtLyDo.setText(hoSo.lyDoHoacGhiChu);
        }

        new AlertDialog.Builder(getContext())
                .setTitle(tieuDePrefix + " · " + hoSo.maHoSo)
                .setView(edtLyDo)
                .setPositiveButton("Lưu", (dialog, which) -> {
                    String lyDo = edtLyDo.getText().toString().trim();
                    if (TextUtils.isEmpty(lyDo)) {
                        Toast.makeText(getContext(), "Vui lòng nhập lý do", Toast.LENGTH_SHORT).show();
                        return;
                    }
                    hoSo.trangThai = trangThaiMoi;
                    hoSo.lyDoHoacGhiChu = lyDo;
                    apDungBoLoc();
                    Toast.makeText(getContext(),
                            "Đã cập nhật " + layNhanTrangThaiTiengViet(trangThaiMoi) + " cho " + hoSo.maHoSo,
                            Toast.LENGTH_SHORT).show();
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private static class HoSoAdapter extends RecyclerView.Adapter<HoSoAdapter.HoSoViewHolder> {

        interface OnHoSoActionListener {
            void onXemChiTiet(HoSoGianHang hoSo);
            void onDuyetHoacMoKhoa(HoSoGianHang hoSo);
            void onTuChoiHoacKhoa(HoSoGianHang hoSo);
        }

        private final List<HoSoGianHang> danhSach;
        private final OnHoSoActionListener listener;

        HoSoAdapter(List<HoSoGianHang> danhSach, OnHoSoActionListener listener) {
            this.danhSach = danhSach;
            this.listener = listener;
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
            } else if ("approved".equals(hoSo.trangThai)) {
                holder.btnDuyet.setVisibility(View.GONE);
                holder.btnTuChoiHoacKhoa.setVisibility(View.VISIBLE);
                holder.btnTuChoiHoacKhoa.setText("Khóa sạp");
            } else if ("locked".equals(hoSo.trangThai)) {
                holder.btnDuyet.setVisibility(View.VISIBLE);
                holder.btnDuyet.setText("Mở khóa");
                holder.btnTuChoiHoacKhoa.setVisibility(View.GONE);
            } else {
                holder.btnDuyet.setVisibility(View.GONE);
                holder.btnTuChoiHoacKhoa.setVisibility(View.GONE);
            }

            holder.btnDuyet.setOnClickListener(v -> listener.onDuyetHoacMoKhoa(hoSo));
            holder.btnTuChoiHoacKhoa.setOnClickListener(v -> listener.onTuChoiHoacKhoa(hoSo));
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