package vn.edu.vhu.ltdd.marketadmin;

import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Bundle;
import android.text.TextUtils;
import android.util.Log;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.widget.ProgressBar;
import android.widget.Toast;

import androidx.appcompat.app.AppCompatActivity;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;

import com.google.android.material.button.MaterialButton;
import com.google.android.material.textfield.TextInputEditText;
import com.google.android.material.textfield.TextInputLayout;

import java.util.Locale;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.api.TokenStore;

public class LoginActivity extends AppCompatActivity {
    private static final String TAG = "LOGIN_API";

    private TextInputEditText edtEmail;
    private TextInputEditText edtPassword;
    private TextInputLayout tilEmail;
    private TextInputLayout tilPassword;
    private MaterialButton btnDangNhap;
    private ProgressBar progressLogin;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_login);

        apDungInsetsChoHeader();

        edtEmail = findViewById(R.id.edtEmail);
        edtPassword = findViewById(R.id.edtPassword);
        tilEmail = findViewById(R.id.tilEmail);
        tilPassword = findViewById(R.id.tilPassword);
        btnDangNhap = findViewById(R.id.btnDangNhap);
        progressLogin = findViewById(R.id.progressLogin);

        edtPassword.setOnEditorActionListener((v, actionId, event) -> {
            if (actionId == EditorInfo.IME_ACTION_DONE) {
                btnDangNhap.performClick();
                return true;
            }
            return false;
        });

        btnDangNhap.setOnClickListener(v -> thucHienDangNhap());
    }

    private void apDungInsetsChoHeader() {
        View loginHeader = findViewById(R.id.loginHeader);
        if (loginHeader == null) return;
        final int padL = loginHeader.getPaddingLeft();
        final int padT = loginHeader.getPaddingTop();
        final int padR = loginHeader.getPaddingRight();
        final int padB = loginHeader.getPaddingBottom();

        ViewCompat.setOnApplyWindowInsetsListener(loginHeader, (v, insets) -> {
            Insets statusBar = insets.getInsets(WindowInsetsCompat.Type.statusBars());
            v.setPadding(padL, padT + statusBar.top, padR, padB);
            return insets;
        });
    }

    private void thucHienDangNhap() {
        String email = edtEmail.getText() != null ? edtEmail.getText().toString().trim() : "";
        String password = edtPassword.getText() != null ? edtPassword.getText().toString().trim() : "";

        tilEmail.setError(null);
        tilPassword.setError(null);

        Log.d("LOGIN_TEST", "Da bam nut! Email=" + email);
        if (TextUtils.isEmpty(email)) {
            tilEmail.setError("Vui lòng nhập email!");
            edtEmail.requestFocus();
            return;
        }
        if (TextUtils.isEmpty(password)) {
            tilPassword.setError("Vui lòng nhập mật khẩu!");
            edtPassword.requestFocus();
            return;
        }

        setLoading(true);
        Toast.makeText(this, "Đang kết nối máy chủ...", Toast.LENGTH_SHORT).show();

        ApiModels.LoginRequest body = new ApiModels.LoginRequest(email, password);
        ApiClient.get(this).login(body).enqueue(new Callback<ApiModels.LoginResponse>() {
            @Override
            public void onResponse(Call<ApiModels.LoginResponse> call,
                                   Response<ApiModels.LoginResponse> response) {
                if (!response.isSuccessful() || response.body() == null) {
                    setLoading(false);
                    if (response.code() == 401) {
                        tilPassword.setError("Sai email hoặc mật khẩu!");
                        Toast.makeText(LoginActivity.this, "Sai email hoặc mật khẩu!", Toast.LENGTH_LONG).show();
                    } else if (response.code() == 404) {
                        Toast.makeText(LoginActivity.this, "Không tìm thấy endpoint đăng nhập (404).", Toast.LENGTH_LONG).show();
                    } else {
                        Toast.makeText(LoginActivity.this, "Đăng nhập thất bại (Mã lỗi: " + response.code() + ")", Toast.LENGTH_LONG).show();
                    }
                    return;
                }

                ApiModels.LoginResponse res = response.body();
                if (TextUtils.isEmpty(res.token)) {
                    setLoading(false);
                    Toast.makeText(LoginActivity.this, "Phản hồi thiếu token đăng nhập.", Toast.LENGTH_LONG).show();
                    return;
                }

                String role = (res.user != null && res.user.role != null)
                        ? res.user.role.trim().toLowerCase(Locale.ROOT)
                        : "";
                if (!"admin".equals(role)) {
                    TokenStore.xoaToken(LoginActivity.this);
                    xoaThongTinUser();
                    setLoading(false);
                    Toast.makeText(LoginActivity.this, "Tài khoản này không có quyền Admin.", Toast.LENGTH_LONG).show();
                    return;
                }

                TokenStore.luuToken(LoginActivity.this, res.token);
                luuThongTinUser(email, res.user);
                setLoading(false);

                Toast.makeText(LoginActivity.this, "Đăng nhập thành công!", Toast.LENGTH_SHORT).show();

                Intent intent = new Intent(LoginActivity.this, MainActivity.class);
                startActivity(intent);
                finish();
            }

            @Override
            public void onFailure(Call<ApiModels.LoginResponse> call, Throwable t) {
                setLoading(false);
                Log.e(TAG, "Lỗi gọi API login", t);
                Toast.makeText(LoginActivity.this, "Không kết nối được máy chủ: " + t.getMessage(), Toast.LENGTH_LONG).show();
            }
        });
    }

    private void xoaThongTinUser() {
        getSharedPreferences("auth_prefs", Context.MODE_PRIVATE)
                .edit()
                .clear()
                .apply();
    }

    private void luuThongTinUser(String emailFallback, ApiModels.User user) {
        SharedPreferences.Editor editor = getSharedPreferences("auth_prefs", Context.MODE_PRIVATE).edit();
        editor.putString("email", user != null && !TextUtils.isEmpty(user.email) ? user.email : emailFallback);
        if (user != null) {
            if (!TextUtils.isEmpty(user.fullName)) {
                editor.putString("full_name", user.fullName);
            }
            if (!TextUtils.isEmpty(user.phone)) {
                editor.putString("phone", user.phone);
            }
            if (!TextUtils.isEmpty(user.role)) {
                editor.putString("role", user.role);
            }
        }
        editor.apply();
    }

    private void setLoading(boolean loading) {
        btnDangNhap.setEnabled(!loading);
        edtEmail.setEnabled(!loading);
        edtPassword.setEnabled(!loading);
        btnDangNhap.setText(loading ? "Đang đăng nhập..." : "Đăng nhập");
        if (progressLogin != null) {
            progressLogin.setVisibility(loading ? View.VISIBLE : View.GONE);
        }
    }
}