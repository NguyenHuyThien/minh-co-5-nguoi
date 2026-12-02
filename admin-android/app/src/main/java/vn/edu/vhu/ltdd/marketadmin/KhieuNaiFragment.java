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
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import java.text.Normalizer;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.regex.Pattern;

import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class KhieuNaiFragment extends Fragment {

    private RecyclerView rvKhieuNai;
    private TextView tvThongKeKhieuNai;
    private TextView tvTrongKhieuNai;
    private EditText edtTimKiemKhieuNai;
    private Button btnLocKnAll, btnLocKnPending, btnLocKnResolved;

    public static final List<KhieuNai> tatCaKhieuNai = new ArrayList<>();
    private final List<KhieuNai> danhSachHienThi = new ArrayList<>();
    private KhieuNaiAdapter adapter;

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
        public String trangThai; // pending, resolved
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

        thietLapBoLocVaTimKiem();
        thietLapRecyclerView();
        apDungBoLoc();

        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        apDungBoLoc();
    }

    @Override
    public void onStop() {
        super.onStop();
        MarketRepository.removeMarketChangeListener(marketListener);
    }

    private void thietLapBoLocVaTimKiem() {
        btnLocKnAll.setOnClickListener(v -> chonTrangThai("all"));
        btnLocKnPending.setOnClickListener(v -> chonTrangThai("pending"));
        btnLocKnResolved.setOnClickListener(v -> chonTrangThai("resolved"));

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
        String[] keys = {"all", "pending", "resolved"};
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
            public void onPhanLoai(KhieuNai kn) {
                hienDialogPhanLoai(kn);
            }

            @Override
            public void onXuLyVaDong(KhieuNai kn) {
                hienDialogXuLyVaDong(kn);
            }
        });
        rvKhieuNai.setLayoutManager(new LinearLayoutManager(getContext()));
        rvKhieuNai.setAdapter(adapter);
        capNhatMauNut();
    }

    private void apDungBoLoc() {
        String currentMarketId = MarketRepository.currentMarketId;
        int tongTheoCho = 0;
        int choXuLy = 0;
        int daDong = 0;

        danhSachHienThi.clear();
        for (KhieuNai kn : tatCaKhieuNai) {
            boolean hopCho = TextUtils.isEmpty(currentMarketId)
                    || TextUtils.isEmpty(kn.marketId)
                    || currentMarketId.equals(kn.marketId);
            if (!hopCho) continue;

            tongTheoCho++;
            if ("resolved".equals(kn.trangThai)) {
                daDong++;
            } else {
                choXuLy++;
            }

            boolean hopTrangThai = "all".equals(trangThaiLoc)
                    || ("resolved".equals(trangThaiLoc) && "resolved".equals(kn.trangThai))
                    || ("pending".equals(trangThaiLoc) && !"resolved".equals(kn.trangThai));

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

        tvThongKeKhieuNai.setText("Tổng: " + tongTheoCho
                + " khiếu nại • Chờ xử lý: " + choXuLy
                + " • Đã xử lý: " + daDong);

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
                + "\nPhân loại: " + (TextUtils.isEmpty(kn.phanLoai) ? "Chưa phân loại" : kn.phanLoai)
                + "\nNội dung khiếu nại:\n" + kn.noiDung
                + (TextUtils.isEmpty(kn.anhUrl) ? "" : "\nẢnh minh chứng: " + kn.anhUrl)
                + "\nTrạng thái: " + ("resolved".equals(kn.trangThai) ? "Đã xử lý" : "Chờ xử lý")
                + (TextUtils.isEmpty(kn.huongXuLy) ? "" : "\nHướng xử lý: " + kn.huongXuLy)
                + (TextUtils.isEmpty(kn.xuLyBoi) ? "" : "\nNgười xử lý: " + kn.xuLyBoi);

        new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết khiếu nại " + kn.maKhieuNai)
                .setMessage(chiTiet)
                .setPositiveButton("Đóng", null)
                .show();
    }

    private void hienDialogPhanLoai(KhieuNai kn) {
        if (getContext() == null) return;
        final String[] danhMuc = {
                "Chất lượng hàng không đạt",
                "Thiếu / nhầm mặt hàng",
                "Giao hàng trễ khung giờ",
                "Thái độ phục vụ / Khác"
        };

        int selected = 0;
        for (int i = 0; i < danhMuc.length; i++) {
            if (danhMuc[i].equalsIgnoreCase(kn.phanLoai)) {
                selected = i;
                break;
            }
        }
        final int[] chon = {selected};

        new AlertDialog.Builder(getContext())
                .setTitle("Phân loại • " + kn.maKhieuNai)
                .setSingleChoiceItems(danhMuc, selected, (dialog, which) -> chon[0] = which)
                .setPositiveButton("Lưu phân loại", (dialog, which) -> {
                    kn.phanLoai = danhMuc[chon[0]];
                    apDungBoLoc();
                    Toast.makeText(getContext(), "Đã phân loại: " + kn.phanLoai, Toast.LENGTH_SHORT).show();
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void hienDialogXuLyVaDong(KhieuNai kn) {
        if (getContext() == null) return;

        LinearLayout layout = new LinearLayout(getContext());
        layout.setOrientation(LinearLayout.VERTICAL);
        int pad = (int) (20 * getResources().getDisplayMetrics().density);
        layout.setPadding(pad, pad / 2, pad, 0);

        EditText edtHuongXuLy = new EditText(getContext());
        edtHuongXuLy.setHint("Nhập hướng xử lý (VD: Hoàn tiền 100%, nhắc nhở sạp...)");
        edtHuongXuLy.setMinLines(2);
        if (!TextUtils.isEmpty(kn.huongXuLy)) {
            edtHuongXuLy.setText(kn.huongXuLy);
        }
        layout.addView(edtHuongXuLy);

        AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                .setTitle("Xử lý & đóng khiếu nại • " + kn.maKhieuNai)
                .setView(layout)
                .setPositiveButton("Đóng khiếu nại", null)
                .setNegativeButton("Hủy", null);

        if ("resolved".equals(kn.trangThai)) {
            builder.setNeutralButton("Mở lại", (d, which) -> {
                kn.trangThai = "pending";
                apDungBoLoc();
                Toast.makeText(getContext(), "Đã mở lại khiếu nại " + kn.maKhieuNai, Toast.LENGTH_SHORT).show();
            });
        }

        AlertDialog dialog = builder.create();
        dialog.setOnShowListener(d -> dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String huongXuLy = edtHuongXuLy.getText().toString().trim();
            if (TextUtils.isEmpty(huongXuLy)) {
                edtHuongXuLy.setError("Vui lòng nhập hướng xử lý trước khi đóng");
                return;
            }
            kn.huongXuLy = huongXuLy;
            kn.trangThai = "resolved";
            if (TextUtils.isEmpty(kn.xuLyBoi)) {
                kn.xuLyBoi = "Ban quản lý chợ";
            }
            apDungBoLoc();
            Toast.makeText(getContext(), "Đã xử lý và đóng " + kn.maKhieuNai, Toast.LENGTH_SHORT).show();
            dialog.dismiss();
        }));
        dialog.show();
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
            void onPhanLoai(KhieuNai kn);
            void onXuLyVaDong(KhieuNai kn);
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
            boolean daDong = "resolved".equals(kn.trangThai);

            holder.tvMaKhieuNai.setText(kn.maKhieuNai
                    + (TextUtils.isEmpty(kn.maDon) ? "" : " · Đơn " + kn.maDon));

            holder.tvBadgeTrangThaiKn.setText(daDong ? "Đã xử lý" : "Chờ xử lý");
            holder.tvBadgeTrangThaiKn.setBackgroundColor(Color.parseColor(daDong ? "#DCFCE7" : "#FEF3C7"));
            holder.tvBadgeTrangThaiKn.setTextColor(Color.parseColor(daDong ? "#15803D" : "#B45309"));

            holder.tvPhanLoaiKhieuNai.setText("Loại: "
                    + (TextUtils.isEmpty(kn.phanLoai) ? "Chưa phân loại" : kn.phanLoai));

            String lienQuan = "Khách: " + kn.tenKhachHang
                    + (TextUtils.isEmpty(kn.tenSap) ? "" : " • Sạp: " + kn.tenSap);
            holder.tvThongTinLienQuanKn.setText(lienQuan);
            holder.tvNoiDungKhieuNai.setText("Nội dung: " + kn.noiDung);

            if (!TextUtils.isEmpty(kn.huongXuLy)) {
                holder.tvHuongXuLyKn.setVisibility(View.VISIBLE);
                holder.tvHuongXuLyKn.setText("Hướng xử lý: " + kn.huongXuLy);
            } else {
                holder.tvHuongXuLyKn.setVisibility(View.GONE);
            }

            holder.btnPhanLoaiKn.setVisibility(daDong ? View.GONE : View.VISIBLE);
            holder.btnXuLyDongKn.setText(daDong ? "Cập nhật xử lý" : "Xử lý & đóng");

            holder.btnChiTietKn.setOnClickListener(v -> listener.onXemChiTiet(kn));
            holder.btnPhanLoaiKn.setOnClickListener(v -> listener.onPhanLoai(kn));
            holder.btnXuLyDongKn.setOnClickListener(v -> listener.onXuLyVaDong(kn));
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