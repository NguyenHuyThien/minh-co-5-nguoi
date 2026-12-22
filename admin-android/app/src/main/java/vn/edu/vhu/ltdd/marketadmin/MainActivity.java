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
import androidx.fragment.app.FragmentTransaction;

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

    private Fragment activeFragment;
    private TrangChuFragment trangChuFragment;
    private SoDoChoFragment soDoChoFragment;
    private TieuThuongFragment tieuThuongFragment;
    private DonDiChoFragment donDiChoFragment;
    private BaoCaoFragment baoCaoFragment;
    private HoSoFragment hoSoFragment;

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

        khoiPhucHoacKhoiTaoTabChinh(savedInstanceState);
        capNhatThanhTieuDeVaNav();
    }

    private void khoiPhucHoacKhoiTaoTabChinh(Bundle savedInstanceState) {
        FragmentManager fm = getSupportFragmentManager();
        if (savedInstanceState != null) {
            trangChuFragment = (TrangChuFragment) fm.findFragmentByTag("TAB_TRANG_CHU");
            soDoChoFragment = (SoDoChoFragment) fm.findFragmentByTag("TAB_CHO");
            tieuThuongFragment = (TieuThuongFragment) fm.findFragmentByTag("TAB_TIEU_THUONG");
            donDiChoFragment = (DonDiChoFragment) fm.findFragmentByTag("TAB_DON_HANG");
            baoCaoFragment = (BaoCaoFragment) fm.findFragmentByTag("TAB_BAO_CAO");
            hoSoFragment = (HoSoFragment) fm.findFragmentByTag("TAB_TOI");

            if (trangChuFragment != null && !trangChuFragment.isHidden()) {
                activeFragment = trangChuFragment;
            } else if (soDoChoFragment != null && !soDoChoFragment.isHidden()) {
                activeFragment = soDoChoFragment;
            } else if (tieuThuongFragment != null && !tieuThuongFragment.isHidden()) {
                activeFragment = tieuThuongFragment;
            } else if (donDiChoFragment != null && !donDiChoFragment.isHidden()) {
                activeFragment = donDiChoFragment;
            } else if (baoCaoFragment != null && !baoCaoFragment.isHidden()) {
                activeFragment = baoCaoFragment;
            } else if (hoSoFragment != null && !hoSoFragment.isHidden()) {
                activeFragment = hoSoFragment;
            } else {
                activeFragment = trangChuFragment;
            }
            return;
        }

        trangChuFragment = new TrangChuFragment();
        activeFragment = trangChuFragment;
        fm.beginTransaction()
                .add(R.id.fragment_container, trangChuFragment, "TAB_TRANG_CHU")
                .commit();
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
            if (trangChuFragment == null) trangChuFragment = new TrangChuFragment();
            chuyenTabChinh(trangChuFragment, "TAB_TRANG_CHU", "Trang chủ quản lý chợ");
            dongBoTabNav(R.id.nav_trang_chu);
            return true;
        }
        if (id == R.id.nav_cho) {
            if (soDoChoFragment == null) soDoChoFragment = new SoDoChoFragment();
            chuyenTabChinh(soDoChoFragment, "TAB_CHO", "Quản lý sơ đồ chợ");
            dongBoTabNav(R.id.nav_cho);
            return true;
        }
        if (id == R.id.nav_tieu_thuong) {
            if (tieuThuongFragment == null) tieuThuongFragment = new TieuThuongFragment();
            chuyenTabChinh(tieuThuongFragment, "TAB_TIEU_THUONG", "Quản lý tiểu thương");
            dongBoTabNav(R.id.nav_tieu_thuong);
            return true;
        }
        if (id == R.id.nav_don_hang) {
            if (donDiChoFragment == null) donDiChoFragment = new DonDiChoFragment();
            chuyenTabChinh(donDiChoFragment, "TAB_DON_HANG", "Theo dõi đơn đi chợ hộ");
            dongBoTabNav(R.id.nav_don_hang);
            return true;
        }
        if (id == R.id.nav_bao_cao) {
            if (baoCaoFragment == null) baoCaoFragment = new BaoCaoFragment();
            chuyenTabChinh(baoCaoFragment, "TAB_BAO_CAO", "Báo cáo thống kê");
            dongBoTabNav(R.id.nav_bao_cao);
            return true;
        }
        if (id == R.id.nav_toi) {
            if (hoSoFragment == null) hoSoFragment = new HoSoFragment();
            chuyenTabChinh(hoSoFragment, "TAB_TOI", "Hồ sơ");
            dongBoTabNav(R.id.nav_toi);
            return true;
        }
        return false;
    }

    private void chuyenTabChinh(Fragment target, String tag, String title) {
        FragmentManager fm = getSupportFragmentManager();
        if (fm.getBackStackEntryCount() > 0) {
            fm.popBackStack(null, FragmentManager.POP_BACK_STACK_INCLUSIVE);
        }

        FragmentTransaction tx = fm.beginTransaction();
        if (activeFragment != null && activeFragment != target && activeFragment.isAdded()) {
            tx.hide(activeFragment);
        }
        if (!target.isAdded()) {
            tx.add(R.id.fragment_container, target, tag);
        } else {
            tx.show(target);
        }
        tx.commit();

        activeFragment = target;
        capNhatTieuDeManHinh(title, false);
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
        FragmentManager fm = getSupportFragmentManager();
        FragmentTransaction tx = fm.beginTransaction();
        if (activeFragment != null && activeFragment.isAdded()) {
            tx.hide(activeFragment);
        }
        tx.replace(R.id.fragment_container, fragment)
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
        FragmentManager fm = getSupportFragmentManager();
        int count = fm.getBackStackEntryCount();
        boolean dangOManCon = count > 0;

        if (!dangOManCon) {
            FragmentTransaction tx = fm.beginTransaction();
            Fragment currentContainerFrag = fm.findFragmentById(R.id.fragment_container);
            if (currentContainerFrag != null && !laManHinhTabChinh(currentContainerFrag)) {
                tx.remove(currentContainerFrag);
            }
            if (activeFragment != null && activeFragment.isAdded()) {
                tx.show(activeFragment);
            } else if (trangChuFragment != null && trangChuFragment.isAdded()) {
                activeFragment = trangChuFragment;
                tx.show(trangChuFragment);
            }
            tx.commit();

            String title = layTieuDeMacDinh(activeFragment);
            capNhatTieuDeManHinh(title, false);
            dongBoTabNavTheoFragment(activeFragment);
        } else {
            String title = fm.getBackStackEntryAt(count - 1).getName();
            Fragment current = fm.findFragmentById(R.id.fragment_container);
            String resolvedTitle = title != null ? title : layTieuDeMacDinh(current);
            boolean hienNutBack = current != null && !laManHinhTabChinh(current);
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
        if (trangChuFragment != null && trangChuFragment.isAdded()) {
            trangChuFragment.reloadTuServer();
        }
    }
}
