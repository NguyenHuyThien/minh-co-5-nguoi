package vn.edu.vhu.ltdd.marketadmin;

import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewParent;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.viewpager2.adapter.FragmentStateAdapter;
import androidx.viewpager2.widget.ViewPager2;

import com.google.android.material.badge.BadgeDrawable;
import com.google.android.material.card.MaterialCardView;
import com.google.android.material.tabs.TabLayout;
import com.google.android.material.tabs.TabLayoutMediator;

public class KiemDuyetFragment extends Fragment {

    private TabLayout tabKiemDuyet;
    private ViewPager2 viewPagerKiemDuyet;

    public static KiemDuyetFragment newInstance(int initialTab) {
        KiemDuyetFragment fragment = new KiemDuyetFragment();
        Bundle args = new Bundle();
        args.putInt("INITIAL_TAB", initialTab);
        fragment.setArguments(args);
        return fragment;
    }

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.activity_kiem_duyet_fragment, container, false);

        tabKiemDuyet = view.findViewById(R.id.tabKiemDuyet);
        viewPagerKiemDuyet = view.findViewById(R.id.viewPagerKiemDuyet);

        viewPagerKiemDuyet.setAdapter(new FragmentStateAdapter(this) {
            @NonNull
            @Override
            public Fragment createFragment(int position) {
                if (position == 0) {
                    return new DuyetGianHangFragment();
                } else {
                    return new DuyetMatHangFragment();
                }
            }

            @Override
            public int getItemCount() {
                return 2;
            }
        });

        new TabLayoutMediator(tabKiemDuyet, viewPagerKiemDuyet, (tab, position) -> {
            if (position == 0) {
                tab.setText("Hồ sơ sạp hàng");
            } else {
                tab.setText("Mặt hàng đăng ký");
            }
        }).attach();

        if (getArguments() != null) {
            int initialTab = getArguments().getInt("INITIAL_TAB", 0);
            viewPagerKiemDuyet.setCurrentItem(initialTab, false);
        }

        return view;
    }

    // Dùng nếu muốn hiện số lượng chờ duyệt trực tiếp trên TabLayout
    public void capNhatBadgeTab(int tabIndex, int soLuongChoDuyet) {
        if (tabKiemDuyet == null) return;
        TabLayout.Tab tab = tabKiemDuyet.getTabAt(tabIndex);
        if (tab == null) return;

        BadgeDrawable badge = tab.getOrCreateBadge();
        if (soLuongChoDuyet > 0) {
            badge.setVisible(true);
            badge.setNumber(soLuongChoDuyet);
            badge.setBackgroundColor(Color.parseColor("#DC2626"));
            badge.setBadgeTextColor(Color.WHITE);
        } else {
            badge.setVisible(false);
            badge.clearNumber();
        }
    }

    // Helper dùng chung cho chip/nút lọc "Chờ duyệt" trong DuyetGianHangFragment & DuyetMatHangFragment
    public static void capNhatTagChoDuyet(TextView tvTag, int soLuongChoDuyet) {
        if (tvTag == null) return;

        boolean coChoDuyet = soLuongChoDuyet > 0;
        tvTag.setText(soLuongChoDuyet >= 0 ? String.valueOf(soLuongChoDuyet) : "--");

        int bgColor = coChoDuyet
                ? Color.parseColor("#DC2626")
                : Color.parseColor("#FFFFFF");
        int textColor = coChoDuyet
                ? Color.WHITE
                : Color.parseColor("#64748B");
        int strokeColor = coChoDuyet
                ? Color.parseColor("#DC2626")
                : Color.parseColor("#E2E8F0");
        int strokeWidthPx = (int) (1 * tvTag.getResources().getDisplayMetrics().density);

        ViewParent parent = tvTag.getParent();
        if (parent instanceof MaterialCardView) {
            MaterialCardView card = (MaterialCardView) parent;
            card.setCardBackgroundColor(bgColor);
            card.setStrokeColor(strokeColor);
            card.setStrokeWidth(strokeWidthPx);
        } else if (parent instanceof View) {
            GradientDrawable bg = new GradientDrawable();
            bg.setColor(bgColor);
            bg.setCornerRadius(999f);
            bg.setStroke(strokeWidthPx, strokeColor);
            ((View) parent).setBackground(bg);
        }

        tvTag.setTextColor(textColor);
    }
}