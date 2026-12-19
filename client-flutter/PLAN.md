# Kế hoạch hoàn thiện Flutter Client Đi Chợ Hộ

## Mục đích và trạng thái

Kế hoạch giúp triển khai chủ động theo mục tiêu có thể kiểm chứng, trong phạm vi của Toàn. Tuân thủ [AGENTS.md](AGENTS.md) và yêu cầu trực tiếp mới nhất của người dùng.

**Kế hoạch không tự cấp quyền triển khai các giai đoạn. Giai đoạn 12–14 và 15.1–15.2 (HTTP giả trong test) đã được Toàn giao riêng; các giai đoạn sau vẫn chờ chỉ dẫn.** Quyết định nghiệp vụ mới cần được xác nhận trước khi thực hiện phần phụ thuộc.

Mốc rà soát: **22/11/2026**. Source đang ở nhánh `flutter-client-toan`, HEAD `2c053f2`, working tree sạch trước khi tạo hai tài liệu này. Đây là mốc ghi nhận, không phải yêu cầu các tác vụ sau phải giữ nguyên commit.

| Phần việc | Trạng thái đã đối chiếu |
|---|---|
| Giao diện đăng nhập/đăng ký và validator | Đã có; chưa xác thực thật |
| Chợ → khu vực → gian hàng → sản phẩm/chi tiết | Đã có demo, tìm theo tên trong chợ |
| Giỏ nhiều gian hàng cùng chợ | Đã có demo, ghi chú/gộp dòng/xóa/hoàn tác/đổi chợ |
| Kiểm thử | 15.1–15.2 HTTP giả và demo: 320 bài đạt, thêm 5 test vùng nhập/kết quả khi mở bàn phím trên mốc 315; 25 info có sẵn trong nháp 15.3 giữ nguyên |
| APK release demo | Đã build/cài/chạy các luồng demo trên emulator-5554; có lỗi cache Kotlin nhưng build cuối cùng thành công; chưa nghiệm thu điện thoại thật, mạng thật hoặc ký phát hành |
| Checkout, khung giờ và phí | Đã triển khai demo; xác nhận tạo đơn local |
| Đơn local và theo dõi | Đã triển khai trong bộ nhớ; thành công xóa giỏ, giữ chợ; trạng thái mô phỏng |
| Đơn thật | Chưa triển khai |
| Khiếu nại ảnh | Đã có demo trong bộ nhớ: form, chọn/xem ảnh thật, lưu MOI; chưa upload |
| Xác thực/token 15.1 | Có service/model/session và test HTTP giả; main mặc định chưa bật |
| Danh mục HTTP 15.2 | Có parser/service/giao diện chỉ đọc, kiểm thử HTTP giả; main chưa bật |
| API thật, định vị, ảnh URL thật | Chưa kết nối/kiểm chứng với server; widget ảnh đã có placeholder/loading/lỗi |
| Drawer hoặc NavigationBar theo C.2 | Đã có NavigationBar demo ba mục, giữ State bằng IndexedStack; chưa nối vào phiên HTTP |

## Nguyên tắc điều hành

- Mỗi giai đoạn có đầu vào, việc cần làm, kiểm chứng và điểm dừng. Khi được giao một giai đoạn đã chốt, tự hoàn thiện các bước kỹ thuật đến điều kiện đạt.
- Giai đoạn chưa đủ nghiệp vụ: tập hợp câu hỏi cụ thể và tiếp tục đọc/đối chiếu phần độc lập; không tự bịa phí, giờ, điều kiện hủy hoặc quyền thao tác.
- API thật có thể được tích hợp sớm vào phần đã có khi hợp đồng và server sẵn sàng; không bắt buộc chờ hoàn thành mọi mock.
- Tên model, file, API trong kế hoạch là định hướng, không phải cấu trúc hoặc endpoint đã tồn tại.
- Mỗi lần bắt đầu phải kiểm tra Git/source thực tế; không dùng bảng này để bỏ qua thay đổi mới.

## Giai đoạn 11 – Chốt checkout và hợp đồng dữ liệu tối thiểu

**Được làm khi nhận nhiệm vụ:** đọc phần liên quan trong tài liệu/source, đối chiếu thiết kế mới của nhóm và lập bản quyết định/request/response để người dùng duyệt. Chưa viết checkout khi quy tắc còn thiếu.

Cần chốt với Toàn, Thiện và Phúc:

1. Thông tin nhận hàng: các trường bắt buộc, định dạng SĐT/địa chỉ và giá trị dùng trong demo.
2. Khung giờ: theo ngày/chợ nào; múi giờ, thời điểm hết hạn chọn; có giới hạn lượt hay không.
3. Phí dịch vụ: công thức hoặc bảng phí demo được duyệt; thời điểm xác nhận giá. Không suy ra phí từ khoảng cách giả.
4. Giá thay đổi/hết hàng/gian hàng khóa: lỗi nào được trả về, cách khách sửa đơn và thời điểm kiểm tra lại.
5. Số lượng và tiền: tiếp tục số nguyên hay hỗ trợ kg lẻ; giải quyết DECIMAL/INTEGER, biểu diễn tiền JSON và làm tròn.
6. Sau xác nhận demo: có tạo đơn local hay chỉ thông báo; khi nào giữ/xóa giỏ; cách chống bấm lặp.
7. API đã triển khai: method, đường dẫn, request/response, mã lỗi, xác thực và quyền sở hữu. Mọi API đề xuất phải ghi rõ chưa thống nhất.

**Đạt khi:** có các quyết định được xác nhận cho phần sắp triển khai; phần chưa có câu trả lời được liệt kê, không tự chọn thay. Có thể tách checkout mock khỏi API thật nhưng phải chốt dữ liệu demo.

**Đã được Toàn xác nhận cho demo:** họ tên (tối thiểu 2 ký tự), SĐT theo validator hiện có và địa chỉ bắt buộc; lịch hôm nay/ngày mai theo UTC+7 với 08–10h, 10–12h, 14–16h, chọn trước ít nhất 30 phút; phí mẫu 15.000 đồng/đơn; số lượng nguyên theo giỏ. Giai đoạn 12 chỉ thông báo/giữ giỏ; giai đoạn 13 đã được duyệt thay bằng tạo đơn local, thành công xóa giỏ nhưng giữ chợ. Khi giỏ/người nhận thay đổi phải xem lại báo phí; khung giờ được kiểm tra lại trước xác nhận. API vẫn là đề xuất, chưa có hợp đồng được Backend xác nhận.

## Giai đoạn 12 – Checkout UI và khung giờ/phí mẫu

**Điều kiện bắt đầu:** người dùng cho phép triển khai và đã chốt các quy tắc cần thiết ở giai đoạn 11.

- Mở từ giỏ không rỗng; hiển thị chợ, gian hàng, các dòng, số lượng và ghi chú.
- Dùng model riêng cho thông tin nhận hàng/khung giờ/báo phí nếu cần; dữ liệu mẫu tách khỏi Widget.
- Form có validator, chọn khung giờ bằng Navigator trả kết quả; xử lý Hủy/Back.
- Hiển thị tiền hàng tạm tính, phí mẫu và tổng mẫu theo chính sách đã duyệt. Không coi tổng Client là giá thanh toán thật.
- Không âm thầm xóa giỏ, thay đổi ghi chú hoặc tạo đơn local nếu chưa được cho phép.
- Bảo toàn dữ liệu khi quay lại; xử lý việc giỏ bị thay đổi để không xác nhận trên bản tổng hợp cũ.
- Có trạng thái tải/rỗng/lỗi/thử lại khi service mock mô phỏng tải.

**Kiểm chứng:** giỏ rỗng, form sai/đúng, thiếu khung giờ, Hủy/Back, phí theo quy tắc đã duyệt, giỏ thay đổi, bàn phím/màn hình nhỏ, test cũ và emulator.

**Điểm dừng:** checkout demo đạt tiêu chí; báo cáo và giữ source chưa commit. Không tự chuyển sang tạo đơn nếu chưa nằm trong mục tiêu được giao.

## Giai đoạn 13 – Đơn hàng và theo dõi bằng Mock Data

**Trạng thái:** đã được giao và triển khai demo. Quy tắc đã duyệt: snapshot độc lập, ID DEMO theo phiên, thành công xóa giỏ/giữ chợ/vô hiệu Hoàn tác cũ; lỗi hoặc Hủy giữ giỏ; chống tạo trùng và chặn Back lúc đang tạo. Theo dõi bằng nút mô phỏng tuần tự, không hủy đơn/hoàn tiền hoặc xác thực giả; mất dữ liệu khi khởi động lại.

- Tạo đơn local trong bộ nhớ với ID demo, snapshot tên/đơn vị/giá/số lượng/ghi chú, khung giờ và phí đã chọn.
- Ghi rõ chưa gửi Backend, chưa thanh toán và chưa có người đi chợ thực nhận đơn.
- Danh sách đơn → chi tiết đơn; dùng mã trạng thái đã được nhóm xác nhận. Thiết kế hiện có nêu CHO_NGUOI_DI_CHO → DANG_DI_CHO → DANG_GIAO → DA_GIAO và DA_HUY.
- Nếu cần đổi trạng thái để trình diễn, ghi rõ là kịch bản demo; không cấp cho khách quyền cập nhật trạng thái vận hành thật.
- Không tự bổ sung quyền hủy đơn, hoàn tiền hoặc tự nhận đơn.
- Không làm lịch sử đơn thay đổi theo Product/giỏ đang được chỉnh sửa sau đó.

**Kiểm chứng:** tạo local chỉ một lần theo quy tắc chống gửi lặp đã duyệt, snapshot, dữ liệu qua Navigator, trạng thái/rỗng/lỗi/thử lại, không truy cập chéo dữ liệu demo.

**Đạt khi:** luồng đơn demo liên kết được với checkout và trạng thái được ghi rõ nguồn; chưa tuyên bố API đặt đơn hoàn thành.

## Giai đoạn 14 – Khiếu nại kèm ảnh

**Đã được Toàn duyệt và triển khai demo:** một khiếu nại/đơn local đã giao, nội dung 10–1.000 ký tự, 1–3 ảnh JPEG/PNG/WebP không quá 5 MiB/ảnh, chọn từ thư viện bằng image_picker 1.2.3. Giữ byte ảnh trong bộ nhớ, snapshot độc lập, MOI và không gửi BQL/Backend. Chưa áp thời hạn sau giao; lỗi giữ bản nháp, Back hỏi bỏ, chống lưu trùng; không tự xử lý/đóng khiếu nại.

- Form nội dung gắn đúng đơn; lựa chọn/xem trước/bỏ ảnh; xử lý hủy chọn hoặc quyền bị từ chối.
- Giải thích package chọn ảnh và cấu hình nền tảng trước khi thêm, nếu chức năng thực sự cần.
- Giai đoạn mock chỉ lưu trạng thái local được duyệt; không tạo URL upload giả hoặc thông báo đã gửi đến Ban quản lý.
- Khi có API: upload theo hợp đồng của nhóm, kiểm tra quyền sở hữu đơn ở server; không viết chức năng xử lý/đóng khiếu nại của Admin.

**Kiểm chứng:** trường bắt buộc, ảnh sai/quá giới hạn theo quy tắc đã duyệt, hủy chọn, lỗi upload khi tích hợp, gửi lặp, đúng đơn và bàn phím.

## Giai đoạn 15 – Tích hợp Backend theo từng luồng

Có thể thực hiện từng phần sớm hơn khi backend sẵn sàng.

| Thứ tự | Phần Client | Đầu vào cần từ Backend |
|---|---|---|
| 1 | Đăng ký/đăng nhập, đọc/xóa token, đăng xuất | URL thật, tài khoản thử, JSON người dùng/token, mã lỗi và hạn phiên |
| 2 | Chợ/khu vực/gian hàng/sản phẩm/tìm kiếm | Schema JSON, bộ lọc, trạng thái được hiển thị, ảnh và phân trang nếu có |
| 3 | Báo phí/khung giờ/tạo đơn | Giá server, lỗi từng dòng, khóa/hết hàng, cách chống tạo trùng và snapshot |
| 4 | Danh sách/chi tiết đơn | Quyền sở hữu, mã trạng thái, cách tải lại và lịch sử nếu hỗ trợ |
| 5 | Khiếu nại ảnh | Hợp đồng upload, điều kiện gửi, mã lỗi và kết quả trả về |

- Ưu tiên `http` theo phụ lục đồ án và `shared_preferences` cho token theo yêu cầu môn; giải thích trước khi thêm dependency.
- Không lưu mật khẩu; không tạo JWT phía Client. Chỉ thêm refresh token nếu Backend có hợp đồng được xác nhận.
- Phân biệt 401 của đăng nhập sai với 401 của API được bảo vệ; xử lý phiên hết hạn và 403 đúng nghĩa.
- Tách cấu hình base URL; không đưa khóa server/database/service role vào app.
- Có timeout/lỗi mạng/thử lại theo thao tác; không tự gửi lại yêu cầu tạo đơn khi chưa biết kết quả, tránh trùng đơn.
- Client hiển thị và gửi yêu cầu; giá/phí/quyền/tính hợp lệ do Backend quyết định.
- Không sửa Backend/Database trong các bước tích hợp. Ghi vấn đề và yêu cầu thành viên phụ trách xử lý.
- Giữ demo và API thật phân biệt rõ; không âm thầm fallback sang mock khi API lỗi.

**Đạt khi:** kiểm thử với API được triển khai trên Internet, dùng cùng dữ liệu với Admin; báo cáo endpoint nào đã thực chạy và endpoint nào còn thiếu. Mock không được tính thay cho yêu cầu này.

### 15.1 – Nền tảng xác thực, chưa gọi API thật

Đã được giao triển khai bằng MockClient trong test. Có model/service/config, TokenStore SharedPreferences, SessionController/Scope/Gate và nối form đăng nhập/đăng ký. Đăng ký không tạo phiên; role/token/khôi phục/logout theo quy tắc đã chốt. Có hàng đợi token và vô hiệu response cũ; lỗi lưu/xóa không báo thành công giả. Demo giữ riêng.

Main mặc định không có sessionFactory, không tạo HTTP client hoặc gọi /me. Chưa có base URL thật, chưa xác minh Backend triển khai và chưa kết nối xác thực thật. 15.2 đã được giao riêng và triển khai bằng HTTP giả như phần dưới. Mã lỗi fixture không được coi là hành vi đã sửa trên Backend.
### 15.2 – Đối chiếu Backend mới bằng HTTP giả

Mốc trước đối chiếu origin/backend@5132a72 và tài liệu/schema origin/main@489edc1. Hiện đã cập nhật theo hợp đồng backend@1871c14, dùng main@bc77f0c làm nguồn tình huống dữ liệu; hai nhánh chưa phải một bản deploy/schema thống nhất. Giữ envelope data, UUID ở biên HTTP, query marketId/areaId/stallId/search, phân trang page/limit và ProductPage. Tải thêm có lỗi/thử lại, giữ trang trước, chặn metadata/trùng ID và response cũ khi đổi tìm kiếm/chợ/gian hàng.

Product không tự nhận stall_status giả: tải riêng Stall đúng chợ để xác minh, lọc gian hàng khóa/chưa duyệt; thiếu gian hàng hoặc lỗi xác minh thì báo lỗi. Giữ cổng customer ở Flutter dù GET Backend đang công khai; demo giữ nguyên và main chưa bật HTTP.

Fixture auth 500 của mốc cũ được giữ như test lỗi server tổng quát, không còn mô tả là hợp đồng Backend mới. backend 1871c14 trả login 401/403, register 409 và rate limit 429; middleware chỉ có error dạng chuỗi, không trả code nghiệp vụ. Flutter có phản hồi 429, thông báo 409 chung email/SĐT, không tự retry hoặc suy đoán nội dung error. Email chỉ trim, giữ hoa/thường. Màn phiên HTTP thêm kiểm tra lại /me và đăng xuất khi xác minh lỗi; /me 403 giữ token và khóa API, client cũ hết hiệu lực theo revision.

Rà soát khoảng trống 15.2: thêm 7 widget test phân trang/vòng đời trong test/catalog_pagination_test.dart, tổng danh mục 26 service/parser + 26 widget. Bao phủ trang đầu bị lọc hết, tổng server thay đổi, dispose, đổi chợ, 401, nhấn lặp và trang sau sai phạm vi. Mốc rà soát kiểm thử trước: 240 bài toàn project đạt; file test mới không có lint. Không thay đổi logic ứng dụng, các test cũ hoặc nháp 15.3.
### Kết quả cập nhật backend 1871c14 / main bc77f0c

Thêm 17 bài (7 unit auth, 2 widget auth, 7 service/catalog, 1 widget phân trang). Fixture ba chợ có trường sơ đồ/chủ sạp/mã sản phẩm, thiếu tọa độ, trạng thái duyệt, hàng hết tồn và từ khóa trùng giữa các chợ; không phải dump database triển khai. Kiểm tra 403 danh mục không tự logout/gọi /me, kiểm tra lại phiên thủ công vô hiệu client cũ. Trang sau trùng ID khi created_at bằng nhau giữ trang trước; thử lại dữ liệu ổn định không nhân đôi. Không sửa logic demo hoặc parser danh mục đang đáp ứng hợp đồng.

`flutter test --no-pub`: 268 bài đạt. Đã dart format các file thay đổi. `flutter analyze --no-pub`: không có error/warning, còn đúng 25 info trong nháp 15.3 nên exit code 1; chưa sửa/tắt lint. `flutter devices` không có Android emulator kết nối, chưa chạy lại Android trong lượt này. Không cần VS Code/emulator để chạy unit/widget test bằng HTTP giả.

Trước tích hợp thật: nhóm xác nhận bản deploy và cặp schema/Backend; thống nhất sort sản phẩm ổn định vì main có created_at + id nhưng backend hiện chỉ có created_at. Giữ kiểm tra dòng trùng/quan hệ và VND nguyên; không dùng tài khoản seed main để đăng nhập. Chưa gọi API thật hoặc tạo client HTTP từ main.

### Kéo làm mới danh mục HTTP theo F8

Đã được giao và triển khai cho chợ/khu vực/gian hàng/sản phẩm; dùng CatalogRefreshList với RefreshIndicator và AlwaysScrollableScrollPhysics. Nhánh demo trả về FutureBuilder cũ, không thêm refresh. Không có package mới, URL thật hoặc thay đổi nháp 15.3.

Giữ dữ liệu cũ khi chờ/lỗi refresh, thông báo lỗi bằng SnackBar; thành công với mảng rỗng chuyển sang trạng thái rỗng. Không gọi chồng refresh/tải đầu, bỏ response cũ khi đổi phạm vi/phiên hoặc Back. 401 che dữ liệu theo quy tắc phiên. Sản phẩm refresh trang 1 theo query đã submit; chỉ thay cache/metadata sau thành công, lỗi giữ các trang cũ. Tải thêm bị khóa trong refresh; response tải thêm cũ không nối lại sau refresh.

22 widget test mới dùng MockClient đều đạt; toàn project 290 bài đạt. Sau sửa lint đã chạy lại 22 test refresh và analyze riêng 6 file, không có vấn đề. Analyze toàn project còn 25 info có sẵn trong nháp 15.3; giữ nguyên. Không có Android emulator kết nối nên chưa chạy lại Android. F8 đã có trong tài liệu; không tự mở rộng sang định vị, release hoặc API thật.

### NavigationBar demo theo F6 đã được Toàn duyệt

Đã thêm lối “Trải nghiệm demo đầy đủ” trên đăng nhập, giữ mọi lối demo cũ. DemoHomePage có một Scaffold/AppBar, NavigationBar ba mục Đi chợ/Giỏ hàng/Đơn hàng và IndexedStack dùng cùng selectedIndex. CartPage/DemoOrderListPage có chế độ hiển thị nội dung trong khung; mở riêng vẫn giữ giao diện cũ. Mỗi danh sách có ScrollController được dispose theo State, không dùng chung vị trí cuộn.

Tab Đi chợ đọc CartController.market và dùng chung hàm chọn chợ với LoginPage; không tạo bản lựa chọn độc lập. Không đổi quy tắc xác nhận đổi chợ/xóa giỏ hoặc nháp checkout. Giỏ/checkout/đơn/khiếu nại vẫn thuộc các Scope root. Chuyển tab hoặc thoát demo không xóa chúng; không lưu disk hoặc giả đăng nhập.

Màn con dùng Navigator hiện có và che NavigationBar. Back ở Giỏ/Đơn về Đi chợ, Back ở Đi chợ hoặc Thoát demo về đăng nhập; mở lại ở Đi chợ. Không tạo Navigator riêng mỗi tab hoặc giữ ngăn xếp màn con sau pop. 14 widget test mới bao phủ điều hướng, dữ liệu, cuộn, ảnh và màn hình nhỏ; toàn project 304 bài đạt. Test form cũ thêm pumpAndSettle sau ensureVisible để chờ cuộn ổn định, không đổi kỳ vọng nghiệp vụ. Đã format/analyze 8 file thay đổi, không có vấn đề; analyze toàn project còn đúng 25 info cũ trong nháp 15.3. Chưa có Android emulator để chạy lại, chưa gọi API thật hoặc sửa nháp 15.3.

### Xoay màn hình và lỗi mạng theo F8

Đã thêm kiểm thử dọc → ngang → dọc cho đăng nhập, đăng ký và checkout, mô phỏng vùng bàn phím trên cùng cây Widget. Giữ nội dung form/trạng thái hiện mật khẩu, người nhận, khung giờ, báo phí và giỏ; không đổi nghiệp vụ demo. Đây là widget test, chưa thay thế kiểm chứng xoay trên Android.

AuthService và CatalogHttpClient bắt riêng SocketException thành lỗi mạng với thông báo tiếng Việt, không lộ hostname hoặc tự retry. Kiểm thử giữ token khi /me lỗi, khóa truy cập đến khi kiểm tra lại thành công, không phục hồi phiên sau logout và giữ danh sách cũ khi refresh lỗi socket. Chỉ dùng MockClient, không gọi API thật hoặc sửa nháp 15.3.

Đã khai báo INTERNET trong android/app/src/main/AndroidManifest.xml theo F8 slide 11; kiểm tra XML hợp lệ và quyền có đúng một lần. Chưa build/chạy kiểm chứng mạng APK release. Toàn bộ 315 test đạt; 5 file Dart vừa sửa không có lint, toàn project còn 25 info cũ trong nháp 15.3. Không có emulator Android kết nối.

### Hoàn thiện UX demo đã được Toàn duyệt

Cập nhật sau rà soát emulator: đăng nhập/đăng ký/checkout tạm ẩn AppBar khi bàn phím khiến vùng còn lại dưới 180 dp; đóng bàn phím tự hiện lại, giữ dữ liệu/focus và Back hệ thống. Không trừ viewInsets hai lần. Màn sản phẩm thu gọn giới thiệu/kịch bản khi nhập, vẫn có nhãn demo/chỉ đọc, không đổi query/phân trang/HTTP hoặc nghiệp vụ. Kiến thức F2 về bố cục và F3 về form; kiểm thử đo con trỏ/vùng kết quả là phần bổ sung của Flutter Test.

320 test đạt, thêm 5 test; format/analyze 8 file Dart thay đổi không có vấn đề, toàn project còn 25 info trong nháp 15.3. Đã chạy debug trên emulator-5554 ở 320 × 568 dp: đăng ký chặn trống/email/phone/xác nhận sai, hiện mật khẩu, giữ năm trường khi xoay, gửi hợp lệ chỉ thông báo chờ Backend và Back về login. Màn ngang với bàn phím đã thấy đủ dòng xác nhận mật khẩu; tìm kiếm có dữ liệu/rỗng thấy trên bàn phím. Khôi phục kích thước/mật độ/tự xoay ban đầu sau kiểm tra. Release demo đã được kiểm tra riêng theo mục dưới; chưa nghiệm thu mạng thật hoặc điện thoại thật. Nháp 15.3 và quy tắc demo giữ nguyên.

Giữ bản nháp checkout trong bộ nhớ qua Back/giỏ/mở lại, kể cả dữ liệu đang nhập dở. Root sở hữu DemoCheckoutController/Scope. Báo phí chỉ tái sử dụng khi giỏ, người nhận, giờ và service mẫu còn khớp; giỏ đổi bỏ báo phí, giờ hết hạn yêu cầu chọn lại; đổi chợ hoặc tạo đơn thành công xóa nháp phiên cũ. Không lưu disk/token hoặc dùng code nháp HTTP 15.3.

Dialog ghi chú dùng vùng cuộn cho cả tiêu đề và nội dung để tránh co ô nhập khi bàn phím mở. Checkout chuyển focus sang vùng không nhập liệu để Back từ khung giờ không tự mở bàn phím địa chỉ.

11 kiểm thử UX mới (4 unit + 7 widget); tổng 251 bài đạt. Phần sửa không có lint; 25 info của nháp 15.3 giữ nguyên. Đã kiểm tra lại emulator khoảng 320 × 568 dp với bàn phím: ô ghi chú đầy đủ vùng nhập, Back từ giờ có mInputShown=false, mở lại checkout giữ người nhận/giờ/báo phí 33.000 đồng mẫu. Đã khôi phục cấu hình emulator gốc; không gọi API thật.
### 15.3 – Nháp giữ nguyên, tạm dừng

Có năm file nháp API checkout model/lỗi/service/controller/màn hình từ lượt triển khai trước, chưa hoàn thiện và chưa có kiểm thử 15.3. Không sửa/format những file này trong lần cập nhật 15.1–15.2; chưa nối vào main.

backend@1871c14 đã mount backend/src/routes/order.routes.js: POST /api/orders và GET /api/orders/mine, /mine/:id. main@bc77f0c chỉ mount danh sách Admin. Nháp vẫn không khớp: quote_id/request_id, người nhận, slot ID, lỗi từng dòng và trạng thái. Backend nhận payload trực tiếp, phí tạm 0, chưa có báo phí trước đặt/danh sách khung giờ/idempotency/tra cứu lượt gửi; chưa được coi là hợp đồng đã chốt. Server commit trước khi đọc chi tiết nên timeout/lỗi response có thể xảy ra sau khi đơn đã tạo; không tự gửi lại POST hoặc dùng danh sách đơn để suy đoán chống trùng. Chờ Thiện/Phúc chốt các phần còn thiếu; giữ nguyên cả năm file nháp và demo.

Emulator-5554: build/chạy mới thành công, đã kiểm tra demo chọn chợ/khu vực/gian hàng/tìm tên/xóa tìm kiếm/chi tiết. HTTP giả vẫn chỉ được inject trong test.

**Điểm dừng:** hoàn tất cập nhật 15.1–15.2 bằng HTTP giả. Chưa gọi API thật hoặc tiếp tục 15.3.

### Kiểm tra APK release demo đã thực hiện

- Đã chạy `flutter build apk --release --no-pub`, exit code 0. APK tại `build/app/outputs/flutter-apk/app-release.apk`, 49.410.880 byte (khoảng 47,1 MB), versionName 1.0.0 / versionCode 1; applicationId giữ nguyên. APK có armeabi-v7a/arm64-v8a/x86_64, đã cài cập nhật và khởi động thực tế trên emulator-5554 x86_64. Không có cờ debuggable; INTERNET có trong APK và được cấp cho ứng dụng đã cài.
- Luồng đã quan sát: chặn đăng nhập trống và vào demo riêng; chợ → khu vực → gian hàng → sản phẩm/chi tiết; lỗi tải mẫu/Thử lại; thêm giỏ và hủy xóa; checkout giữ người nhận/giờ/báo phí qua Back; tạo đơn local xóa giỏ, giữ chợ; mô phỏng đến Đã giao; chọn ảnh PNG từ Android và lưu khiếu nại local, giữ nội dung/ảnh sau xoay màn hình nhỏ.
- Chưa thấy crash, Unhandled Exception, RenderFlex overflow hoặc MissingPluginException trong log tiến trình release đã kiểm tra. Đã khôi phục kích thước/mật độ/tự xoay máy ảo. Không sửa source, nháp, cấu hình hoặc dependency trong lượt build/chạy. Không gọi Backend thật, không upload ảnh; không chạy lại bộ 320 test trong lượt này.
- Lỗi build ghi nhận: Kotlin `Daemon compilation failed`, lỗi đóng incremental cache của shared_preferences_android, `this and base files have different roots` giữa Pub Cache ổ C: và project ổ D:. Build sau đó vẫn tạo APK thành công; chưa sửa nguyên nhân hoặc chứng minh lỗi không tái diễn. Không coi đây là build không có thông báo lỗi chỉ vì exit code cuối là 0.
- Release đang ký bằng khóa debug theo cấu hình hiện có; chưa phải ký phát hành chính thức. Còn kiểm tra điện thoại thật, xác thực/API/ảnh URL/upload thật, mất mạng khi gọi API thật và dữ liệu chung với Admin. Quyền INTERNET được xác minh không thay cho kiểm thử mạng thật; kết quả này không nghiệm thu nháp 15.3 hoặc toàn bộ nghiệp vụ Backend.

**Điểm dừng:** demo release chạy được trên emulator trong các luồng đã thử. Giữ nguyên nháp 15.3, chờ chốt Backend trước kết nối thật; không tự sửa cấu hình ký/cache hoặc tiếp tục giai đoạn mới.

## Giai đoạn 16 – Định vị, ảnh và khung ứng dụng

- Định vị để chọn chợ gần nhất: chỉ dùng tọa độ thật hoặc kết quả khoảng cách từ API; xử lý thiếu quyền/tắt vị trí, có cách chọn thủ công rõ ràng.
- Ảnh URL thật có loadingBuilder/errorBuilder; giữ placeholder khi ảnh thiếu/lỗi, không lấy ảnh không rõ nguồn.
- Đã có Scaffold + NavigationBar demo theo C.2, giữ state giỏ và lựa chọn; chờ giai đoạn được giao riêng để nối khung vào phiên HTTP thật. Không cần thêm Drawer chỉ để có cả hai loại điều hướng.
- Đã có F7–F8; đã bổ sung quyền INTERNET trong main manifest, bắt SocketException, kiểm thử xoay form và chạy demo debug/release trên emulator. Còn kiểm chứng điện thoại thật, mạng của APK release và cấu hình ký phát hành khi được giao. Định vị và một số kỹ thuật ảnh/vòng đời vẫn cần phân biệt với kiến thức F1–F8 đã cung cấp.

**Đạt khi:** không giả lập khoảng cách, không mất giỏ qua điều hướng, ảnh lỗi không làm vỡ giao diện và hoàn tất yêu cầu kỹ thuật tương ứng.

## Giai đoạn 17 – Nghiệm thu Flutter Client và bàn giao

- Đối chiếu đủ mục C.2: tối thiểu 6 màn hình, Navigator trả kết quả, ít nhất 2 ListView.builder từ API, Form/validator, Drawer hoặc NavigationBar, xác nhận/hoàn tác, tải/dữ liệu/lỗi, ảnh URL, mounted và analyze.
- Kiểm thử luồng đăng nhập → chọn chợ → chọn hàng → giỏ → đặt đơn → theo dõi → khiếu nại trong phạm vi được triển khai.
- Kiểm tra mất mạng, hết phiên, ảnh lỗi, dữ liệu rỗng, đổi chợ, trạng thái hàng/gian hàng thay đổi và chống gửi lặp.
- Chạy format/analyze/test; kiểm tra emulator và APK release trên máy Android thật khi có thiết bị.
- README phản ánh đúng chức năng/API/demo, cách chạy và hạn chế; hỗ trợ bằng chứng kiểm thử, ảnh màn hình, video và phần báo cáo Client.
- Đối chiếu yêu cầu dữ liệu mẫu toàn hệ thống với Phúc; không tự sửa seed/schema.
- Đề xuất commit có ý nghĩa và phần đóng góp của Toàn; người dùng tự quyết định commit/push.

**Đạt khi:** tiêu chí được kiểm chứng có kết quả thực tế, phần chưa xong được ghi rõ. Không đánh dấu toàn bộ nhiệm vụ hoàn thành chỉ vì số test cao hoặc đã có đủ file/màn hình.

## Phương án chuẩn bị commit phần Flutter đã hoàn thiện

Chia theo phụ thuộc source, không gán commit vào tuần học giả định. Nhóm 1 gồm 41 file: các model mới/cập nhật (trừ nháp), service mock/HTTP/token/ảnh, controller và scope, catalog_json.dart, pubspec.yaml/pubspec.lock cùng sáu file test/support tầng xác thực và danh mục. Thông điệp đề xuất: `feat(flutter): chuẩn bị xác thực, danh mục và trạng thái demo`. Bản sao HEAD chỉ thêm nhóm này đã chạy 145 test đạt và analyze không có vấn đề; giao diện cũ vẫn chạy được, chưa bật HTTP.

Nhóm 2 gồm 46 file còn lại: main, màn hình mới/cập nhật, widget, catalog_future.dart/keyboard_layout.dart, quyền INTERNET, test giao diện/luồng, hai fixture ảnh, README/PLAN/AGENTS. Thông điệp đề xuất: `feat(flutter): hoàn thiện luồng demo, giao diện danh mục và kiểm thử`. README đi cùng chức năng, không cần commit README riêng. Khi thực hiện, commit nhóm 1 trước nhóm 2; không tự commit/push trong bước chuẩn bị.

Đã kiểm tra bản sao gồm cả hai nhóm, không có năm file nháp: 320 test đạt, analyze không có vấn đề. Đây là kiểm chứng source chuẩn bị commit; workspace gốc vẫn giữ nguyên nháp và 25 info của nháp. Không lấy kết quả sạch của bản sao để khẳng định đã sửa nháp hoặc hoàn thành 15.3. Theo yêu cầu của Toàn, nhóm 1 đã commit thành 508b434; 46 file nhóm 2 được stage để kiểm tra, chưa commit hoặc push. Mỗi nhóm đã có test đi kèm và không cần nháp local để chạy. Không phát hiện file môi trường/APK/khóa ký hoặc mẫu bí mật trong 87 file đã rà soát; đây là kiểm tra theo mẫu, không phải cam kết tuyệt đối về bảo mật.

Năm file giữ local, tuyệt đối ngoài cả hai commit: lib/models/api_checkout.dart, lib/models/api_checkout_failure.dart, lib/services/http_checkout_service.dart, lib/state/api_checkout_controller.dart và lib/screens/api_checkout_page.dart. Không có import từ phần hoàn thiện vào các file này. Không đưa build/APK, .dart_tool, local.properties, .env hoặc khóa ký vào commit. Các bản sao dùng kiểm tra đặt dưới build/ đã được ignore; không thay nhánh hoặc chỉnh source để mô phỏng commit.

### Danh sách nhóm 1 – 41 file

Đường dẫn tính từ client-flutter/. Nhóm này đã commit thành 508b434 với message `feat(flutter): chuẩn bị xác thực, danh mục và trạng thái demo`, đúng 41 file; chưa push.

```text
lib/models/auth_failure.dart
lib/models/auth_user.dart
lib/models/catalog_failure.dart
lib/models/checkout.dart
lib/models/demo_complaint.dart
lib/models/demo_order.dart
lib/models/market.dart
lib/models/market_area.dart
lib/models/product.dart
lib/models/product_page.dart
lib/models/stall.dart
lib/services/api_config.dart
lib/services/auth_service.dart
lib/services/catalog_http_client.dart
lib/services/catalog_services.dart
lib/services/complaint_image_service.dart
lib/services/mock_checkout_service.dart
lib/services/mock_complaint_service.dart
lib/services/mock_market_directory_service.dart
lib/services/mock_market_service.dart
lib/services/mock_order_service.dart
lib/services/mock_product_service.dart
lib/services/token_store.dart
lib/state/cart_controller.dart
lib/state/demo_checkout_controller.dart
lib/state/demo_checkout_scope.dart
lib/state/demo_complaint_controller.dart
lib/state/demo_complaint_scope.dart
lib/state/demo_order_controller.dart
lib/state/demo_order_scope.dart
lib/state/session_controller.dart
lib/state/session_scope.dart
lib/utils/catalog_json.dart
pubspec.lock
pubspec.yaml
test/auth_backend_contract_test.dart
test/auth_service_session_test.dart
test/auth_test_support.dart
test/catalog_backend_contract_test.dart
test/catalog_service_test.dart
test/catalog_test_support.dart
```

### Danh sách nhóm 2 – 46 file

Sau commit nhóm 1, stage riêng 46 file dưới đây để Toàn kiểm tra; chưa commit nhóm 2 hoặc push. Chỉ thực hiện bước tiếp theo khi Toàn yêu cầu.

```text
AGENTS.md
PLAN.md
README.md
android/app/src/main/AndroidManifest.xml
lib/main.dart
lib/screens/cart_page.dart
lib/screens/catalog_product_detail_page.dart
lib/screens/checkout_page.dart
lib/screens/delivery_slot_page.dart
lib/screens/demo_complaint_detail_page.dart
lib/screens/demo_complaint_form_page.dart
lib/screens/demo_home_page.dart
lib/screens/demo_order_detail_page.dart
lib/screens/demo_order_list_page.dart
lib/screens/demo_shopping_tab.dart
lib/screens/login_page.dart
lib/screens/market_area_page.dart
lib/screens/market_selection_page.dart
lib/screens/product_detail_page.dart
lib/screens/product_list_page.dart
lib/screens/register_page.dart
lib/screens/session_gate.dart
lib/screens/stall_list_page.dart
lib/utils/catalog_future.dart
lib/utils/keyboard_layout.dart
lib/widgets/cart_note_dialog.dart
lib/widgets/catalog_access_boundary.dart
lib/widgets/catalog_product_image.dart
lib/widgets/catalog_refresh_list.dart
lib/widgets/complaint_photo_view.dart
lib/widgets/demo_market_picker.dart
test/auth_widget_test.dart
test/catalog_pagination_test.dart
test/catalog_refresh_test.dart
test/catalog_widget_test.dart
test/checkout_test.dart
test/demo_checkout_ux_test.dart
test/demo_complaint_test.dart
test/demo_navigation_test.dart
test/demo_order_test.dart
test/fixtures/complaint_sample.jpg
test/fixtures/complaint_sample.png
test/form_rotation_test.dart
test/product_keyboard_test.dart
test/socket_exception_test.dart
test/widget_test.dart
```

## Quy trình mỗi lần nhận giai đoạn mới

1. Kiểm tra nhánh/trạng thái và đọc source, tài liệu liên quan.
2. Nhận diện phần đã được xác nhận và câu hỏi mới; không hỏi lại quy tắc cũ.
3. Nêu kế hoạch ngắn, tự triển khai phần đã được giao, kiểm tra và sửa lỗi đến khi đạt.
4. Cập nhật README và trạng thái kế hoạch khi phù hợp, giữ phần chưa được giao ở trạng thái kế hoạch.
5. Báo cáo phạm vi, kiểm chứng, hạn chế và commit đề xuất; không tự commit/push.

**Việc tiếp theo đề xuất:** xác nhận commit Backend/schema đang deploy, URL và tài khoản customer thử nghiệm trước kết nối thật. 15.1–15.2 đã cập nhật theo backend 1871c14 với HTTP giả và dữ liệu đại diện main bc77f0c; demo giữ nguyên. 15.3 tiếp tục đóng băng chờ hợp đồng checkout/chống trùng; 15.4–15.5 chưa triển khai. Chờ chỉ dẫn cho bước tiếp theo.
