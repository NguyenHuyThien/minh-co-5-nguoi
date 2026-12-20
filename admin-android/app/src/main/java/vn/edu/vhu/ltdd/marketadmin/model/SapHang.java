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
    public int trangThai; // 2: hoạt động, 1: chờ duyệt, 0: trống, -1: từ chối, -2: tạm khóa
    public String lyDo;

    public SapHang() {
    }

    // Constructor tạo sạp tạm trong hienDialogThemSap()
    public SapHang(String maSap,
                   String khuVuc,
                   String tenGianHang,
                   String maTT,
                   String tenTieuThuong,
                   String soDienThoai,
                   String ngayDangKy,
                   int trangThai,
                   String lyDo) {
        this.stallId = "";
        this.maSap = maSap;
        this.khuVuc = khuVuc;
        this.tenGianHang = tenGianHang;
        this.maTT = maTT;
        this.tenTieuThuong = tenTieuThuong;
        this.soDienThoai = soDienThoai;
        this.ngayDangKy = ngayDangKy;
        this.toaDoX = "";
        this.toaDoY = "";
        this.trangThai = trangThai;
        this.lyDo = lyDo;
    }

    // Constructor đầy đủ dùng trong taiDanhSachSap()
    public SapHang(String stallId,
                   String maSap,
                   String khuVuc,
                   String tenGianHang,
                   String maTT,
                   String tenTieuThuong,
                   String soDienThoai,
                   String ngayDangKy,
                   String toaDoX,
                   String toaDoY,
                   int trangThai,
                   String lyDo) {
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