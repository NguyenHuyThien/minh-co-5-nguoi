package vn.edu.vhu.ltdd.marketadmin.model;

public class SapHang {
    public String stallId;
    public String maSap;
    public String khuVuc;
    public String tenGianHang;
    public String maTT;
    public String tenTieuThuong;
    public String soDienThoai;
    public String ngayDangKy;
    public String toaDoX;
    public String toaDoY;
    public int trangThai;
    public String lyDo;

    public SapHang(String maSap, String khuVuc, String tenGianHang, String maTT,
                   String tenTieuThuong, String soDienThoai, String ngayDangKy,
                   int trangThai, String lyDo) {
        this("", maSap, khuVuc, tenGianHang, maTT, tenTieuThuong,
                soDienThoai, ngayDangKy, "", "", trangThai, lyDo);
    }

    public SapHang(String stallId, String maSap, String khuVuc, String tenGianHang,
                   String maTT, String tenTieuThuong, String soDienThoai,
                   String ngayDangKy, String toaDoX, String toaDoY,
                   int trangThai, String lyDo) {
        this.stallId = stallId;
        this.maSap = maSap;
        this.khuVuc = khuVuc;
        this.tenGianHang = tenGianHang;
        this.maTT = maTT;
        this.tenTieuThuong = tenTieuThuong;
        this.soDienThoai = soDienThoai;
        this.ngayDangKy = ngayDangKy;
        this.toaDoX = toaDoX;
        this.toaDoY = toaDoY;
        this.trangThai = trangThai;
        this.lyDo = lyDo;
    }
}