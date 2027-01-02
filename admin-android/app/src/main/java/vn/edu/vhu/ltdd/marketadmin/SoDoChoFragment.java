package vn.edu.vhu.ltdd.marketadmin;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.TextUtils;
import android.util.Base64;
import android.util.Log;
import android.view.Gravity;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.EditText;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.recyclerview.widget.GridLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import okhttp3.ResponseBody;
import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.adapter.SapHangAdapter;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;
import vn.edu.vhu.ltdd.marketadmin.model.SapHang;
import vn.edu.vhu.ltdd.marketadmin.model.TieuThuong;

public class SoDoChoFragment extends Fragment {

    private static final String TAG = "SoDoChoFragment";
    private static final Pattern MA_SAP_PATTERN = Pattern.compile("^([A-Za-z]+)[-\\s]*(\\d+)");
    private static final int TRANG_THAI_O_TRONG = -999;
    private static final ExecutorService IMAGE_EXECUTOR = Executors.newFixedThreadPool(3);
    private static final Map<String, Bitmap> BITMAP_CACHE = new HashMap<>();

    private RecyclerView rvSoDoSap;
    private SapHangAdapter adapter;
    private TextView tvBadgeKiemDuyetCho;
    private TextView tvChuThichCotA;
    private TextView tvChuThichCotB;
    private TextView tvChuThichCotC;
    private TextView tvChuThichCotD;

    private int requestVersion = 0;
    private final Set<String> dangCapNhatStallIds = new HashSet<>();

    private final MarketRepository.OnMarketChangeListener marketListener =
            (marketId, marketName) -> taiDuLieuSapTheoCho(marketId);

    private final MarketRepository.OnStallStatusChangeListener stallStatusListener =
            (stallId, trangThaiMoi, lyDo) -> {
                if (!isAdded() || getActivity() == null) return;
                getActivity().runOnUiThread(() -> {
                    if (!isAdded()) return;
                    capNhatChuThichCot();
                    locVaHienThiDanhSach();
                });
            };

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
                             @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_so_do_cho, container, false);

        MarketRepository.khoiTaoDuLieu();

        View cardMoKiemDuyet = view.findViewById(R.id.cardMoKiemDuyet);
        tvBadgeKiemDuyetCho = view.findViewById(R.id.tvBadgeKiemDuyetCho);
        tvChuThichCotA = view.findViewById(R.id.tvChuThichCotA);
        tvChuThichCotB = view.findViewById(R.id.tvChuThichCotB);
        tvChuThichCotC = view.findViewById(R.id.tvChuThichCotC);
        tvChuThichCotD = view.findViewById(R.id.tvChuThichCotD);
        rvSoDoSap = view.findViewById(R.id.rvSoDoSap);

        rvSoDoSap.setLayoutManager(new GridLayoutManager(getContext(), 4));
        adapter = new SapHangAdapter(
                new ArrayList<>(),
                sap -> {
                    if (sap == null || sap.trangThai == TRANG_THAI_O_TRONG) return;
                    hienDialogChiTietSap(sap);
                },
                SapHangAdapter.MODE_GRID
        );
        rvSoDoSap.setAdapter(adapter);

        if (cardMoKiemDuyet != null) {
            cardMoKiemDuyet.setOnClickListener(v -> {
                if (getActivity() instanceof MainActivity) {
                    ((MainActivity) getActivity()).moFragmentCon(
                            KiemDuyetFragment.newInstance(0),
                            "Kiểm duyệt"
                    );
                }
            });
        }

        capNhatChuThichCot();
        locVaHienThiDanhSach();
        return view;
    }

    @Override
    public void onStart() {
        super.onStart();
        MarketRepository.addMarketChangeListener(marketListener);
        MarketRepository.addStallStatusChangeListener(stallStatusListener);
        taiDuLieuSapTheoCho(MarketRepository.currentMarketId);
    }

    @Override
    public void onStop() {
        super.onStop();
        requestVersion++;
        dangCapNhatStallIds.clear();
        MarketRepository.removeMarketChangeListener(marketListener);
        MarketRepository.removeStallStatusChangeListener(stallStatusListener);
    }

    @Override
    public void onResume() {
        super.onResume();
        capNhatChuThichCot();
        locVaHienThiDanhSach();
    }

    @Override
    public void onDestroyView() {
        super.onDestroyView();
        requestVersion++;
        if (rvSoDoSap != null) rvSoDoSap.setAdapter(null);
        adapter = null;
        rvSoDoSap = null;
        tvBadgeKiemDuyetCho = null;
        tvChuThichCotA = null;
        tvChuThichCotB = null;
        tvChuThichCotC = null;
        tvChuThichCotD = null;
    }

    private boolean laSapDaDuyetVaCoViTriTrenSoDo(SapHang sap) {
        if (sap == null) return false;
        boolean coChuSap = !TextUtils.isEmpty(sap.tenTieuThuong);
        boolean daDuyet = sap.trangThai == 2 && coChuSap;
        boolean coViTri = !TextUtils.isEmpty(sap.maSap)
                || !TextUtils.isEmpty(sap.toaDoX)
                || !TextUtils.isEmpty(sap.toaDoY);
        return daDuyet && coViTri && !TextUtils.isEmpty(layKhoaStall(sap));
    }

    private void taiMatHangVaoHopThoai(SapHang sap,
                                       AlertDialog dialog,
                                       TextView tvHeader,
                                       LinearLayout listContainer) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null) return;

        String stallId = sap.stallId != null ? sap.stallId.trim() : "";
        String stallCode = sap.maSap != null ? sap.maSap.trim() : "";
        String marketId = TextUtils.isEmpty(MarketRepository.currentMarketId)
                ? null : MarketRepository.currentMarketId.trim();

        goiApiMatHang(ctx, stallId, stallCode, marketId, 50, dialog, tvHeader, listContainer, true);
    }

    private void goiApiMatHang(Context ctx,
                               String stallId,
                               String stallCode,
                               @Nullable String marketId,
                               @Nullable Integer limit,
                               AlertDialog dialog,
                               TextView tvHeader,
                               LinearLayout listContainer,
                               boolean choPhepThuLai) {
        ApiClient.get(ctx.getApplicationContext())
                .getProducts(null, marketId, null, null, limit != null ? 1 : null, limit)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Product>> response) {
                        if (!isAdded() || !dialog.isShowing()) return;

                        if (response.code() == 400 && choPhepThuLai) {
                            String err = docLoiServer(response);
                            Log.w(TAG, "getProducts 400 (marketId=" + marketId + ", limit=" + limit + "): " + err);
                            goiApiMatHang(ctx, stallId, stallCode, null, null, dialog, tvHeader, listContainer, false);
                            return;
                        }

                        listContainer.removeAllViews();
                        float d = getResources().getDisplayMetrics().density;

                        if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                            String err = docLoiServer(response);
                            Log.w(TAG, "getProducts failed " + response.code() + ": " + err);
                            tvHeader.setText("Sản phẩm của sạp (lỗi " + response.code() + ")");
                            if (!TextUtils.isEmpty(err)) {
                                TextView tvErr = new TextView(ctx);
                                tvErr.setText(err);
                                tvErr.setTextSize(11.5f);
                                tvErr.setTextColor(Color.parseColor("#B91C1C"));
                                listContainer.addView(tvErr);
                            }
                            return;
                        }

                        List<ApiModels.Product> dsMon = new ArrayList<>();
                        for (ApiModels.Product p : response.body().data) {
                            if (p == null) continue;
                            String pStallId = p.stallId != null ? p.stallId.trim() : "";
                            String pStallName = p.stallName != null ? p.stallName.trim() : "";
                            boolean dungSap = (!TextUtils.isEmpty(stallId) && stallId.equals(pStallId))
                                    || (!TextUtils.isEmpty(stallCode) && stallCode.equalsIgnoreCase(pStallName));
                            if (!dungSap) continue;

                            String st = p.status != null ? p.status.trim().toLowerCase(Locale.ROOT) : "";
                            boolean daDuyetMon = TextUtils.isEmpty(st)
                                    || "approved".equals(st)
                                    || "active".equals(st);
                            if (daDuyetMon && p.isInStock) {
                                dsMon.add(p);
                            }
                        }

                        tvHeader.setText("Sản phẩm đang bán (" + dsMon.size() + ")");

                        if (dsMon.isEmpty()) {
                            TextView tvEmpty = new TextView(ctx);
                            tvEmpty.setText("Chưa có mặt hàng nào đang bán.");
                            tvEmpty.setTextSize(12.5f);
                            tvEmpty.setTextColor(Color.parseColor("#64748B"));
                            tvEmpty.setPadding(0, Math.round(6 * d), 0, Math.round(6 * d));
                            listContainer.addView(tvEmpty);
                            return;
                        }

                        for (int i = 0; i < dsMon.size(); i++) {
                            listContainer.addView(taoDongSanPham(ctx, dsMon.get(i), d, i < dsMon.size() - 1));
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Product>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || !dialog.isShowing()) return;
                        tvHeader.setText("Sản phẩm của sạp (lỗi kết nối)");
                    }
                });
    }

    private View taoDongSanPham(Context ctx, ApiModels.Product p, float d, boolean coDuongKe) {
        LinearLayout wrap = new LinearLayout(ctx);
        wrap.setOrientation(LinearLayout.VERTICAL);

        LinearLayout row = new LinearLayout(ctx);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, Math.round(7 * d), 0, Math.round(7 * d));

        ImageView img = new ImageView(ctx);
        int size = Math.round(44 * d);
        LinearLayout.LayoutParams imgLp = new LinearLayout.LayoutParams(size, size);
        imgLp.setMarginEnd(Math.round(10 * d));
        img.setLayoutParams(imgLp);
        img.setScaleType(ImageView.ScaleType.CENTER_CROP);
        img.setBackgroundColor(Color.parseColor("#E2E8F0"));
        row.addView(img);
        taiAnhVaoView(img, p.imageUrl);

        LinearLayout info = new LinearLayout(ctx);
        info.setOrientation(LinearLayout.VERTICAL);
        info.setLayoutParams(new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));

        TextView tvTen = new TextView(ctx);
        tvTen.setText(!TextUtils.isEmpty(p.name) ? p.name.trim() : "Mặt hàng");
        tvTen.setTextSize(13f);
        tvTen.setTextColor(Color.parseColor("#0F172A"));
        tvTen.getPaint().setFakeBoldText(true);
        info.addView(tvTen);

        NumberFormat nf = NumberFormat.getInstance(new Locale("vi", "VN"));
        String donVi = !TextUtils.isEmpty(p.unit) ? p.unit.trim() : "phần";
        TextView tvGia = new TextView(ctx);
        tvGia.setText(nf.format(p.price) + " đ / " + donVi + " · SL: " + p.stockQuantity);
        tvGia.setTextSize(12f);
        tvGia.setTextColor(Color.parseColor("#15803D"));
        info.addView(tvGia);

        row.addView(info);
        wrap.addView(row);

        if (coDuongKe) {
            View divider = new View(ctx);
            divider.setBackgroundColor(Color.parseColor("#E2E8F0"));
            divider.setLayoutParams(new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, Math.round(d)));
            wrap.addView(divider);
        }
        return wrap;
    }

    private static void taiAnhVaoView(ImageView iv, @Nullable String source) {
        if (iv == null) return;
        iv.setImageResource(android.R.drawable.ic_menu_gallery);
        if (TextUtils.isEmpty(source)) return;

        Bitmap cached = BITMAP_CACHE.get(source);
        if (cached != null) {
            iv.setImageBitmap(cached);
            return;
        }

        if (source.startsWith("data:image")) {
            int comma = source.indexOf(',');
            if (comma > 0) {
                byte[] bytes = Base64.decode(source.substring(comma + 1), Base64.DEFAULT);
                Bitmap bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.length);
                if (bmp != null) {
                    BITMAP_CACHE.put(source, bmp);
                    iv.setImageBitmap(bmp);
                }
            }
            return;
        }

        iv.setTag(source);
        IMAGE_EXECUTOR.execute(() -> {
            HttpURLConnection conn = null;
            try {
                URL url = new URL(source);
                conn = (HttpURLConnection) url.openConnection();
                conn.setConnectTimeout(10000);
                conn.setReadTimeout(15000);
                try (InputStream is = conn.getInputStream()) {
                    Bitmap bmp = BitmapFactory.decodeStream(is);
                    if (bmp != null) {
                        BITMAP_CACHE.put(source, bmp);
                        iv.post(() -> {
                            if (source.equals(iv.getTag())) {
                                iv.setImageBitmap(bmp);
                            }
                        });
                    }
                }
            } catch (Exception ignored) {
            } finally {
                if (conn != null) conn.disconnect();
            }
        });
    }

    private Map<String, String> taoBodyTrangThaiSap(String status, @Nullable String lyDo) {
        Map<String, String> body = new HashMap<>();
        body.put("status", status);
        String cleanReason = lyDo != null ? lyDo.trim() : "";
        if ("locked".equals(status) && !cleanReason.isEmpty()) {
            body.put("lockReason", cleanReason);
            body.put("lock_reason", cleanReason);
            body.put("rejectionReason", cleanReason);
        }
        return body;
    }

    private void capNhatChuThichCot() {
        Map<String, String> tenTheoCot = new HashMap<>();
        for (SapHang sap : MarketRepository.dsSap) {
            if (sap == null || TextUtils.isEmpty(sap.khuVuc)) continue;
            String col = layTienToDay(sap);
            if (!TextUtils.isEmpty(col) && !tenTheoCot.containsKey(col)) {
                tenTheoCot.put(col, sap.khuVuc.trim());
            }
        }

        ganNhanCot(tvChuThichCotA, "A", tenTheoCot.get("A"), "Rau củ");
        ganNhanCot(tvChuThichCotB, "B", tenTheoCot.get("B"), "Thịt cá");
        ganNhanCot(tvChuThichCotC, "C", tenTheoCot.get("C"), "Gia dụng");
        ganNhanCot(tvChuThichCotD, "D", tenTheoCot.get("D"), "Đồ khô");
    }

    private void ganNhanCot(TextView tv, String maCot, @Nullable String tenApi, String macDinh) {
        if (tv == null) return;
        String nhan = !TextUtils.isEmpty(tenApi) ? tenApi : macDinh;
        tv.setText(maCot + " · " + nhan);
    }

    private void locVaHienThiDanhSach() {
        if (adapter == null) return;
        List<SapHang> ketQua = new ArrayList<>();

        for (SapHang sap : MarketRepository.dsSap) {
            if (sap == null) continue;
            ketQua.add(sap);
        }

        if (tvBadgeKiemDuyetCho != null) {
            tvBadgeKiemDuyetCho.setText("Kiểm duyệt");
        }

        adapter.setData(sapXepLuoiCotCoDinh(ketQua));
    }

    private List<SapHang> sapXepLuoiCotCoDinh(List<SapHang> source) {
        List<String> thuTuCot = new ArrayList<>();
        thuTuCot.add("A");
        thuTuCot.add("B");
        thuTuCot.add("C");
        thuTuCot.add("D");

        Map<String, List<SapHang>> theoCot = new LinkedHashMap<>();
        for (String col : thuTuCot) {
            theoCot.put(col, new ArrayList<>());
        }

        for (SapHang s : source) {
            if (s == null) continue;
            String col = layTienToDay(s);
            if (TextUtils.isEmpty(col)) col = "D";
            List<SapHang> ds = theoCot.get(col);
            if (ds == null) {
                ds = new ArrayList<>();
                theoCot.put(col, ds);
            }
            ds.add(s);
        }

        int soHang = 5;
        for (Map.Entry<String, List<SapHang>> entry : theoCot.entrySet()) {
            List<SapHang> ds = entry.getValue();
            Collections.sort(ds, (a, b) -> {
                int cmpNum = Integer.compare(laySoThuTu(a), laySoThuTu(b));
                if (cmpNum != 0) return cmpNum;
                String mA = a != null && a.maSap != null ? a.maSap : "";
                String mB = b != null && b.maSap != null ? b.maSap : "";
                return mA.compareToIgnoreCase(mB);
            });
            if (ds.size() > soHang) {
                soHang = ds.size();
            }
        }

        List<String> danhSachCot = new ArrayList<>(theoCot.keySet());
        int soCot = Math.max(4, danhSachCot.size());

        if (rvSoDoSap != null && rvSoDoSap.getLayoutManager() instanceof GridLayoutManager) {
            GridLayoutManager glm = (GridLayoutManager) rvSoDoSap.getLayoutManager();
            if (glm.getOrientation() != RecyclerView.VERTICAL || glm.getSpanCount() != soCot) {
                rvSoDoSap.setLayoutManager(new GridLayoutManager(getContext(), soCot));
            }
        }

        List<SapHang> ketQua = new ArrayList<>(soHang * soCot);
        for (int r = 0; r < soHang; r++) {
            for (int c = 0; c < soCot; c++) {
                String colKey = c < danhSachCot.size() ? danhSachCot.get(c) : "";
                List<SapHang> ds = theoCot.get(colKey);
                if (ds != null && r < ds.size()) {
                    ketQua.add(ds.get(r));
                } else {
                    ketQua.add(taoPlaceholderOTrong());
                }
            }
        }
        return ketQua;
    }

    private SapHang taoPlaceholderOTrong() {
        return new SapHang(
                "", "", "", "", "", "", "", "", "", "",
                TRANG_THAI_O_TRONG, ""
        );
    }

    private String layTienToDay(SapHang s) {
        if (s == null || TextUtils.isEmpty(s.maSap)) return "";
        Matcher m = MA_SAP_PATTERN.matcher(s.maSap.trim());
        if (m.find()) {
            return m.group(1).toUpperCase(Locale.ROOT);
        }
        return "";
    }

    private int laySoThuTu(SapHang s) {
        if (s == null || TextUtils.isEmpty(s.maSap)) return Integer.MAX_VALUE;
        Matcher m = MA_SAP_PATTERN.matcher(s.maSap.trim());
        if (m.find()) {
            try {
                return Integer.parseInt(m.group(2));
            } catch (NumberFormatException ignored) {
                return Integer.MAX_VALUE;
            }
        }
        return Integer.MAX_VALUE;
    }

    private String layLyDoKhoaAnToan(SapHang sap) {
        if (sap == null) return "";
        String cacheById = MarketRepository.layLyDoKhoaCache(sap.stallId);
        if (!TextUtils.isEmpty(cacheById)) return cacheById.trim();
        String cacheByCode = MarketRepository.layLyDoKhoaCache(sap.maSap);
        if (!TextUtils.isEmpty(cacheByCode)) return cacheByCode.trim();
        return sap.lyDo != null ? sap.lyDo.trim() : "";
    }

    private void hienDialogChiTietSap(SapHang sap) {
        if (getContext() == null) return;

        float d = getResources().getDisplayMetrics().density;
        int pad = Math.round(20 * d);
        int gap = Math.round(8 * d);

        LinearLayout root = new LinearLayout(getContext());
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(pad, Math.round(18 * d), pad, Math.round(16 * d));

        GradientDrawable bgRoot = new GradientDrawable();
        bgRoot.setColor(Color.WHITE);
        bgRoot.setCornerRadius(20f * d);
        root.setBackground(bgRoot);

        LinearLayout header = new LinearLayout(getContext());
        header.setOrientation(LinearLayout.HORIZONTAL);
        header.setGravity(Gravity.CENTER_VERTICAL);

        TextView tvTitle = new TextView(getContext());
        tvTitle.setText("Sạp " + sap.maSap);
        tvTitle.setTextSize(18f);
        tvTitle.setTextColor(Color.parseColor("#0F172A"));
        tvTitle.getPaint().setFakeBoldText(true);
        LinearLayout.LayoutParams titleLp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        titleLp.setMarginEnd(gap);
        tvTitle.setLayoutParams(titleLp);
        header.addView(tvTitle);

        TextView tvBadge = new TextView(getContext());
        tvBadge.setTextSize(11.5f);
        tvBadge.getPaint().setFakeBoldText(true);
        tvBadge.setPadding(Math.round(10 * d), Math.round(4 * d), Math.round(10 * d), Math.round(4 * d));
        GradientDrawable bgBadge = new GradientDrawable();
        bgBadge.setCornerRadius(999f * d);

        boolean coChuSap = !TextUtils.isEmpty(sap.tenTieuThuong);
        if (sap.trangThai == 2 && coChuSap) {
            tvBadge.setText("Đang hoạt động");
            bgBadge.setColor(Color.parseColor("#DCFCE7"));
            tvBadge.setTextColor(Color.parseColor("#15803D"));
        } else if (sap.trangThai == -1 && coChuSap) {
            tvBadge.setText("Bị từ chối");
            bgBadge.setColor(Color.parseColor("#FEE2E2"));
            tvBadge.setTextColor(Color.parseColor("#B91C1C"));
        } else if (sap.trangThai == -2) {
            tvBadge.setText("Đang tạm khóa");
            bgBadge.setColor(Color.parseColor("#FEE2E2"));
            tvBadge.setTextColor(Color.parseColor("#B91C1C"));
        } else {
            tvBadge.setText("Sạp trống");
            bgBadge.setColor(Color.parseColor("#F1F5F9"));
            tvBadge.setTextColor(Color.parseColor("#475569"));
        }
        tvBadge.setBackground(bgBadge);
        header.addView(tvBadge);
        root.addView(header);

        TextView tvSub = new TextView(getContext());
        tvSub.setText(TextUtils.isEmpty(sap.khuVuc) ? "Khu vực chung" : "Khu vực: " + sap.khuVuc);
        tvSub.setTextSize(12.5f);
        tvSub.setTextColor(Color.parseColor("#64748B"));
        tvSub.setPadding(0, Math.round(2 * d), 0, Math.round(12 * d));
        root.addView(tvSub);

        LinearLayout infoBox = new LinearLayout(getContext());
        infoBox.setOrientation(LinearLayout.VERTICAL);
        infoBox.setPadding(Math.round(14 * d), Math.round(8 * d), Math.round(14 * d), Math.round(8 * d));
        GradientDrawable bgBox = new GradientDrawable();
        bgBox.setColor(Color.parseColor("#F8FAFC"));
        bgBox.setCornerRadius(14f * d);
        bgBox.setStroke(Math.round(d), Color.parseColor("#E2E8F0"));
        infoBox.setBackground(bgBox);

        boolean coToaDo = !TextUtils.isEmpty(sap.toaDoX) || !TextUtils.isEmpty(sap.toaDoY);

        String lyDoHienThi = "";
        if (sap.trangThai == -2) {
            lyDoHienThi = layLyDoKhoaAnToan(sap);
        } else if (sap.trangThai == -1) {
            lyDoHienThi = !TextUtils.isEmpty(sap.lyDo)
                    ? sap.lyDo.trim()
                    : MarketRepository.layLyDoTuChoiCache(sap.stallId);
        }
        boolean coLyDo = !TextUtils.isEmpty(lyDoHienThi);

        if (coToaDo) {
            String viTri = "X: " + (!TextUtils.isEmpty(sap.toaDoX) ? sap.toaDoX : "-")
                    + "  •  Y: " + (!TextUtils.isEmpty(sap.toaDoY) ? sap.toaDoY : "-");
            themDongThongTin(infoBox, "Vị trí sơ đồ", viTri, d, true);
        }

        if (coChuSap) {
            themDongThongTin(infoBox, "Tên sạp hàng",
                    TextUtils.isEmpty(sap.tenGianHang) ? "Chưa đặt tên" : sap.tenGianHang, d, true);
            themDongThongTin(infoBox, "Chủ sạp", sap.tenTieuThuong, d, true);
            themDongThongTin(infoBox, "SĐT liên hệ",
                    TextUtils.isEmpty(sap.soDienThoai) ? "Chưa cập nhật" : sap.soDienThoai, d, coLyDo);
        } else {
            themDongThongTin(infoBox, "Trạng thái", "Trống", d, coLyDo);
        }

        if (coLyDo) {
            themDongThongTin(infoBox, "Lý do", lyDoHienThi, d, false);
        }

        root.addView(infoBox);

        AlertDialog dialog = new AlertDialog.Builder(getContext())
                .setView(root)
                .create();
        if (dialog.getWindow() != null) {
            dialog.getWindow().setBackgroundDrawableResource(android.R.color.transparent);
        }

        if (laSapDaDuyetVaCoViTriTrenSoDo(sap)) {
            TextView tvProdHeader = new TextView(getContext());
            tvProdHeader.setText("Sản phẩm đang bán (đang tải...)");
            tvProdHeader.setTextSize(13f);
            tvProdHeader.setTextColor(Color.parseColor("#0F172A"));
            tvProdHeader.getPaint().setFakeBoldText(true);
            tvProdHeader.setPadding(0, Math.round(14 * d), 0, Math.round(6 * d));
            root.addView(tvProdHeader);

            LinearLayout prodBox = new LinearLayout(getContext());
            prodBox.setOrientation(LinearLayout.VERTICAL);
            prodBox.setPadding(Math.round(12 * d), Math.round(6 * d), Math.round(12 * d), Math.round(6 * d));
            GradientDrawable bgProdBox = new GradientDrawable();
            bgProdBox.setColor(Color.parseColor("#F8FAFC"));
            bgProdBox.setCornerRadius(14f * d);
            bgProdBox.setStroke(Math.round(d), Color.parseColor("#E2E8F0"));
            prodBox.setBackground(bgProdBox);

            ScrollView scroll = new ScrollView(getContext());
            LinearLayout listContainer = new LinearLayout(getContext());
            listContainer.setOrientation(LinearLayout.VERTICAL);
            scroll.addView(listContainer);

            LinearLayout.LayoutParams scrollLp = new LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, Math.round(170 * d));
            scroll.setLayoutParams(scrollLp);
            prodBox.addView(scroll);
            root.addView(prodBox);

            taiMatHangVaoHopThoai(sap, dialog, tvProdHeader, listContainer);
        }

        LinearLayout actionRow = new LinearLayout(getContext());
        actionRow.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout.LayoutParams actionLp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
        );
        actionLp.topMargin = Math.round(16 * d);
        actionRow.setLayoutParams(actionLp);

        TextView btnDong = new TextView(getContext());
        btnDong.setText("Đóng");
        btnDong.setTextSize(13.5f);
        btnDong.setTextColor(Color.parseColor("#475569"));
        btnDong.getPaint().setFakeBoldText(true);
        btnDong.setGravity(Gravity.CENTER);
        btnDong.setPadding(0, Math.round(11 * d), 0, Math.round(11 * d));
        GradientDrawable bgDong = new GradientDrawable();
        bgDong.setColor(Color.parseColor("#F1F5F9"));
        bgDong.setCornerRadius(999f * d);
        btnDong.setBackground(bgDong);

        boolean coNutPhai = ((sap.trangThai == 2 && coChuSap) || sap.trangThai == -2);
        LinearLayout.LayoutParams dongLp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        if (coNutPhai) dongLp.setMarginEnd(gap);
        btnDong.setLayoutParams(dongLp);
        actionRow.addView(btnDong);

        String stallKey = layKhoaStall(sap);
        boolean dangXuLy = !TextUtils.isEmpty(stallKey) && dangCapNhatStallIds.contains(stallKey);

        TextView btnPhai = null;
        if (coNutPhai) {
            btnPhai = new TextView(getContext());
            btnPhai.setTextSize(13.5f);
            btnPhai.setTextColor(Color.WHITE);
            btnPhai.getPaint().setFakeBoldText(true);
            btnPhai.setGravity(Gravity.CENTER);
            btnPhai.setPadding(0, Math.round(11 * d), 0, Math.round(11 * d));
            GradientDrawable bgPhai = new GradientDrawable();
            bgPhai.setCornerRadius(999f * d);

            if (dangXuLy) {
                btnPhai.setText("Đang cập nhật...");
                bgPhai.setColor(Color.parseColor("#94A3B8"));
                btnPhai.setEnabled(false);
            } else if (sap.trangThai == -2) {
                btnPhai.setText("Mở khóa sạp");
                bgPhai.setColor(Color.parseColor("#15803D"));
            } else {
                btnPhai.setText("Ngừng hoạt động");
                bgPhai.setColor(Color.parseColor("#B91C1C"));
            }
            btnPhai.setBackground(bgPhai);
            LinearLayout.LayoutParams phaiLp = new LinearLayout.LayoutParams(
                    0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.25f);
            btnPhai.setLayoutParams(phaiLp);
            actionRow.addView(btnPhai);
        }

        root.addView(actionRow);

        btnDong.setOnClickListener(v -> dialog.dismiss());
        if (btnPhai != null) {
            btnPhai.setOnClickListener(v -> {
                if (dangXuLy) return;
                dialog.dismiss();
                if (sap.trangThai == -2) {
                    hienDialogXacNhanMoKhoaSap(sap);
                } else {
                    hienDialogNhapLyDoKhoaSap(sap);
                }
            });
        }

        dialog.show();
    }

    private void hienDialogXacNhanMoKhoaSap(SapHang sap) {
        if (getContext() == null) return;
        String ten = TextUtils.isEmpty(sap.tenGianHang) ? sap.maSap : sap.tenGianHang;
        new AlertDialog.Builder(getContext())
                .setTitle("Mở khóa Sạp " + sap.maSap)
                .setMessage("Xác nhận mở khóa hoạt động lại cho \"" + ten + "\"?")
                .setPositiveButton("Mở khóa", (d, w) -> capNhatTrangThaiSapQuaApi(sap, "approved", ""))
                .setNegativeButton("Hủy", null)
                .show();
    }

    private void themDongThongTin(LinearLayout parent, String label, String value, float d, boolean coDuongKe) {
        LinearLayout row = new LinearLayout(getContext());
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, Math.round(7 * d), 0, Math.round(7 * d));

        TextView tvLabel = new TextView(getContext());
        tvLabel.setText(label);
        tvLabel.setTextSize(12.5f);
        tvLabel.setTextColor(Color.parseColor("#64748B"));
        LinearLayout.LayoutParams labelLp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 0.9f);
        tvLabel.setLayoutParams(labelLp);

        TextView tvValue = new TextView(getContext());
        tvValue.setText(value);
        tvValue.setTextSize(13f);
        tvValue.setTextColor(Color.parseColor("#0F172A"));
        tvValue.getPaint().setFakeBoldText(true);
        tvValue.setGravity(Gravity.END);
        LinearLayout.LayoutParams valueLp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.3f);
        tvValue.setLayoutParams(valueLp);

        row.addView(tvLabel);
        row.addView(tvValue);
        parent.addView(row);

        if (coDuongKe) {
            View divider = new View(getContext());
            divider.setBackgroundColor(Color.parseColor("#E2E8F0"));
            LinearLayout.LayoutParams divLp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, Math.round(d));
            divider.setLayoutParams(divLp);
            parent.addView(divider);
        }
    }

    private void hienDialogNhapLyDoKhoaSap(SapHang sap) {
        if (getContext() == null) return;

        float d = getResources().getDisplayMetrics().density;
        int pad = Math.round(20 * d);
        int gap = Math.round(8 * d);

        LinearLayout root = new LinearLayout(getContext());
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(pad, Math.round(18 * d), pad, Math.round(16 * d));

        GradientDrawable bgRoot = new GradientDrawable();
        bgRoot.setColor(Color.WHITE);
        bgRoot.setCornerRadius(20f * d);
        root.setBackground(bgRoot);

        TextView tvTitle = new TextView(getContext());
        tvTitle.setText("Khóa Sạp " + sap.maSap);
        tvTitle.setTextSize(17f);
        tvTitle.setTextColor(Color.parseColor("#0F172A"));
        tvTitle.getPaint().setFakeBoldText(true);
        root.addView(tvTitle);

        TextView tvSub = new TextView(getContext());
        tvSub.setText("Vui lòng nhập lý do khóa sạp hàng này");
        tvSub.setTextSize(12.5f);
        tvSub.setTextColor(Color.parseColor("#64748B"));
        tvSub.setPadding(0, Math.round(4 * d), 0, Math.round(12 * d));
        root.addView(tvSub);

        EditText etLyDoKhoa = new EditText(getContext());
        etLyDoKhoa.setHint("Nhập lý do khóa sạp hàng...");
        etLyDoKhoa.setMinLines(2);
        etLyDoKhoa.setMaxLines(4);
        etLyDoKhoa.setGravity(Gravity.TOP | Gravity.START);
        etLyDoKhoa.setTextSize(13.5f);
        etLyDoKhoa.setTextColor(Color.parseColor("#0F172A"));
        etLyDoKhoa.setHintTextColor(Color.parseColor("#94A3B8"));
        etLyDoKhoa.setPadding(Math.round(12 * d), Math.round(10 * d), Math.round(12 * d), Math.round(10 * d));
        GradientDrawable bgEdt = new GradientDrawable();
        bgEdt.setColor(Color.parseColor("#F8FAFC"));
        bgEdt.setCornerRadius(12f * d);
        bgEdt.setStroke(Math.round(d), Color.parseColor("#CBD5E1"));
        etLyDoKhoa.setBackground(bgEdt);
        root.addView(etLyDoKhoa);

        LinearLayout boxC03 = new LinearLayout(getContext());
        boxC03.setOrientation(LinearLayout.VERTICAL);
        boxC03.setPadding(Math.round(12 * d), Math.round(10 * d), Math.round(12 * d), Math.round(10 * d));
        LinearLayout.LayoutParams boxLp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        boxLp.topMargin = Math.round(12 * d);
        boxC03.setLayoutParams(boxLp);
        GradientDrawable bgC03 = new GradientDrawable();
        bgC03.setColor(Color.parseColor("#FFFBEB"));
        bgC03.setCornerRadius(12f * d);
        bgC03.setStroke(Math.round(d), Color.parseColor("#FDE68A"));
        boxC03.setBackground(bgC03);

        TextView tvC03Title = new TextView(getContext());
        tvC03Title.setText("Cảnh báo");
        tvC03Title.setTextSize(12.5f);
        tvC03Title.setTextColor(Color.parseColor("#92400E"));
        tvC03Title.getPaint().setFakeBoldText(true);
        boxC03.addView(tvC03Title);

        TextView tvTacDongC03 = new TextView(getContext());
        tvTacDongC03.setText("Đang kiểm tra đơn hàng...");
        tvTacDongC03.setTextSize(12.5f);
        tvTacDongC03.setTextColor(Color.parseColor("#78350F"));
        tvTacDongC03.setPadding(0, Math.round(3 * d), 0, 0);
        boxC03.addView(tvTacDongC03);
        root.addView(boxC03);

        LinearLayout actionRow = new LinearLayout(getContext());
        actionRow.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout.LayoutParams actionLp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
        );
        actionLp.topMargin = Math.round(16 * d);
        actionRow.setLayoutParams(actionLp);

        TextView btnHuy = new TextView(getContext());
        btnHuy.setText("Hủy");
        btnHuy.setTextSize(13.5f);
        btnHuy.setTextColor(Color.parseColor("#475569"));
        btnHuy.getPaint().setFakeBoldText(true);
        btnHuy.setGravity(Gravity.CENTER);
        btnHuy.setPadding(0, Math.round(11 * d), 0, Math.round(11 * d));
        GradientDrawable bgHuy = new GradientDrawable();
        bgHuy.setColor(Color.parseColor("#F1F5F9"));
        bgHuy.setCornerRadius(999f * d);
        btnHuy.setBackground(bgHuy);
        LinearLayout.LayoutParams huyLp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        huyLp.setMarginEnd(gap);
        btnHuy.setLayoutParams(huyLp);

        TextView btnXacNhan = new TextView(getContext());
        btnXacNhan.setText("Xác nhận khóa");
        btnXacNhan.setTextSize(13.5f);
        btnXacNhan.setTextColor(Color.WHITE);
        btnXacNhan.getPaint().setFakeBoldText(true);
        btnXacNhan.setGravity(Gravity.CENTER);
        btnXacNhan.setPadding(0, Math.round(11 * d), 0, Math.round(11 * d));
        GradientDrawable bgOk = new GradientDrawable();
        bgOk.setColor(Color.parseColor("#B91C1C"));
        bgOk.setCornerRadius(999f * d);
        btnXacNhan.setBackground(bgOk);
        LinearLayout.LayoutParams okLp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.3f);
        btnXacNhan.setLayoutParams(okLp);

        actionRow.addView(btnHuy);
        actionRow.addView(btnXacNhan);
        root.addView(actionRow);

        AlertDialog dialog = new AlertDialog.Builder(getContext())
                .setView(root)
                .create();
        if (dialog.getWindow() != null) {
            dialog.getWindow().setBackgroundDrawableResource(android.R.color.transparent);
        }

        btnHuy.setOnClickListener(v -> dialog.dismiss());
        btnXacNhan.setOnClickListener(v -> {
            String lyDo = etLyDoKhoa.getText().toString().trim();
            if (lyDo.isEmpty()) {
                etLyDoKhoa.setError("Vui lòng nhập lý do khóa");
                etLyDoKhoa.requestFocus();
                return;
            }
            dialog.dismiss();
            capNhatTrangThaiSapQuaApi(sap, "locked", lyDo);
        });

        dialog.show();
        kiemTraTacDongDonHangC03(sap, dialog, tvTacDongC03);
    }

    private void kiemTraTacDongDonHangC03(SapHang sap, AlertDialog dialog, TextView tvTarget) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null || sap == null) return;

        String stallId = sap.stallId != null ? sap.stallId.trim() : "";
        String marketId = TextUtils.isEmpty(MarketRepository.currentMarketId)
                ? null : MarketRepository.currentMarketId.trim();

        ApiClient.get(ctx.getApplicationContext())
                .getOrders(null, null, null, marketId)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Order>> response) {
                        if (!isAdded() || !dialog.isShowing()) return;
                        if (!response.isSuccessful() || response.body() == null || response.body().data == null) {
                            tvTarget.setText("Không kiểm tra được số đơn hàng ảnh hưởng.");
                            return;
                        }

                        int soDon = 0;
                        for (ApiModels.Order order : response.body().data) {
                            if (order == null || order.items == null || order.items.isEmpty()) continue;
                            if (!laDonChuaGiao(order.status)) continue;

                            for (ApiModels.OrderItem item : order.items) {
                                if (item != null && !TextUtils.isEmpty(item.stallId)
                                        && item.stallId.trim().equals(stallId)) {
                                    soDon++;
                                    break;
                                }
                            }
                        }

                        tvTarget.setText("Có " + soDon + " đơn hàng chưa giao chứa sản phẩm của sạp " + sap.maSap + ".");
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Order>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || !dialog.isShowing()) return;
                        tvTarget.setText("Không kiểm tra được số đơn hàng ảnh hưởng.");
                    }
                });
    }

    private boolean laDonChuaGiao(@Nullable String status) {
        if (TextUtils.isEmpty(status)) return false;
        String s = status.trim().toLowerCase(Locale.ROOT);
        return !"delivered".equals(s)
                && !"completed".equals(s)
                && !"cancelled".equals(s)
                && !"canceled".equals(s);
    }

    private String docLoiServer(Response<?> response) {
        ResponseBody errorBody = response.errorBody();
        if (errorBody == null) return "";
        try {
            String raw = errorBody.string().trim();
            return raw.length() > 160 ? raw.substring(0, 160) + "..." : raw;
        } catch (IOException e) {
            return "";
        }
    }

    private String layKhoaStall(SapHang sap) {
        if (sap == null) return "";
        if (!TextUtils.isEmpty(sap.stallId)) return sap.stallId.trim();
        return sap.maSap != null ? sap.maSap.trim() : "";
    }

    private void capNhatTrangThaiSapQuaApi(SapHang sap, String trangThaiMoi, String lyDo) {
        Context ctx = getContext();
        if (!isAdded() || ctx == null) return;
        final Context appCtx = ctx.getApplicationContext();

        String stallId = layKhoaStall(sap);
        if (TextUtils.isEmpty(stallId)) {
            Toast.makeText(appCtx, "Thiếu mã định danh sạp", Toast.LENGTH_SHORT).show();
            return;
        }
        if (dangCapNhatStallIds.contains(stallId)) return;

        dangCapNhatStallIds.add(stallId);

        Map<String, String> body = taoBodyTrangThaiSap(trangThaiMoi, lyDo);

        ApiClient.get(appCtx).updateStallStatus(stallId, body)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ItemResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ItemResponse<ApiModels.Stall>> response) {
                        dangCapNhatStallIds.remove(stallId);
                        if (!isAdded()) return;
                        if (response.isSuccessful()) {
                            int trangThaiSoMoi = "locked".equals(trangThaiMoi) ? -2 : 2;
                            String lyDoMoi = "locked".equals(trangThaiMoi) && lyDo != null ? lyDo.trim() : "";
                            MarketRepository.capNhatTrangThaiSapVaThongBao(
                                    stallId,
                                    sap.maSap,
                                    trangThaiSoMoi,
                                    lyDoMoi
                            );

                            String thongBao = "locked".equals(trangThaiMoi)
                                    ? "Đã khóa sạp " + sap.maSap + " và áp dụng quy tắc C03"
                                    : "Đã mở khóa sạp " + sap.maSap;
                            Toast.makeText(appCtx, thongBao, Toast.LENGTH_LONG).show();
                            taiDuLieuSapTheoCho(MarketRepository.currentMarketId);
                        } else {
                            String chiTietLoi = docLoiServer(response);
                            String msg = "Cập nhật trạng thái sạp thất bại (" + response.code() + ")"
                                    + (TextUtils.isEmpty(chiTietLoi) ? "" : ": " + chiTietLoi);
                            Toast.makeText(appCtx, msg, Toast.LENGTH_LONG).show();
                        }
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ItemResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        dangCapNhatStallIds.remove(stallId);
                        if (!isAdded()) return;
                        Toast.makeText(appCtx,
                                "Lỗi kết nối khi cập nhật trạng thái sạp",
                                Toast.LENGTH_SHORT).show();
                    }
                });
    }

    private void taiDuLieuSapTheoCho(String marketId) {
        final int currentVersion = ++requestVersion;
        Context ctx = getContext();
        if (!isAdded() || ctx == null || marketId == null || marketId.trim().isEmpty()) {
            capNhatChuThichCot();
            locVaHienThiDanhSach();
            return;
        }

        final Context appCtx = ctx.getApplicationContext();
        final String targetMarketId = marketId.trim();

        ApiClient.get(appCtx).getAreasByMarket(targetMarketId)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Area>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Area>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            MarketRepository.capNhatDanhSachKhuVuc(response.body().data);
                        }
                        taiDanhSachSap(appCtx, targetMarketId, currentVersion);
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Area>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        taiDanhSachSap(appCtx, targetMarketId, currentVersion);
                    }
                });
    }

    private void taiDanhSachSap(@NonNull Context appCtx, String targetMarketId, int currentVersion) {
        ApiClient.get(appCtx).getStalls(targetMarketId, null, null)
                .enqueue(new Callback<>() {
                    @Override
                    public void onResponse(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                           @NonNull Response<ApiModels.ListResponse<ApiModels.Stall>> response) {
                        if (!isAdded() || currentVersion != requestVersion) return;

                        if (response.isSuccessful() && response.body() != null && response.body().data != null) {
                            List<SapHang> danhSachMoi = new ArrayList<>();
                            Set<String> seenOwnerIds = new HashSet<>();
                            for (TieuThuong tt : MarketRepository.dsTieuThuong) {
                                if (tt != null && !TextUtils.isEmpty(tt.maTT)) {
                                    seenOwnerIds.add(tt.maTT.trim());
                                }
                            }

                            for (ApiModels.Stall st : response.body().data) {
                                String itemMarketId = st.marketId != null ? st.marketId.trim() : "";
                                if (!targetMarketId.isEmpty() && !itemMarketId.isEmpty()
                                        && !targetMarketId.equals(itemMarketId)) {
                                    continue;
                                }

                                String ownerId = st.ownerId != null ? st.ownerId.trim() : "";
                                String ownerName = st.ownerName != null ? st.ownerName.trim() : "";
                                boolean coChuSap = !ownerId.isEmpty() || !ownerName.isEmpty();

                                int trangThaiSo = quyDoiTrangThaiSap(st.status);
                                if (!coChuSap || trangThaiSo == 1) {
                                    trangThaiSo = 0;
                                }

                                String stallId = st.id != null ? st.id.trim() : "";
                                String maSap = (st.stallCode != null && !st.stallCode.trim().isEmpty())
                                        ? st.stallCode.trim() : stallId;
                                String khuVuc = MarketRepository.layTenKhuVuc(st.areaId);
                                String phone = st.contactPhone != null ? st.contactPhone.trim() : "";
                                String mapX = (st.mapX == 0.0) ? "" : String.valueOf(st.mapX);
                                String mapY = (st.mapY == 0.0) ? "" : String.valueOf(st.mapY);

                                if (!ownerId.isEmpty() && !ownerName.isEmpty()
                                        && !seenOwnerIds.contains(ownerId)
                                        && MarketRepository.timTieuThuongTheoMa(ownerId) == null) {
                                    seenOwnerIds.add(ownerId);
                                    MarketRepository.dsTieuThuong.add(new TieuThuong(ownerId, ownerName, phone));
                                }

                                String lyDoFinal = "";
                                if (trangThaiSo == -2) {
                                    lyDoFinal = MarketRepository.layLyDoKhoaCache(stallId);
                                    if (lyDoFinal.isEmpty()) {
                                        lyDoFinal = MarketRepository.layLyDoKhoaCache(maSap);
                                    }
                                    if (lyDoFinal.isEmpty() && !TextUtils.isEmpty(st.lockReason)) {
                                        lyDoFinal = st.lockReason.trim();
                                    }
                                    if (lyDoFinal.isEmpty() && st.rejectionReason != null) {
                                        lyDoFinal = st.rejectionReason.trim();
                                    }
                                } else if (trangThaiSo == -1) {
                                    lyDoFinal = st.rejectionReason != null ? st.rejectionReason.trim() : "";
                                    if (lyDoFinal.isEmpty()) {
                                        lyDoFinal = MarketRepository.layLyDoTuChoiCache(stallId);
                                    }
                                }

                                if (trangThaiSo == 2) {
                                    MarketRepository.capNhatTrangThaiSapVaThongBao(stallId, maSap, 2, "");
                                } else if (trangThaiSo == -2 && !lyDoFinal.isEmpty()) {
                                    MarketRepository.capNhatTrangThaiSapVaThongBao(stallId, maSap, -2, lyDoFinal);
                                }

                                danhSachMoi.add(new SapHang(
                                        stallId,
                                        maSap,
                                        khuVuc,
                                        st.name != null ? st.name : "",
                                        ownerId,
                                        ownerName,
                                        phone,
                                        st.createdAt != null ? st.createdAt : "",
                                        mapX,
                                        mapY,
                                        trangThaiSo,
                                        lyDoFinal
                                ));
                            }
                            MarketRepository.dsSap.clear();
                            MarketRepository.dsSap.addAll(danhSachMoi);
                        } else if (!response.isSuccessful()) {
                            String chiTietLoi = docLoiServer(response);
                            Toast.makeText(appCtx,
                                    "Không tải được danh sách sạp (" + response.code() + ")"
                                            + (TextUtils.isEmpty(chiTietLoi) ? "" : ": " + chiTietLoi),
                                    Toast.LENGTH_SHORT).show();
                        }
                        capNhatChuThichCot();
                        locVaHienThiDanhSach();
                    }

                    @Override
                    public void onFailure(@NonNull Call<ApiModels.ListResponse<ApiModels.Stall>> call,
                                          @NonNull Throwable t) {
                        if (!isAdded() || currentVersion != requestVersion) return;
                        Toast.makeText(appCtx,
                                "Lỗi kết nối khi tải sơ đồ sạp",
                                Toast.LENGTH_SHORT).show();
                        capNhatChuThichCot();
                        locVaHienThiDanhSach();
                    }
                });
    }

    private int quyDoiTrangThaiSap(String status) {
        if (status == null) return 0;
        switch (status.trim().toLowerCase(Locale.ROOT)) {
            case "approved":
            case "active":
                return 2;
            case "pending":
                return 1;
            case "locked":
                return -2;
            case "rejected":
                return -1;
            default:
                return 0;
        }
    }
}