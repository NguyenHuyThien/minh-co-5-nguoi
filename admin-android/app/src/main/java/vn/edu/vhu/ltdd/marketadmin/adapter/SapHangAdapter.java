package vn.edu.vhu.ltdd.marketadmin.adapter;

import android.graphics.Color;
import android.text.TextUtils;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.recyclerview.widget.RecyclerView;

import java.util.ArrayList;
import java.util.List;

import vn.edu.vhu.ltdd.marketadmin.R;
import vn.edu.vhu.ltdd.marketadmin.model.SapHang;

public class SapHangAdapter extends RecyclerView.Adapter<RecyclerView.ViewHolder> {

    public static final int MODE_LIST = 0;
    public static final int MODE_GRID = 1;

    public interface OnStallClickListener {
        void onStallClick(SapHang sap);
    }

    private final List<SapHang> items = new ArrayList<>();
    private final OnStallClickListener listener;
    private final int mode;

    public SapHangAdapter(List<SapHang> initialData, OnStallClickListener listener, int mode) {
        if (initialData != null) items.addAll(initialData);
        this.listener = listener;
        this.mode = (mode == MODE_LIST) ? MODE_LIST : MODE_GRID;
    }

    public void setData(List<SapHang> list) {
        items.clear();
        if (list != null) items.addAll(list);
        notifyDataSetChanged();
    }

    public void updateData(List<SapHang> list) {
        setData(list);
    }

    @Override
    public int getItemViewType(int position) {
        return mode;
    }

    @NonNull
    @Override
    public RecyclerView.ViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
        LayoutInflater inflater = LayoutInflater.from(parent.getContext());
        View v = inflater.inflate(R.layout.item_sap_hang, parent, false);
        return (viewType == MODE_LIST) ? new ListVH(v) : new GridVH(v);
    }

    @Override
    public void onBindViewHolder(@NonNull RecyclerView.ViewHolder holder, int position) {
        SapHang sap = items.get(position);
        if (holder instanceof ListVH) {
            bindList((ListVH) holder, sap);
        } else if (holder instanceof GridVH) {
            bindGrid((GridVH) holder, sap);
        }
        holder.itemView.setOnClickListener(v -> {
            if (listener != null) listener.onStallClick(sap);
        });
    }

    private void bindGrid(GridVH h, SapHang s) {
        String code = !TextUtils.isEmpty(s.maSap) ? s.maSap : ("Sạp #" + s.stallId);
        h.tvMaSap.setText(code);

        if (s.trangThai == 1) {
            h.layout.setBackgroundResource(R.drawable.bg_stall_pending);
            h.tvDot.setText("●");
            h.tvDot.setTextColor(Color.parseColor("#D97706"));
            h.tvTenChuSap.setText("Chờ duyệt");
            h.tvTenChuSap.setTextColor(Color.parseColor("#B45309"));
        } else if (s.trangThai == 0 || s.trangThai == -1) {
            h.layout.setBackgroundResource(R.drawable.bg_stall_empty);
            h.tvDot.setText("○");
            h.tvDot.setTextColor(Color.parseColor("#2563EB"));
            h.tvTenChuSap.setText("Trống");
            h.tvTenChuSap.setTextColor(Color.parseColor("#334155"));
        } else {
            h.layout.setBackgroundResource(R.drawable.bg_stall_active);
            h.tvDot.setText("●");
            h.tvDot.setTextColor(Color.parseColor("#16A34A"));
            h.tvTenChuSap.setText(!TextUtils.isEmpty(s.tenTieuThuong) ? s.tenTieuThuong : "Hoạt động");
            h.tvTenChuSap.setTextColor(Color.parseColor("#475569"));
        }
    }

    private void bindList(ListVH h, SapHang s) {
        String code = !TextUtils.isEmpty(s.maSap) ? s.maSap : ("Sạp #" + s.stallId);
        String khu = !TextUtils.isEmpty(s.khuVuc) ? s.khuVuc : "Chưa rõ khu";
        String owner = !TextUtils.isEmpty(s.tenTieuThuong) ? s.tenTieuThuong : "Sạp trống";
        h.tvTitle.setText(code + " • " + khu);
        h.tvSubtitle.setText(owner + (!TextUtils.isEmpty(s.soDienThoai) ? " - " + s.soDienThoai : ""));
    }

    @Override
    public int getItemCount() {
        return items.size();
    }

    static class GridVH extends RecyclerView.ViewHolder {
        LinearLayout layout;
        TextView tvMaSap, tvDot, tvTenChuSap;

        GridVH(@NonNull View itemView) {
            super(itemView);
            layout = itemView.findViewById(R.id.layoutStallItem);
            tvMaSap = itemView.findViewById(R.id.tvMaSap);
            tvDot = itemView.findViewById(R.id.tvDotTrangThai);
            tvTenChuSap = itemView.findViewById(R.id.tvTenChuSap);
        }
    }

    static class ListVH extends RecyclerView.ViewHolder {
        TextView tvTitle, tvSubtitle;

        ListVH(@NonNull View itemView) {
            super(itemView);
            tvTitle = itemView.findViewById(R.id.tvMaSap);
            tvSubtitle = itemView.findViewById(R.id.tvTenChuSap);
        }
    }
}