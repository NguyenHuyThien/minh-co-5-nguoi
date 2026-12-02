package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.graphics.Color;
import android.os.Bundle;
import android.text.Editable;
import android.text.InputType;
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
import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.regex.Pattern;

import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class DonDiChoFragment extends Fragment {

    private RecyclerView rvDonDiCho;
    private TextView tvThongKeDonDiCho;
    private TextView tvTrongDonDiCho;
    private EditText edtTimKiemDon;
    private Button btnLocDonAll, btnLocDonChoNhan, btnLocDonDangGiao, btnLocDonHoanTat, btnLocDonHuy;

    public static final List<DonDiCho> tatCaDonDiCho = new ArrayList<>();
    public static final List<NguoiDiChoTaiKhoan> danhSachNguoiDiCho = new ArrayList<>();

    private final List<DonDiCho> danhSachHienThi = new ArrayList<>();
    private DonDiChoAdapter adapter;

    private String trangThaiDangLoc = "all";
    private String tuKhoaTimKiem = "";

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> apDungBoLoc();

    public static class NguoiDiChoTaiKhoan {
        public final String id;
        public final String hoTen;
        public final String sdt;

        public NguoiDiChoTaiKhoan(String id, String hoTen, String sdt) {
            this.id = id;
            this.hoTen = hoTen;
            this.sdt = sdt;
        }
    }

    public static class DonDiCho {
        public final String id;
        public final String maDon;
        public final String marketId;
        public final String tenCho;
        public final String tenKhachHang;
        public final String sdtKhachHang;
        public final String diaChiGiao;
        public final String khungGio;
        public final String tomTatMon;
        public final long phiDichVu;
        public final long tongTien;
        public String nguoiDiChoId;
        public String tenNguoiDiCho;
        public String sdtNguoiDiCho;
        public String trangThai; // pending, shopping, delivering, delivered, cancelled
        public String lyDoHuy;

        public DonDiCho(String id, String maDon, String marketId, String tenCho,
                        String tenKhachHang, String sdtKhachHang, String diaChiGiao,
                        String khungGio, String tomTatMon, long phiDichVu, long tongTien,
                        String nguoiDiChoId, String tenNguoiDiCho, String sdtNguoiDiCho,
                        String trangThai, String lyDoHuy) {
            this.id = id;
            this.maDon = maDon;
            this.marketId = marketId;
            this.tenCho = tenCho;
            this.tenKhachHang = tenKhachHang;
            this.sdtKhachHang = sdtKhachHang;
            this.diaChiGiao = diaChiGiao;
            this.khungGio = khungGio;
            this.tomTatMon = tomTatMon;
            this.phiDichVu = phiDichVu;
            this.tongTien = tongTien;
            this.nguoiDiChoId = nguoiDiChoId;
            this.tenNguoiDiCho = tenNguoiDiCho;
            this.sdtNguoiDiCho = sdtNguoiDiCho;
            this.trangThai = trangThai;
            this.lyDoHuy = lyDoHuy;
        }
    }

    private static String layNhanTrangThai(String trangThai) {
        if ("shopping".equals(trangThai)) return "Đang đi chợ";
        if ("delivering".equals(trangThai)) return "Đang giao";
        if ("delivered".equals(trangThai) || "completed".equals(trangThai)) return "Đã giao";
        if ("cancelled".equals(trangThai)) return "Đã hủy";
        return "Chờ nhận";
    }

    private static boolean laTrangThaiKetThuc(String trangThai) {
        return "delivered".equals(trangThai)
                || "completed".equals(trangThai)
                || "cancelled".equals(trangThai);
    }

    private static String dinhDangTien(long soTien) {
        NumberFormat nf = NumberFormat.getInstance(new Locale("vi", "VN"));
        return nf.format(soTien) + " đ";
    }

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_don_di_cho, container, false);

        rvDonDiCho = view.findViewById(R.id.rvDonDiCho);
        tvThongKeDonDiCho = view.findViewById(R.id.tvThongKeDonDiCho);
        tvTrongDonDiCho = view.findViewById(R.id.tvTrongDonDiCho);
        edtTimKiemDon = view.findViewById(R.id.edtTimKiemDon);

        btnLocDonAll = view.findViewById(R.id.btnLocDonAll);
        btnLocDonChoNhan = view.findViewById(R.id.btnLocDonChoNhan);
        btnLocDonDangGiao = view.findViewById(R.id.btnLocDonDangGiao);
        btnLocDonHoanTat = view.findViewById(R.id.btnLocDonHoanTat);
        btnLocDonHuy = view.findViewById(R.id.btnLocDonHuy);

        if (btnLocDonHoanTat != null) {
            btnLocDonHoanTat.setText("Đã giao");
        }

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
        btnLocDonAll.setOnClickListener(v -> chonTrangThaiLoc("all"));
        btnLocDonChoNhan.setOnClickListener(v -> chonTrangThaiLoc("pending"));
        btnLocDonDangGiao.setOnClickListener(v -> chonTrangThaiLoc("shopping"));
        btnLocDonHoanTat.setOnClickListener(v -> chonTrangThaiLoc("delivered"));
        btnLocDonHuy.setOnClickListener(v -> chonTrangThaiLoc("cancelled"));

        edtTimKiemDon.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {
                tuKhoaTimKiem = boDauTiengViet(s == null ? "" : s.toString().trim());
                apDungBoLoc();
            }

            @Override
            public void afterTextChanged(Editable s) {}
        });
    }

    private void chonTrangThaiLoc(String trangThai) {
        trangThaiDangLoc = trangThai;
        capNhatMauNutLoc();
        apDungBoLoc();
    }

    private void capNhatMauNutLoc() {
        Button[] buttons = {btnLocDonAll, btnLocDonChoNhan, btnLocDonDangGiao, btnLocDonHoanTat, btnLocDonHuy};
        String[] statuses = {"all", "pending", "shopping", "delivered", "cancelled"};
        for (int i = 0; i < buttons.length; i++) {
            boolean active = statuses[i].equals(trangThaiDangLoc);
            buttons[i].setBackgroundColor(Color.parseColor(active ? "#15803D" : "#E2E8F0"));
            buttons[i].setTextColor(Color.parseColor(active ? "#FFFFFF" : "#1E293B"));
        }
    }

    private void thietLapRecyclerView() {
        adapter = new DonDiChoAdapter(danhSachHienThi, new DonDiChoAdapter.OnDonDiChoActionListener() {
            @Override
            public void onXemChiTiet(DonDiCho don) {
                hienDialogChiTietDon(don);
            }

            @Override
            public void onGanNguoiDiCho(DonDiCho don) {
                if (!danhSachNguoiDiCho.isEmpty()) {
                    hienDialogChonNguoiDiCho(don);
                } else {
                    hienDialogNhapNguoiDiChoTam(don);
                }
            }

            @Override
            public void onCapNhatTrangThai(DonDiCho don) {
                hienDialogCapNhatTrangThai(don);
            }
        });
        rvDonDiCho.setLayoutManager(new LinearLayoutManager(getContext()));
        rvDonDiCho.setAdapter(adapter);
        capNhatMauNutLoc();
    }

    private void apDungBoLoc() {
        String currentMarketId = MarketRepository.currentMarketId;
        int tongTheoCho = 0;
        int soDangXuLy = 0;
        int soDaGiao = 0;

        danhSachHienThi.clear();
        for (DonDiCho don : tatCaDonDiCho) {
            boolean hopCho = TextUtils.isEmpty(currentMarketId)
                    || TextUtils.isEmpty(don.marketId)
                    || currentMarketId.equals(don.marketId);
            if (!hopCho) continue;

            tongTheoCho++;
            if ("shopping".equals(don.trangThai) || "delivering".equals(don.trangThai)) {
                soDangXuLy++;
            }
            if ("delivered".equals(don.trangThai) || "completed".equals(don.trangThai)) {
                soDaGiao++;
            }

            boolean hopTrangThai;
            if ("all".equals(trangThaiDangLoc)) {
                hopTrangThai = true;
            } else if ("delivered".equals(trangThaiDangLoc)) {
                hopTrangThai = "delivered".equals(don.trangThai) || "completed".equals(don.trangThai);
            } else if ("shopping".equals(trangThaiDangLoc)) {
                hopTrangThai = "shopping".equals(don.trangThai) || "delivering".equals(don.trangThai);
            } else {
                hopTrangThai = trangThaiDangLoc.equals(don.trangThai);
            }

            boolean hopTuKhoa = TextUtils.isEmpty(tuKhoaTimKiem)
                    || boDauTiengViet(don.maDon).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.tenKhachHang).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.sdtKhachHang).contains(tuKhoaTimKiem)
                    || boDauTiengViet(don.tenNguoiDiCho).contains(tuKhoaTimKiem);

            if (hopTrangThai && hopTuKhoa) {
                danhSachHienThi.add(don);
            }
        }

        tvThongKeDonDiCho.setText("Tổng: " + tongTheoCho
                + " đơn • Đang xử lý: " + soDangXuLy
                + " • Đã giao: " + soDaGiao);

        adapter.notifyDataSetChanged();
        tvTrongDonDiCho.setVisibility(danhSachHienThi.isEmpty() ? View.VISIBLE : View.GONE);
        rvDonDiCho.setVisibility(danhSachHienThi.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private void hienDialogChiTietDon(DonDiCho don) {
        if (getContext() == null) return;
        String nguoiDiCho = TextUtils.isEmpty(don.tenNguoiDiCho)
                ? "Chưa phân công"
                : don.tenNguoiDiCho + (TextUtils.isEmpty(don.sdtNguoiDiCho) ? "" : " (" + don.sdtNguoiDiCho + ")");

        String chiTiet = "Mã đơn: " + don.maDon
                + "\nChợ: " + don.tenCho
                + "\nKhách hàng: " + don.tenKhachHang + " (" + don.sdtKhachHang + ")"
                + "\nĐịa chỉ giao: " + don.diaChiGiao
                + "\nKhung giờ nhận: " + (TextUtils.isEmpty(don.khungGio) ? "Trong ngày" : don.khungGio)
                + "\nMặt hàng: " + don.tomTatMon
                + "\nPhí đi chợ hộ: " + dinhDangTien(don.phiDichVu)
                + "\nTổng tiền: " + dinhDangTien(don.tongTien)
                + "\nNgười đi chợ hộ: " + nguoiDiCho
                + "\nTrạng thái: " + layNhanTrangThai(don.trangThai)
                + (TextUtils.isEmpty(don.lyDoHuy) ? "" : "\nLý do hủy: " + don.lyDoHuy);

        new AlertDialog.Builder(getContext())
                .setTitle("Chi tiết đơn " + don.maDon)
                .setMessage(chiTiet)
                .setPositiveButton("Đóng", null)
                .show();
    }

    private void hienDialogChonNguoiDiCho(DonDiCho don) {
        if (getContext() == null) return;
        String[] luaChon = new String[danhSachNguoiDiCho.size()];
        int viTriChon = 0;
        for (int i = 0; i < danhSachNguoiDiCho.size(); i++) {
            NguoiDiChoTaiKhoan ndc = danhSachNguoiDiCho.get(i);
            luaChon[i] = ndc.hoTen + (TextUtils.isEmpty(ndc.sdt) ? "" : " • " + ndc.sdt);
            if (!TextUtils.isEmpty(don.nguoiDiChoId) && don.nguoiDiChoId.equals(ndc.id)) {
                viTriChon = i;
            }
        }
        final int[] chon = {viTriChon};

        AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                .setTitle("Gán tài khoản NGUOI_DI_CHO • " + don.maDon)
                .setSingleChoiceItems(luaChon, viTriChon, (dialog, which) -> chon[0] = which)
                .setPositiveButton("Xác nhận", (dialog, which) -> {
                    NguoiDiChoTaiKhoan duocChon = danhSachNguoiDiCho.get(chon[0]);
                    don.nguoiDiChoId = duocChon.id;
                    don.tenNguoiDiCho = duocChon.hoTen;
                    don.sdtNguoiDiCho = duocChon.sdt;
                    if ("pending".equals(don.trangThai)) {
                        don.trangThai = "shopping";
                    }
                    apDungBoLoc();
                    Toast.makeText(getContext(),
                            "Đã gán " + duocChon.hoTen + " cho " + don.maDon,
                            Toast.LENGTH_SHORT).show();
                })
                .setNegativeButton("Hủy", null);

        if (!TextUtils.isEmpty(don.tenNguoiDiCho)) {
            builder.setNeutralButton("Bỏ gán", (dialog, which) -> {
                don.nguoiDiChoId = null;
                don.tenNguoiDiCho = "";
                don.sdtNguoiDiCho = "";
                if ("shopping".equals(don.trangThai)) {
                    don.trangThai = "pending";
                }
                apDungBoLoc();
                Toast.makeText(getContext(), "Đã bỏ phân công cho " + don.maDon, Toast.LENGTH_SHORT).show();
            });
        }

        builder.show();
    }

    private void hienDialogNhapNguoiDiChoTam(DonDiCho don) {
        if (getContext() == null) return;
        LinearLayout layout = new LinearLayout(getContext());
        layout.setOrientation(LinearLayout.VERTICAL);
        int pad = (int) (20 * getResources().getDisplayMetrics().density);
        layout.setPadding(pad, pad / 2, pad, 0);

        EditText edtTen = new EditText(getContext());
        edtTen.setHint("Họ tên người đi chợ hộ");
        edtTen.setSingleLine(true);
        if (!TextUtils.isEmpty(don.tenNguoiDiCho)) {
            edtTen.setText(don.tenNguoiDiCho);
        }
        layout.addView(edtTen);

        EditText edtSdt = new EditText(getContext());
        edtSdt.setHint("Số điện thoại");
        edtSdt.setInputType(InputType.TYPE_CLASS_PHONE);
        edtSdt.setSingleLine(true);
        if (!TextUtils.isEmpty(don.sdtNguoiDiCho)) {
            edtSdt.setText(don.sdtNguoiDiCho);
        }
        layout.addView(edtSdt);

        AlertDialog.Builder builder = new AlertDialog.Builder(getContext())
                .setTitle("Gán người đi chợ • " + don.maDon)
                .setView(layout)
                .setPositiveButton("Xác nhận", null)
                .setNegativeButton("Hủy", null);

        if (!TextUtils.isEmpty(don.tenNguoiDiCho)) {
            builder.setNeutralButton("Bỏ gán", (d, which) -> {
                don.nguoiDiChoId = null;
                don.tenNguoiDiCho = "";
                don.sdtNguoiDiCho = "";
                if ("shopping".equals(don.trangThai)) {
                    don.trangThai = "pending";
                }
                apDungBoLoc();
            });
        }

        AlertDialog dialog = builder.create();
        dialog.setOnShowListener(d -> dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String ten = edtTen.getText().toString().trim();
            String sdt = edtSdt.getText().toString().trim();
            if (TextUtils.isEmpty(ten)) {
                edtTen.setError("Vui lòng nhập họ tên");
                return;
            }
            don.tenNguoiDiCho = ten;
            don.sdtNguoiDiCho = sdt;
            if ("pending".equals(don.trangThai)) {
                don.trangThai = "shopping";
            }
            apDungBoLoc();
            Toast.makeText(getContext(), "Đã gán " + ten + " cho " + don.maDon, Toast.LENGTH_SHORT).show();
            dialog.dismiss();
        }));
        dialog.show();
    }

    private void hienDialogCapNhatTrangThai(DonDiCho don) {
        if (getContext() == null) return;
        final String[] nhanTrangThai = {"Chờ nhận", "Đang đi chợ", "Đang giao", "Đã giao", "Đã hủy"};
        final String[] maTrangThai = {"pending", "shopping", "delivering", "delivered", "cancelled"};

        int viTriHienTai = 0;
        for (int i = 0; i < maTrangThai.length; i++) {
            if (maTrangThai[i].equals(don.trangThai)) {
                viTriHienTai = i;
                break;
            }
        }
        if ("completed".equals(don.trangThai)) {
            viTriHienTai = 3;
        }

        final int[] luaChon = {viTriHienTai};
        new AlertDialog.Builder(getContext())
                .setTitle("Cập nhật trạng thái • " + don.maDon)
                .setSingleChoiceItems(nhanTrangThai, viTriHienTai, (dialog, which) -> luaChon[0] = which)
                .setPositiveButton("Cập nhật", (dialog, which) -> {
                    String trangThaiMoi = maTrangThai[luaChon[0]];
                    if ("cancelled".equals(trangThaiMoi)) {
                        hienDialogNhapLyDoHuy(don);
                    } else {
                        don.trangThai = trangThaiMoi;
                        don.lyDoHuy = "";
                        apDungBoLoc();
                        Toast.makeText(getContext(),
                                "Đơn " + don.maDon + ": " + layNhanTrangThai(trangThaiMoi),
                                Toast.LENGTH_SHORT).show();
                    }
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void hienDialogNhapLyDoHuy(DonDiCho don) {
        if (getContext() == null) return;
        EditText edtLyDo = new EditText(getContext());
        edtLyDo.setHint("Nhập lý do hủy đơn");
        if (!TextUtils.isEmpty(don.lyDoHuy)) {
            edtLyDo.setText(don.lyDoHuy);
        }

        AlertDialog dialog = new AlertDialog.Builder(getContext())
                .setTitle("Hủy đơn " + don.maDon)
                .setView(edtLyDo)
                .setPositiveButton("Xác nhận hủy", null)
                .setNegativeButton("Đóng", null)
                .create();

        dialog.setOnShowListener(d -> dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String lyDo = edtLyDo.getText().toString().trim();
            if (TextUtils.isEmpty(lyDo)) {
                edtLyDo.setError("Vui lòng nhập lý do hủy");
                return;
            }
            don.trangThai = "cancelled";
            don.lyDoHuy = lyDo;
            apDungBoLoc();
            Toast.makeText(getContext(), "Đã hủy đơn " + don.maDon, Toast.LENGTH_SHORT).show();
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

    private static class DonDiChoAdapter extends RecyclerView.Adapter<DonDiChoAdapter.DonViewHolder> {

        interface OnDonDiChoActionListener {
            void onXemChiTiet(DonDiCho don);
            void onGanNguoiDiCho(DonDiCho don);
            void onCapNhatTrangThai(DonDiCho don);
        }

        private final List<DonDiCho> danhSach;
        private final OnDonDiChoActionListener listener;

        DonDiChoAdapter(List<DonDiCho> danhSach, OnDonDiChoActionListener listener) {
            this.danhSach = danhSach;
            this.listener = listener;
        }

        @NonNull
        @Override
        public DonViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
            View v = LayoutInflater.from(parent.getContext())
                    .inflate(R.layout.item_don_di_cho, parent, false);
            return new DonViewHolder(v);
        }

        @Override
        public void onBindViewHolder(@NonNull DonViewHolder holder, int position) {
            DonDiCho don = danhSach.get(position);
            holder.tvMaDonHang.setText(don.maDon + (TextUtils.isEmpty(don.tenCho) ? "" : " · " + don.tenCho));
            holder.tvKhachHangDon.setText("Khách: " + don.tenKhachHang
                    + (TextUtils.isEmpty(don.sdtKhachHang) ? "" : " (" + don.sdtKhachHang + ")")
                    + (TextUtils.isEmpty(don.khungGio) ? "" : " • " + don.khungGio));
            holder.tvDanhSachMonTomTat.setText("Mặt hàng: " + don.tomTatMon);
            holder.tvTongTienDon.setText("Tổng tiền: " + dinhDangTien(don.tongTien));

            if (TextUtils.isEmpty(don.tenNguoiDiCho)) {
                holder.tvNguoiDiChoDon.setText("Người đi chợ hộ: Chưa phân công");
                holder.tvNguoiDiChoDon.setTextColor(Color.parseColor("#B45309"));
            } else {
                String sdt = TextUtils.isEmpty(don.sdtNguoiDiCho) ? "" : " (" + don.sdtNguoiDiCho + ")";
                holder.tvNguoiDiChoDon.setText("Người đi chợ hộ: " + don.tenNguoiDiCho + sdt);
                holder.tvNguoiDiChoDon.setTextColor(Color.parseColor("#0F766E"));
            }

            holder.tvBadgeTrangThaiDon.setText(layNhanTrangThai(don.trangThai));
            if ("delivered".equals(don.trangThai) || "completed".equals(don.trangThai)) {
                holder.tvBadgeTrangThaiDon.setBackgroundColor(Color.parseColor("#DCFCE7"));
                holder.tvBadgeTrangThaiDon.setTextColor(Color.parseColor("#15803D"));
            } else if ("shopping".equals(don.trangThai) || "delivering".equals(don.trangThai)) {
                holder.tvBadgeTrangThaiDon.setBackgroundColor(Color.parseColor("#E0F2FE"));
                holder.tvBadgeTrangThaiDon.setTextColor(Color.parseColor("#0369A1"));
            } else if ("cancelled".equals(don.trangThai)) {
                holder.tvBadgeTrangThaiDon.setBackgroundColor(Color.parseColor("#FEE2E2"));
                holder.tvBadgeTrangThaiDon.setTextColor(Color.parseColor("#B91C1C"));
            } else {
                holder.tvBadgeTrangThaiDon.setBackgroundColor(Color.parseColor("#FEF3C7"));
                holder.tvBadgeTrangThaiDon.setTextColor(Color.parseColor("#B45309"));
            }

            if (!TextUtils.isEmpty(don.lyDoHuy)) {
                holder.tvGhiChuHuyDon.setVisibility(View.VISIBLE);
                holder.tvGhiChuHuyDon.setText("Lý do hủy: " + don.lyDoHuy);
            } else {
                holder.tvGhiChuHuyDon.setVisibility(View.GONE);
            }

            boolean daKetThuc = laTrangThaiKetThuc(don.trangThai);
            holder.btnGanNguoiDiCho.setVisibility(daKetThuc ? View.GONE : View.VISIBLE);
            holder.btnGanNguoiDiCho.setText(TextUtils.isEmpty(don.tenNguoiDiCho) ? "Gán người đi chợ" : "Đổi người đi chợ");

            holder.btnChiTietDon.setOnClickListener(v -> listener.onXemChiTiet(don));
            holder.btnGanNguoiDiCho.setOnClickListener(v -> listener.onGanNguoiDiCho(don));
            holder.btnCapNhatTrangThaiDon.setOnClickListener(v -> listener.onCapNhatTrangThai(don));
        }

        @Override
        public int getItemCount() {
            return danhSach.size();
        }

        static class DonViewHolder extends RecyclerView.ViewHolder {
            TextView tvMaDonHang, tvBadgeTrangThaiDon, tvKhachHangDon, tvDanhSachMonTomTat,
                    tvTongTienDon, tvNguoiDiChoDon, tvGhiChuHuyDon;
            Button btnChiTietDon, btnGanNguoiDiCho, btnCapNhatTrangThaiDon;

            DonViewHolder(@NonNull View itemView) {
                super(itemView);
                tvMaDonHang = itemView.findViewById(R.id.tvMaDonHang);
                tvBadgeTrangThaiDon = itemView.findViewById(R.id.tvBadgeTrangThaiDon);
                tvKhachHangDon = itemView.findViewById(R.id.tvKhachHangDon);
                tvDanhSachMonTomTat = itemView.findViewById(R.id.tvDanhSachMonTomTat);
                tvTongTienDon = itemView.findViewById(R.id.tvTongTienDon);
                tvNguoiDiChoDon = itemView.findViewById(R.id.tvNguoiDiChoDon);
                tvGhiChuHuyDon = itemView.findViewById(R.id.tvGhiChuHuyDon);
                btnChiTietDon = itemView.findViewById(R.id.btnChiTietDon);
                btnGanNguoiDiCho = itemView.findViewById(R.id.btnGanNguoiDiCho);
                btnCapNhatTrangThaiDon = itemView.findViewById(R.id.btnCapNhatTrangThaiDon);
            }
        }
    }

}