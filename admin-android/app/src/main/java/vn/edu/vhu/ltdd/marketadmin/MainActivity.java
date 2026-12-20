package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.os.Bundle;
import android.view.MenuItem;
import android.view.View;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.Spinner;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.appcompat.app.AppCompatActivity;
import androidx.appcompat.widget.Toolbar;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.fragment.app.Fragment;
import androidx.fragment.app.FragmentManager;

import com.google.android.material.bottomnavigation.BottomNavigationView;

import java.util.ArrayList;
import java.util.List;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.api.TokenStore;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class MainActivity extends AppCompatActivity {

    private Toolbar toolbar;
    private Spinner spMainChonCho;
    private BottomNavigationView bottomNav;
    private boolean dangDongBoNav = false;
    private final List<ApiModels.Market> dsCho = new ArrayList<>();

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_main);

        toolbar = findViewById(R.id.toolbar);
        setSupportActionBar(toolbar);
        if (toolbar != null) {
            toolbar.setTitleTextColor(Color.WHITE);
            toolbar.setNavigationOnClickListener(v -> getOnBackPressedDispatcher().onBackPressed());
        }
        if (getSupportActionBar() != null) {
            getSupportActionBar().setDisplayShowTitleEnabled(true);
        }
        apDungInsetsChoToolbar();

        thietLapBottomNav();
        getSupportFragmentManager().addOnBackStackChangedListener(this::capNhatThanhTieuDeVaNav);

        thietLapSpinnerCho();

        if (savedInstanceState == null) {
            getSupportFragmentManager().beginTransaction()
                    .replace(R.id.fragment_container, new TrangChuFragment())
                    .commit();
        }
        capNhatThanhTieuDeVaNav();
    }

    private void apDungInsetsChoToolbar() {
        if (toolbar == null) return;
        ViewCompat.setOnApplyWindowInsetsListener(toolbar, (v, insets) -> {
            Insets statusBar = insets.getInsets(WindowInsetsCompat.Type.statusBars());
            v.setPadding(v.getPaddingLeft(), statusBar.top, v.getPaddingRight(), v.getPaddingBottom());
            return insets;
        });
    }

    private void thietLapBottomNav() {
        bottomNav = findViewById(R.id.bottomNav);
        if (bottomNav == null) return;
        bottomNav.setOnItemSelectedListener(this::xuLyChonTabNav);
    }

    private boolean xuLyChonTabNav(@NonNull MenuItem item) {
        if (dangDongBoNav) return true;

        int id = item.getItemId();
        if (id == R.id.nav_trang_chu) {
            veTrangChu();
            return true;
        }
        if (id == R.id.nav_cho) {
            moFragmentCon(new SoDoChoFragment(), "Quản lý sơ đồ chợ");
            return true;
        }
        if (id == R.id.nav_tieu_thuong) {
            moFragmentCon(new TieuThuongFragment(), "Quản lý tiểu thương");
            return true;
        }
        if (id == R.id.nav_don_hang) {
            moFragmentCon(new DonDiChoFragment(), "Theo dõi đơn đi chợ hộ");
            return true;
        }
        if (id == R.id.nav_bao_cao) {
            moFragmentCon(new BaoCaoFragment(), "Báo cáo thống kê");
            return true;
        }
        if (id == R.id.nav_toi) {
            xacNhanDangXuat();
            return false;
        }
        return false;
    }

    private void veTrangChu() {
        FragmentManager fm = getSupportFragmentManager();
        fm.popBackStack(null, FragmentManager.POP_BACK_STACK_INCLUSIVE);
        fm.beginTransaction()
                .replace(R.id.fragment_container, new TrangChuFragment())
                .commit();
        if (getSupportActionBar() != null) {
            getSupportActionBar().setDisplayHomeAsUpEnabled(false);
            getSupportActionBar().setTitle("Trang chủ quản lý chợ");
        }
        dongBoTabNav(R.id.nav_trang_chu);
    }

    public void moFragmentCon(Fragment fragment, String title) {
        getSupportFragmentManager().beginTransaction()
                .replace(R.id.fragment_container, fragment)
                .addToBackStack(title)
                .commit();
        if (getSupportActionBar() != null) {
            getSupportActionBar().setTitle(title);
        }
        dongBoTabNavTheoFragment(fragment);
    }

    private void dongBoTabNavTheoFragment(Fragment fragment) {
        if (fragment instanceof SoDoChoFragment) {
            dongBoTabNav(R.id.nav_cho);
        } else if (fragment instanceof TieuThuongFragment) {
            dongBoTabNav(R.id.nav_tieu_thuong);
        } else if (fragment instanceof DonDiChoFragment) {
            dongBoTabNav(R.id.nav_don_hang);
        } else if (fragment instanceof BaoCaoFragment) {
            dongBoTabNav(R.id.nav_bao_cao);
        } else if (fragment instanceof TrangChuFragment) {
            dongBoTabNav(R.id.nav_trang_chu);
        } else if (fragment instanceof KiemDuyetFragment) {
            // Có thể đồng bộ với tab_cho hoặc giữ nguyên
            dongBoTabNav(R.id.nav_cho);
        }
    }

    private void dongBoTabNav(int menuId) {
        if (bottomNav == null) return;
        dangDongBoNav = true;
        bottomNav.setSelectedItemId(menuId);
        dangDongBoNav = false;
    }

    private void capNhatThanhTieuDeVaNav() {
        int count = getSupportFragmentManager().getBackStackEntryCount();
        boolean dangOManCon = count > 0;

        if (getSupportActionBar() != null) {
            getSupportActionBar().setDisplayHomeAsUpEnabled(dangOManCon);
            if (!dangOManCon) {
                getSupportActionBar().setTitle("Trang chủ quản lý chợ");
                dongBoTabNav(R.id.nav_trang_chu);
            } else {
                String title = getSupportFragmentManager().getBackStackEntryAt(count - 1).getName();
                if (title != null) {
                    getSupportActionBar().setTitle(title);
                }
                Fragment current = getSupportFragmentManager().findFragmentById(R.id.fragment_container);
                dongBoTabNavTheoFragment(current);
            }
        }
    }

    private void xacNhanDangXuat() {
        new AlertDialog.Builder(this)
                .setTitle("Đăng xuất")
                .setMessage("Bạn có chắc muốn đăng xuất khỏi tài khoản quản lý?")
                .setPositiveButton("Đăng xuất", (dialog, which) -> {
                    TokenStore.xoaToken(this);
                    getSharedPreferences("auth_prefs", Context.MODE_PRIVATE)
                            .edit()
                            .clear()
                            .apply();

                    MarketRepository.currentMarketId = null;
                    MarketRepository.currentMarketName = null;

                    Toast.makeText(this, "Đã đăng xuất", Toast.LENGTH_SHORT).show();

                    Intent intent = new Intent(this, LoginActivity.class);
                    intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK
                            | Intent.FLAG_ACTIVITY_CLEAR_TASK);
                    startActivity(intent);
                    finish();
                })
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void thietLapSpinnerCho() {
        spMainChonCho = findViewById(R.id.spMainChonCho);
        if (spMainChonCho == null) return;

        ApiClient.get(this).getMarkets().enqueue(new Callback<ApiModels.ListResponse<ApiModels.Market>>() {
            @Override
            public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Market>> call,
                                   @NonNull Response<ApiModels.ListResponse<ApiModels.Market>> response) {
                if (!response.isSuccessful() || response.body() == null
                        || response.body().data == null || response.body().data.isEmpty()) {
                    return;
                }

                dsCho.clear();
                dsCho.addAll(response.body().data);

                List<String> tenCho = new ArrayList<>();
                for (ApiModels.Market m : dsCho) {
                    tenCho.add(m.name != null && !m.name.isEmpty() ? m.name : ("Chợ #" + m.id));
                }

                spMainChonCho.setAdapter(new ArrayAdapter<>(
                        MainActivity.this,
                        android.R.layout.simple_spinner_dropdown_item,
                        tenCho
                ));
                spMainChonCho.setEnabled(true);

                spMainChonCho.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
                    @Override
                    public void onItemSelected(AdapterView<?> parent, View view, int position, long id) {
                        if (position < 0 || position >= dsCho.size()) return;
                        ApiModels.Market chosen = dsCho.get(position);
                        MarketRepository.setCurrentMarket(chosen.id, tenCho.get(position));
                        thongBaoFragmentDangMoDoiCho();
                    }

                    @Override
                    public void onNothingSelected(AdapterView<?> parent) {}
                });

                spMainChonCho.setSelection(0, false);
                ApiModels.Market first = dsCho.get(0);
                MarketRepository.setCurrentMarket(first.id, tenCho.get(0));
                thongBaoFragmentDangMoDoiCho();
            }

            @Override
            public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Market>> call, @NonNull Throwable t) {}
        });
    }

    private void thongBaoFragmentDangMoDoiCho() {
        Fragment current = getSupportFragmentManager().findFragmentById(R.id.fragment_container);
        if (current instanceof TrangChuFragment) {
            ((TrangChuFragment) current).reloadTuServer();
        }
    }
}