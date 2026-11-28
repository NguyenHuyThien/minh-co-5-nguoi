package vn.edu.vhu.ltdd.marketadmin;

import android.content.Intent;
import android.graphics.Color;
import android.os.Bundle;
import android.util.Log;
import android.widget.Button;
import android.widget.EditText;
import android.widget.TextView;
import android.widget.Toast;

import androidx.appcompat.app.AppCompatActivity;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.api.TokenStore;

public class LoginActivity extends AppCompatActivity {
    private static final String TAG = "LOGIN_API";
    private EditText edtEmail, edtPassword;
    private Button btnLogin;
    private TextView tvStatus;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_login);

        edtEmail = findViewById(R.id.edtEmail);
        edtPassword = findViewById(R.id.edtPassword);
        btnLogin = findViewById(R.id.btnLogin);
        tvStatus = findViewById(R.id.tvStatus);

        btnLogin.setOnClickListener(v -> {
            String email = edtEmail.getText().toString().trim();
            String password = edtPassword.getText().toString().trim();

            Log.d("LOGIN_TEST", "Da bam nut! Email=" + email + ", Pass=" + password);

            if (email.isEmpty() && password.isEmpty()) {
                tvStatus.setTextColor(Color.RED);
                tvStatus.setText("Vui lòng nhập đầy đủ Email và Mật khẩu!");
                return;
            }

            if (email.isEmpty()) {
                tvStatus.setTextColor(Color.RED);
                tvStatus.setText("Vui lòng nhập email!");
                return;
            }

            if (password.isEmpty()) {
                tvStatus.setTextColor(Color.RED);
                tvStatus.setText("Vui lòng nhập mật khẩu!");
                return;
            }

            setLoading(true);
            tvStatus.setTextColor(Color.parseColor("#1565C0"));
            tvStatus.setText("Đang kết nối máy chủ...");

            ApiModels.LoginRequest body = new ApiModels.LoginRequest(email, password);
            ApiClient.get(this).login(body).enqueue(new Callback<ApiModels.LoginResponse>() {
                @Override
                public void onResponse(Call<ApiModels.LoginResponse> call,
                                       Response<ApiModels.LoginResponse> response) {
                    setLoading(false);

                    if (!response.isSuccessful() || response.body() == null) {
                        if (response.code() == 401) {
                            setErrorStatus("Sai email hoặc mật khẩu!");
                        } else if (response.code() == 404) {
                            setErrorStatus("Không tìm thấy endpoint đăng nhập (404).");
                        } else {
                            setErrorStatus("Đăng nhập thất bại (Mã lỗi: " + response.code() + ")");
                        }
                        return;
                    }

                    ApiModels.LoginResponse res = response.body();
                    if (res.token == null || res.token.isEmpty()) {
                        setErrorStatus("Phản hồi thiếu token đăng nhập.");
                        return;
                    }

                    if (res.user != null && res.user.role != null
                            && !"admin".equalsIgnoreCase(res.user.role)) {
                        setErrorStatus("Tài khoản này không có quyền Admin.");
                        return;
                    }

                    // TODO: Kiểm tra lại tên hàm lưu token trong TokenStore.java của bạn
                    TokenStore.luuToken(LoginActivity.this, res.token);

                    tvStatus.setTextColor(Color.parseColor("#2E7D32"));
                    tvStatus.setText("Đăng nhập thành công!");
                    Toast.makeText(LoginActivity.this, "Đăng nhập thành công!", Toast.LENGTH_SHORT).show();

                    Intent intent = new Intent(LoginActivity.this, MainActivity.class);
                    startActivity(intent);
                    finish();
                }

                @Override
                public void onFailure(Call<ApiModels.LoginResponse> call, Throwable t) {
                    setLoading(false);
                    Log.e(TAG, "Lỗi gọi API login", t);
                    setErrorStatus("Không kết nối được máy chủ: " + t.getMessage());
                }
            });
        });
    }

    private void setLoading(boolean loading) {
        btnLogin.setEnabled(!loading);
        edtEmail.setEnabled(!loading);
        edtPassword.setEnabled(!loading);
        btnLogin.setText(loading ? "Đang đăng nhập..." : "Đăng nhập");
    }

    private void setErrorStatus(String message) {
        tvStatus.setTextColor(Color.RED);
        tvStatus.setText(message);
    }
}