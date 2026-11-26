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
import android.widget.ImageView;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

public class DuyetMatHangFragment extends Fragment {

    private RecyclerView rvDuyetMatHang;
    private TextView tvThongKeMatHang;
    private TextView tvTrongMatHang;
    private EditText edtTimKiemMatHang;
    private Button btnLocAllMH, btnLocPendingMH, btnLocApprovedMH, btnLocRejectedMH, btnLocLockedMH;

    private final List<MatHangDuyet> tatCaMatHang = new ArrayList<>();
    private final List<MatHangDuyet> danhSachHienThi = new ArrayList<>();
    private MatHangAdapter adapter;

    private String trangThaiDangLoc = "all";
    private String tuKhoaTimKiem = "";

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
        public final int anhResId;
        public String trangThai;
        public String lyDoHoacGhiChu;

        public MatHangDuyet(String maDinhDanh, String maMatHang, String tenMatHang, String danhMuc,
                            String donViTinh, long giaBan, String maSap,
                            String tenGianHang, String tenTieuThuong, String tenCho,
                            String moTaSanPham, int anhResId, String trangThai, String lyDoHoacGhiChu) {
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
            this.anhResId = anhResId;
            this.trangThai = trangThai;
            this.lyDoHoacGhiChu = lyDoHoacGhiChu;
        }
    }

    private static String layNhanTrangThaiTiengViet(String trangThai) {
        if ("approved".equals(trangThai)) return "Đã duyệt";
        if ("rejected".equals(trangThai)) return "Từ chối";
        if ("locked".equals(trangThai)) return "Ngừng bán";
        return "Chờ duyệt";
    }

    private static String dinhDangTien(long gia) {
        NumberFormat nf = NumberFormat.getInstance(new Locale("vi", "VN"));
        return nf.format(gia) + " đ";
    }

    private static int layAnhHopLe(int anhResId) {
        return anhResId != 0 ? anhResId : android.R.drawable.ic_menu_gallery;
    }

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_duyet_mat_hang, container, false);

        rvDuyetMatHang = view.findViewById(R.id.rvDuyetMatHang);
        tvThongKeMatHang = view.findViewById(R.id.tvThongKeMatHang);
        tvTrongMatHang = view.findViewById(R.id.tvTrongMatHang);
        edtTimKiemMatHang = view.findViewById(R.id.edtTimKiemMatHang);

        btnLocAllMH = view.findViewById(R.id.btnLocAllMH);
        btnLocPendingMH = view.findViewById(R.id.btnLocPendingMH);
        btnLocApprovedMH = view.findViewById(R.id.btnLocApprovedMH);
        btnLocRejectedMH = view.findViewById(R.id.btnLocRejectedMH);
        btnLocLockedMH = view.findViewById(R.id.btnLocLockedMH);

        btnLocLockedMH.setText("Ngừng bán");

        khoiTaoDuLieuMau();
        thietLapBoLocVaTimKiem();
        thietLapRecyclerView();
        apDungBoLoc();

        return view;
    }

    private void khoiTaoDuLieuMau() {
        tatCaMatHang.clear();
        tatCaMatHang.add(new MatHangDuyet("1", "MH1", "Cải bó xôi Đà Lạt", "Rau củ",
                "kg", 32000, "R01", "Sạp Rau Sạch Cô Ba", "Nguyễn Thị Ba",
                "Chợ Bà Chiểu", "Rau tươi thu hoạch buổi sáng, đạt chuẩn VietGAP",
                android.R.drawable.ic_menu_gallery, "pending", ""));
        tatCaMatHang.add(new MatHangDuyet("2", "MH2", "Thịt ba rọi heo nóng", "Thịt cá",
                "kg", 145000, "T04", "Sạp Thịt Heo Tươi Anh Nam", "Trần Văn Nam",
                "Chợ Bà Chiểu", "Thịt heo tươi trong ngày, có chứng nhận kiểm dịch thú y",
                android.R.drawable.ic_menu_gallery, "pending", ""));
        tatCaMatHang.add(new MatHangDuyet("3", "MH3", "Tôm khô Cà Mau loại 1", "Hàng khô",
                "hộp 500g", 280000, "K02", "Sạp Khô & Gia Vị Dì Tư", "Lê Thị Tư",
                "Chợ Tân Định", "Tôm đất phơi nắng tự nhiên, không sử dụng phẩm màu",
                android.R.drawable.ic_menu_gallery, "approved", ""));
        tatCaMatHang.add(new MatHangDuyet("4", "MH4", "Mắm nêm pha sẵn", "Hàng khô",
                "chai 500ml", 45000, "K02", "Sạp Khô & Gia Vị Dì Tư", "Lê Thị Tư",
                "Chợ Tân Định", "Chai 500ml, chưa đính kèm thông tin hạn sử dụng",
                android.R.drawable.ic_menu_gallery, "rejected", "Thiếu thông tin ngày sản xuất và hạn sử dụng trên nhãn"));
        tatCaMatHang.add(new MatHangDuyet("5", "MH5", "Cá nóc biển làm sạch", "Thịt cá",
                "kg", 90000, "T09", "Sạp Hải Sản Tươi Sống", "Đỗ Hoàng Long",
                "Chợ Tân Định", "Hải sản tươi sống, cần đối chiếu danh mục an toàn thực phẩm",
                android.R.drawable.ic_menu_gallery, "locked", "Vi phạm quy định an toàn thực phẩm, có nguy cơ chứa độc tố"));
    }

    private void thietLapBoLocVaTimKiem() {
        btnLocAllMH.setOnClickListener(v -> chonTrangThaiLoc("all"));
        btnLocPendingMH.setOnClickListener(v -> chonTrangThaiLoc("pending"));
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
        Button[] buttons = {btnLocAllMH, btnLocPendingMH, btnLocApprovedMH, btnLocRejectedMH, btnLocLockedMH};
        String[] statuses = {"all", "pending", "approved", "rejected", "locked"};
        for (int i = 0; i < buttons.length; i++) {
            boolean active = statuses[i].equals(trangThaiDangLoc);
            buttons[i].setBackgroundColor(Color.parseColor(active ? "#1B5E20" : "#E0E6E0"));
            buttons[i].setTextColor(Color.parseColor(active ? "#FFFFFF" : "#212121"));
        }
    }

    private void thietLapRecyclerView() {
        adapter = new MatHangAdapter(danhSachHienThi, new MatHangAdapter.OnMatHangActionListener() {
            @Override
            public void onXemChiTiet(MatHangDuyet matHang) {
                hienDialogChiTiet(matHang);
            }

            @Override
            public void onDuyetHoacMoBan(MatHangDuyet matHang) {
                xacNhanDuyetHoacMoBan(matHang);
            }

            @Override
            public void onTuChoiHoacNgungBan(MatHangDuyet matHang) {
                if ("pending".equals(matHang.trangThai)) {
                    hienDialogNhapLyDo(matHang, "rejected", "Từ chối mặt hàng");
                } else if ("approved".equals(matHang.trangThai)) {
                    hienDialogNhapLyDo(matHang, "locked", "Ngừng bán mặt hàng");
                }
            }
        });
        rvDuyetMatHang.setLayoutManager(new LinearLayoutManager(getContext()));
        rvDuyetMatHang.setAdapter(adapter);
        capNhatMauNutLoc();
    }

    private void apDungBoLoc() {
        int soChoDuyet = 0;
        for (MatHangDuyet mh : tatCaMatHang) {
            if ("pending".equals(mh.trangThai)) soChoDuyet++;
        }
        tvThongKeMatHang.setText("Tổng: " + tatCaMatHang.size()
                + " · Chờ duyệt: " + soChoDuyet);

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

        adapter.notifyDataSetChanged();
        tvTrongMatHang.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
        rvDuyetMatHang.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private void hienDialogChiTiet(MatHangDuyet mh) {
        if (getContext() == null) return;
        String chiTiet = "Mã mặt hàng: " + mh.maMatHang
                + "\nTên mặt hàng: " + mh.tenMatHang
                + "\nDanh mục: " + mh.danhMuc
                + "\nGiá niêm yết: " + dinhDangTien(mh.giaBan) + " / " + mh.donViTinh
                + "\nGian hàng: " + mh.tenGianHang + " (" + mh.maSap + ")"
                + "\nTiểu thương: " + mh.tenTieuThuong + " · " + mh.tenCho
                + "\nMô tả: " + mh.moTaSanPham
                + "\nTrạng thái kiểm duyệt: " + layNhanTrangThaiTiengViet(mh.trangThai)
                + (TextUtils.isEmpty(mh.lyDoHoacGhiChu) ? "" : "\nLý do / Ghi chú: " + mh.lyDoHoacGhiChu);

        ImageView imgPreview = new ImageView(getContext());
        imgPreview.setImageResource(layAnhHopLe(mh.anhResId));
        imgPreview.setScaleType(ImageView.ScaleType.CENTER_CROP);
        imgPreview.setPadding(48, 24, 48, 0);
        imgPreview.setMinimumHeight(360);

        new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết mặt hàng " + mh.maMatHang)
                .setView(imgPreview)
                .setMessage(chiTiet)
                .setPositiveButton("Đóng", null)
                .show();
    }

    private void xacNhanDuyetHoacMoBan(MatHangDuyet mh) {
        if (getContext() == null) return;
        String tieuDe = "locked".equals(mh.trangThai)
                ? "Mở bán lại mặt hàng " + mh.maMatHang + "?"
                : "Duyệt mặt hàng " + mh.maMatHang + "?";

        new AlertDialog.Builder(getContext())
                .setTitle(tieuDe)
                .setMessage(mh.tenMatHang + " · " + mh.tenGianHang + " (" + mh.maSap + ")")
                .setPositiveButton("Xác nhận", (dialog, which) -> {
                    mh.trangThai = "approved";
                    mh.lyDoHoacGhiChu = "";
                    apDungBoLoc();
                    Toast.makeText(getContext(),
                            "Đã duyệt mặt hàng " + mh.maMatHang,
                            Toast.LENGTH_SHORT).show();
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void hienDialogNhapLyDo(MatHangDuyet mh, String trangThaiMoi, String tieuDePrefix) {
        if (getContext() == null) return;
        EditText edtLyDo = new EditText(getContext());
        edtLyDo.setHint("Nhập lý do (bắt buộc)");
        if (!TextUtils.isEmpty(mh.lyDoHoacGhiChu)) {
            edtLyDo.setText(mh.lyDoHoacGhiChu);
        }

        new AlertDialog.Builder(getContext())
                .setTitle(tieuDePrefix + " · " + mh.maMatHang)
                .setView(edtLyDo)
                .setPositiveButton("Lưu", (dialog, which) -> {
                    String lyDo = edtLyDo.getText().toString().trim();
                    if (TextUtils.isEmpty(lyDo)) {
                        Toast.makeText(getContext(), "Vui lòng nhập lý do", Toast.LENGTH_SHORT).show();
                        return;
                    }
                    mh.trangThai = trangThaiMoi;
                    mh.lyDoHoacGhiChu = lyDo;
                    apDungBoLoc();
                    Toast.makeText(getContext(),
                            "Đã cập nhật trạng thái " + layNhanTrangThaiTiengViet(trangThaiMoi) + " cho " + mh.maMatHang,
                            Toast.LENGTH_SHORT).show();
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private static class MatHangAdapter extends RecyclerView.Adapter<MatHangAdapter.MatHangViewHolder> {

        interface OnMatHangActionListener {
            void onXemChiTiet(MatHangDuyet matHang);
            void onDuyetHoacMoBan(MatHangDuyet matHang);
            void onTuChoiHoacNgungBan(MatHangDuyet matHang);
        }

        private final List<MatHangDuyet> danhSach;
        private final OnMatHangActionListener listener;

        MatHangAdapter(List<MatHangDuyet> danhSach, OnMatHangActionListener listener) {
            this.danhSach = danhSach;
            this.listener = listener;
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
            holder.imgAnhMatHang.setImageResource(layAnhHopLe(mh.anhResId));
            holder.tvTieuDeMatHang.setText(mh.tenMatHang);
            holder.tvGiaVaTonKho.setText(dinhDangTien(mh.giaBan) + " / " + mh.donViTinh);
            holder.tvGianHangChuSap.setText("Gian hàng: " + mh.tenGianHang + " (" + mh.maSap + ") · " + mh.tenTieuThuong);
            holder.tvMoTaMatHang.setText(mh.moTaSanPham);

            holder.tvBadgeTrangThaiMH.setText(layNhanTrangThaiTiengViet(mh.trangThai));
            if ("approved".equals(mh.trangThai)) {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#E8F5E9"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#2E7D32"));
            } else if ("rejected".equals(mh.trangThai)) {
                holder.tvBadgeTrangThaiMH.setBackgroundColor(Color.parseColor("#FFEBEE"));
                holder.tvBadgeTrangThaiMH.setTextColor(Color.parseColor("#C62828"));
            } else if ("locked".equals(mh.trangThai)) {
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

            if ("pending".equals(mh.trangThai)) {
                holder.btnDuyetMH.setVisibility(View.VISIBLE);
                holder.btnDuyetMH.setText("Duyệt");
                holder.btnTuChoiHoacNgungMH.setVisibility(View.VISIBLE);
                holder.btnTuChoiHoacNgungMH.setText("Từ chối");
            } else if ("approved".equals(mh.trangThai)) {
                holder.btnDuyetMH.setVisibility(View.GONE);
                holder.btnTuChoiHoacNgungMH.setVisibility(View.VISIBLE);
                holder.btnTuChoiHoacNgungMH.setText("Ngừng bán");
            } else if ("locked".equals(mh.trangThai)) {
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
            Button btnChiTietMH, btnDuyetMH, btnTuChoiHoacNgungMH;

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