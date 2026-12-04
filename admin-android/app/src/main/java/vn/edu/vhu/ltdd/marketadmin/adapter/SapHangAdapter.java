package vn.edu.vhu.ltdd.marketadmin.adapter;

import android.graphics.Color;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;
import androidx.annotation.NonNull;
import androidx.cardview.widget.CardView;
import androidx.recyclerview.widget.RecyclerView;
import java.util.List;

import vn.edu.vhu.ltdd.marketadmin.R;
import vn.edu.vhu.ltdd.marketadmin.model.SapHang;

public class SapHangAdapter extends RecyclerView.Adapter<SapHangAdapter.SapViewHolder> {

    private List<SapHang> listSap;
    private final OnSapClickListener listener;

    public interface OnSapClickListener {
        void onSapClick(SapHang sap);
    }

    public SapHangAdapter(List<SapHang> listSap, OnSapClickListener listener) {
        this.listSap = listSap;
        this.listener = listener;
    }

    public void updateData(List<SapHang> newList) {
        this.listSap = newList;
        notifyDataSetChanged();
    }

    @NonNull
    @Override
    public SapViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
        View view = LayoutInflater.from(parent.getContext()).inflate(R.layout.item_vi_tri_sap, parent, false);
        return new SapViewHolder(view);
    }

    @Override
    public void onBindViewHolder(@NonNull SapViewHolder holder, int position) {
        SapHang sap = listSap.get(position);
        holder.tvMaSap.setText("Sạp " + sap.maSap);
        holder.tvKhuVucLabel.setText(sap.khuVuc);

        if (sap.trangThai == 2) {
            holder.tvChuSap.setText(sap.tenGianHang + " • Chủ: " + sap.tenTieuThuong);
            holder.tvChuSap.setTextColor(Color.parseColor("#334155"));
            holder.tvTrangThaiBadge.setText("Hoạt động");
            holder.tvTrangThaiBadge.setTextColor(Color.parseColor("#15803D"));
            holder.cardTrangThaiBadge.setCardBackgroundColor(Color.parseColor("#DCFCE7"));
        } else if (sap.trangThai == 1) {
            holder.tvChuSap.setText("Hồ sơ chờ duyệt: " + sap.tenGianHang + " (" + sap.tenTieuThuong + ")");
            holder.tvChuSap.setTextColor(Color.parseColor("#B45309"));
            holder.tvTrangThaiBadge.setText("Chờ duyệt");
            holder.tvTrangThaiBadge.setTextColor(Color.parseColor("#B45309"));
            holder.cardTrangThaiBadge.setCardBackgroundColor(Color.parseColor("#FEF3C7"));
        } else if (sap.trangThai == -2) {
            String chu = (sap.tenTieuThuong != null && !sap.tenTieuThuong.isEmpty()) ? "Chủ: " + sap.tenTieuThuong + " • " : "";
            holder.tvChuSap.setText(chu + "Khóa: " + sap.lyDo);
            holder.tvChuSap.setTextColor(Color.parseColor("#B91C1C"));
            holder.tvTrangThaiBadge.setText("Tạm khóa");
            holder.tvTrangThaiBadge.setTextColor(Color.parseColor("#B91C1C"));
            holder.cardTrangThaiBadge.setCardBackgroundColor(Color.parseColor("#FEE2E2"));
        } else {
            holder.tvChuSap.setText("Sạp trống • Sẵn sàng đăng ký");
            holder.tvChuSap.setTextColor(Color.parseColor("#64748B"));
            holder.tvTrangThaiBadge.setText("Sạp trống");
            holder.tvTrangThaiBadge.setTextColor(Color.parseColor("#475569"));
            holder.cardTrangThaiBadge.setCardBackgroundColor(Color.parseColor("#E2E8F0"));
        }

        String khuLower = (sap.khuVuc != null) ? sap.khuVuc.toLowerCase() : "";
        if (khuLower.contains("rau")) {
            holder.tvEmojiKhuVuc.setText("🥬");
            holder.cardIconBg.setCardBackgroundColor(Color.parseColor("#DCFCE7"));
        } else if (khuLower.contains("thịt") || khuLower.contains("cá") || khuLower.contains("thực phẩm")) {
            holder.tvEmojiKhuVuc.setText("🥩");
            holder.cardIconBg.setCardBackgroundColor(Color.parseColor("#FEE2E2"));
        } else if (khuLower.contains("khô")) {
            holder.tvEmojiKhuVuc.setText("🥜");
            holder.cardIconBg.setCardBackgroundColor(Color.parseColor("#FEF3C7"));
        } else {
            holder.tvEmojiKhuVuc.setText("🍳");
            holder.cardIconBg.setCardBackgroundColor(Color.parseColor("#E0E7FF"));
        }

        holder.itemView.setOnClickListener(v -> listener.onSapClick(sap));
    }

    @Override
    public int getItemCount() {
        return listSap.size();
    }

    static class SapViewHolder extends RecyclerView.ViewHolder {
        CardView cardIconBg, cardTrangThaiBadge;
        TextView tvEmojiKhuVuc, tvMaSap, tvKhuVucLabel, tvChuSap, tvTrangThaiBadge;

        public SapViewHolder(@NonNull View itemView) {
            super(itemView);
            cardIconBg = itemView.findViewById(R.id.cardIconBg);
            cardTrangThaiBadge = itemView.findViewById(R.id.cardTrangThaiBadge);
            tvEmojiKhuVuc = itemView.findViewById(R.id.tvEmojiKhuVuc);
            tvMaSap = itemView.findViewById(R.id.tvMaSap);
            tvKhuVucLabel = itemView.findViewById(R.id.tvKhuVucLabel);
            tvChuSap = itemView.findViewById(R.id.tvChuSap);
            tvTrangThaiBadge = itemView.findViewById(R.id.tvTrangThaiBadge);
        }
    }
}