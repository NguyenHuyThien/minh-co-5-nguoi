package vn.edu.vhu.ltdd.marketadmin;

import android.graphics.Color;
import android.graphics.PorterDuff;
import android.graphics.drawable.Drawable;
import android.os.Bundle;
import android.view.MenuItem;
import android.view.View;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.Spinner;

import androidx.annotation.NonNull;
import androidx.appcompat.app.AppCompatActivity;
import androidx.appcompat.widget.Toolbar;
import androidx.core.graphics.Insets;
import androidx.core.graphics.drawable.DrawableCompat;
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
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class MainActivity extends AppCompatActivity {

    private View appBarContainer;
    private Toolbar toolbar;
    private Spinner spMainChonCho;
    private BottomNavigationView bottomNav;
    private boolean dangDongBoNav = false;
    private final List<ApiModels.Market> dsCho = new ArrayList<>();

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_main);

        appBarContainer = findViewById(R.id.appBarContainer);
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
        apDungInsetsChoBottomNav();
        getSupportFragmentManager().addOnBackStackChangedListener(this::capNhatThanhTieuDeVaNav);

        thietLapSpinnerCho();

        if (savedInstanceState == null) {
            getSupportFragmentManager().beginTransaction()
                    .replace(R.id.fragment_container, new TrangChuFragment())
                    .commit();
        }
        capNhatThanhTieuDeVaNav();
    }

    @Override
    public boolean onOptionsItemSelected(@NonNull MenuItem item) {
        if (item.getItemId() == android.R.id.home) {
            getOnBackPressedDispatcher().onBackPressed();
            return true;
        }
        return super.onOptionsItemSelected(item);
    }

    private void apDungInsetsChoToolbar() {
        View target = appBarContainer != null ? appBarContainer : toolbar;
        if (target == null) return;

        final int baseLeft = target.getPaddingLeft();
        final int baseTop = target.getPaddingTop();
        final int baseRight = target.getPaddingRight();
        final int baseBottom = target.getPaddingBottom();

        ViewCompat.setOnApplyWindowInsetsListener(target, (v, insets) -> {
            Insets statusBar = insets.getInsets(WindowInsetsCompat.Type.statusBars());
            v.setPadding(baseLeft, baseTop + statusBar.top, baseRight, baseBottom);
            if (toolbar != null) {
                toolbar.post(this::dongBoMauVaCanLeNavigationIcon);
            }
            return insets;
        });
    }

    private void apDungInsetsChoBottomNav() {
        if (bottomNav == null) return;
        final int baseLeft = bottomNav.getPaddingLeft();
        final int baseTop = bottomNav.getPaddingTop();
        final int baseRight = bottomNav.getPaddingRight();
        final int baseBottom = bottomNav.getPaddingBottom();

        ViewCompat.setOnApplyWindowInsetsListener(bottomNav, (v, insets) -> {
            Insets navBar = insets.getInsets(WindowInsetsCompat.Type.navigationBars());
            v.setPadding(baseLeft, baseTop, baseRight, baseBottom + navBar.bottom);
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
            moFragmentCon(new HoSoFragment(), "Hồ sơ");
            return true;
        }
        return false;
    }

    private void veTrangChu() {
        FragmentManager fm = getSupportFragmentManager();
        fm.popBackStack(null, FragmentManager.POP_BACK_STACK_INCLUSIVE);
        fm.beginTransaction()
                .replace(R.id.fragment_container, new TrangChuFragment())
                .commit();
        capNhatTieuDeManHinh("Trang chủ quản lý chợ", false);
        dongBoTabNav(R.id.nav_trang_chu);
    }

    private boolean laManHinhTabChinh(Fragment fragment) {
        return fragment instanceof TrangChuFragment
                || fragment instanceof SoDoChoFragment
                || fragment instanceof TieuThuongFragment
                || fragment instanceof DonDiChoFragment
                || fragment instanceof BaoCaoFragment
                || fragment instanceof HoSoFragment;
    }

    public void moFragmentCon(Fragment fragment, String title) {
        getSupportFragmentManager().beginTransaction()
                .replace(R.id.fragment_container, fragment)
                .addToBackStack(title)
                .commit();
        capNhatTieuDeManHinh(title, !laManHinhTabChinh(fragment));
        dongBoTabNavTheoFragment(fragment);
    }

    private void capNhatTieuDeManHinh(String title, boolean hienNutBack) {
        if (toolbar != null) {
            toolbar.setTitle(title);
            toolbar.setTitleTextColor(Color.WHITE);
        }
        if (getSupportActionBar() != null) {
            getSupportActionBar().setDisplayHomeAsUpEnabled(hienNutBack);
            getSupportActionBar().setTitle(title);
        }
        if (toolbar != null) {
            if (hienNutBack) {
                toolbar.post(this::dongBoMauVaCanLeNavigationIcon);
            } else {
                toolbar.setNavigationIcon(null);
            }
        }
    }

    private void dongBoMauVaCanLeNavigationIcon() {
        if (toolbar == null) return;
        Drawable navIcon = toolbar.getNavigationIcon();
        if (navIcon != null) {
            Drawable wrapped = DrawableCompat.wrap(navIcon.mutate());
            DrawableCompat.setTintMode(wrapped, PorterDuff.Mode.SRC_IN);
            DrawableCompat.setTint(wrapped, Color.WHITE);
            toolbar.setNavigationIcon(wrapped);
        }
        for (int i = 0; i < toolbar.getChildCount(); i++) {
            View child = toolbar.getChildAt(i);
            if (child instanceof ImageButton) {
                ImageButton navButton = (ImageButton) child;
                navButton.setColorFilter(Color.WHITE, PorterDuff.Mode.SRC_IN);
                navButton.setMinimumHeight(0);
                navButton.setPadding(0, 0, 0, 0);
                navButton.setScaleType(ImageView.ScaleType.CENTER_INSIDE);
            }
        }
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
        } else if (fragment instanceof HoSoFragment) {
            dongBoTabNav(R.id.nav_toi);
        } else if (fragment instanceof TrangChuFragment) {
            dongBoTabNav(R.id.nav_trang_chu);
        } else if (fragment instanceof KiemDuyetFragment) {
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
        Fragment current = getSupportFragmentManager().findFragmentById(R.id.fragment_container);

        if (!dangOManCon) {
            capNhatTieuDeManHinh("Trang chủ quản lý chợ", false);
            dongBoTabNav(R.id.nav_trang_chu);
        } else {
            String title = getSupportFragmentManager().getBackStackEntryAt(count - 1).getName();
            String resolvedTitle = title != null ? title : layTieuDeMacDinh(current);
            boolean hienNutBack = !laManHinhTabChinh(current);
            capNhatTieuDeManHinh(resolvedTitle, hienNutBack);
            dongBoTabNavTheoFragment(current);
        }
    }

    private String layTieuDeMacDinh(Fragment fragment) {
        if (fragment instanceof SoDoChoFragment) return "Quản lý sơ đồ chợ";
        if (fragment instanceof TieuThuongFragment) return "Quản lý tiểu thương";
        if (fragment instanceof DonDiChoFragment) return "Theo dõi đơn đi chợ hộ";
        if (fragment instanceof BaoCaoFragment) return "Báo cáo thống kê";
        if (fragment instanceof HoSoFragment) return "Hồ sơ";
        if (fragment instanceof KiemDuyetFragment) return "Kiểm duyệt";
        return "Trang chủ quản lý chợ";
    }

    private void thietLapSpinnerCho() {
        spMainChonCho = findViewById(R.id.spMainChonCho);
        if (spMainChonCho == null) return;

        ApiClient.get(this).getMarkets().enqueue(new Callback<>() {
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
