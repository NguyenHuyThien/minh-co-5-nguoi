# Hướng dẫn làm việc với Flutter Client Đi Chợ Hộ

## Phạm vi và nguồn yêu cầu

- Phụ trách Flutter Client dành cho khách hàng của Trịnh Thanh Toàn, MSSV 221A010953, môn INT4211.
- Chỉ thay đổi file bên trong `client-flutter/`, trên nhánh `flutter-client-toan`. Đọc các phần khác để đối chiếu khi cần.
- Không sửa Backend, Database, Android Admin, tài liệu thành viên khác hoặc cấu hình Codex toàn máy.
- Tuân thủ yêu cầu trực tiếp mới nhất của người dùng. Phân biệt yêu cầu giảng viên, thiết kế nhóm và quy tắc demo đã được xác nhận.
- Nguồn đối chiếu: tài liệu môn học tại `D:\KeHoach_DoAn_LTDD`, bảng phân công, [use-case](../docs/use-case.md), [ERD](../docs/ERD.md), [schema](../database/schema.sql), source và [README](README.md).
- Nếu các nguồn mâu thuẫn hoặc chưa quy định nghiệp vụ, nêu rõ từng nguồn và hỏi trước khi thực hiện phần phụ thuộc. Không tự coi schema hoặc Mock Data là quy tắc đã thống nhất.

## Cách làm chủ động

- Khi nhận mục tiêu triển khai, đọc source liên quan và kiểm tra nhánh, working tree, diff trước khi sửa. Tái sử dụng phần đang hoạt động.
- Trình bày ngắn gọn kế hoạch và file dự kiến thay đổi, sau đó tự triển khai trong phạm vi đã được giao; không chờ xác nhận lại từng file hoặc thao tác kỹ thuật thông thường.
- Tự chia bước, viết kiểm thử phù hợp, chạy kiểm tra, sửa lỗi và cập nhật README theo kết quả thực tế. Tiếp tục đến tiêu chí hoàn thành của mục tiêu, không dừng chỉ vì đã xong giao diện.
- Chỉ xử lý giai đoạn được người dùng giao hoặc chuỗi giai đoạn đã được cho phép. [PLAN.md](PLAN.md) là lộ trình, không tự cấp phép thực hiện các giai đoạn sau.
- Giữ nguyên thay đổi có sẵn của người dùng. Có thể tiếp tục nếu không chồng lấn; nếu thay đổi bất ngờ ảnh hưởng trực tiếp phần cần sửa, báo rõ trước khi chỉnh.
- Cập nhật tiến độ ngắn gọn trong quá trình làm: kết quả, vấn đề còn lại và bước kiểm tra tiếp theo.
- Nếu bị hạn chế quyền ghi/cache/mạng, dùng cơ chế xin quyền của công cụ cho đúng thao tác. Không tự mở rộng quyền hoặc coi hướng dẫn này là quyền vượt sandbox.
- Khi chỉ được giao phân tích hoặc tài liệu, không triển khai chức năng hoặc chạy build/test không cần thiết.

## Những việc cần hỏi và những việc được tự xử lý

Hỏi người dùng khi cần quyết định mới về dữ liệu hoặc nghiệp vụ, ví dụ: phí dịch vụ, khung giờ, số lượng lẻ, làm tròn, điều kiện gửi khiếu nại, quyền hủy đơn, lưu giỏ hoặc hợp đồng API có mâu thuẫn. Có thể tiếp tục những phần độc lập trong lúc chờ, nhưng không thực hiện phần phụ thuộc khi chưa có câu trả lời.

Tự xử lý cách chia widget/file, bố cục theo thiết kế hiện có, sửa lỗi kỹ thuật, lint, test thất bại và trường hợp lỗi phù hợp yêu cầu đã chốt. Không xin lại quyết định người dùng đã xác nhận trong phiên làm việc.

Trước khi thêm package, giải thích mục đích và tác động; chỉ thêm khi cần cho chức năng được giao và phù hợp phạm vi đã được đồng ý. Không tự nâng/hạ Flutter, Dart, Gradle hoặc thay applicationId.

## Git và bảo toàn công việc

- Dùng Git chỉ đọc để kiểm tra nhánh, trạng thái, lịch sử và diff.
- Không tự commit, push, fetch, pull, checkout/switch, merge, amend, rebase, reset, clean hoặc force-push. Chỉ thực hiện thao tác ngoài đọc khi người dùng yêu cầu rõ thao tác đó.
- Nếu đang ở nhánh khác, dừng sửa và thông báo; không tự chuyển nhánh.
- Không xóa, khôi phục, stage hoặc ghi đè thay đổi của người dùng nếu chưa được yêu cầu.
- Đề xuất commit nhỏ theo Conventional Commits với mô tả tiếng Việt có dấu. README có thể đi cùng commit chức năng; không cần commit tài liệu riêng.
- Không tạo AGENTS/config ở cấp repository hoặc thư mục khác để mở rộng phạm vi tác động.

## Kỹ thuật và kiến thức môn học

- Flutter project `dichoho`, Android host Kotlin, applicationId `com.minhco5nguoi.dichoho`. Giữ cấu trúc hiện có.
- Ưu tiên F1: class/List/state; F2: bố cục/scroll/responsive; F3: form/validator/controller; F4: Navigator/truyền và trả kết quả; F5: model/ListView.builder; F6: Scaffold/Dialog/SnackBar/Hoàn tác.
- Giải thích kiến thức ngoài Lab khi cần. FutureBuilder/gọi API có căn cứ ở phụ lục đồ án; không gán nhầm thành nội dung chính của F6.
- Cấu trúc đơn giản: model, service, screen, widget; dùng Flutter SDK. Không thêm Provider, Riverpod, BLoC hoặc kiến trúc nhiều lớp khi chưa có nhu cầu được xác nhận.
- Giữ một CartController ở root qua CartScope; không tạo giỏ theo màn hình hoặc dùng singleton toàn cục để né vòng đời.
- Dispose controller/listener do State sở hữu. Kiểm tra mounted sau await trước khi dùng context/setState; xử lý kết quả Navigator/Dialog bằng null khi Back/Hủy.
- Giao diện tiếng Việt, Material 3 theo theme hiện có; xử lý bàn phím, màn hình nhỏ, loading/rỗng/lỗi/thử lại khi có tải dữ liệu.
- Mock service tách khỏi Widget; ghi rõ dữ liệu/giá/kịch bản mẫu. Không tạo JWT giả, giả đăng nhập thật, giả upload hoặc gọi thao tác local là API thật.
- Backend quyết định quyền, giá, phí và tính hợp lệ trước tạo đơn. Không gửi tổng Client rồi coi là căn cứ thanh toán; không đặt khóa bí mật Backend vào Flutter.

## Quy tắc giỏ mẫu đã được Toàn xác nhận

- Nhiều gian hàng nhưng cùng một chợ. Ghi chú thuộc từng dòng CartItem, không thuộc Product dùng chung.
- Giỏ có hàng mà chọn chợ khác: hỏi “Hủy” hoặc “Đổi chợ và xóa giỏ”. Hủy/Back giữ cả chợ và giỏ; chỉ xác nhận mới xóa. Chỉ duyệt danh sách chợ hoặc chọn lại chợ hiện tại không xóa.
- Số lượng nguyên dương, khởi đầu 1, bước ±1; không tự đặt trần 99 hoặc giới hạn tồn chưa thống nhất. Không tự sửa chênh lệch DECIMAL trong ERD và INTEGER trong schema.
- Cùng Product ID và ghi chú giống nhau sau trim: gộp số lượng. Khác ghi chú: giữ dòng riêng. Khi sửa thành trùng: cộng đủ số lượng và giữ ID dòng đang sửa.
- Giảm từ 1 mở xác nhận xóa. Xóa có SnackBar Hoàn tác, phục hồi đúng dòng/số lượng/ghi chú/vị trí; không phục hồi giỏ cũ sau đổi chợ.
- Chỉ thêm Product còn hàng trong mẫu. Giá là giá mẫu, tổng là tạm tính chưa gồm phí; chưa có kiểm tra giá/khóa/tồn thời gian thực.
- Giỏ dùng chung trong bộ nhớ, mất khi khởi động lại; không tự thêm SharedPreferences/SQLite hoặc đồng bộ server cho giỏ.
- Giữ kiểm tra số nguyên chính xác bằng BigInt và giới hạn kỹ thuật hiện có. Không diễn giải giới hạn kỹ thuật thành quy định mua hàng.
- Các mục trên là chính sách demo của Toàn; các yêu cầu nhiều gian hàng cùng chợ, ghi chú từng dòng và xác nhận/hoàn tác có căn cứ tài liệu môn học. Không thay đổi chính sách đã chốt nếu chưa được đồng ý.

## Kiểm tra và điều kiện hoàn thành

Chạy từ `client-flutter/` khi thay đổi code:

```powershell
dart format lib test
flutter analyze
flutter test
```

- Test có ý nghĩa theo hành vi, bao gồm dữ liệu đúng/sai, không lọt chợ/gian hàng, hủy/Back, điều hướng và trạng thái liên quan.
- Khi đổi giao diện/luồng Android, kiểm tra thiết bị bằng `flutter devices`, rồi chạy `flutter run -d emulator-5554` nếu ID đó thực sự có mặt. Không khẳng định chạy thành công chỉ vì build/cài APK xong.
- Nếu không có emulator, báo giới hạn kiểm chứng; không thay đổi thiết bị hoặc cấu hình hệ thống tùy tiện.
- Tự sửa lỗi trong phạm vi cho đến khi kiểm tra đạt. Không tắt lint, xóa test hoặc nới kỳ vọng chỉ để có kết quả xanh.
- Cập nhật test khi hành vi đã được phép thay đổi; giải thích test cũ nào cần điều chỉnh.
- Không chạy pub upgrade hoặc cài package để xử lý thay đổi tài liệu. Với tài liệu: kiểm tra đường dẫn, nội dung, diff và phạm vi file là đủ.
- Kiểm tra `git diff --check` và Git status cuối tác vụ. Tính cả file mới chưa track khi báo phạm vi.
- Báo cáo chức năng/file thay đổi, test thực chạy và số đạt, thao tác emulator đã quan sát, hạn chế còn lại và commit đề xuất. Không lấy số test hoặc kết quả cũ làm kết quả vừa chạy.
- Cập nhật README đúng source: tách “demo đã có”, “API thật”, “dự kiến” và chính sách còn chờ thống nhất.

## Quy tắc đơn local đã được Toàn xác nhận (giai đoạn 13)

- Giai đoạn 13 thay hành vi chỉ thông báo của giai đoạn 12 bằng tạo đơn local trong bộ nhớ; không tạo đơn thật hoặc giả xác thực.
- Tạo thành công mới xóa giỏ, giữ chợ, vô hiệu mọi phiếu Hoàn tác cũ. Lỗi/Hủy/giỏ hoặc giờ thay đổi giữ giỏ và không tạo đơn.
- Chỉ tạo một lần theo lượt xác nhận; khóa nút và chặn Back lúc đang tạo. Không xóa dữ liệu giỏ mới phát sinh khi đang chờ.
- Lưu snapshot độc lập của từng dòng, người nhận, chợ/gian hàng, khung giờ và tiền mẫu. Không sửa lịch sử đơn theo giỏ/Product sau này.
- Root sở hữu DemoOrderController/DemoOrderScope; danh sách gồm các đơn demo trong phiên, không phải dữ liệu tài khoản thật; mất khi khởi động lại.
- Chỉ nút mô phỏng riêng mới chuyển tuần tự CHO_NGUOI_DI_CHO → DANG_DI_CHO → DANG_GIAO → DA_GIAO; có lịch sử giờ UTC+7, không chuyển tự động.
- DA_HUY chỉ được biểu diễn nếu có dữ liệu mẫu, không bổ sung quyền hủy/hoàn tiền/đặt lại/phân công. Thanh toán luôn chưa thanh toán, tách riêng trạng thái đơn.
- Phí/khung giờ/validator theo quy tắc demo đã chốt; API vẫn là đề xuất. Không triển khai giai đoạn 14 nếu chưa được giao.

## Quy tắc khiếu nại đã được Toàn xác nhận (giai đoạn 14)

- Chỉ đơn local đã giao trong phiên hiện tại; một khiếu nại/đơn, chưa giới hạn thời hạn sau giao.
- Nội dung 10–1.000 ký tự sau trim; 1–3 ảnh JPEG/PNG/WebP, tối đa 5 MiB/ảnh, từ thư viện. Không camera/chỉnh sửa ảnh.
- image_picker ghim đúng 1.2.3 đã được duyệt; không tự nâng Flutter/SDK, thêm package hay quyền truy cập rộng khác. Các dependency gián tiếp do pub giải quyết không phải API Backend đã tích hợp.
- Kiểm tra dữ liệu ảnh thật và giải mã, giữ byte bất biến trong bộ nhớ; xem trước/xem lớn/bỏ ảnh. Không upload, URL giả hoặc sửa/xóa ảnh gốc.
- Lưu thành công tạo DEMO-KN theo phiên, gắn đúng đơn, trạng thái MOI. Chỉ thông báo lưu mẫu, chưa gửi BQL/Backend.
- Lỗi hoặc hủy chọn giữ nội dung/ảnh. Bản nháp có xác nhận bỏ khi Back; khóa lúc lưu, chống trùng. Không sửa đơn/giỏ/thanh toán.
- Root sở hữu DemoComplaintController/DemoComplaintScope. Mất dữ liệu khi khởi động lại; retrieveLostData chỉ xử lý kết quả thất lạc, không khôi phục đơn hoặc tự gắn ảnh sang đơn khác.
- Chưa làm quyền xử lý/đóng khiếu nại của BQL, hoàn tiền hay tích hợp API thật. Các giai đoạn sau cần được giao riêng.

## Quy tắc 15.1 đã được Toàn xác nhận

- Giai đoạn này chỉ triển khai và kiểm thử bằng HTTP client giả; chưa được gọi API thật hoặc tự bật base URL.
- Main mặc định không có sessionFactory, không tạo HTTP client/khôi phục phiên. MockClient, domain và token fixture chỉ nằm trong test; không giả JWT hoặc login thành công trong luồng demo.
- Đăng ký trả email về đăng nhập, không tạo phiên. Chỉ customer hợp lệ mới mở phiên, sau khi lưu token thành công.
- /me dùng để xác minh token; 401 kết thúc phiên, mạng/timeout/500/403 giữ token và khóa luồng xác thực để thử lại.
- Login 401 là sai đăng nhập, không phải sự kiện hết phiên. Không đổi HTTP 500 thành lỗi nghiệp vụ chỉ bằng so khớp chuỗi thông báo.
- Ghi token lỗi không mở phiên; dọn token ghi một phần. Xóa token lỗi khóa phiên và chỉ cho thử lại đăng xuất, chưa báo hoàn tất.
- Vô hiệu response cũ sau logout/phiên mới/dispose; xếp hàng ghi/xóa token để không phục hồi token sau logout.
- Chỉ xóa dữ liệu riêng phiên API; không xóa demo. Không lưu mật khẩu/khóa server, không thêm refresh token hoặc quyền vận hành.
- http/shared_preferences được duyệt cho 15.1; không tự nâng SDK hoặc thêm package khác. Kết nối thật cần đầu vào Backend và chỉ dẫn tiếp theo; 15.2 đã được giao riêng bằng HTTP giả như bên dưới.

## Quy tắc 15.2 đã được Toàn xác nhận

- Chỉ MockClient trong test, chưa gọi API/ảnh mạng thật; main mặc định không tạo catalog HTTP. Giữ nguyên lối vào và toàn bộ dữ liệu demo.
- Giá VND nguyên, từ chối phần lẻ; không tự làm tròn. Một bản ghi sai schema/quan hệ làm lỗi cả lượt tải, không âm thầm bỏ bản ghi hoặc fallback mock.
- HTTP tìm kiếm chỉ submit khi Search; query Backend dùng marketId/stallId/search, luôn giữ marketId và chỉ bỏ stallId khi tìm toàn chợ. Envelope danh mục là data; UUID chỉ ở biên HTTP, không đổi ID demo. Demo local giữ tìm theo từng ký tự.
- Catalog HTTP cần phiên customer hợp lệ; client gắn với revision phiên, không dùng lại sau logout/phiên mới. 401 cũ không làm hết phiên mới; lỗi xóa token vẫn khóa API.
- Mốc hợp đồng HTTP hiện tại là backend@1871c14, dữ liệu đại diện tham khảo main@bc77f0c. Không trộn hai nhánh thành một bản deploy/schema thống nhất. 15.1 dùng đúng 401/403/409/429, lỗi 500 vẫn là server; response lỗi hiện không có code nghiệp vụ. 15.3 vẫn là nháp đề xuất; có API tạo/xem đơn trên backend nhưng chưa có quote/khung giờ/idempotency tương ứng.
- HTTP chỉ đọc: không thêm vào giỏ/checkout/đơn demo. Product cần Stall đúng chợ đã tải riêng; không tự gán approved vào JSON thiếu stall_status. Phân trang có Tải thêm/thử lại, reset trang 1 khi đổi phạm vi/tìm kiếm, bỏ response cũ và không tạo dòng trùng. Không tự nối HTTP vào main hoặc tiếp tục 15.3.
- Nơi tạo client sở hữu và đóng client; không tạo client/token fixture trong lib. URL/domain và token fixture chỉ đặt trong test.
- Đã duyệt kéo làm mới HTTP theo F8 cho chợ/khu vực/gian hàng/sản phẩm; không thêm vào demo. Giữ cache khi chờ/lỗi và báo SnackBar; thành công rỗng phải thay cache. Sản phẩm chỉ thay trang/metadata sau refresh thành công, giữ query đã submit, bỏ response tải thêm cũ và chặn gửi chồng. Đổi phạm vi/phiên hoặc dispose không được phục hồi dữ liệu cũ hoặc hiện SnackBar sai màn hình. 401 vẫn che cache theo quy tắc phiên.


## Quy tắc bản nháp checkout demo đã được Toàn duyệt

- Root giữ DemoCheckoutController/Scope trong bộ nhớ; Back khỏi checkout không xóa dữ liệu nhập dở, người nhận, khung giờ và báo phí còn hợp lệ. Không lưu disk/SharedPreferences hoặc gộp với nháp API 15.3.
- Giỏ cùng chợ thay đổi bỏ báo phí, giữ người nhận/giờ còn hợp lệ. Khi mở lại phải kiểm tra giờ và snapshot; giờ hết hạn thì bỏ giờ/báo phí, báo chọn lại.
- Đổi chợ hoặc tạo đơn local thành công bắt đầu generation giỏ mới, xóa nháp. Không save lại dữ liệu từ dispose hoặc response cũ để hồi sinh nháp phiên đã kết thúc. Phiên mới/controller mới không đọc bản nháp cũ.
- Dialog ghi chú phải giữ đủ vùng nhập khi bàn phím mở; không chỉ kiểm tra hết overflow. Back từ màn hình khung giờ không được tự khôi phục focus vào ô địa chỉ.
## NavigationBar demo đã được Toàn duyệt

- Giữ lối demo cũ, thêm “Trải nghiệm demo đầy đủ”; khung chỉ dùng Mock Data, không tạo phiên/token hoặc mở HTTP.
- Ba mục Đi chợ/Giỏ hàng/Đơn hàng dùng một selectedIndex và IndexedStack, cùng các controller root hiện có. Không tạo giỏ hoặc controller đơn riêng theo tab. Giữ vị trí cuộn; bấm lại tab hiện tại không reset.
- Chợ lấy từ CartController.market; hàm chọn chợ/xác nhận đổi chợ dùng chung với LoginPage. Không sửa quy tắc giỏ, checkout hoặc khiếu nại.
- Màn con dùng Navigator và che thanh dưới; Back ở Giỏ/Đơn về Đi chợ, Back ở Đi chợ hoặc Thoát demo về đăng nhập. Giữ dữ liệu trong phiên khi thoát/mở lại; không lưu disk, không giữ ngăn xếp màn con đã pop. Không thêm Drawer hoặc tài khoản demo giả.

## Điểm dừng hiện tại

Chuẩn bị commit phần hoàn thiện thành hai nhóm: 41 file model/service/state và test tầng dữ liệu, sau đó 46 file giao diện/điều hướng/test luồng và tài liệu. Nhóm đầu đã được kiểm tra trên bản sao HEAD không có nháp 15.3: 145 test đạt, analyze không có vấn đề. README không liệt kê nháp trong cây source bàn giao; cả năm file nháp chỉ giữ local, không stage/commit. Đã build/cài/chạy APK release demo trên emulator; build gặp lỗi incremental cache Kotlin khác ổ C:/D: nhưng cuối cùng exit 0. Chưa kiểm chứng API thật hoặc điện thoại thật; release hiện ký khóa debug. Không tự commit/push.

Bản sao sau khi thêm đủ nhóm 2 cũng đạt 320 test và analyze không có vấn đề, không chứa nháp 15.3. Theo yêu cầu của Toàn, đã commit đúng 41 file nhóm 1 thành 508b434 (`feat(flutter): chuẩn bị xác thực, danh mục và trạng thái demo`); 46 file nhóm 2 được stage để kiểm tra, chưa commit. Năm nháp vẫn chưa track và nguyên vẹn; chưa push. PLAN có danh sách đầy đủ; không git add cả client-flutter/ hoặc dùng git commit -a khiến trộn nhóm. Các bước commit/push tiếp theo chỉ làm khi Toàn yêu cầu. Kết quả 25 info của workspace có nháp không được diễn giải thành lỗi của phần source xuất để kiểm tra.

Cập nhật UX bàn phím: đã sửa đăng nhập/đăng ký/checkout tạm ẩn AppBar khi vùng còn lại dưới 180 dp lúc bàn phím mở, tự khôi phục khi đóng. Màn sản phẩm thu gọn header/kịch bản khi nhập, vẫn có nhãn mẫu/chỉ đọc và không đổi nghiệp vụ tìm kiếm. 320 test đạt, thêm 5 test đo con trỏ và vùng kết quả trên bàn phím; 8 file Dart vừa đổi không có lint. Đã chạy debug emulator-5554 ở 320 × 568 dp và kiểm tra đủ năm trường đăng ký, validator, ẩn/hiện, xoay, gửi demo và Back; tìm kiếm có dữ liệu/rỗng hiển thị trên bàn phím. Khôi phục cấu hình máy ảo sau kiểm tra. Working tree đầy đủ vẫn còn 25 info nháp 15.3; giữ nguyên cả năm file. Demo release đã được kiểm tra riêng; chưa gọi API thật hoặc nghiệm thu điện thoại thật, không commit/push.

Nền tảng giữ nguyên: AuthService/CatalogHttpClient bắt SocketException theo F8, main manifest có INTERNET; không tự retry hoặc sửa chính sách phiên. Demo NavigationBar F6 và quy tắc dữ liệu giữ nguyên; controller nghiệp vụ vẫn ở root, chợ lấy từ CartController. 15.1–15.2 theo backend 1871c14 với HTTP giả và dữ liệu đại diện main bc77f0c, có kéo làm mới HTTP F8. Giữ nguyên cả năm file nháp 15.3, không format/sửa hoặc đánh dấu hoàn thành. Chưa gọi API thật, chưa bật session/catalog từ main hoặc tiếp tục checkout. Các giai đoạn sau chờ được giao; không commit/push hoặc sửa Backend/Database.
