package vn.edu.vhu.ltdd.marketadmin.adapter;

import android.graphics.Color;
import android.text.TextUtils;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ImageView;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.recyclerview.widget.RecyclerView;

import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import vn.edu.vhu.ltdd.marketadmin.R;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;
import vn.edu.vhu.ltdd.marketadmin.model.SapHang;
import vn.edu.vhu.ltdd.marketadmin.model.TieuThuong;

public class TieuThuongAdapter extends RecyclerView.Adapter<TieuThuongAdapter.TieuThuongViewHolder> {

    private List<TieuThuong> listTieuThuong;
    private Map<String, List<SapHang>> sapTheoTieuThuong = new HashMap<>();
    private Map<String, List<String>> lichSuViPhamTheoTT = new HashMap<>();
    private final OnTieuThuongClickListener listener;

    public interface OnTieuThuongClickListener {
        void onTieuThuongClick(TieuThuong tieuThuong);
    }

    public TieuThuongAdapter(List<TieuThuong> listTieuThuong, OnTieuThuongClickListener listener) {
        this.listTieuThuong = listTieuThuong;
        this.listener = listener;
    }

    public void updateData(List<TieuThuong> newList) {
        this.listTieuThuong = newList;
        notifyDataSetChanged();
    }

    public void updateData(List<TieuThuong> newList,
                           Map<String, List<SapHang>> sapMap,
                           Map<String, List<String>> viPhamMap) {
        this.listTieuThuong = newList;
        this.sapTheoTieuThuong = sapMap != null ? sapMap : new HashMap<>();
        this.lichSuViPhamTheoTT = viPhamMap != null ? viPhamMap : new HashMap<>();
        notifyDataSetChanged();
    }

    @NonNull
    @Override
    public TieuThuongViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
        View view = LayoutInflater.from(parent.getContext()).inflate(R.layout.item_tieu_thuong, parent, false);
        return new TieuThuongViewHolder(view);
    }

    @Override
    public void onBindViewHolder(@NonNull TieuThuongViewHolder holder, int position) {
        TieuThuong tt = listTieuThuong.get(position);

        List<SapHang> dsSapSoHuu = laySapTheoKey(tt.maTT);
        if (dsSapSoHuu == null) {
            dsSapSoHuu = MarketRepository.laySapCuaTieuThuong(tt.maTT);
        }
        if (dsSapSoHuu == null) {
            dsSapSoHuu = Collections.emptyList();
        }

        List<String> dsViPham = layViPhamTheoKey(tt.maTT);
        if (dsViPham == null) {
            dsViPham = (tt.lichSuViPham != null ? tt.lichSuViPham : Collections.emptyList());
        }

        int tongSap = dsSapSoHuu.size();
        int soHoatDong = 0;
        int soBiKhoa = 0;
        StringBuilder lyDoKhoa = new StringBuilder();

        for (SapHang s : dsSapSoHuu) {
            if (s == null) continue;
            if (s.trangThai == 2) {
                soHoatDong++;
            } else if (s.trangThai == -2) {
                soBiKhoa++;
                if (lyDoKhoa.length() > 0) lyDoKhoa.append("; ");
                lyDoKhoa.append(s.maSap);
                if (!TextUtils.isEmpty(s.lyDo)) {
                    lyDoKhoa.append(": ").append(s.lyDo.trim());
                }
            }
        }

        String tieuDe = (tt.hoTen == null || tt.hoTen.trim().isEmpty())
                ? "Chưa gán chủ sạp" : tt.hoTen.trim();
        holder.tvMaTT.setText(tieuDe);
        holder.tvHoTenTT.setText("Đang sở hữu: " + tongSap + " sạp hàng");

        String sdtHienThi = (tt.soDienThoai == null || tt.soDienThoai.trim().isEmpty())
                ? "Chưa có" : tt.soDienThoai.trim();
        holder.tvSdtTT.setText("SĐT: " + sdtHienThi);
        holder.tvViPhamTT.setText("Vi phạm: " + dsViPham.size() + " lần");

        if (lyDoKhoa.length() > 0) {
            holder.tvLyDoTT.setVisibility(View.VISIBLE);
            holder.tvLyDoTT.setText("Lý do khóa: " + lyDoKhoa);
        } else {
            holder.tvLyDoTT.setVisibility(View.GONE);
        }

        if (tongSap == 0) {
            holder.tvTrangThaiTT.setText("Chưa có sạp");
            holder.tvTrangThaiTT.setTextColor(Color.parseColor("#475569"));
            holder.tvTrangThaiTT.setBackgroundColor(Color.parseColor("#E2E8F0"));
        } else if (soBiKhoa == tongSap) {
            holder.tvTrangThaiTT.setText("Đã khóa");
            holder.tvTrangThaiTT.setTextColor(Color.parseColor("#B91C1C"));
            holder.tvTrangThaiTT.setBackgroundColor(Color.parseColor("#FEE2E2"));
        } else if (soBiKhoa > 0) {
            holder.tvTrangThaiTT.setText("Khóa " + soBiKhoa + "/" + tongSap);
            holder.tvTrangThaiTT.setTextColor(Color.parseColor("#B45309"));
            holder.tvTrangThaiTT.setBackgroundColor(Color.parseColor("#FEF3C7"));
        } else if (soHoatDong > 0) {
            holder.tvTrangThaiTT.setText("Hoạt động");
            holder.tvTrangThaiTT.setTextColor(Color.parseColor("#15803D"));
            holder.tvTrangThaiTT.setBackgroundColor(Color.parseColor("#DCFCE7"));
        } else {
            holder.tvTrangThaiTT.setText("Chờ duyệt");
            holder.tvTrangThaiTT.setTextColor(Color.parseColor("#B45309"));
            holder.tvTrangThaiTT.setBackgroundColor(Color.parseColor("#FEF3C7"));
        }

        holder.itemView.setOnClickListener(v -> {
            if (listener != null) listener.onTieuThuongClick(tt);
        });
    }

    private List<SapHang> laySapTheoKey(String maTT) {
        if (sapTheoTieuThuong == null || maTT == null) return null;
        if (sapTheoTieuThuong.containsKey(maTT)) {
            return sapTheoTieuThuong.get(maTT);
        }
        String target = maTT.trim();
        for (Map.Entry<String, List<SapHang>> entry : sapTheoTieuThuong.entrySet()) {
            if (entry.getKey() != null && entry.getKey().trim().equalsIgnoreCase(target)) {
                return entry.getValue();
            }
        }
        return null;
    }

    private List<String> layViPhamTheoKey(String maTT) {
        if (lichSuViPhamTheoTT == null || maTT == null) return null;
        if (lichSuViPhamTheoTT.containsKey(maTT)) {
            return lichSuViPhamTheoTT.get(maTT);
        }
        String target = maTT.trim();
        for (Map.Entry<String, List<String>> entry : lichSuViPhamTheoTT.entrySet()) {
            if (entry.getKey() != null && entry.getKey().trim().equalsIgnoreCase(target)) {
                return entry.getValue();
            }
        }
        return null;
    }

    @Override
    public int getItemCount() {
        return listTieuThuong != null ? listTieuThuong.size() : 0;
    }

    static class TieuThuongViewHolder extends RecyclerView.ViewHolder {
        ImageView ivAvatarTT;
        TextView tvMaTT, tvHoTenTT, tvSdtTT, tvViPhamTT, tvLyDoTT, tvTrangThaiTT;

        public TieuThuongViewHolder(@NonNull View itemView) {
            super(itemView);
            ivAvatarTT = itemView.findViewById(R.id.ivAvatarTT);
            tvMaTT = itemView.findViewById(R.id.tvMaTT);
            tvHoTenTT = itemView.findViewById(R.id.tvHoTenTT);
            tvSdtTT = itemView.findViewById(R.id.tvSdtTT);
            tvViPhamTT = itemView.findViewById(R.id.tvViPhamTT);
            tvLyDoTT = itemView.findViewById(R.id.tvLyDoTT);
            tvTrangThaiTT = itemView.findViewById(R.id.tvTrangThaiTT);
        }
    }
}
