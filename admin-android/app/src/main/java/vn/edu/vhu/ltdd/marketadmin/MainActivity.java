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
import android.widget.Toast;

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
import java.util.Collections;
import java.util.List;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class MainActivity extends AppCompatActivity {

    private static final String TAG_TRANG_CHU = "TAB_TRANG_CHU";
    private static final String TAG_CHO = "TAB_CHO";
    private static final String TAG_TIEU_THUONG = "TAB_TIEU_THUONG";
    private static final String TAG_DON_HANG = "TAB_DON_HANG";
    private static final String TAG_BAO_CAO = "TAB_BAO_CAO";
    private static final String TAG_TOI = "TAB_TOI";

    private View appBarContainer;
    private View cardChonChoMain;
    private Toolbar toolbar;
    private Spinner spMainChonCho;
    private BottomNavigationView bottomNav;
    private boolean dangDongBoNav = false;
    private final List<ApiModels.Market> dsCho = new ArrayList<>();

    private Fragment activeFragment;
    private String activeTag;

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
        cardChonChoMain = findViewById(R.id.cardChonChoMain);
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

        trangChuFragment = (TrangChuFragment) fm.findFragmentByTag(TAG_TRANG_CHU);
        soDoChoFragment = (SoDoChoFragment) fm.findFragmentByTag(TAG_CHO);
        tieuThuongFragment = (TieuThuongFragment) fm.findFragmentByTag(TAG_TIEU_THUONG);
        donDiChoFragment = (DonDiChoFragment) fm.findFragmentByTag(TAG_DON_HANG);
        baoCaoFragment = (BaoCaoFragment) fm.findFragmentByTag(TAG_BAO_CAO);
        hoSoFragment = (HoSoFragment) fm.findFragmentByTag(TAG_TOI);

        if (savedInstanceState != null) {
            if (trangChuFragment != null && !trangChuFragment.isHidden()) {
                activeFragment = trangChuFragment;
                activeTag = TAG_TRANG_CHU;
            } else if (soDoChoFragment != null && !soDoChoFragment.isHidden()) {
                activeFragment = soDoChoFragment;
                activeTag = TAG_CHO;
            } else if (tieuThuongFragment != null && !tieuThuongFragment.isHidden()) {
                activeFragment = tieuThuongFragment;
                activeTag = TAG_TIEU_THUONG;
            } else if (donDiChoFragment != null && !donDiChoFragment.isHidden()) {
                activeFragment = donDiChoFragment;
                activeTag = TAG_DON_HANG;
            } else if (baoCaoFragment != null && !baoCaoFragment.isHidden()) {
                activeFragment = baoCaoFragment;
                activeTag = TAG_BAO_CAO;
            } else if (hoSoFragment != null && !hoSoFragment.isHidden()) {
                activeFragment = hoSoFragment;
                activeTag = TAG_TOI;
            } else {
                Fragment[] allTabs = {
                        trangChuFragment, soDoChoFragment, tieuThuongFragment,
                        donDiChoFragment, baoCaoFragment, hoSoFragment
                };
                String[] allTags = {
                        TAG_TRANG_CHU, TAG_CHO, TAG_TIEU_THUONG,
                        TAG_DON_HANG, TAG_BAO_CAO, TAG_TOI
                };
                for (int i = 0; i < allTabs.length; i++) {
                    Fragment f = allTabs[i];
                    if (f != null && f.isAdded()) {
                        activeFragment = f;
                        activeTag = allTags[i];
                        break;
                    }
                }
            }

            if (activeFragment != null) {
                return;
            }
        }

        if (trangChuFragment == null) {
            trangChuFragment = new TrangChuFragment();
        }
        activeFragment = trangChuFragment;
        activeTag = TAG_TRANG_CHU;

        if (!trangChuFragment.isAdded()) {
            FragmentTransaction tx = fm.beginTransaction();
            tx.add(R.id.fragment_container, trangChuFragment, TAG_TRANG_CHU);
            commitAnToan(fm, tx);
        }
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
            chuyenTabChinh(trangChuFragment, TAG_TRANG_CHU, "Trang chủ quản lý chợ");
            return true;
        }
        if (id == R.id.nav_cho) {
            if (soDoChoFragment == null) soDoChoFragment = new SoDoChoFragment();
            chuyenTabChinh(soDoChoFragment, TAG_CHO, "Quản lý sơ đồ chợ");
            return true;
        }
        if (id == R.id.nav_tieu_thuong) {
            if (tieuThuongFragment == null) tieuThuongFragment = new TieuThuongFragment();
            chuyenTabChinh(tieuThuongFragment, TAG_TIEU_THUONG, "Quản lý tiểu thương");
            return true;
        }
        if (id == R.id.nav_don_hang) {
            if (donDiChoFragment == null) donDiChoFragment = new DonDiChoFragment();
            chuyenTabChinh(donDiChoFragment, TAG_DON_HANG, "Theo dõi đơn đi chợ hộ");
            return true;
        }
        if (id == R.id.nav_bao_cao) {
            if (baoCaoFragment == null) baoCaoFragment = new BaoCaoFragment();
            chuyenTabChinh(baoCaoFragment, TAG_BAO_CAO, "Báo cáo thống kê");
            return true;
        }
        if (id == R.id.nav_toi) {
            if (hoSoFragment == null) hoSoFragment = new HoSoFragment();
            chuyenTabChinh(hoSoFragment, TAG_TOI, "Hồ sơ");
            return true;
        }
        return false;
    }

    private void chuyenTabChinh(Fragment target, String tag, String title) {
        FragmentManager fm = getSupportFragmentManager();
        if (fm.isStateSaved()) return;

        if (fm.getBackStackEntryCount() > 0) {
            fm.popBackStackImmediate(null, FragmentManager.POP_BACK_STACK_INCLUSIVE);
        }

        Fragment existing = fm.findFragmentByTag(tag);
        Fragment toShow = existing != null ? existing : target;

        if (activeFragment == toShow && tag.equals(activeTag) && toShow.isAdded()) {
            capNhatTieuDeManHinh(title, false);
            capNhatHienThiChromeTheoFragment(toShow);
            return;
        }

        FragmentTransaction tx = fm.beginTransaction();
        if (activeFragment != null && activeFragment != toShow && activeFragment.isAdded()) {
            tx.hide(activeFragment);
        }
        if (!toShow.isAdded()) {
            tx.add(R.id.fragment_container, toShow, tag);
        } else {
            tx.show(toShow);
        }
        commitAnToan(fm, tx);

        activeFragment = toShow;
        activeTag = tag;
        dongBoTabNavTheoFragment(toShow);
        capNhatTieuDeManHinh(title, false);
        capNhatHienThiChromeTheoFragment(toShow);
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
        if (fm.isStateSaved()) return;

        FragmentTransaction tx = fm.beginTransaction();
        if (activeFragment != null && activeFragment.isAdded()) {
            tx.hide(activeFragment);
        }
        tx.replace(R.id.fragment_container, fragment)
                .addToBackStack(title);
        commitAnToan(fm, tx);

        capNhatTieuDeManHinh(title, !laManHinhTabChinh(fragment));
        dongBoTabNavTheoFragment(fragment);
        capNhatHienThiChromeTheoFragment(fragment);
    }

    private void commitAnToan(FragmentManager fm, FragmentTransaction tx) {
        if (fm.isStateSaved()) {
            tx.commitAllowingStateLoss();
        } else {
            tx.commit();
        }
    }

    private void capNhatHienThiChromeTheoFragment(Fragment fragment) {
        boolean laManHoSo = fragment instanceof HoSoFragment;
        if (appBarContainer != null) {
            appBarContainer.setVisibility(laManHoSo ? View.GONE : View.VISIBLE);
        }
        if (cardChonChoMain != null) {
            cardChonChoMain.setVisibility(laManHoSo ? View.GONE : View.VISIBLE);
        } else if (spMainChonCho != null) {
            spMainChonCho.setVisibility(laManHoSo ? View.GONE : View.VISIBLE);
        }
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
        int targetMenuId;
        if (fragment instanceof SoDoChoFragment) {
            targetMenuId = R.id.nav_cho;
        } else if (fragment instanceof TieuThuongFragment) {
            targetMenuId = R.id.nav_tieu_thuong;
        } else if (fragment instanceof DonDiChoFragment) {
            targetMenuId = R.id.nav_don_hang;
        } else if (fragment instanceof BaoCaoFragment) {
            targetMenuId = R.id.nav_bao_cao;
        } else if (fragment instanceof HoSoFragment) {
            targetMenuId = R.id.nav_toi;
        } else if (fragment instanceof KiemDuyetFragment) {
            targetMenuId = R.id.nav_cho;
        } else {
            targetMenuId = R.id.nav_trang_chu;
        }

        if (bottomNav != null && bottomNav.getSelectedItemId() != targetMenuId) {
            dongBoTabNav(targetMenuId);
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
            if (activeFragment == null || !activeFragment.isAdded()) {
                Fragment current = fm.findFragmentById(R.id.fragment_container);
                if (current != null && laManHinhTabChinh(current)) {
                    activeFragment = current;
                    activeTag = current.getTag();
                } else if (trangChuFragment != null && trangChuFragment.isAdded()) {
                    activeFragment = trangChuFragment;
                    activeTag = TAG_TRANG_CHU;
                }
            }

            String title = layTieuDeMacDinh(activeFragment);
            capNhatTieuDeManHinh(title, false);
            dongBoTabNavTheoFragment(activeFragment);
            capNhatHienThiChromeTheoFragment(activeFragment);
        } else {
            String title = fm.getBackStackEntryAt(count - 1).getName();
            Fragment current = fm.findFragmentById(R.id.fragment_container);
            String resolvedTitle = title != null ? title : layTieuDeMacDinh(current);
            boolean hienNutBack = current != null && !laManHinhTabChinh(current);
            capNhatTieuDeManHinh(resolvedTitle, hienNutBack);
            dongBoTabNavTheoFragment(current);
            capNhatHienThiChromeTheoFragment(current);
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

        spMainChonCho.setEnabled(false);
        spMainChonCho.setAdapter(new ArrayAdapter<>(
                this,
                android.R.layout.simple_spinner_dropdown_item,
                Collections.singletonList("Đang tải danh sách chợ...")
        ));

        ApiClient.get(this).getMarkets().enqueue(new Callback<>() {
            @Override
            public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Market>> call,
                                   @NonNull Response<ApiModels.ListResponse<ApiModels.Market>> response) {
                if (isFinishing() || isDestroyed() || spMainChonCho == null) return;

                if (!response.isSuccessful() || response.body() == null
                        || response.body().data == null || response.body().data.isEmpty()) {
                    hienFallbackSpinnerCho("Không có dữ liệu chợ");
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
            public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Market>> call, @NonNull Throwable t) {
                if (isFinishing() || isDestroyed() || spMainChonCho == null) return;
                hienFallbackSpinnerCho("Lỗi tải danh sách chợ");
                Toast.makeText(MainActivity.this, "Không tải được danh sách chợ.", Toast.LENGTH_SHORT).show();
            }
        });
    }

    private void hienFallbackSpinnerCho(String thongBao) {
        spMainChonCho.setEnabled(false);
        spMainChonCho.setAdapter(new ArrayAdapter<>(
                MainActivity.this,
                android.R.layout.simple_spinner_dropdown_item,
                Collections.singletonList(thongBao)
        ));
    }

    private void thongBaoFragmentDangMoDoiCho() {
        if (trangChuFragment != null && trangChuFragment.isAdded()) {
            trangChuFragment.reloadTuServer();
        }
    }
}
