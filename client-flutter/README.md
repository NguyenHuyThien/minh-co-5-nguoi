# Đi Chợ Hộ – Flutter Client

Ứng dụng khách hàng thuộc đồ án **Nền tảng số hóa chợ truyền thống – Đi chợ hộ**, môn **INT4211 – Lập trình trên các thiết bị di động**.

**Thành viên phụ trách:** Trịnh Thanh Toàn – MSSV **221A010953**.

Flutter Client phục vụ khách hàng chọn chợ, mua hàng và theo dõi đơn đi chợ hộ. Xem [README chung của nhóm](../README.md) để biết phân công toàn hệ thống.

## Bắt đầu nhanh trên máy mới (Chạy bản Render UI mới nhất)

> **Lưu ý khi pull từ GitHub:** Lệnh `flutter run` mặc định chạy điểm vào [lib/main.dart](lib/main.dart) (**bản Demo offline**, dữ liệu mẫu, 0 HTTP). Để chạy **bản Render UI kết nối API**, cần chọn đúng nhánh **`flutter-client-toan`** và dùng điểm vào [lib/main_render_ui.dart](lib/main_render_ui.dart) kèm [tool/render_ui.gradle](tool/render_ui.gradle). Lưu ý phân biệt mốc lịch sử trên remote `origin/flutter-client-toan` (`9dfb393`) với trạng thái nhánh cục bộ hiện hành đã bổ sung VietQR (`b34a55a`), C03 khóa sạp & hoàn tiền thủ công (`46b6a68`, `2f052dc`) và nhập trực tiếp số lượng/kiểm tồn kho (`9fd3436`, chưa push).

### 1. Chọn đúng nhánh và vào thư mục Flutter

```powershell
git fetch origin
git checkout flutter-client-toan
git pull --ff-only origin flutter-client-toan
cd client-flutter
```

### 2. Phân biệt nhanh bản Demo và bản Render UI

| Cách chạy | Điểm vào | Gói Android (`applicationId`) | Đặc điểm chính |
|---|---|---|---|
| `flutter run` | [lib/main.dart](lib/main.dart) | `com.minhco5nguoi.dichoho` | **Demo offline** (dữ liệu mẫu, `0 HTTP`, không đăng nhập thật). |
| Build/cài với [tool/render_ui.gradle](tool/render_ui.gradle) | [lib/main_render_ui.dart](lib/main_render_ui.dart) | `com.minhco5nguoi.dichoho.renderui` | **Render UI API mới nhất**: 4 tab (*Trang chủ, Danh mục, Đơn hàng, Cá nhân*), có quyền vị trí `ACCESS_COARSE_LOCATION` + `ACCESS_FINE_LOCATION` (không có quyền nền), **khóa gửi đơn mặc định (`RENDER_UI_ALLOW_ORDER_CREATION=false`)**, cài song song **không ghi đè bản Demo**. |

> Không dùng riêng `flutter run -t lib/main_render_ui.dart` khi muốn nghiệm thu đầy đủ: lệnh này bỏ qua [tool/render_ui.gradle](tool/render_ui.gradle) và [tool/render_ui_manifest.xml](tool/render_ui_manifest.xml) nên sẽ cài đè lên gói Demo `com.minhco5nguoi.dichoho` và **thiếu quyền vị trí** cho nút **Tìm chợ gần tôi**.

### 3. Thiết lập SDK, dependency và Gradle wrapper trên máy clone sạch

- Môi trường cần có: Flutter SDK tương thích Dart `^3.10.7` (đã phát triển với Flutter `3.38.6`), Android SDK, JDK 17 và Android Emulator hoặc thiết bị Android bật USB debugging (kiểm tra bằng `flutter doctor -v`).
- **Lưu ý tệp không track trong Git ([android/.gitignore](android/.gitignore)):** Khi clone mới sẽ **chưa có** `android/local.properties`, `android/gradlew`, `android/gradlew.bat` và `android/gradle/wrapper/gradle-wrapper.jar` (repo chỉ track [android/gradle/wrapper/gradle-wrapper.properties](android/gradle/wrapper/gradle-wrapper.properties) ghim Gradle `8.14`).
- Tại `client-flutter/`, tải dependency và khởi tạo cấu hình Android (`android/local.properties`):

```powershell
flutter pub get
flutter build apk --config-only
```

- Nếu máy clone sạch chưa có `android\gradlew.bat` và `android\gradle\wrapper\gradle-wrapper.jar`, tạo lại wrapper đúng Gradle `8.14` trước khi chạy bước build Render UI:
  - **Cách 1 (có sẵn Gradle CLI trên máy):** `cd android; gradle wrapper --gradle-version 8.14; cd ..`
  - **Cách 2 (Android Studio):** Mở thư mục `client-flutter/android` một lần trong Android Studio và chờ Gradle Sync hoàn tất (tự tạo `local.properties` và wrapper).

### 4. Build và cài đúng gói Render UI (giữ nguyên Demo & giữ phiên/dữ liệu)

Thực hiện theo khối lệnh đầy đủ duy nhất tại mục [Build và cài bản Render UI từ máy sạch hoặc máy đã có cache](#build-và-cài-bản-render-ui-từ-máy-sạch-hoặc-máy-đã-có-cache). Khối lệnh này tự kiểm tra và dừng ngay nếu sai tên gói `.renderui`, thiếu quyền `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` hoặc có quyền vị trí nền, đồng thời mặc định khóa gửi đơn (`RENDER_UI_ALLOW_ORDER_CREATION=false`) và dùng `adb install -r` để giữ phiên/dữ liệu mà không ghi đè gói Demo `com.minhco5nguoi.dichoho`.

## Công nghệ và môi trường

| Thành phần | Cấu hình hiện tại |
|---|---|
| Flutter project | `dichoho` |
| Flutter | Đã phát triển và chạy thử với **3.38.6**, Material 3 |
| Dart | **3.10.7**; ràng buộc SDK trong `pubspec.yaml` là `^3.10.7` |
| Nền tảng đã khởi tạo | Android |
| Ngôn ngữ giao diện và logic | Dart |
| Android host | Kotlin |
| Android applicationId | `com.minhco5nguoi.dichoho` |

Cấu hình dependency nằm trong [pubspec.yaml](pubspec.yaml); applicationId nằm trong [android/app/build.gradle.kts](android/app/build.gradle.kts).

Project dùng Flutter SDK, `cupertino_icons`, `flutter_test`, `flutter_lints`, **`image_picker: 1.2.3`** (chọn ảnh Android), **`geolocator: 14.1.2`** (gợi ý chợ gần nhất trên bản Render UI) và **`qr: 3.0.3`** (thư viện thuần Dart vẽ mã VietQR cục bộ từ payload backend cho đơn chuyển khoản ngân hàng). Có thêm `http: ^1.6.0` và `shared_preferences: ^2.5.5` cho xác thực và lưu phiên cục bộ. Điểm vào Render UI ([lib/main_render_ui.dart](lib/main_render_ui.dart)) lưu token phiên qua `SharedPreferencesTokenStore` (giữ phiên khi cập nhật `adb install -r`); bản Demo mặc định ([lib/main.dart](lib/main.dart)) không khởi tạo phiên hay HTTP. Package nền tảng/dependency gián tiếp được ghi trong [pubspec.lock](pubspec.lock).

## Trạng thái chức năng của bản demo mặc định

| Chức năng | Trạng thái thực tế | Giới hạn |
|---|---|---|
| Giao diện đăng nhập | Đã triển khai | Email, mật khẩu, ẩn/hiện mật khẩu và kiểm tra dữ liệu |
| Giao diện đăng ký khách hàng | Đã triển khai | Họ tên, email, SĐT, mật khẩu, xác nhận mật khẩu |
| Gửi form đăng nhập | Demo phản hồi cục bộ | Bản Render UI gửi khi người dùng bấm và kiểm tra lại qua `/me` |
| Điều hướng tài khoản | Đã triển khai | Mở đăng ký và quay lại đăng nhập bằng Navigator |
| Khung NavigationBar theo F6 | Đã triển khai demo | Đi chợ / Giỏ hàng / Đơn hàng; giữ State bằng IndexedStack, chưa nối vào phiên HTTP |
| Chọn chợ | Đã triển khai **demo với Mock Data** | Danh sách chợ mẫu, chọn và trả kết quả về màn hình trước |
| Loading, dữ liệu, rỗng, lỗi và thử lại | Đã triển khai cho chợ, khu vực, gian hàng và sản phẩm mẫu | Chuyển kịch bản bằng bộ chọn trên từng màn hình demo |
| Nền tảng xác thực và lưu token | Có code và luồng kiểm thử HTTP giả | Service/model/session, SharedPreferences; có điểm inject factory, chưa bật trong main mặc định |
| Danh mục HTTP 15.2 | Có service/model/giao diện và khung phiên inject bằng factory | Render UI đọc danh mục thật trong phiên khách hàng, demo dùng danh mục mẫu |
| Xác thực Backend thật | Bản Demo không gọi API; Render UI đã nối `/api/auth/login` và `/api/auth/me` | Bản Render UI ([lib/main_render_ui.dart](lib/main_render_ui.dart)) lưu token phiên cục bộ qua `SharedPreferencesTokenStore` và xác minh lại qua `/me`; bản Demo mặc định vẫn 0 HTTP |
| Gợi ý chợ gần nhất | Có trong bản Render UI | Dùng vị trí gần đúng khi bấm; vẫn chọn thủ công nếu thiếu quyền, vị trí hoặc tọa độ chợ |
| Khu vực và gian hàng | Đã triển khai demo bằng Mock Data | Xem khu vực theo chợ, gian hàng theo khu vực; lọc đúng ID chợ và khu vực, chưa gọi API thật |
| Tìm kiếm và chi tiết sản phẩm | Đã triển khai demo bằng Mock Data | Danh sách theo gian hàng; tìm tên trong gian hàng hoặc toàn chợ; chi tiết, giá và tồn hàng đều là mẫu |
| Giỏ hàng nhiều gian hàng trong cùng chợ | Đã triển khai demo bằng Mock Data | Thêm/gộp dòng, tăng/giảm và nhập trực tiếp số lượng nguyên dương (không đặt tồn kho giả), ghi chú riêng, nhóm gian hàng, xác nhận xóa và hoàn tác; chỉ giữ trong bộ nhớ |
| Checkout, chọn khung giờ và xem phí | Đã triển khai demo bằng Mock Data | Phí mẫu 15.000 đồng; xem lại trước tạo đơn local |
| Tạo đơn local | Đã triển khai demo trong bộ nhớ | Thành công xóa giỏ nhưng giữ chợ; lưu snapshot, chống tạo trùng |
| Tạo đơn thật | Bản Demo chỉ tạo đơn local; Render UI đã có `POST /api/orders` (khóa gửi mặc định) | Render UI ([lib/main_render_ui.dart](lib/main_render_ui.dart)) hỗ trợ tiền mặt/VietQR, kiểm sạp & tồn kho trước gửi nhưng mặc định `RENDER_UI_ALLOW_ORDER_CREATION=false`; 5 nháp checkout 15.3 vẫn tạm gác |
| Theo dõi đơn hàng | Render UI đọc đơn của khách (gồm C03 món bị loại/hoàn tiền thủ công & VietQR), demo dùng đơn mẫu | Danh sách phân trang, chi tiết và lịch sử trạng thái; nút mô phỏng chỉ có trong demo; kiểm chứng đợt mới bằng HTTP giả & E2E Express/PGlite cục bộ |
| Khiếu nại kèm ảnh | Đã triển khai demo trong bộ nhớ | Chọn ảnh thật, form, xem lại; chưa upload/gửi BQL hoặc xử lý thật |

### NavigationBar demo theo Lab F6

Tại màn đăng nhập, bấm **“Trải nghiệm demo đầy đủ”** để mở khung ba mục **Đi chợ – Giỏ hàng – Đơn hàng**. Đây là lối demo riêng, không đăng nhập thành công giả hoặc tạo token. Các nút chọn chợ, khu vực/gian hàng và đơn hàng demo cũ vẫn được giữ.

- **Đi chợ:** chọn/đổi chợ mẫu, mở khu vực/gian hàng hoặc tìm sản phẩm trong chợ. Chưa chọn chợ thì các nút cần chợ bị vô hiệu hóa. Tên chợ lấy từ CartController, đồng bộ cả khi quay lại màn đăng nhập.
- **Giỏ hàng:** tái sử dụng màn giỏ, ghi chú, xóa/Hoàn tác và checkout hiện có. **Đơn hàng:** tái sử dụng danh sách, chi tiết, trạng thái mô phỏng và khiếu nại ảnh hiện có. Nội dung tab dùng chung một Scaffold/AppBar của khung; mở riêng bằng nút cũ vẫn có AppBar như trước.
- NavigationBar và IndexedStack dùng chung một selectedIndex. Các tab giữ State, giỏ và vị trí cuộn riêng; bấm lại mục đang chọn không cuộn về đầu. Controller giỏ/checkout/đơn/khiếu nại vẫn thuộc root, không tạo controller nghiệp vụ mới theo tab.
- Màn con mở bằng Navigator và che NavigationBar. Back từ màn con về màn trước; Back tại Giỏ/Đơn về Đi chợ; Back tại Đi chợ hoặc biểu tượng × **Thoát demo** về đăng nhập. Thoát demo giữ dữ liệu trong phiên và nội dung form đăng nhập; mở lại bắt đầu ở Đi chợ, không khôi phục ngăn xếp các màn con đã đóng.
- Quy tắc đổi chợ/xóa giỏ/nháp checkout không đổi. Tạo đơn local thành công vẫn xóa giỏ, giữ chợ và mở chi tiết theo luồng hiện tại; tab Đơn nhận dữ liệu mới từ cùng controller. Tắt ứng dụng vẫn mất dữ liệu demo.

[DemoHomePage](lib/screens/demo_home_page.dart) quản lý khung, [DemoShoppingTab](lib/screens/demo_shopping_tab.dart) hiển thị chợ và các lối duyệt hàng; [chooseDemoMarket](lib/widgets/demo_market_picker.dart) dùng chung thao tác chọn chợ/xác nhận đổi chợ với lối cũ. Chưa thêm Drawer, mục tài khoản giả hoặc lối vào danh mục HTTP.

### Phạm vi demo

- **Chưa kết nối Backend và chưa xác thực người dùng thật.** Gửi form hợp lệ không tạo tài khoản hoặc phiên đăng nhập.
- Bản Demo ([lib/main.dart](lib/main.dart)) chỉ kiểm tra dữ liệu nhập cục bộ, không tạo phiên hay gọi HTTP. Bản Render UI ([lib/main_render_ui.dart](lib/main_render_ui.dart)) lưu token phiên cục bộ qua `SharedPreferencesTokenStore` (giữ phiên qua khởi động lại / `adb install -r` và xác minh lại qua `GET /api/auth/me`, chỉ xóa khi đăng xuất hoặc gặp `401`).
- Nút **“Demo chọn chợ · Dữ liệu mẫu”** là lối trải nghiệm giao diện được ghi rõ trên màn hình đăng nhập; không cấp quyền đặt hàng.
- Tên và địa chỉ chợ trong [MockMarketService](lib/services/mock_market_service.dart) đều là dữ liệu minh họa trong bộ nhớ, không phải danh sách chợ lấy từ API.
- Không hiển thị khoảng cách, tọa độ hoặc vị trí giả như dữ liệu thật.
- Chợ đang mua được ghi nhận trong controller giỏ và hiển thị trên màn hình đăng nhập; chợ, giỏ và đơn demo chỉ giữ trong bộ nhớ, chưa lưu bền vững hoặc tạo đơn thật.
- Sau khi chọn chợ, nút **“Demo xem khu vực và gian hàng”** mở luồng **chợ đã chọn → danh sách khu vực → danh sách gian hàng**. Chợ và khu vực được truyền qua Navigator.
- [MockMarketDirectoryService](lib/services/mock_market_directory_service.dart) cung cấp khu vực, gian hàng và vị trí sạp minh họa. Service và màn hình lọc theo ID để không hiển thị gian hàng sai chợ hoặc khu vực; đây chưa phải dữ liệu từ Backend API.

### Sản phẩm và giá mẫu

- [MockProductService](lib/services/mock_product_service.dart) cung cấp sản phẩm theo gian hàng; kiểm tra ID chợ và gian hàng. Màn hình tiếp tục lọc ID để không hiển thị sản phẩm của chợ khác.
- Mỗi gian hàng có 3 sản phẩm mẫu. Giá là số đồng nguyên, hiển thị dạng **“Giá mẫu: 18.000 ₫ / kg”**; tên, giá và tình trạng còn/hết hàng đều chỉ để thử giao diện, không phải dữ liệu thực tế từ chợ.
- Tìm theo tên bằng dữ liệu đã tải, không phân biệt chữ hoa/thường và bỏ khoảng trắng đầu/cuối; dấu tiếng Việt vẫn được giữ khi so khớp. Chưa tìm kiếm qua Backend API.
- Ảnh dùng biểu tượng placeholder; chưa tải ảnh URL. Chi tiết hỗ trợ thêm vào giỏ mẫu; từ giỏ có thể checkout và tạo đơn local, chưa đặt đơn thật.

### Giỏ hàng mẫu

- Yêu cầu từ đề bài: nhiều gian hàng **cùng một chợ**, ghi chú riêng từng dòng; xóa có xác nhận và SnackBar Hoàn tác theo mục C.2.6. Giá/tạm tính Client không phải giá trị thanh toán chính thức.
- [CartItem](lib/models/cart_item.dart) lưu ID dòng riêng, Product, số lượng nguyên và ghi chú. Product dùng chung không bị sửa để lưu ghi chú.
- [CartController](lib/state/cart_controller.dart) tách nghiệp vụ khỏi Widget; root ứng dụng sở hữu một controller, chia sẻ qua [CartScope](lib/state/cart_scope.dart) dùng `InheritedNotifier` của Flutter SDK. Không tạo giỏ riêng ở từng màn hình và không dùng thư viện quản lý trạng thái ngoài.
- Giỏ nhóm dòng theo gian hàng, hiển thị giá mẫu và tổng tiền hàng **tạm tính, chưa gồm phí dịch vụ**. Chưa có thanh toán hoặc tạo đơn thật; checkout có thể tạo đơn local.
- Trong giỏ mẫu (Demo), khách có thể tăng/giảm bằng `+/−` hoặc chạm vào số lượng để mở [CartQuantityDialog](lib/widgets/cart_quantity_dialog.dart) nhập trực tiếp số nguyên dương (`> 0`, lỗi inline cho rỗng/`0`/âm/lẻ/ký tự rác/quá giới hạn kỹ thuật `BigInt`, **Hủy** giữ số cũ, **Xóa** tách riêng, giữ ghi chú và tự cập nhật tổng). Bản Demo giữ không có tồn kho giả (`stockQuantity == null`); quy tắc kiểm tồn kho qua API áp dụng ở bản Render UI bên dưới.
- Nút giỏ trên thanh tiêu đề hiển thị số dòng, không phải tổng số đơn vị sản phẩm.

### Checkout mẫu

- Từ giỏ có hàng, chọn **“Tiếp tục checkout · Demo”**; nhập họ tên, SĐT và địa chỉ, rồi chọn khung giờ và **“Xem báo phí mẫu”**.
- Khung giờ theo chợ, hôm nay/ngày mai: 08:00–10:00, 10:00–12:00, 14:00–16:00, giờ Việt Nam (UTC+7). Chỉ chọn được khi giờ bắt đầu còn cách ít nhất 30 phút.
- Phí dịch vụ mẫu cố định **15.000 đồng/đơn**. Tổng mẫu gồm tiền hàng và phí, không tính khoảng cách hoặc thanh toán trực tuyến.
- **“Tạo đơn mẫu” lưu đơn local trong bộ nhớ; chỉ thành công mới xóa giỏ và giữ chợ.** Hủy/Back trước tạo không xóa giỏ; quay lại từ màn hình chọn giờ giữ form. Chưa gửi Backend hoặc thanh toán.
- Bản nháp checkout demo giữ trong bộ nhớ qua Back → giỏ → mở lại, kể cả nội dung đang nhập dở. Giữ người nhận, giờ và báo phí còn hợp lệ; không lưu SharedPreferences/file hoặc dùng nháp HTTP 15.3.
- Giỏ cùng chợ thay đổi giữ người nhận/giờ nhưng bỏ báo phí. Giờ hết hạn khi mở lại sẽ được bỏ và có thông báo chọn lại. Đổi chợ hoặc tạo đơn local thành công bắt đầu phiên giỏ mới và xóa bản nháp cũ. Khởi động lại app không khôi phục bản nháp.
- Đã kiểm chứng ba sửa UX trên emulator khoảng 320 × 568 dp có bàn phím: vùng nhập ghi chú đầy đủ, Back từ khung giờ không mở lại bàn phím, Back về giỏ/mở lại vẫn giữ người nhận/giờ/báo phí mẫu. Cấu hình emulator đã được khôi phục.
- [DemoCheckoutController](lib/state/demo_checkout_controller.dart)/[DemoCheckoutScope](lib/state/demo_checkout_scope.dart) do root sở hữu; không ghi lại cache từ dispose của màn hình cũ. Hộp ghi chú cuộn cả tiêu đề/nội dung khi bàn phím mở; checkout chuyển focus sang vùng không nhập liệu trước/sau màn hình khung giờ.
- Sửa thông tin người nhận hoặc giỏ thay đổi phải xem lại báo phí. Kiểm tra lại hiệu lực khung giờ và snapshot giỏ trước/sau hộp xác nhận; khóa nút khi đang xử lý.
- Bộ chọn kịch bản mẫu hỗ trợ dữ liệu bình thường, khung giờ rỗng, lỗi tải, hết hàng, gian hàng khóa và giá thay đổi. Lỗi không tự sửa giá, xóa hàng hoặc giảm số lượng; quay lại kiểm tra giỏ hoặc chọn kịch bản bình thường để tiếp tục demo.
- Các quy tắc phí/khung giờ/người nhận này đã được Toàn duyệt **cho demo**, không phải công thức nghiệp vụ chính thức. API báo giá/tạo đơn vẫn là đề xuất cần thống nhất với Backend.
- [checkout.dart](lib/models/checkout.dart) lưu người nhận, khung giờ UTC và snapshot báo phí; [MockCheckoutService](lib/services/mock_checkout_service.dart) cung cấp dữ liệu mẫu, không gọi API.
- F1/F2 áp dụng model, state và bố cục cuộn; F3 Form/validator; F4 Navigator trả khung giờ; F5 danh sách; F6 Dialog/SnackBar. FutureBuilder theo phụ lục đồ án, không coi là nội dung chính F6.

### Đơn local và theo dõi mô phỏng

- Sau báo phí hợp lệ, chọn **“Tạo đơn mẫu”** và xác nhận. Đơn chỉ lưu trong bộ nhớ với mã `DEMO-0001`, không gửi Backend, không có người đi chợ thật và chưa thanh toán.
- Thành công: lưu bản chụp tên/đơn vị/giá/số lượng/ghi chú từng dòng, chợ/gian hàng, người nhận, khung giờ và các khoản tiền; **xóa giỏ nhưng giữ chợ**. Các phiếu Hoàn tác xóa hàng trước đó hết hiệu lực.
- Lỗi, Hủy hoặc giỏ/khung giờ thay đổi trong lúc tạo: không lưu đơn và không xóa giỏ. Nút bị khóa khi xử lý; Back được chặn trong khoảng đang tạo. Cùng lượt xác nhận chỉ tạo một đơn.
- Từ màn hình đăng nhập, chọn **“Đơn hàng · Demo”** để xem danh sách của phiên demo, gồm tất cả chợ. Ban đầu danh sách rỗng; chạm từng đơn để xem chi tiết. Đổi chợ hoặc sửa giỏ không thay đổi đơn đã lưu.
- Chi tiết có khu vực **“Công cụ mô phỏng — không phải thao tác khách hàng thật”**. Nút **“Mô phỏng bước tiếp theo”** chuyển tuần tự: `CHO_NGUOI_DI_CHO` → `DANG_DI_CHO` → `DANG_GIAO` → `DA_GIAO`. Lịch sử ghi thời điểm thao tác demo theo UTC+7; không tự chuyển theo thời gian.
- Model biểu diễn được `DA_HUY`, nhưng chưa có quyền/nút hủy đơn. Không mô phỏng phân công thật, hoàn tiền hoặc đặt lại đơn. Trạng thái thanh toán luôn hiển thị riêng **“Chưa thanh toán — demo”**, kể cả đã giao.
- Có công tắc mô phỏng lỗi tạo tại checkout và lỗi tải tại danh sách đơn; có loading/rỗng/lỗi/thử lại. Tắt kịch bản lỗi để tiếp tục thử thành công.
- Đơn và giỏ cùng thuộc một phiên demo trong bộ nhớ, mất khi khởi động lại ứng dụng. Không phải lịch sử của tài khoản đã xác thực.
- [DemoOrder](lib/models/demo_order.dart) tách dữ liệu snapshot/lịch sử; [DemoOrderController](lib/state/demo_order_controller.dart) quản lý tạo đơn và mô phỏng; [DemoOrderScope](lib/state/demo_order_scope.dart) chia sẻ controller do root sở hữu. [MockOrderService](lib/services/mock_order_service.dart) chỉ mô phỏng tải/lỗi local.
- API tạo đơn/theo dõi vẫn là đề xuất; chưa có kết nối API hoặc quyền vận hành thật.

### Khiếu nại kèm ảnh trong bộ nhớ

- Từ chi tiết **đơn đã giao** của phiên demo, chọn **“Tạo khiếu nại mẫu”**. Mỗi đơn chỉ có **một khiếu nại mẫu**; không áp thời hạn sau giao trong demo.
- Nội dung bắt buộc **10–1.000 ký tự sau trim**; chọn **1–3 ảnh JPEG/PNG/WebP**, tối đa **5 MiB/ảnh**, từ thư viện hệ thống. Chưa dùng camera hoặc chỉnh sửa ảnh.
- Có xem trước, xem lớn và bỏ ảnh. Hủy chọn hoặc chọn ảnh lỗi không làm mất nội dung/ảnh hợp lệ trước đó. Kiểm tra dung lượng, chữ ký định dạng và giải mã thật; không chỉ dựa vào đuôi tên file.
- Ảnh được sao chép vào dữ liệu byte bất biến trong bộ nhớ; ảnh xem trước được giảm kích thước giải mã. Không ghi ảnh vào repository, không lưu đường dẫn tạm như dữ liệu bền vững, không upload hoặc tạo URL giả.
- Xác nhận **“Lưu mẫu”** tạo mã `DEMO-KN-0001`, gắn đúng đơn, nội dung, ảnh và thời điểm. Trạng thái **`MOI` — “Mới tạo — chỉ lưu demo”**. Thông báo ghi rõ chưa gửi Backend/Ban quản lý.
- Lưu lỗi giữ nội dung/ảnh để thử lại; có công tắc mô phỏng lỗi. Khóa thao tác khi lưu và chống gửi trùng. Rời form đang nhập phải xác nhận bỏ bản nháp; “Ở lại” giữ nguyên dữ liệu.
- Sau lưu, chi tiết đơn hiển thị **“Xem khiếu nại mẫu”**. Không sửa/xóa khiếu nại, mô phỏng BQL xử lý, hoàn tiền hoặc thay đổi đơn/giỏ.
- Khi khởi động lại, đơn/khiếu nại/ảnh đều mất. Kiểm tra `retrieveLostData()` lúc khởi động Android; nếu có kết quả chọn ảnh thất lạc, chỉ thông báo phiên demo đã kết thúc, không tự gắn ảnh vào đơn khác.
- `image_picker 1.2.3` được ghim theo phiên bản đã duyệt, tương thích SDK hiện tại. Chưa thêm quyền đọc toàn bộ thư viện/camera hoặc đổi Android SDK. Các package nền tảng và `http` trong lockfile là dependency gián tiếp, không đồng nghĩa đã có API Backend.
- [DemoComplaint](lib/models/demo_complaint.dart), [DemoComplaintController](lib/state/demo_complaint_controller.dart) và [DemoComplaintScope](lib/state/demo_complaint_scope.dart) tách dữ liệu/state dùng chung; [ComplaintImageService](lib/services/complaint_image_service.dart) xử lý ảnh thật, [MockComplaintService](lib/services/mock_complaint_service.dart) chỉ mô phỏng lưu local.
- Quy tắc giới hạn trên là demo được Toàn duyệt, không phải hợp đồng Backend đã chốt. Đơn thật cần kiểm tra quyền sở hữu, điều kiện gửi và upload ở server.

### Nền tảng xác thực 15.1 và kiểm thử HTTP giả

- Đã có [AuthUser/LoginResult](lib/models/auth_user.dart), [AuthFailure](lib/models/auth_failure.dart), [ApiConfig](lib/services/api_config.dart), [AuthService](lib/services/auth_service.dart), [TokenStore](lib/services/token_store.dart), [SessionController](lib/state/session_controller.dart), [SessionScope](lib/state/session_scope.dart) và [SessionGate](lib/screens/session_gate.dart).
- **Trong demo**, `main()` chạy `MyApp()` không có `sessionFactory`, không tạo HTTP client, không khôi phục token hoặc tự gọi `/me`. Đăng nhập/đăng ký mặc định vẫn thông báo chờ Backend. Không có base URL mặc định hoặc công tắc tự bật API qua môi trường.
- Test inject `MockClient` qua service/factory và dùng domain `.invalid` cùng token fixture chỉ trong thư mục test. Không tạo JWT hoặc tài khoản demo trong app để giả xác thực.
- Hợp đồng tạm theo source Backend đã rà soát: POST `/api/auth/register` gửi `full_name/email/phone/password/role: customer`, nhận user và không tạo phiên; POST `/api/auth/login` nhận token/user; GET `/api/auth/me` dùng Bearer. Cần chốt URL, JSON và lỗi thực tế trước kết nối.
- Đăng ký thành công (trong test) trả email về form đăng nhập và xóa mật khẩu. Role khác customer hoặc user có trạng thái không active bị chặn trước mở phiên.
- Chỉ đăng nhập hoàn tất sau khi lưu token thành công. Ghi token lỗi có thể để lại dữ liệu một phần nên controller thử xóa; nếu xóa tiếp tục lỗi thì khóa phiên và cho thử lại đăng xuất.
- Hợp đồng xác thực đối chiếu source `backend@255259f` đang được nhập trong merge chưa commit: sai đăng nhập 401, tài khoản khóa 403, trùng email/SĐT 409 và quá số lần đăng nhập thất bại 429; phần này giữ nguyên so với 1871c14. Test dùng response `{error: chuỗi}` như middleware hiện tại, không giả định có `code`. Hiển thị thông báo 409 chung cho email/SĐT và 429 yêu cầu chờ; không tự retry hoặc suy đoán từ chuỗi error. Test lỗi server 500 vẫn được giữ riêng. Email chỉ trim, không đổi chữ hoa/thường; mật khẩu giữ nguyên. Mốc source không chứng minh SHA đang deploy trên Render.
- Khôi phục phiên phải kiểm tra `/me`. 401 xóa token; lỗi mạng/timeout/500/403 giữ token nhưng chưa mở luồng cần xác thực. Màn tài khoản HTTP có **Kiểm tra lại phiên**; khi xác minh thất bại có **Thử lại kiểm tra phiên** và **Đăng xuất local**. Kiểm tra lại tăng revision nên client danh mục cũ không được tái sử dụng. Không tự gọi `/me` hoặc đăng xuất chỉ vì một GET danh mục trả 403.
- Đăng xuất local xóa token/user và có callback xóa dữ liệu API theo người dùng khi các luồng đó được tích hợp. Không xóa giỏ/đơn/khiếu nại demo, không tuyên bố đã thu hồi JWT trên server.
- Xóa token thất bại không báo đăng xuất hoàn tất: khóa API và cho thử lại. Dùng số hiệu thao tác để bỏ response cũ, hàng đợi lưu/xóa để tránh login ghi lại token sau logout.
- `http` được khai báo trực tiếp; `shared_preferences` lưu đúng khóa token, không lưu mật khẩu. Service sở hữu client, root sở hữu controller được tạo qua factory và dispose đúng vòng đời.
- Kiểm thử tự động dùng bộ nhớ/SharedPreferences mock, không dùng server hoặc database thật. Các mã lỗi fixture thể hiện hành vi cần kiểm tra, **không chứng minh Backend đã sửa các lỗi được rà soát**.

### Nối phiên xác thực với danh mục bằng factory

- `MyApp` nhận `sessionFactory` và `catalogClientFactory` tùy chọn. `main()` vẫn chạy `const MyApp()` không truyền factory; không tạo client thật, không có base URL mặc định hoặc cờ môi trường tự bật API. Test inject MockClient, token store trong bộ nhớ và cấu hình domain `.invalid`.
- Khi có phiên customer hợp lệ và có factory danh mục, [SessionGate](lib/screens/session_gate.dart) mở [ApiSessionPage](lib/screens/api_session_page.dart), gắn với cặp đối tượng phiên và sessionRevision. Không có factory danh mục thì giao diện xác thực độc lập hiện có vẫn hoạt động.
- Nhánh phiên API sở hữu một CatalogHttpClient và CatalogServices, có Navigator và ScaffoldMessenger riêng. Từ trang tài khoản có thể chọn chợ rồi duyệt khu vực → gian hàng → sản phẩm → chi tiết bằng các màn hiện có. Chợ API chỉ thuộc nhánh này, không thay chợ hoặc giỏ demo. Back ưu tiên màn API con rồi mới trả về hành vi root.
- Rời phiên đã xác thực hoặc đổi revision sẽ tháo cả nhánh và đóng client cũ. Kiểm tra lại phiên thành công tạo client mới; logout/401 hoặc lỗi kiểm tra phiên không giữ ngăn xếp API cũ. Response đến muộn không phục hồi màn, dữ liệu hoặc thông báo của phiên trước.
- Giữ nguyên chính sách lỗi: 401 kết thúc đúng phiên, lỗi xóa token khóa truy cập đến khi đăng xuất lại thành công; 403/mạng/server không tự logout hoặc tự gửi lại request. Refresh lỗi vẫn giữ cache theo quy tắc đã duyệt. Không đưa sản phẩm API vào giỏ/checkout/đơn demo, không nối năm nháp 15.3.
- Kiểm thử giao diện dùng HTTP giả. [Render UI](lib/main_render_ui.dart) truyền hai factory thật khi chạy gói tương tác riêng. Xem hướng dẫn dưới đây để phân biệt với demo.
- Đăng nhập và đăng ký tự cuộn đến ô đang nhập khi xoay màn hình với bàn phím mở. Khi hủy đăng ký, form đăng nhập giữ dữ liệu và bỏ tiêu điểm. Đăng ký thành công điền email, xóa mật khẩu và bắt đầu lượt kiểm tra mới khi nhập hoặc gửi form.

### Danh mục 15.2 và kiểm thử HTTP giả

- Mốc hợp đồng HTTP được đối chiếu là source `backend@255259f`; fixture ba chợ/trạng thái duyệt tiếp tục dùng dữ liệu đại diện tham khảo từ `main@bc77f0c`, không phải dump database đang deploy. Các mốc 1871c14 và main cũ trong lịch sử không còn là hợp đồng hiện hành. Việc kiểm thử này chỉ dùng HTTP giả; SHA thực tế trên Render chưa được xác minh.
- [CatalogHttpClient](lib/services/catalog_http_client.dart) đọc danh sách/chi tiết trong `data`. Auth vẫn đọc `user/token`, không dùng chung cách unwrap `data`.
- MockClient, domain `.invalid`, token fixture và UUID thử chỉ ở test. **Main mặc định không tạo catalog HTTP, không có lối vào HTTP và không khôi phục phiên thật.** Demo giữ nguyên, không fallback sang mock khi HTTP lỗi.
- Ứng dụng vẫn yêu cầu phiên customer để mở danh mục HTTP theo lựa chọn của Toàn. Backend cho đọc danh mục công khai; riêng danh sách và chi tiết sản phẩm xác thực JWT khi có header Authorization. Vì Client gửi Bearer, hai route sản phẩm có thể trả 401/403 theo token/trạng thái tài khoản. Các GET chợ/khu vực/gian hàng không kiểm tra JWT; không dùng response giả 401/403 ở chúng làm bằng chứng xác thực phía server.

| Method | Route đã đối chiếu source | Query | Response |
|---|---|---|---|
| GET | `/api/markets` | `status=active` | `{data: [...]}` |
| GET | `/api/markets/{marketId}/areas` | ID chợ UUID | `{data: [...]}` |
| GET | `/api/stalls` | `marketId`, `areaId` khi xem khu vực | `{data: [...]}` |
| GET | `/api/products` | `marketId`, `stallId` khi có, `search` khi khác rỗng, `page`, `limit` | `{data: [...], pagination: {page,limit,total,totalPages}}` |
| GET | `/api/products/{id}` | ID sản phẩm UUID | `{data: {...}}` |

- UUID chỉ kiểm tra tại biên HTTP; không đổi ID trong Mock Data. Parser tiếp tục từ chối bản ghi hỏng/sai quan hệ thay vì hiển thị một phần.
- Product API không có `stall_status`. Service tải riêng gian hàng thuộc đúng chợ, đối chiếu `stall_id`, chợ và khu vực nếu có; [Product](lib/models/product.dart) nhận Stall đã xác minh. Không tự thêm `approved` vào JSON thiếu trường. Không xác minh được gian hàng hoặc lỗi tải gian hàng thì báo lỗi cả lượt; gian hàng đã xác minh nhưng bị khóa/chưa duyệt không được hiển thị như sản phẩm khả dụng.
- Chỉ hiển thị sản phẩm approved thuộc gian hàng approved. Hàng hết tồn vẫn xem được với nhãn hết hàng. Kiểm tra này là snapshot; server vẫn phải kiểm tra lại giá/quyền/trạng thái/tồn kho lúc đặt đơn.
- Backend 255259f lọc sản phẩm approved, gian hàng approved và chợ active tại truy vấn sản phẩm công khai. Response có thêm stall_code/owner_id/owner_name nhưng không có stall_status; Client vẫn xác minh Stall riêng. Các route khu vực/gian hàng chưa lọc trạng thái chợ; kiểm tra chợ trước mỗi request và thay đổi cache khi chợ inactive chưa được triển khai trong đợt cập nhật test này. Trường sơ đồ, chủ sạp, mã hàng và tọa độ không được tự diễn giải thành vị trí/khoảng cách thật trên Flutter; tài khoản seed không dùng để đăng nhập.
- [ProductPage/ProductPagination](lib/models/product_page.dart) giữ metadata server. Có nút **Tải thêm**, loading/lỗi/thử tải lại; trang trước được giữ khi tải trang sau lỗi. Từ chối metadata sai, tổng thay đổi hoặc ID lặp giữa các trang; người dùng có thể gửi lại tìm kiếm để làm mới danh sách.
- Truy vấn danh sách sản phẩm công khai trong backend 255259f có `ORDER BY p.created_at DESC, p.id`. Flutter giữ thứ tự server, vẫn chặn dòng trùng và giữ trang trước, không âm thầm bỏ trùng hoặc nới kiểm tra. Test HTTP giả kiểm tra cách Client xử lý thứ tự/metadata và thay đổi dữ liệu giữa các trang; không chứng minh SQL hoặc database thật đã được kiểm thử, cũng không bảo đảm dữ liệu bất biến giữa hai request.
- Theo F8, danh sách HTTP chợ/khu vực/gian hàng/sản phẩm có **kéo làm mới**, kể cả danh sách ngắn hoặc rỗng. [CatalogRefreshList](lib/widgets/catalog_refresh_list.dart) dùng RefreshIndicator và AlwaysScrollableScrollPhysics; demo vẫn dùng FutureBuilder theo hành vi cũ, không thêm kéo làm mới vào demo.
- Trong lúc refresh vẫn hiện dữ liệu cũ; lỗi mạng/server/schema giữ dữ liệu và báo SnackBar, kéo lại để thử tiếp. Lượt tải đầu chưa có dữ liệu vẫn có loading/lỗi/thử lại; thành công với mảng rỗng thay danh sách bằng trạng thái rỗng. Không gọi chồng refresh; response sau đổi phạm vi/phiên hoặc Back bị bỏ, 401 vẫn che dữ liệu theo quy tắc phiên.
- Refresh sản phẩm dùng chợ/gian hàng/từ khóa đã submit hiện tại (không lấy từ khóa đang gõ chưa gửi), tải trang 1. Thành công thay toàn bộ các trang cũ và metadata; thất bại giữ cả danh sách đã tải và metadata cũ. Vô hiệu response Tải thêm đang chờ, khóa Tải thêm trong lúc refresh; đổi Search vẫn bắt đầu lượt tải độc lập. Refresh chỉ đọc danh mục của phiên hiện tại.
- Search chỉ gửi khi nút/keyboard Search. Đổi từ khóa/chợ/gian hàng hoặc xóa tìm kiếm tải lại trang 1; phản hồi cũ không được trộn vào danh sách mới. Tìm toàn chợ bỏ `stallId` nhưng luôn giữ `marketId`. Demo vẫn tìm local theo từng ký tự.
- Giữ giá VND nguyên, đọc được `18000.00`, từ chối phần lẻ thay vì làm tròn. Schema NUMERIC vẫn cho phép phần lẻ nên quy ước VND cần nhóm xác nhận trước kết nối thật.
- HTTP chỉ đọc: không đưa sản phẩm vào giỏ/checkout/đơn demo. Chi tiết tải lại từ service và xác minh gian hàng; ảnh thiếu/lỗi có placeholder/loading/error, test dùng ảnh bộ nhớ, không tải ảnh mạng.
- Giữ xử lý phiên 401 đúng lượt, response cũ sau logout/phiên mới và 403/404/mạng/timeout. Client gắn với một phiên; nơi tạo client chịu trách nhiệm đóng client.
- Đã build và chạy lại demo trên emulator-5554 sau cập nhật: chọn chợ → khu vực → gian hàng → tìm tên Rau/xóa từ khóa → chi tiết Cải xanh. Phân trang HTTP được kiểm thử bằng MockClient, chưa bật trong app mặc định.
- **15.3 đang tạm dừng:** năm file nháp model/lỗi/service/controller/màn hình checkout HTTP chỉ giữ local, không nằm trong phạm vi commit phần đã hoàn thiện; chưa hoàn thiện/kiểm thử và chưa mở trong main. Các endpoint báo phí/khung giờ/chống trùng của nháp vẫn là đề xuất, chưa có route Backend được đăng ký tương ứng.
- Backend 255259f mount `order.routes.js`: POST `/api/orders`, GET `/api/orders/mine` và GET `/api/orders/mine/:id`; Render UI dùng hai GET để đọc đơn của khách. Payload trực tiếp và `{data: order}` không khớp nháp `quote_id/request_id`. Phí service customer hiện tạm bằng 0, không phải chính sách được chốt; chưa có quote/danh sách khung giờ/idempotency như đề xuất. File `orders.routes.js` không được mount trong app.js. Không tự gửi lại tạo đơn khi timeout vì có thể server đã commit.
- Các thay đổi COD, loại bỏ hàng từ gian hàng khóa và ánh xạ trạng thái đơn cần được chốt cho bước checkout; tác vụ này không sửa demo, Backend hoặc Database.


### Kiểm tra dữ liệu tài khoản

Form dùng `Form`, `TextFormField` và `validator`:

- Đăng nhập: email có định dạng cơ bản hợp lệ, mật khẩu không trống.
- Đăng ký: họ tên ít nhất 2 ký tự sau khi bỏ khoảng trắng đầu/cuối; email hợp lệ; SĐT gồm 10 chữ số bắt đầu bằng `0` hoặc `+84` kèm 9 chữ số.
- Mật khẩu đăng ký ít nhất 8 ký tự, không chỉ gồm khoảng trắng; xác nhận mật khẩu phải trùng.
- Các quy tắc trên là kiểm tra phía giao diện, cần thống nhất lại với Backend khi tích hợp.

## Cấu trúc thư mục hiện tại

Cây dưới đây liệt kê các file và thư mục chính trong phần chuẩn bị commit; lược bớt file Android do Flutter sinh và thư mục build/cache. Năm file nháp HTTP checkout 15.3 giữ riêng trên máy, không thuộc cây source bàn giao này.

```text
client-flutter/
├── android/
│   └── app/
│       ├── build.gradle.kts
│       └── src/main/
│           ├── AndroidManifest.xml
│           └── kotlin/com/minhco5nguoi/dichoho/MainActivity.kt
├── lib/
│   ├── main.dart
│   ├── models/
│   │   ├── market.dart
│   │   ├── market_area.dart
│   │   ├── stall.dart
│   │   ├── product.dart
│   │   ├── product_page.dart
│   │   ├── cart_item.dart
│   │   ├── checkout.dart
│   │   ├── demo_order.dart
│   │   ├── demo_complaint.dart
│   │   ├── auth_failure.dart
│   │   ├── auth_user.dart
│   │   └── catalog_failure.dart
│   ├── screens/
│   │   ├── api_session_page.dart
│   │   ├── login_page.dart
│   │   ├── demo_home_page.dart
│   │   ├── demo_shopping_tab.dart
│   │   ├── register_page.dart
│   │   ├── market_selection_page.dart
│   │   ├── market_area_page.dart
│   │   ├── stall_list_page.dart
│   │   ├── product_list_page.dart
│   │   ├── product_detail_page.dart
│   │   ├── catalog_product_detail_page.dart
│   │   ├── cart_page.dart
│   │   ├── checkout_page.dart
│   │   ├── delivery_slot_page.dart
│   │   ├── demo_order_list_page.dart
│   │   ├── demo_order_detail_page.dart
│   │   ├── demo_complaint_form_page.dart
│   │   ├── demo_complaint_detail_page.dart
│   │   └── session_gate.dart
│   ├── services/
│   │   ├── mock_market_service.dart
│   │   ├── mock_market_directory_service.dart
│   │   ├── mock_product_service.dart
│   │   ├── mock_checkout_service.dart
│   │   ├── mock_order_service.dart
│   │   ├── mock_complaint_service.dart
│   │   ├── complaint_image_service.dart
│   │   ├── api_config.dart
│   │   ├── auth_service.dart
│   │   ├── catalog_http_client.dart
│   │   ├── catalog_services.dart
│   │   └── token_store.dart
│   ├── state/
│   │   ├── cart_controller.dart
│   │   ├── cart_scope.dart
│   │   ├── demo_checkout_controller.dart
│   │   ├── demo_checkout_scope.dart
│   │   ├── demo_order_controller.dart
│   │   ├── demo_order_scope.dart
│   │   ├── demo_complaint_controller.dart
│   │   ├── demo_complaint_scope.dart
│   │   ├── session_controller.dart
│   │   └── session_scope.dart
│   ├── utils/
│   │   ├── currency_formatter.dart
│   │   ├── keyboard_layout.dart
│   │   ├── catalog_json.dart
│   │   └── catalog_future.dart
│   ├── validators/
│   │   └── auth_validators.dart
│   └── widgets/
│       ├── demo_market_picker.dart
│       ├── demo_list_widgets.dart
│       ├── cart_button.dart
│       ├── cart_note_dialog.dart
│       ├── complaint_photo_view.dart
│       ├── catalog_access_boundary.dart
│       ├── catalog_product_image.dart
│       └── catalog_refresh_list.dart
├── test/
│   ├── widget_test.dart
│   ├── form_rotation_test.dart
│   ├── product_keyboard_test.dart
│   ├── socket_exception_test.dart
│   ├── market_selection_test.dart
│   ├── market_directory_test.dart
│   ├── product_test.dart
│   ├── cart_controller_test.dart
│   ├── cart_widget_test.dart
│   ├── checkout_test.dart
│   ├── demo_checkout_ux_test.dart
│   ├── demo_order_test.dart
│   ├── demo_navigation_test.dart
│   ├── demo_complaint_test.dart
│   ├── auth_service_session_test.dart
│   ├── auth_widget_test.dart
│   ├── auth_test_support.dart
│   ├── auth_backend_contract_test.dart
│   ├── api_auth_small_screen_test.dart
│   ├── session_catalog_test_support.dart
│   ├── session_catalog_wiring_test.dart
│   ├── catalog_service_test.dart
│   ├── catalog_widget_test.dart
│   ├── catalog_pagination_test.dart
│   ├── catalog_test_support.dart
│   ├── catalog_backend_contract_test.dart
│   ├── catalog_refresh_test.dart
│   └── fixtures/
│       ├── complaint_sample.png
│       └── complaint_sample.jpg
├── AGENTS.md
├── PLAN.md
├── analysis_options.yaml
├── pubspec.yaml
├── pubspec.lock
└── README.md
```

- [main.dart](lib/main.dart): điểm khởi chạy, sở hữu vòng đời CartController, DemoOrderController và DemoComplaintController, theme xanh Material 3 và màn hình đăng nhập.
- [models/market.dart](lib/models/market.dart): model chợ bất biến gồm ID, tên và địa chỉ.
- [models/market_area.dart](lib/models/market_area.dart) và [models/stall.dart](lib/models/stall.dart): model khu vực và gian hàng, có ID liên kết chợ/khu vực.
- [models/product.dart](lib/models/product.dart): sản phẩm gắn ID chợ/gian hàng, tên, giá mẫu, đơn vị, mô tả và còn hàng.
- [screens/](lib/screens/): giao diện tài khoản, chọn chợ, khu vực/gian hàng, danh sách/tìm kiếm/chi tiết sản phẩm và giỏ mẫu.
- [state/cart_controller.dart](lib/state/cart_controller.dart): quy tắc giỏ dùng chung; [state/cart_scope.dart](lib/state/cart_scope.dart) chia sẻ controller qua Flutter SDK.
- [widgets/cart_button.dart](lib/widgets/cart_button.dart), [widgets/cart_note_dialog.dart](lib/widgets/cart_note_dialog.dart) và [widgets/cart_quantity_dialog.dart](lib/widgets/cart_quantity_dialog.dart): mở giỏ, chỉnh sửa ghi chú và hộp thoại nhập trực tiếp số lượng từng dòng.
- [services/mock_market_service.dart](lib/services/mock_market_service.dart): cung cấp dữ liệu mẫu, độ trễ và lỗi mô phỏng, tách khỏi Widget.
- [services/mock_market_directory_service.dart](lib/services/mock_market_directory_service.dart): dữ liệu khu vực/gian hàng theo ID chợ và khu vực, có mô phỏng rỗng và lỗi.
- [services/mock_product_service.dart](lib/services/mock_product_service.dart): sản phẩm mẫu theo chợ/gian hàng và kịch bản loading/rỗng/lỗi.
- [utils/currency_formatter.dart](lib/utils/currency_formatter.dart): định dạng tiền Việt Nam, không cần package ngoài.
- [widgets/demo_list_widgets.dart](lib/widgets/demo_list_widgets.dart): bộ chọn kịch bản mẫu và thông báo rỗng/lỗi/thử lại dùng chung.
- [validators/auth_validators.dart](lib/validators/auth_validators.dart): quy tắc kiểm tra dùng chung.
- [test/](test/): kiểm thử validator, form, điều hướng và các trạng thái danh sách chợ, khu vực, gian hàng và sản phẩm.

## Ba bản Android

| Điểm vào | Hậu tố gói | Cách dùng |
|---|---|---|
| [Demo mặc định](lib/main.dart) | Gói gốc | Chạy `flutter run` để dùng dữ liệu mẫu. |
| [Kiểm tra tự động](lib/main_render.dart) | `.rendercheck` | [Script kiểm tra](tool/render_check.gradle). Một lần đăng nhập thủ công khởi chạy đối chiếu tự động rồi xóa phiên. |
| [Giao diện Render](lib/main_render_ui.dart) | `.renderui` | Người dùng tự nhập, chọn chợ và duyệt từng màn. APK dùng thư mục build riêng. |

### Đăng nhập và sử dụng bản Render UI

1. Mở biểu tượng **Đi Chợ Hộ · Render UI** (`com.minhco5nguoi.dichoho.renderui`). Ứng dụng gửi `GET /health` đến địa chỉ HTTPS trong [README nhóm](../README.md). Khi máy chủ sẵn sàng, nhập email, mật khẩu tài khoản khách hàng rồi bấm **Đăng nhập**. Nếu kiểm tra kết nối thất bại, bấm **Kiểm tra lại kết nối**.
2. Ứng dụng gửi `POST /api/auth/login` và xác minh `GET /api/auth/me` (khớp ID, email, vai trò `customer`, trạng thái `active`), lưu token phiên cục bộ qua `SharedPreferencesTokenStore` để giữ phiên khi cập nhật ứng dụng bằng `adb install -r`. Sau khi vào phiên, giao diện hiển thị 4 tab **Trang chủ / Danh mục / Đơn hàng / Cá nhân** cùng nút **Giỏ hàng** trên AppBar.
3. Chọn hoặc đổi chợ trên **Trang chủ** / **Danh mục** để xem danh sách sản phẩm phân trang (**Tải thêm**), tìm theo tên, duyệt **Khu vực → Gian hàng → Sản phẩm → Chi tiết sản phẩm**, thêm vào giỏ (hỗ trợ cả `+/−` lẫn nhập trực tiếp số lượng kèm chốt tồn kho chung, ghi chú, xác nhận xóa, **Hoàn tác**, giữ xác nhận khi đổi chợ có giỏ) và mở màn **Xác nhận đặt đơn** (tự làm mới trạng thái gian hàng và tồn kho trước khi gửi; mặc định khóa nút gửi với `RENDER_UI_ALLOW_ORDER_CREATION=false`).
4. Tab **Đơn hàng** hiển thị 4 nhóm lọc (*Tất cả / Chờ giao / Thành công / Đã hủy*), kéo để làm mới, phân trang và mở **Chi tiết đơn** (thời gian/khung giờ theo giờ Việt Nam UTC+7, người nhận, tổng tiền máy chủ, lịch sử trạng thái và thẻ khiếu nại theo điều kiện đơn). Tab **Cá nhân** hiển thị thông tin tài khoản, tùy chọn phiên cục bộ, **Kiểm tra lại phiên** và **Đăng xuất** (có hộp thoại xác nhận).

#### Nhập trực tiếp số lượng và kiểm tra tồn kho (Demo vs Render/API)

- **Bản Demo (`lib/main.dart`, 0 HTTP):** hỗ trợ `+/−` và chạm vào số lượng trong giỏ để mở [CartQuantityDialog](lib/widgets/cart_quantity_dialog.dart) nhập trực tiếp số nguyên dương (`> 0`). Báo lỗi inline khi rỗng/`0`/âm/lẻ/ký tự không hợp lệ hoặc vượt giới hạn kỹ thuật `BigInt` (`2^53−1`); **Hủy** giữ số cũ, **Xóa** tách riêng, giữ nguyên ghi chú và tự tính lại tổng. Bản Demo giữ **không có tồn kho giả** (`stockQuantity == null`) và giữ nguyên các chặn số hiện có.
- **Bản Render UI / API (`lib/main_render_ui.dart`):**
  - *Chốt tồn kho dùng chung phía Client:* [CartController](lib/state/cart_controller.dart) kiểm tra tồn kho thống nhất cho `add`, `setQuantity`, `restore` (Hoàn tác), hộp thoại nhập trực tiếp ([CartQuantityDialog](lib/widgets/cart_quantity_dialog.dart)), nút `+/−` trong [CartPage](lib/screens/cart_page.dart), Chi tiết sản phẩm ([CatalogProductDetailPage](lib/screens/catalog_product_detail_page.dart)) và thẻ ngoài giỏ ([RenderProductCard](lib/widgets/render_product_card.dart)). Hệ thống cộng dồn theo `productId` qua **mọi dòng khác ghi chú** (`tổng mới = tổng hiện tại − số cũ của dòng + số mới`), giữ ghi chú và tự tính lại tổng; chặn vượt tồn kho nhưng **cho phép giảm** dòng đang vượt để khách tự xử lý giỏ đã vượt, đồng thời cung cấp lựa chọn **Áp mức tối đa** kèm hộp thoại xác nhận.
  - *Làm mới tồn kho khi mở giỏ và trước khi `POST /api/orders`:* [CartStallCheckService](lib/services/cart_stall_check_service.dart) gọi `GET /api/stalls?marketId=...` và `GET /api/products/{id}` (chỉ cho các `productId` duy nhất thuộc sạp `approved` theo C03) khi mở [CartPage](lib/screens/cart_page.dart) và ngay trước `POST /api/orders` trên [RenderOrderConfirmPage](lib/screens/render_order_confirm_page.dart). Khi tồn giảm, hết hàng (`0`), sản phẩm tạm ẩn (`404`) hoặc chưa xác minh do lỗi mạng, ứng dụng **giữ nguyên giỏ**, khóa nút tiếp tục/đặt đơn, cho **Thử lại** hoặc để khách tự điều chỉnh/xóa (không tự sửa/tự xóa hộ, bỏ qua phản hồi muộn nếu giỏ đã đổi).
  - *Xử lý `HTTP 409 Conflict` lúc gửi đơn:* giữ nguyên giỏ, khóa chống gửi lặp trên ảnh chụp giỏ hiện tại và tự đối chiếu làm mới lại trạng thái gian hàng cùng tồn kho qua `GET /api/stalls` + `GET /api/products/{id}`; **không đoán nguyên nhân từ chuỗi lỗi `409` và không tự gửi lại đơn**.

[Client Render UI](lib/services/render_ui_client.dart) chặn chuyển hướng. [Bộ đọc đơn](lib/services/order_read_service.dart) sử dụng các đường dẫn sau với phiên khách hàng đã xác minh.

| Phương thức | Đường dẫn | Dữ liệu hiển thị |
|---|---|---|
| GET | `/api/orders/mine?page=1&limit=20` | Danh sách và phân trang |
| GET | `/api/orders/mine/{id}` | Chi tiết đơn theo UUID |

[Kiểm thử màn đơn](test/customer_orders_ui_test.dart) và [kiểm thử Đợt 2](test/render_phase2_ux_test.dart) dùng HTTP giả từ đăng nhập qua danh sách đến chi tiết. Nút mô phỏng trạng thái đơn chỉ có trong bản demo.

Trong **Chọn chợ**, bấm **Tìm chợ gần tôi** và cấp quyền vị trí khi Android hỏi. [tool/render_ui_manifest.xml](tool/render_ui_manifest.xml) khai báo `ACCESS_COARSE_LOCATION` và `ACCESS_FINE_LOCATION` (không có quyền vị trí nền); trên Android 12+ người dùng có thể chọn **Chính xác** (*Precise*) hoặc **Gần đúng** (*Approximate*). Khoảng cách là ước tính đường chim bay tính cục bộ trên máy, không gửi hay lưu tọa độ; chợ thiếu tọa độ vẫn chọn thủ công bình thường. Để thử trực tiếp trên Android Emulator (`Medium_Phone`), bật Location trong Android, cấp quyền vị trí **Chính xác** khi hộp thoại hiện ra rồi gửi điểm công khai qua **Extended Controls → Location → Set Location** hoặc `adb emu geo fix` (đã nghiệm thu đạt trên APK `5007C7FB…` cho 2 điểm Chợ Bến Thành và Chợ Tân Định; chi tiết ở cuối [PLAN.md](PLAN.md)).

### Build và cài bản Render UI từ máy sạch hoặc máy đã có cache

- **Tiên quyết trên máy clone sạch:** Đã chạy `flutter pub get`, có `android/local.properties` (tạo bằng `flutter build apk --config-only`) và có `android/gradlew.bat` + `android/gradle/wrapper/gradle-wrapper.jar` (xem mục **Bắt đầu nhanh** ở đầu tệp vì các tệp này nằm trong [android/.gitignore](android/.gitignore)).
- [tool/render_ui.gradle](tool/render_ui.gradle) và [tool/render_ui_manifest.xml](tool/render_ui_manifest.xml) cấu hình riêng thư mục build `build/render-ui`, hậu tố `.renderui`, nhãn `Đi Chợ Hộ · Render UI`, quyền `ACCESS_COARSE_LOCATION` + `ACCESS_FINE_LOCATION` và khóa backup/cleartext. Bản release hiện ký bằng khóa debug theo cấu hình dự án.
- Chạy từ thư mục `client-flutter/` trong PowerShell (lần build đầu trên máy mới **bỏ `--offline`**; máy đã có cache Gradle có thể thêm `--offline`; dùng dấu nháy đơn cho `'-Ptarget=...'` và `'-Pkotlin.incremental=false'` để tránh PowerShell 5.1 tách tham số tại dấu chấm):

```powershell
$initUi = (Resolve-Path 'tool/render_ui.gradle').Path
# Thêm --offline nếu máy đã build thành công ít nhất một lần và đã có đủ cache Gradle
.\android\gradlew.bat -p android --no-daemon --max-workers=3 `
  -I $initUi '-Ptarget=lib/main_render_ui.dart' '-Pkotlin.incremental=false' :app:assembleRelease
if ($LASTEXITCODE -ne 0) { throw 'Build lỗi' }

$apkUi = 'build/render-ui/outputs/apk/release/app-release.apk'
$pkgUi = 'com.minhco5nguoi.dichoho.renderui'
$sdkUi = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { 'D:\AndroidStudio\Sdk' }
$adbUi = Join-Path $sdkUi 'platform-tools\adb.exe'
$aapt2 = Get-ChildItem (Join-Path $sdkUi 'build-tools') -Directory |
  Sort-Object Name -Descending |
  ForEach-Object { Join-Path $_.FullName 'aapt2.exe' } |
  Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $aapt2) { throw 'Không tìm thấy aapt2.exe trong Android SDK build-tools' }

$metaUi = & $aapt2 dump badging $apkUi
if ($LASTEXITCODE -ne 0 -or !($metaUi -match "^package: name='$([regex]::Escape($pkgUi))' ")) { throw 'Sai gói thử' }
$permUi = & $aapt2 dump permissions $apkUi
if ($LASTEXITCODE -ne 0 -or !($permUi -match 'ACCESS_FINE_LOCATION') -or !($permUi -match 'ACCESS_COARSE_LOCATION')) { throw 'Thiếu quyền vị trí' }
if ($permUi -match 'ACCESS_BACKGROUND_LOCATION') { throw 'Không được khai báo quyền vị trí nền' }

# Kiểm tra đúng thiết bị mục tiêu trước khi cài
& $adbUi devices -l
$deviceUi = 'emulator-5554' # Thay bằng serial thực tế trên máy của bạn
# Dùng install -r để cài mới hoặc cập nhật đè đúng gói .renderui mà giữ nguyên phiên/dữ liệu
& $adbUi -s $deviceUi install -r $apkUi
if ($LASTEXITCODE -ne 0) { throw 'Cài đặt lỗi' }
& $adbUi -s $deviceUi shell am start -W -n "$pkgUi/com.minhco5nguoi.dichoho.MainActivity"
```

Mặc định không truyền cờ bật gửi đơn nên `RENDER_UI_ALLOW_ORDER_CREATION` luôn là **`false`** (khóa nút gửi `POST /api/orders` thật). Lệnh build đủ 3 ABI (`arm64-v8a`, `armeabi-v7a`, `x86_64`); nếu chỉ build cho AVD x86_64 có thể thêm `'-Ptarget-platform=android-x64'`. Chỉ cài sau khi xác minh đúng hậu tố `.renderui` để không ghi đè bản Demo `com.minhco5nguoi.dichoho`. Không dùng `adb uninstall` hoặc `pm clear` nếu muốn giữ phiên/dữ liệu đang đăng nhập. Lệnh `flutter run -t lib/main_render_ui.dart` riêng lẻ bỏ qua init script nên sẽ thay thế gói Demo và thiếu quyền vị trí.

## Chạy ứng dụng demo

Cần Flutter SDK tương thích với ràng buộc Dart trong project, Android SDK, JDK và Android Emulator hoặc điện thoại đã bật USB debugging. Kiểm tra môi trường bằng `flutter doctor -v`; hoàn tất Android licenses nếu công cụ yêu cầu.

Mở terminal tại thư mục `client-flutter/`. Nếu đang ở thư mục gốc repository, chuyển vào bằng:

```powershell
cd client-flutter
```

Tải các dependency đã khai báo, liệt kê thiết bị rồi chạy:

```powershell
flutter pub get
flutter devices
flutter run
```

Nếu thiết bị xuất hiện với ID `emulator-5554`, có thể chỉ định:

```powershell
flutter run -d emulator-5554
```

Dùng ID thực tế từ `flutter devices` nếu khác ví dụ. Project hiện chỉ khởi tạo Android; hướng dẫn này dành cho thiết bị Android.

### Trải nghiệm chọn chợ, khu vực, gian hàng và sản phẩm mẫu

1. Mở ứng dụng tại màn hình đăng nhập.
2. Bấm **“Demo chọn chợ · Dữ liệu mẫu”**; không cần gửi form đăng nhập.
3. Dùng **“Kịch bản dữ liệu mẫu”** để thử:
   - **Có dữ liệu:** hiển thị 3 chợ mẫu.
   - **Danh sách rỗng:** hiển thị thông báo chưa có chợ.
   - **Lỗi lần đầu, thử lại thành công:** hiển thị lỗi; bấm **“Thử lại”** để tải danh sách mẫu.
4. Chọn một chợ: Navigator trả về đối tượng `Market`; màn hình đăng nhập hiển thị tên chợ mẫu đã chọn và SnackBar.
5. Bấm **“Demo xem khu vực và gian hàng”** trên màn hình đăng nhập để mở danh sách khu vực của chợ đã chọn.
6. Chọn một khu vực để xem gian hàng tương ứng. Mỗi dòng hiển thị tên gian hàng, khu vực và vị trí sạp mẫu. Bấm gian hàng để mở danh sách sản phẩm của gian đó; bấm sản phẩm để xem chi tiết.
7. Ở màn hình khu vực và gian hàng, dùng **“Kịch bản dữ liệu mẫu”** để thử dữ liệu, danh sách rỗng hoặc lỗi lần đầu; bấm **“Thử lại”** để tải thành công. Dữ liệu mặc định có 3 khu vực mỗi chợ và 2 gian hàng mỗi khu vực.
8. Tìm theo tên trong ô tìm kiếm của danh sách sản phẩm. Từ danh sách của một gian hàng, bấm **“Tìm sản phẩm trong toàn chợ”** để mở phạm vi toàn chợ. Cũng có thể bấm biểu tượng tìm kiếm trên thanh tiêu đề màn hình khu vực.
9. Màn hình tìm toàn chợ luôn dùng chợ đã chọn, không chỉ khu vực đang xem; các dòng kết quả ghi tên gian hàng để phân biệt sản phẩm trùng tên.
10. Ở danh sách sản phẩm, có thể đổi kịch bản mẫu, thử lại hoặc xóa từ khóa để khôi phục danh sách. Giá và đơn vị tính được hiển thị cả ở danh sách và chi tiết.
11. Bấm Back lần lượt để về màn hình trước. Bấm Back ở màn hình chọn chợ khi chưa chọn không thay đổi lựa chọn trước đó. Luồng này vẫn là demo, không xác thực hoặc tạo đơn.

### Trải nghiệm giỏ hàng mẫu

1. Theo luồng demo đến chi tiết một sản phẩm còn hàng.
2. Chọn số lượng bằng nút +/−, nhập ghi chú riêng rồi bấm **“Thêm vào giỏ”**. Sản phẩm hết hàng có nút thêm bị vô hiệu hóa.
3. Quay lại và thêm sản phẩm từ gian hàng khác trong cùng chợ. Có thể tìm trong toàn chợ để thử nhanh nhiều gian hàng.
4. Bấm biểu tượng **“Giỏ hàng mẫu”** trên thanh tiêu đề để xem danh sách nhóm theo gian hàng và tổng tạm tính.
5. Thử tăng/giảm bằng `+/−` hoặc chạm vào số lượng để mở hộp thoại nhập trực tiếp số nguyên dương (báo lỗi inline cho rỗng/`0`/âm/lẻ/quá giới hạn kỹ thuật; **Hủy** giữ số cũ, giữ nguyên ghi chú và tự cập nhật tổng; **Xóa** tách riêng), **“Sửa ghi chú”**, xóa nội dung ghi chú, xóa dòng và **“Hoàn tác”**. Giảm từ 1 cũng mở xác nhận xóa.
6. Thêm lại cùng Product ID với ghi chú giống nhau sau trim để thấy cộng số lượng; dùng ghi chú khác để giữ riêng. Sửa ghi chú thành trùng để kiểm tra gộp dòng.
7. Back về sản phẩm/gian hàng rồi mở giỏ lại: dữ liệu vẫn còn. Hoàn tác vẫn dùng được khi SnackBar còn hiển thị sau khi Back khỏi màn hình giỏ.
8. Về màn hình đăng nhập, chọn chợ khác khi giỏ còn hàng: Hủy/Back giữ nguyên; **“Đổi chợ và xóa giỏ”** mới xóa và chuyển chợ. Không có bước đặt đơn thật.

## Các quy tắc tạm thời cần thống nhất với nhóm

Các quy tắc sau do Toàn xác nhận cho **phiên bản Mock Data**, không phải quy định chi tiết của giảng viên:

| Nội dung | Quy tắc demo hiện tại |
|---|---|
| Đổi chợ khi có hàng | Chọn chợ khác sẽ hỏi “Hủy” hoặc “Đổi chợ và xóa giỏ”. Hủy/Back giữ nguyên chợ và giỏ; chỉ xem danh sách chợ không xóa giỏ. Chọn lại chợ hiện tại giữ nguyên giỏ. |
| Số lượng nguyên, nhập trực tiếp và tồn kho | **Demo:** ban đầu 1, hỗ trợ `+/−` (±1) và nhập trực tiếp số nguyên dương qua hộp thoại (không cho rỗng/0/âm/lẻ, chưa hỗ trợ 0,5 kg), **không đặt tồn kho giả** hay trần 99 (chỉ áp giới hạn kỹ thuật `BigInt` bên dưới). **Render/API:** vẫn chỉ nhận số nguyên dương, cộng dồn theo sản phẩm qua mọi dòng ghi chú để chặn vượt tồn kho (cho phép giảm để khách tự xử lý giỏ đã vượt, có lựa chọn áp mức tối đa kèm xác nhận). ERD dùng DECIMAL, schema hiện dùng INTEGER; cần thống nhất khi tích hợp, chưa sửa database. |
| Gộp sản phẩm trùng | Cùng Product ID và ghi chú giống nhau sau trim thì cộng số lượng; khác ghi chú giữ dòng riêng. Sửa ghi chú thành trùng sẽ gộp đủ số lượng, giữ ID dòng đang sửa, không sửa Product hoặc ghi chú khác. |
| Giảm từ 1 | Mở xác nhận xóa; Hủy/Back giữ nguyên. Xác nhận xóa có SnackBar Hoàn tác. |
| Hoàn tác | Phục hồi ID, số lượng, ghi chú và vị trí hợp lý; chỉ dùng một lần trong cùng phiên chợ. Nếu đã thêm lại dòng trùng, cộng số lượng vào ID dòng cũ. Không phục hồi giỏ cũ sau đổi chợ. |
| Làm tròn tiền | Chưa áp dụng quy tắc làm tròn cho số lượng thập phân. Hiện giá là số đồng nguyên, số lượng là số nguyên. Cần chốt lại với Backend trước khi hỗ trợ kg lẻ. |
| Thời gian tồn tại và cách lưu giỏ | Một giỏ dùng chung trong bộ nhớ qua các màn hình. Không lưu SharedPreferences/SQLite, không đồng bộ server; mất khi khởi động lại ứng dụng. |
| Hết hàng, khóa gian hàng và đổi giá | **Demo:** chỉ thêm Product có `inStock = true` trong dữ liệu mẫu, không gọi API kiểm tồn/khóa sạp/đổi giá. **Render/API:** làm mới trạng thái gian hàng (`GET /api/stalls`) và tồn kho (`GET /api/products/{id}` cho sản phẩm thuộc sạp `approved`) khi mở giỏ, ngay trước `POST /api/orders` và sau `409`; giữ giỏ và khóa gửi khi sạp khóa, hết hàng, vượt tồn, món ẩn `404` hoặc lỗi mạng (không tự xóa/sửa hộ, không tự gửi lại). Giá và tồn kho chính thức vẫn do Backend kiểm tra và khóa giao dịch lúc tạo đơn. |

**Giới hạn kỹ thuật:** số lượng mỗi dòng và tổng tạm tính không vượt `2^53−1 = 9.007.199.254.740.991`, là giới hạn số nguyên chính xác dùng được cả khi Dart chạy trên web. Controller kiểm tra bằng `BigInt` trước khi lưu kết quả về `int`; lỗi không làm thay đổi giỏ. Đây không phải giới hạn mua hàng do chợ quy định.

## Kiểm tra chất lượng

Chạy từ `client-flutter/`:

```powershell
flutter analyze
flutter test
```

**Kết quả lịch sử theo phạm vi hai đợt C03 và nhập số lượng/kiểm tồn kho (ngày 31/12/2026 — kiểm chứng theo phạm vi, không phải chạy lại toàn bộ suite và không ghi đè mốc toàn bộ `516/516` bên dưới):**
- *Đợt C03 khóa sạp & hoàn tiền thủ công (commit cục bộ `46b6a68` 13 tệp Backend/DB, `2f052dc` 7 tệp Flutter; phần Admin C03 đã tách bàn giao ngoài nhánh):* Backend unit `34/34`, migration `008` chạy 2 lần idempotent + E2E Express/PGlite cục bộ `6/6` chặng, Flutter scoped analyze `0` lỗi và `64/64` ca hồi quy 7 bộ C03/QR/checkout/đơn (HTTP giả); xem chi tiết tại [mục C03 trong PLAN.md](PLAN.md#quyết-định-triển-khai-c03-và-hoàn-tiền-thủ-công).
- *Đợt nhập trực tiếp số lượng & chặn vượt tồn (commit cục bộ `9fd3436`, 9 tệp Flutter):*
  - *Kiểm thử Flutter theo phạm vi (HTTP giả):* **178/178** ca đạt — gồm **15/15** ca mới tại [cart_quantity_stock_test.dart](test/cart_quantity_stock_test.dart), **64/64** hồi quy 7 bộ C03/QR/checkout/đơn và **99/99** hồi quy 9 bộ giỏ/sạp khóa/Demo/UX; `dart format` và `dart analyze` phạm vi 9 tệp đạt `0` lỗi.
  - *Nghiệm thu E2E trên `Medium_Phone` với Express/PGlite cục bộ (gói APK thử tách biệt):* **5/5** ca đạt (nhập hợp lệ giữ ghi chú/cập nhật tổng; chặn `0`/sai/vượt tồn nhiều dòng và áp mức tối đa chạm đúng tồn; hạ tồn DB chặn trước gửi với **`0 POST`** rồi sửa đúng mức đặt thành công đối chiếu đúng **`1` đơn trong DB** và trừ tồn khớp; tồn `0` giữ giỏ/khóa gửi với `0 POST` mới; race `409` thật giữ giỏ, khóa gửi lặp, làm mới `GET /api/stalls` + `GET /api/products/{id}` và không tự gửi lại).
  - *Giới hạn đợt này:* các ca sản phẩm tạm ẩn `404`, mất mạng và Demo màn hẹp bàn phím mới xác minh qua widget/mock HTTP (chưa chạy trên UI AVD); đợt này chưa nghiệm thu với Render/Supabase thật hoặc thiết bị vật lý. Xem tổng hợp C03 và nhập số lượng/tồn kho tại [điểm tiếp nối cuối PLAN.md](PLAN.md#điểm-tiếp-nối-hiện-hành-đồng-bộ-tài-liệu-c03-và-kiểm-tra-tồn-kho-giỏ-hàng).

**Mốc kiểm chứng toàn bộ gần nhất (bản bàn giao `9dfb393`, ngày 27/12/2026):** Toàn bộ `flutter test --no-pub -r compact` đạt **516/516** (`FULL_TEST_EXIT=0`, bao gồm 44/44 ca chọn chợ & định vị, 10/10 ca Đợt 2 + đo hình học thanh lọc đơn & `NavigationBar` `320×568` chữ `145%`, kiểm thử khiếu nại 1–3 ảnh khóa gửi, khóa sạp/409 và Demo `0 HTTP`). Bản APK release Render UI khóa gửi mặc định (`build/render-ui/outputs/apk/release/app-release.apk`, `SHA-256 = 5007C7FBA31D1BCFF11F2C371362BADFA9B67ABEFF1E569669FC1BCCBF073B0A`, gói `com.minhco5nguoi.dichoho.renderui`) đã được cài đè `-r` và nghiệm thu trên `Medium_Phone` (API 37): định vị GPS chuẩn máy ảo thành công ở cả 2 điểm công khai Chợ Bến Thành (`~78 m`, `4,23s`) và Chợ Tân Định (`~78 m`, `4,14s`), khóa tạo đơn `enabled=false` (0 POST), giữ nguyên phiên và bảo toàn gói Demo (`1F3798CF…`). `flutter analyze --no-pub` không còn lỗi/cảnh báo/info trên toàn bộ mã bàn giao (chỉ còn 26 `info` tồn đọng trên workspace local do 5 tệp nháp 15.3 chưa track và fixture tạm trong `build/`). Các đoạn dưới đây là mốc lịch sử theo từng giai đoạn trước đó.

**Kiểm tra màn hình nhỏ ngày 25/12/2026.** Cả 347 bài đạt khi chạy `flutter --no-version-check --suppress-analytics test --no-pub --reporter expanded`. Bảy bài mới dùng HTTP giả, mô phỏng 320 × 568 và 568 × 320. Sáu tệp Dart đã kiểm tra format. `flutter --no-version-check --suppress-analytics analyze --no-pub` trả mã 1 do 25 thông tin lint trong nháp 15.3. Không có lỗi hoặc cảnh báo. Bàn phím Android và nút Back vật lý của luồng này còn chờ thử trên thiết bị.

**Mốc nối phiên với danh mục trước khi kiểm tra màn hình nhỏ.** File test điều hướng đạt 10/10, toàn bộ đạt 340/340. Đã kiểm chứng cả thông báo từ ScaffoldMessenger gốc trong nhánh API và việc SnackBar danh mục không lọt sang đăng nhập.

**Kết quả lịch sử của lượt cập nhật test hợp đồng backend 255259f ngày 25/12/2026:** `flutter --no-version-check --suppress-analytics test --no-pub --reporter expanded` đạt **330/330**, exit 0 (thêm 10 test: 2 auth, 6 hợp đồng danh mục, 1 phân trang và 1 refresh). Khi đó kiểm tra format đúng 8 file test đã sửa đạt; `flutter --no-version-check --suppress-analytics analyze --no-pub` không có error/warning hoặc chẩn đoán trong test, còn đúng 25 info ở nháp 15.3 nên exit 1. Lượt đó chỉ thay test và tài liệu, toàn bộ lib/, HEAD, stash và index merge đã được đối chiếu giữ nguyên. Đây không phải kết quả của lượt nối phiên với danh mục bằng factory. Chi tiết tiếp nối nằm ở phần cuối [PLAN.md](PLAN.md).

**Kết quả lịch sử trước đợt cập nhật hợp đồng 255259f: 320 bài đều đạt** khi chạy `flutter test --no-pub --reporter expanded`, thêm 5 bài so với mốc 315: vị trí con trỏ nhập ở ba form khi bàn phím chiếm màn ngang nhỏ và vùng kết quả tìm kiếm có dữ liệu/rỗng. Khi đó đã format và analyze riêng 8 file Dart thay đổi, không có vấn đề. Tất cả HTTP dùng MockClient. Analyze toàn project còn 25 info có sẵn trong nháp 15.3, không có error/warning; lệnh trả exit code 1. Không tắt lint hoặc sửa nháp để báo kết quả sạch giả. 15.3 chưa được kiểm thử/hoàn thiện.

Khi chuẩn bị commit, đã kiểm tra lại hai tập source trên bản sao HEAD trong thư mục build/ được ignore, không chuyển nhánh hoặc đụng đến nháp local. Nhóm 41 file tầng dữ liệu cùng giao diện cũ: 145 test đạt và analyze không có vấn đề. Sau khi thêm 46 file giao diện/test/tài liệu: 320 test đạt và analyze không có vấn đề. Cả hai bản sao không chứa năm file nháp 15.3; vì vậy 25 info nêu trên chỉ thuộc workspace có nháp, không thuộc phần source chuẩn bị commit. Không tắt lint hoặc đổi code nháp để có kết quả này; không gọi API thật hoặc chạy lại release trong bước chuẩn bị commit. Danh sách từng nhóm được ghi tại [PLAN.md](PLAN.md).

Đã build/chạy bản debug trên emulator-5554 và mô phỏng 320 × 568 dp. Đăng ký được kiểm tra form trống, email/số điện thoại sai, mật khẩu xác nhận khác, hiện mật khẩu, giữ đủ năm trường sau xoay và gửi hợp lệ chỉ báo chờ Backend; Back về đăng nhập hoạt động. Ở màn ngang thấp với bàn phím mở, AppBar tạm ẩn để ô nhập đủ vùng hiển thị; đóng bàn phím thì AppBar trở lại. Tìm kiếm thu gọn giới thiệu/kịch bản khi bàn phím mở nhưng vẫn ghi dữ liệu mẫu, hiển thị được sản phẩm và thông báo rỗng phía trên bàn phím. Không đổi quy tắc tìm kiếm hoặc gọi API thật. Đã khôi phục cấu hình máy ảo sau kiểm tra. Kết quả release demo được ghi riêng bên dưới; chưa nghiệm thu điện thoại thật hoặc mạng thật.

### Kết quả kiểm tra APK release demo

Đã chạy thành công lệnh sau từ `client-flutter/`, dùng dependency đã có:

```powershell
flutter build apk --release --no-pub
```

APK tạo tại `build/app/outputs/flutter-apk/app-release.apk`, dung lượng 49.410.880 byte (công cụ báo khoảng 47,1 MB), phiên bản `1.0.0` / versionCode `1`, applicationId `com.minhco5nguoi.dichoho`. APK hỗ trợ `armeabi-v7a`, `arm64-v8a`, `x86_64`; đã cài cập nhật và mở thực tế trên emulator-5554 kiến trúc x86_64. Kiểm tra APK và ứng dụng đã cài xác nhận không có cờ debuggable, có quyền INTERNET và quyền này được cấp. Sản phẩm build nằm trong thư mục đầu ra, không phải source cần commit.

| Luồng đã thử trên release | Kết quả quan sát |
|---|---|
| Đăng nhập trống và lối demo riêng | Form trống bị chặn; vào demo không tạo phiên đăng nhập |
| Chợ → khu vực → gian hàng → sản phẩm/chi tiết | Mở được, hiển thị đúng dữ liệu mẫu trong luồng đã chọn |
| Lỗi tải sản phẩm và Thử lại | Hiện thông báo lỗi mẫu; thử lại có dữ liệu |
| Giỏ và checkout | Thêm hàng, hủy xóa giữ giỏ; chọn người nhận/khung giờ, báo phí mẫu 33.000 đồng; Back rồi mở lại giữ người nhận, giờ và báo phí |
| Đơn local | Tạo được DEMO-0001, giỏ trống nhưng giữ chợ; mô phỏng tuần tự đến Đã giao |
| Khiếu nại ảnh | Bộ chọn ảnh Android trả về PNG; lưu DEMO-KN-0001 gắn đúng đơn, nội dung và ảnh còn sau xoay ngang/dọc ở 320 × 568 dp |

Trong phần log của tiến trình release đã kiểm tra, chưa thấy crash/FATAL EXCEPTION, Unhandled Exception, RenderFlex overflow hoặc MissingPluginException. Kích thước/mật độ và chế độ tự xoay máy ảo đã được khôi phục. Đây là kiểm tra trực tiếp các luồng trên, không phải chạy lại toàn bộ 320 unit/widget test.

**Lỗi build đã gặp:** Kotlin báo `Daemon compilation failed` và không đóng được incremental cache của `shared_preferences_android`, kèm `this and base files have different roots`: cache package ở ổ C:, project ở ổ D:. Tiến trình sau đó vẫn hoàn tất `assembleRelease`, exit code 0 và tạo APK chạy được; không sửa cấu hình, xóa cache hoặc nâng package để xử lý. Chưa xác minh lỗi cache đã hết hoặc build luôn tái lập thành công trên môi trường khác.

**Giới hạn còn lại:** release hiện dùng khóa ký debug theo `android/app/build.gradle.kts`, chưa phải cấu hình ký phát hành chính thức. Chưa kiểm tra trên điện thoại thật, đăng nhập/token thật, dữ liệu chung với Admin, ảnh URL/upload thật hoặc mất mạng khi gọi API thật. Có quyền INTERNET không chứng minh kết nối Backend hoạt động. Demo vẫn chỉ dùng dữ liệu local; nháp 15.3 giữ nguyên, chưa hoàn thiện hoặc được nghiệm thu qua lần chạy này. README/PLAN hiện ghi nhận kết quả; không coi mọi kiểm tra của bản debug là đã chạy lại trên release.

Có thể chạy riêng kiểm thử chọn chợ, khu vực/gian hàng, sản phẩm hoặc danh mục HTTP giả:

```powershell
flutter test test/market_selection_test.dart
flutter test test/market_directory_test.dart
flutter test test/product_test.dart
flutter test test/cart_controller_test.dart
flutter test test/cart_widget_test.dart
flutter test test/cart_quantity_stock_test.dart
flutter test test/catalog_service_test.dart
flutter test test/catalog_widget_test.dart
flutter test test/catalog_pagination_test.dart
flutter test test/auth_backend_contract_test.dart
flutter test test/catalog_backend_contract_test.dart
flutter test test/catalog_refresh_test.dart
flutter test test/demo_navigation_test.dart
flutter test test/form_rotation_test.dart
flutter test test/product_keyboard_test.dart
flutter test test/socket_exception_test.dart
```

- [widget_test.dart](test/widget_test.dart): dữ liệu form, ẩn/hiện mật khẩu, Navigator, phản hồi chờ Backend và bố cục khi có bàn phím.
- [form_rotation_test.dart](test/form_rotation_test.dart): đổi dọc → ngang → dọc trên cùng cây Widget, giữ nội dung đăng nhập/đăng ký và trạng thái hiện mật khẩu; kiểm tra vùng bàn phím, cuộn và gửi form demo sau khi xoay.
- [product_keyboard_test.dart](test/product_keyboard_test.dart): kiểm tra kết quả có dữ liệu/rỗng thực sự nằm phía trên bàn phím ở 320 × 568, giữ từ khóa và nhãn dữ liệu mẫu; gửi tìm kiếm bỏ focus và khôi phục phần giới thiệu. Test form bổ sung đo vị trí con trỏ, không chỉ kiểm tra hết overflow.
- [socket_exception_test.dart](test/socket_exception_test.dart): 8 bài MockClient ném SocketException trực tiếp cho đăng nhập/đăng ký/me và danh mục; phân loại lỗi mạng với thông báo an toàn, không tự gửi lại, giữ token khi kiểm tra phiên lỗi, chặn kết quả phiên cũ và giữ dữ liệu khi refresh lỗi.
- [market_selection_test.dart](test/market_selection_test.dart): service mẫu, loading, danh sách, rỗng, lỗi/thử lại, trả kết quả chọn và kịch bản demo.

- [market_directory_test.dart](test/market_directory_test.dart): lọc đúng chợ/khu vực, loại bản ghi sai liên kết, loading/rỗng/lỗi/thử lại ở hai màn hình, điều hướng và thay đổi chợ trong demo.

- [product_test.dart](test/product_test.dart): lọc đúng chợ/gian hàng, tìm tên và xóa từ khóa, giá/đơn vị, loading/rỗng/lỗi/thử lại, điều hướng chi tiết và màn hình nhỏ có bàn phím.

- [cart_controller_test.dart](test/cart_controller_test.dart): quan hệ chợ/gian hàng, gộp dòng và ghi chú, số lượng, tổng tiền, hoàn tác/ID/vị trí, giới hạn kỹ thuật.
- [cart_widget_test.dart](test/cart_widget_test.dart): thêm hàng, giữ giỏ khi điều hướng, đổi chợ Hủy/Back/xác nhận, sửa ghi chú và bàn phím, xóa/hoàn tác kể cả sau khi Back khỏi màn hình giỏ.
- [cart_quantity_stock_test.dart](test/cart_quantity_stock_test.dart): 15 bài bằng HTTP giả kiểm tra nhập trực tiếp số lượng (lỗi inline rỗng/`0`/âm/lẻ/ký tự rác/số lớn, Hủy giữ số cũ, giữ ghi chú, tách Xóa, Demo màn hẹp bàn phím), chốt tồn kho chung qua nhiều dòng ghi chú, áp mức tối đa có xác nhận, làm mới tồn kho khi mở giỏ/trước POST (`0 POST` khi thiếu/hết/`404`/mất mạng) và xử lý `409` làm mới không tự gửi lại.

- [demo_checkout_ux_test.dart](test/demo_checkout_ux_test.dart): 13 bài kiểm tra giữ nội dung nhập dở/báo phí qua Back, giỏ đổi, đổi chợ, tạo đơn thành công, không khôi phục nháp của phiên cũ, giờ hết hạn, focus khi Back từ khung giờ và ô ghi chú đủ vùng nhập ở 320 × 568 với bàn phím. Bao phủ xoay giữ người nhận/giờ/báo phí/giỏ và con trỏ địa chỉ nằm trên bàn phím ở màn ngang thấp.
- [checkout_test.dart](test/checkout_test.dart): giờ UTC+7 và mốc 30 phút, phí mẫu/giới hạn số nguyên, form, điều hướng, loading/rỗng/lỗi/thử lại, snapshot giỏ, Hủy giữ giỏ/tạo local thành công xóa giỏ và màn hình nhỏ có bàn phím.

- [demo_order_test.dart](test/demo_order_test.dart): tạo đơn/snapshot, chống trùng, lỗi và thử lại, giỏ/giờ thay đổi, vô hiệu Hoàn tác, Back khi tạo, danh sách/chi tiết, lịch sử mô phỏng và nhiều chợ.

- [demo_complaint_test.dart](test/demo_complaint_test.dart): ảnh thật PNG/JPEG, sai loại/hỏng/quá dung lượng, bất biến, hủy chọn/quyền ảnh/lost data, điều kiện đơn và nội dung, lưu lỗi/thử lại/chống trùng, Back và màn hình nhỏ. Ảnh [PNG](test/fixtures/complaint_sample.png)/[JPEG](test/fixtures/complaint_sample.jpg) được tạo riêng với chữ MOCK DATA để kiểm thử; không phải ảnh từ chợ.

- [auth_service_session_test.dart](test/auth_service_session_test.dart): JSON/UTF-8, HTTP giả, token và SharedPreferences mock, lỗi HTTP/mạng/timeout, role, khôi phục, lỗi lưu/xóa, logout và response cũ. [auth_widget_test.dart](test/auth_widget_test.dart): form/điều hướng/loading/retry, mặc định không bật session, logout giữ giỏ demo, dispose và màn hình nhỏ. [auth_test_support.dart](test/auth_test_support.dart) chỉ chứa fixture/MockClient dùng trong test.
- [auth_backend_contract_test.dart](test/auth_backend_contract_test.dart): response backend 255259f, 401/403/409 không có code, 429 không tự retry, giữ hoa/thường email và cấu hình đường dẫn; bổ sung /me lỗi server rồi khôi phục phiên và chuỗi register → login → me → logout local. Widget test giữ kiểm tra 429 giữ form và kiểm tra lại phiên 403 → retry/đăng xuất, không tự xóa token vì 403.
- [api_auth_small_screen_test.dart](test/api_auth_small_screen_test.dart) đo vùng nhập và con trỏ khi xoay màn hình với bàn phím giả. Kiểm tra lỗi nhập, 401, 409, đăng ký thành công và Back khi còn chờ phản hồi.
- [session_catalog_wiring_test.dart](test/session_catalog_wiring_test.dart) kiểm tra MyApp → SessionGate → danh mục theo phiên, vòng đời client, recheck/401/logout, lỗi xóa token, phản hồi muộn và tách SnackBar/giỏ demo. Trên màn hình nhỏ, test mở chi tiết qua khu vực và gian hàng, tìm toàn chợ khi xoay, kiểm tra Back và giữ từ khóa. Cả hai tệp dùng [bộ giả lập phiên và danh mục](test/session_catalog_test_support.dart) với MockClient.

- [catalog_service_test.dart](test/catalog_service_test.dart): contract GET/Bearer/query/UTF-8, giá nguyên, schema/trạng thái/phạm vi, response cũ và 401 đúng phiên. [catalog_widget_test.dart](test/catalog_widget_test.dart): loading/rỗng/lỗi/thử lại, Navigator, tìm submit/xóa/toàn chợ, readonly giữ giỏ demo, đổi phiên/chợ, ảnh bộ nhớ và màn hình nhỏ. [catalog_test_support.dart](test/catalog_test_support.dart) chỉ dùng trong test.
- [catalog_backend_contract_test.dart](test/catalog_backend_contract_test.dart): hợp đồng backend 255259f với dữ liệu đại diện ba chợ main/seed; trường bổ sung/thiếu tọa độ, sạp approved/pending/locked/rejected, tìm tên đúng từng chợ, hàng hết tồn, chi tiết 404 và 403 → kiểm tra `/me` thủ công → vô hiệu client phiên cũ. Bổ sung 401/403 qua service danh sách/chi tiết, đơn vị tiếng Việt, URL ảnh có query/đuôi hoa/WebP và giữ thứ tự server khi created_at trùng. Test phân trang tiếp tục kiểm tra ID lặp, tổng giảm làm trang tiếp theo vượt totalPages, giữ trang trước và thử lại không nhân đôi.
- [catalog_refresh_test.dart](test/catalog_refresh_test.dart): 22 bài với MockClient, thao tác kéo thật trên bốn danh sách ngắn/rỗng, giữ cache và SnackBar khi lỗi, chặn refresh chồng, mảng rỗng mới, 401, sai chợ, đổi chợ/từ khóa và Back. Bao phủ hai trang sản phẩm trước refresh, reset trang 1 khi thành công, giữ phân trang khi lỗi và bỏ response Tải thêm đến muộn; demo không có RefreshIndicator.
- [demo_navigation_test.dart](test/demo_navigation_test.dart): 14 bài kiểm tra lối mới/cũ, ba mục dùng một AppBar, đồng bộ chợ, Back/thoát, giữ form đăng nhập, thêm hàng từ màn con, giữ vị trí cuộn giỏ/đơn, Hoàn tác qua đổi tab, Hủy/xác nhận đổi chợ, giữ nháp checkout và đơn/ảnh khiếu nại khi thoát/mở lại; bố cục 320 × 568. Test form cũ chỉ thêm chờ bố cục ổn định sau ensureVisible trước khi tap, giữ nguyên kỳ vọng thông báo chờ Backend.

- [catalog_pagination_test.dart](test/catalog_pagination_test.dart): 7 bài bổ sung bằng MockClient, kiểm tra trang đầu toàn gian hàng khóa vẫn tải tiếp được; tổng thay đổi giữa trang không làm ghép dữ liệu lệch snapshot; rời màn hình khi tải thêm; đổi chợ và bỏ response cũ; 401 che dữ liệu/xóa token; nhấn tải thêm liên tiếp chỉ gửi một request; trang sau sai chợ không được ghép. Lượt rà soát này chỉ bổ sung test và tài liệu, không đổi logic demo/ứng dụng hoặc năm file nháp 15.3.

Các test danh mục đã dùng envelope data, UUID, query camelCase, phân trang/Tải thêm và Stall riêng; kiểm tra lỗi/thử lại, trang trùng và response cũ khi Search. Các test hiện tại kiểm tra logic và giao diện với dữ liệu trong bộ nhớ; chưa kiểm thử tích hợp API hoặc xác thực thật.

## Kiến thức Lab đã áp dụng

| Lab | Kiến thức được sử dụng trong source hiện tại |
|---|---|
| **F1** | Dart class, List, null safety, StatelessWidget/StatefulWidget và cập nhật giao diện bằng `setState` |
| **F2** | Column, Padding, SizedBox, theme; SafeArea, SingleChildScrollView, ConstrainedBox và giới hạn chiều rộng |
| **F3** | Form, GlobalKey, TextFormField, validator; TextField tìm kiếm, TextEditingController và `dispose` controller |
| **F4** | Navigator.push/pop, MaterialPageRoute, trả đối tượng Market, truyền chợ/khu vực giữa màn hình, xử lý kết quả null và kiểm tra mounted sau await |
| **F5** | Model tách khỏi Widget, ListView.builder, Card/ListTile và key theo ID chợ, khu vực, gian hàng và sản phẩm |
| **F6** | Scaffold, NavigationBar/NavigationDestination, selectedIndex + setState, IndexedStack giữ tab; AlertDialog, SnackBar có Hoàn tác |
| **F7** | shared_preferences cho lưu trữ nhỏ và FutureBuilder; yêu cầu lưu token hiện theo C.2, chưa tự đổi sang secure storage theo khuyến nghị slide F7 |
| **F8** | Service http, JSON/UTF-8, phân biệt SocketException/TimeoutException/ClientException; quyền INTERNET trong main manifest; ChangeNotifier và ListenableBuilder hiện có; RefreshIndicator giữ dữ liệu khi refresh lỗi, AlwaysScrollableScrollPhysics, mounted và Future khởi tạo ngoài build |

ChangeNotifier/ListenableBuilder có căn cứ trực tiếp ở F8. InheritedNotifier để chia sẻ controller và BigInt để kiểm tra số nguyên là phần bổ sung từ Flutter/Dart SDK; không coi toàn bộ các kỹ thuật này là nội dung F1–F6.

Service HTTP inject client, SharedPreferences, kiểm thử MockClient và chống response cũ/hàng đợi lưu token là phần bổ sung để quản lý phiên; HTTP/SharedPreferences có căn cứ phụ lục/yêu cầu đồ án, không coi là toàn bộ nội dung đã dạy trực tiếp trong F1–F6.

Chọn ảnh bằng `image_picker`, dữ liệu byte bất biến, kiểm tra giải mã và xử lý vòng đời Android là kiến thức bổ sung ngoài Lab. Form/validator, Navigator, bố cục, Dialog và SnackBar tiếp tục áp dụng F1–F6.

Loading/error dùng FutureBuilder có căn cứ ở F7–F8 và **Phụ lục 3 của tài liệu đồ án**, không quy thành nội dung chính của F6. Demo vẫn dùng biểu tượng chợ/gian hàng/sản phẩm; widget ảnh URL đã có trong danh mục HTTP nhưng chưa kiểm chứng với URL thật. NavigationBar demo đã có, chưa nối phiên HTTP; Drawer chưa triển khai. APK release gọi mạng theo F8 chưa kiểm chứng.


## Hướng phát triển tiếp theo

Bản Render UI dùng phiên khách hàng để đọc danh mục và đơn của mình. Xem [PLAN](PLAN.md) để biết mức kiểm chứng từng luồng. Checkout 15.3 đang tạm gác.
