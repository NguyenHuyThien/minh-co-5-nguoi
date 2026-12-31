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

    private static final String ARG_INITIAL_TAB = "INITIAL_TAB";
    private static final String ARG_INITIAL_FILTER = "INITIAL_FILTER";

    private TabLayout tabKiemDuyet;
    private ViewPager2 viewPagerKiemDuyet;

    public static KiemDuyetFragment newInstance(int initialTab) {
        return newInstance(initialTab, "pending");
    }

    public static KiemDuyetFragment newInstance(int initialTab, String initialFilter) {
        KiemDuyetFragment fragment = new KiemDuyetFragment();
        Bundle args = new Bundle();
        args.putInt(ARG_INITIAL_TAB, initialTab);
        args.putString(ARG_INITIAL_FILTER, initialFilter != null ? initialFilter : "pending");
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

        String initialFilter = "pending";
        int initialTab = 0;
        if (getArguments() != null) {
            initialTab = getArguments().getInt(ARG_INITIAL_TAB, 0);
            String filterArg = getArguments().getString(ARG_INITIAL_FILTER);
            if (filterArg != null && !filterArg.trim().isEmpty()) {
                initialFilter = filterArg.trim();
            }
        }
        final String filterForTabs = initialFilter;

        viewPagerKiemDuyet.setAdapter(new FragmentStateAdapter(this) {
            @NonNull
            @Override
            public Fragment createFragment(int position) {
                if (position == 0) {
                    return DuyetGianHangFragment.newInstance(filterForTabs);
                } else {
                    return DuyetMatHangFragment.newInstance(filterForTabs);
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

        viewPagerKiemDuyet.setCurrentItem(initialTab, false);

        return view;
    }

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
