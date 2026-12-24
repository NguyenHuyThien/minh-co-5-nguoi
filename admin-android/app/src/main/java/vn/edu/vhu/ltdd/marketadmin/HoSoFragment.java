package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.InputType;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.fragment.app.Fragment;

import java.util.Locale;

import vn.edu.vhu.ltdd.marketadmin.api.TokenStore;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class HoSoFragment extends Fragment {

    private TextView tvAvatarChuCai;
    private TextView tvTenHoSo;

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.activity_ho_so_fragment, container, false);

        View headerHoSo = view.findViewById(R.id.headerHoSo);
        apDungInsetsChoHeader(headerHoSo);

        tvAvatarChuCai = view.findViewById(R.id.tvAvatarChuCai);
        tvTenHoSo = view.findViewById(R.id.tvTenHoSo);

        View btnDoiAnh = view.findViewById(R.id.btnDoiAnhHoSo);
        View rowThongTin = view.findViewById(R.id.rowThongTinCaNhan);
        View rowDoiMatKhau = view.findViewById(R.id.rowDoiMatKhau);
        View btnDangXuat = view.findViewById(R.id.btnDangXuatHoSo);

        if (btnDoiAnh != null) {
            btnDoiAnh.setOnClickListener(v ->
                    Toast.makeText(getContext(), "Ảnh đại diện đang tự động theo chữ cái đầu", Toast.LENGTH_SHORT).show());
        }
        rowThongTin.setOnClickListener(v -> hienDialogThongTinCaNhan());
        rowDoiMatKhau.setOnClickListener(v -> hienDialogDoiMatKhau());
        btnDangXuat.setOnClickListener(v -> xacNhanDangXuat());

        capNhatThongTinHienThi();
        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        capNhatThongTinHienThi();
    }

    private void apDungInsetsChoHeader(@Nullable View header) {
        if (header == null) return;
        final int baseLeft = header.getPaddingLeft();
        final int baseTop = header.getPaddingTop();
        final int baseRight = header.getPaddingRight();
        final int baseBottom = header.getPaddingBottom();

        ViewCompat.setOnApplyWindowInsetsListener(header, (v, insets) -> {
            Insets statusBar = insets.getInsets(WindowInsetsCompat.Type.statusBars());
            v.setPadding(baseLeft, baseTop + statusBar.top, baseRight, baseBottom);
            return insets;
        });
    }

    private void capNhatThongTinHienThi() {
        if (getContext() == null) return;
        SharedPreferences prefs = getContext().getSharedPreferences("auth_prefs", Context.MODE_PRIVATE);
        String ten = prefs.getString("full_name", "");
        if (TextUtils.isEmpty(ten)) {
            ten = prefs.getString("email", "Quản lý chợ");
        }
        tvTenHoSo.setText(ten);

        if (tvAvatarChuCai != null) {
            String trimmed = ten.trim();
            String chuCai = !trimmed.isEmpty()
                    ? trimmed.substring(0, 1).toUpperCase(Locale.ROOT)
                    : "Q";
            tvAvatarChuCai.setText(chuCai);
        }
    }

    private void hienDialogThongTinCaNhan() {
        if (getContext() == null) return;

        SharedPreferences prefs = getContext().getSharedPreferences("auth_prefs", Context.MODE_PRIVATE);
        String tenHienTai = prefs.getString("full_name", "");
        String emailHienTai = prefs.getString("email", "");
        String sdtHienTai = prefs.getString("phone", "");

        float d = getResources().getDisplayMetrics().density;
        LinearLayout root = taoKhungDialog(d, "Thông tin cá nhân", "Cập nhật họ tên và số điện thoại liên hệ");

        EditText edtTen = taoOInput(d, "Họ và tên", tenHienTai, InputType.TYPE_CLASS_TEXT);
        EditText edtSdt = taoOInput(d, "Số điện thoại", sdtHienTai, InputType.TYPE_CLASS_PHONE);
        EditText edtEmail = taoOInput(d, "Email", emailHienTai, InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS);
        edtEmail.setEnabled(false);
        edtEmail.setAlpha(0.7f);

        root.addView(taoNhanInput(d, "Họ và tên"));
        root.addView(edtTen);
        root.addView(taoNhanInput(d, "Số điện thoại"));
        root.addView(edtSdt);
        root.addView(taoNhanInput(d, "Email đăng nhập"));
        root.addView(edtEmail);

        AlertDialog dialog = new AlertDialog.Builder(getContext()).setView(root).create();
        if (dialog.getWindow() != null) {
            dialog.getWindow().setBackgroundDrawableResource(android.R.color.transparent);
        }

        themHangNutDialog(root, d, "Hủy", "Lưu thay đổi", "#15803D",
                v -> dialog.dismiss(),
                v -> {
                    String tenMoi = edtTen.getText().toString().trim();
                    String sdtMoi = edtSdt.getText().toString().trim();
                    if (TextUtils.isEmpty(tenMoi)) {
                        edtTen.setError("Vui lòng nhập họ và tên");
                        edtTen.requestFocus();
                        return;
                    }
                    prefs.edit()
                            .putString("full_name", tenMoi)
                            .putString("phone", sdtMoi)
                            .apply();
                    capNhatThongTinHienThi();
                    Toast.makeText(getContext(), "Đã cập nhật thông tin cá nhân", Toast.LENGTH_SHORT).show();
                    dialog.dismiss();
                });

        dialog.show();
    }

    private void hienDialogDoiMatKhau() {
        if (getContext() == null) return;

        float d = getResources().getDisplayMetrics().density;
        LinearLayout root = taoKhungDialog(d, "Đổi mật khẩu", "Nhập mật khẩu hiện tại và mật khẩu mới");

        EditText edtCu = taoOInput(d, "Mật khẩu hiện tại", "",
                InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        EditText edtMoi = taoOInput(d, "Mật khẩu mới (tối thiểu 6 ký tự)", "",
                InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        EditText edtXacNhan = taoOInput(d, "Nhập lại mật khẩu mới", "",
                InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);

        root.addView(taoNhanInput(d, "Mật khẩu hiện tại"));
        root.addView(edtCu);
        root.addView(taoNhanInput(d, "Mật khẩu mới"));
        root.addView(edtMoi);
        root.addView(taoNhanInput(d, "Xác nhận mật khẩu mới"));
        root.addView(edtXacNhan);

        AlertDialog dialog = new AlertDialog.Builder(getContext()).setView(root).create();
        if (dialog.getWindow() != null) {
            dialog.getWindow().setBackgroundDrawableResource(android.R.color.transparent);
        }

        themHangNutDialog(root, d, "Hủy", "Cập nhật", "#15803D",
                v -> dialog.dismiss(),
                v -> {
                    String cu = edtCu.getText().toString().trim();
                    String moi = edtMoi.getText().toString().trim();
                    String xn = edtXacNhan.getText().toString().trim();
                    if (TextUtils.isEmpty(cu)) {
                        edtCu.setError("Vui lòng nhập mật khẩu hiện tại");
                        edtCu.requestFocus();
                        return;
                    }
                    if (moi.length() < 6) {
                        edtMoi.setError("Mật khẩu mới tối thiểu 6 ký tự");
                        edtMoi.requestFocus();
                        return;
                    }
                    if (!moi.equals(xn)) {
                        edtXacNhan.setError("Mật khẩu xác nhận không khớp");
                        edtXacNhan.requestFocus();
                        return;
                    }
                    Toast.makeText(getContext(),
                            "Đổi mật khẩu thành công (chờ API server)",
                            Toast.LENGTH_SHORT).show();
                    dialog.dismiss();
                });

        dialog.show();
    }

    private void xacNhanDangXuat() {
        if (getContext() == null) return;

        float d = getResources().getDisplayMetrics().density;
        LinearLayout root = taoKhungDialog(
                d,
                "Đăng xuất",
                "Bạn có chắc muốn đăng xuất khỏi tài khoản quản lý?"
        );

        AlertDialog dialog = new AlertDialog.Builder(getContext()).setView(root).create();
        if (dialog.getWindow() != null) {
            dialog.getWindow().setBackgroundDrawableResource(android.R.color.transparent);
        }

        themHangNutDialog(root, d, "Hủy", "Đăng xuất", "#B91C1C",
                v -> dialog.dismiss(),
                v -> {
                    dialog.dismiss();
                    thucHienDangXuat();
                });

        dialog.show();
    }

    private void thucHienDangXuat() {
        if (!isAdded()) return;
        TokenStore.xoaToken(requireContext());
        requireContext().getSharedPreferences("auth_prefs", Context.MODE_PRIVATE)
                .edit()
                .clear()
                .apply();

        MarketRepository.currentMarketId = null;
        MarketRepository.currentMarketName = null;

        Toast.makeText(requireContext(), "Đã đăng xuất", Toast.LENGTH_SHORT).show();

        Intent intent = new Intent(requireContext(), LoginActivity.class);
        intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
        startActivity(intent);
        requireActivity().finish();
    }

    private LinearLayout taoKhungDialog(float d, String title, String subtitle) {
        int pad = Math.round(20 * d);
        LinearLayout root = new LinearLayout(getContext());
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(pad, Math.round(18 * d), pad, Math.round(16 * d));

        GradientDrawable bg = new GradientDrawable();
        bg.setColor(Color.WHITE);
        bg.setCornerRadius(20f * d);
        root.setBackground(bg);

        TextView tvTitle = new TextView(getContext());
        tvTitle.setText(title);
        tvTitle.setTextSize(17f);
        tvTitle.setTextColor(Color.parseColor("#0F172A"));
        tvTitle.getPaint().setFakeBoldText(true);
        root.addView(tvTitle);

        TextView tvSub = new TextView(getContext());
        tvSub.setText(subtitle);
        tvSub.setTextSize(12.5f);
        tvSub.setTextColor(Color.parseColor("#64748B"));
        tvSub.setPadding(0, Math.round(4 * d), 0, Math.round(8 * d));
        root.addView(tvSub);

        return root;
    }

    private TextView taoNhanInput(float d, String label) {
        TextView tv = new TextView(getContext());
        tv.setText(label);
        tv.setTextSize(12.5f);
        tv.setTextColor(Color.parseColor("#334155"));
        tv.getPaint().setFakeBoldText(true);
        tv.setPadding(0, Math.round(8 * d), 0, Math.round(4 * d));
        return tv;
    }

    private EditText taoOInput(float d, String hint, String value, int inputType) {
        EditText edt = new EditText(getContext());
        edt.setHint(hint);
        edt.setText(value);
        edt.setInputType(inputType);
        edt.setSingleLine(true);
        edt.setTextSize(13.5f);
        edt.setTextColor(Color.parseColor("#0F172A"));
        edt.setHintTextColor(Color.parseColor("#94A3B8"));
        edt.setPadding(Math.round(12 * d), Math.round(10 * d), Math.round(12 * d), Math.round(10 * d));

        GradientDrawable bg = new GradientDrawable();
        bg.setColor(Color.parseColor("#F8FAFC"));
        bg.setCornerRadius(12f * d);
        bg.setStroke(Math.round(d), Color.parseColor("#CBD5E1"));
        edt.setBackground(bg);
        return edt;
    }

    private void themHangNutDialog(LinearLayout root,
                                   float d,
                                   String textHuy,
                                   String textOk,
                                   String okColorHex,
                                   View.OnClickListener onHuy,
                                   View.OnClickListener onOk) {
        int gap = Math.round(8 * d);
        LinearLayout row = new LinearLayout(getContext());
        row.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
        );
        lp.topMargin = Math.round(16 * d);
        row.setLayoutParams(lp);

        TextView btnHuy = new TextView(getContext());
        btnHuy.setText(textHuy);
        btnHuy.setTextSize(13.5f);
        btnHuy.setTextColor(Color.parseColor("#475569"));
        btnHuy.getPaint().setFakeBoldText(true);
        btnHuy.setGravity(Gravity.CENTER);
        btnHuy.setPadding(0, Math.round(11 * d), 0, Math.round(11 * d));
        GradientDrawable bgHuy = new GradientDrawable();
        bgHuy.setColor(Color.parseColor("#F1F5F9"));
        bgHuy.setCornerRadius(999f * d);
        btnHuy.setBackground(bgHuy);
        LinearLayout.LayoutParams lpLeft = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        lpLeft.setMarginEnd(gap);
        btnHuy.setLayoutParams(lpLeft);
        btnHuy.setOnClickListener(onHuy);

        TextView btnOk = new TextView(getContext());
        btnOk.setText(textOk);
        btnOk.setTextSize(13.5f);
        btnOk.setTextColor(Color.WHITE);
        btnOk.getPaint().setFakeBoldText(true);
        btnOk.setGravity(Gravity.CENTER);
        btnOk.setPadding(0, Math.round(11 * d), 0, Math.round(11 * d));
        GradientDrawable bgOk = new GradientDrawable();
        bgOk.setColor(Color.parseColor(okColorHex));
        bgOk.setCornerRadius(999f * d);
        btnOk.setBackground(bgOk);
        LinearLayout.LayoutParams lpRight = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.25f);
        btnOk.setLayoutParams(lpRight);
        btnOk.setOnClickListener(onOk);

        row.addView(btnHuy);
        row.addView(btnOk);
        root.addView(row);
    }
}