import '../models/api_order.dart';
import '../models/auth_user.dart';

/// Kết quả kiểm tra điều kiện mở màn soạn khiếu nại cho một đơn hàng Render.
class RenderComplaintEligibility {
  const RenderComplaintEligibility._({required this.eligible, this.reason});

  const RenderComplaintEligibility.allowed() : this._(eligible: true);

  const RenderComplaintEligibility.denied(String reason)
    : this._(eligible: false, reason: reason);

  final bool eligible;
  final String? reason;
}

/// Quy tắc kiểm tra độc lập phía client cho biểu mẫu khiếu nại kèm ảnh trên Render UI.
/// Đối chiếu `database/schema.sql` (`title VARCHAR(200) NOT NULL`, `content TEXT NOT NULL`,
/// ràng buộc `(order_id, customer_id)`) và quy tắc ảnh đã chốt (1–3 ảnh JPEG/PNG/WebP ≤ 5 MiB).
abstract final class RenderComplaintRules {
  static const int maxTitleLength = 200;
  static const int minContentLength = 10;
  static const int maxContentLength = 1000;
  static const int minPhotos = 1;
  static const int maxPhotos = 3;

  /// Các trạng thái đơn đã giao theo `database/migrations/003_orders.sql` và `database/schema.sql`.
  static const Set<String> eligibleOrderStatuses = {'delivered', 'completed'};

  static RenderComplaintEligibility evaluateEligibility({
    required ApiOrder order,
    required AuthUser? currentUser,
  }) {
    if (currentUser == null) {
      return const RenderComplaintEligibility.denied(
        'Phiên đăng nhập không còn hiệu lực để soạn khiếu nại.',
      );
    }
    if (currentUser.role != 'customer') {
      return const RenderComplaintEligibility.denied(
        'Chỉ tài khoản khách hàng mới được tạo khiếu nại cho đơn hàng.',
      );
    }
    if (currentUser.status != null && currentUser.status != 'active') {
      return const RenderComplaintEligibility.denied(
        'Tài khoản khách hàng chưa ở trạng thái hoạt động.',
      );
    }
    if (order.customerId != currentUser.id) {
      return const RenderComplaintEligibility.denied(
        'Đơn hàng không thuộc tài khoản khách hàng hiện tại.',
      );
    }
    final normalizedStatus = order.status.trim().toLowerCase();
    if (normalizedStatus == 'cancelled') {
      return const RenderComplaintEligibility.denied(
        'Đơn hàng đã hủy không áp dụng tạo khiếu nại giao hàng.',
      );
    }
    if (!eligibleOrderStatuses.contains(normalizedStatus)) {
      return const RenderComplaintEligibility.denied(
        'Chỉ hỗ trợ khiếu nại sau khi đơn hàng đã giao hoặc hoàn thành.',
      );
    }
    return const RenderComplaintEligibility.allowed();
  }

  static String? validateTitle(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Vui lòng nhập tiêu đề khiếu nại (tối đa 200 ký tự).';
    }
    if (trimmed.runes.length > maxTitleLength) {
      return 'Tiêu đề khiếu nại tối đa 200 ký tự.';
    }
    return null;
  }

  static String? validateContent(String? value) {
    final length = (value ?? '').trim().runes.length;
    if (length < minContentLength || length > maxContentLength) {
      return 'Nội dung cần từ 10 đến 1.000 ký tự sau khi bỏ khoảng trắng đầu/cuối.';
    }
    return null;
  }

  static String? validatePhotoCount(int count) {
    if (count < minPhotos || count > maxPhotos) {
      return 'Vui lòng chọn từ 1 đến 3 ảnh minh chứng.';
    }
    return null;
  }
}
