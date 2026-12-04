package vn.edu.vhu.ltdd.marketadmin.model;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;

public class MarketRepository {
    public static final List<SapHang> dsSap = new ArrayList<>();
    public static final List<TieuThuong> dsTieuThuong = new ArrayList<>();
    private static final Map<String, String> areaNameMap = new HashMap<>();
    private static boolean daKhoiTao = false;

    public static void khoiTaoDuLieu() {
        if (daKhoiTao) return;
        daKhoiTao = true;

        dsSap.clear();
        dsTieuThuong.clear();
    }

    public static void capNhatDanhSachKhuVuc(List<ApiModels.Area> areas) {
        areaNameMap.clear();
        if (areas == null) return;
        for (ApiModels.Area area : areas) {
            if (area != null && area.id != null && !area.id.trim().isEmpty()
                    && area.name != null && !area.name.trim().isEmpty()) {
                areaNameMap.put(area.id.trim(), area.name.trim());
            }
        }
    }

    public static String layTenKhuVuc(String areaId) {
        if (areaId != null && !areaId.trim().isEmpty()) {
            String mapped = areaNameMap.get(areaId.trim());
            if (mapped != null && !mapped.isEmpty()) {
                return mapped;
            }
        }
        return chuanHoaTenKhuVuc(areaId);
    }

    public static List<SapHang> laySapCuaTieuThuong(String maTT) {
        khoiTaoDuLieu();
        List<SapHang> ketQua = new ArrayList<>();
        for (SapHang sap : dsSap) {
            if (sap.maTT != null && sap.maTT.equalsIgnoreCase(maTT) && (sap.trangThai == 2 || sap.trangThai == -2)) {
                ketQua.add(sap);
            }
        }
        return ketQua;
    }

    public static TieuThuong timTieuThuongTheoMa(String maTT) {
        khoiTaoDuLieu();
        if (maTT == null) return null;
        for (TieuThuong tt : dsTieuThuong) {
            if (tt.maTT != null && tt.maTT.equalsIgnoreCase(maTT)) {
                return tt;
            }
        }
        return null;
    }

    public static void duyetHoSoSap(SapHang sap) {
        sap.trangThai = 2;
        sap.lyDo = "";
        TieuThuong tt = timTieuThuongTheoMa(sap.maTT);
        if (tt == null) {
            dsTieuThuong.add(new TieuThuong(sap.maTT, sap.tenTieuThuong, sap.soDienThoai));
        }
    }

    public static void tuChoiHoSoSap(SapHang sap, String lyDo) {
        sap.trangThai = -1;
        sap.lyDo = lyDo;
    }

    public static void traSapVeTrong(SapHang sap) {
        sap.tenGianHang = "";
        sap.maTT = "";
        sap.tenTieuThuong = "";
        sap.soDienThoai = "";
        sap.ngayDangKy = "";
        sap.trangThai = 0;
        sap.lyDo = "";
    }

    public static void khoaSap(SapHang sap, String lyDo) {
        sap.trangThai = -2;
        sap.lyDo = lyDo;
    }

    public static void moKhoaSap(SapHang sap) {
        sap.trangThai = (sap.maTT != null && !sap.maTT.isEmpty()) ? 2 : 0;
        sap.lyDo = "";
    }

    public interface OnMarketChangeListener {
        void onMarketChanged(String marketId, String marketName);
    }

    public static String currentMarketId = null;
    public static String currentMarketName = "Đang tải chợ...";
    private static final List<OnMarketChangeListener> listeners = new ArrayList<>();

    public static void setCurrentMarket(String marketId, String marketName) {
        currentMarketId = marketId;
        if (marketName != null && !marketName.trim().isEmpty()) {
            currentMarketName = marketName.trim();
        }
        for (OnMarketChangeListener l : new ArrayList<>(listeners)) {
            if (l != null) {
                l.onMarketChanged(currentMarketId, currentMarketName);
            }
        }
    }

    public static void addMarketChangeListener(OnMarketChangeListener listener) {
        if (listener != null && !listeners.contains(listener)) {
            listeners.add(listener);
        }
    }

    public static void removeMarketChangeListener(OnMarketChangeListener listener) {
        listeners.remove(listener);
    }

    public static String chuanHoaTenKhuVuc(String khuVuc) {
        if (khuVuc == null || khuVuc.trim().isEmpty()) {
            return "Tất cả";
        }
        String k = khuVuc.trim();
        if ("Hàng khô".equalsIgnoreCase(k) || "Khô".equalsIgnoreCase(k)) {
            return "Đồ khô";
        }
        if ("Gia dụng".equalsIgnoreCase(k)) {
            return "Đồ gia dụng";
        }
        return k;
    }
}