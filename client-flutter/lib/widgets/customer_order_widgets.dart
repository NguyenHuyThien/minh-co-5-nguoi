import 'package:flutter/material.dart';

import '../models/api_order.dart';
import '../models/catalog_failure.dart';
import '../services/catalog_http_client.dart';
import '../theme/app_theme.dart';
import '../utils/render_delivery_slot.dart';
import 'render_ui_surfaces.dart';

/// Bảng màu xanh lá đậm và nền kem ấm, giữ nguyên tương thích mọi màn hình hiện tại
/// và đồng bộ 1-1 với [RenderDesignTokens].
abstract final class CustomerOrderPalette {
  static const creamBackground = RenderDesignTokens.creamBackground;
  static const cardSurface = RenderDesignTokens.cardSurface;
  static const softCreamTint = RenderDesignTokens.softCreamTint;
  static const cardBorder = RenderDesignTokens.cardBorder;
  static const hairlineDivider = RenderDesignTokens.hairlineDivider;

  static const deepGreen = RenderDesignTokens.deepGreen;
  static const deepGreenDark = RenderDesignTokens.deepGreenDark;
  static const softGreenSurface = RenderDesignTokens.softGreenSurface;
  static const softGreenBorder = RenderDesignTokens.softGreenBorder;

  static const inkPrimary = RenderDesignTokens.inkPrimary;
  static const inkSecondary = RenderDesignTokens.inkSecondary;

  static const errorSurface = RenderDesignTokens.errorSurface;
  static const errorBorder = RenderDesignTokens.errorBorder;
  static const errorForeground = RenderDesignTokens.errorForeground;

  static const tabularFigures = RenderDesignTokens.tabularFigures;
}

class OrderBadgeVisual {
  const OrderBadgeVisual({
    required this.label,
    required this.background,
    required this.border,
    required this.foreground,
    required this.icon,
  });

  final String label;
  final Color background;
  final Color border;
  final Color foreground;
  final IconData icon;
}

/// Định dạng tiền chính xác từ đơn vị nhỏ nhất (1/100 VND), không làm tròn.
String formatOrderMoneyMinor(int minorUnits) {
  final negative = minorUnits < 0;
  final absUnits = minorUnits.abs();
  final whole = absUnits ~/ 100;
  final fraction = absUnits % 100;

  final digits = whole.toString();
  final buffer = StringBuffer();
  if (negative) buffer.write('-');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  if (fraction != 0) {
    buffer.write(',');
    buffer.write(fraction.toString().padLeft(2, '0'));
  }
  buffer.write(' ₫');
  return buffer.toString();
}

/// Rút gọn mã UUID đơn hàng thành mã ngắn dễ đọc và phân biệt được cả đầu lẫn cuối.
String formatShortOrderCode(String id) {
  final compact = id.replaceAll('-', '').trim().toUpperCase();
  if (compact.isEmpty) return '#—';
  if (compact.length <= 8) return '#$compact';
  return '#${compact.substring(0, 4)}…${compact.substring(compact.length - 4)}';
}

/// Định dạng thời gian theo giờ Việt Nam (+07:00), ổn định giữa các múi giờ thiết bị.
String formatOrderDateTime(DateTime at, {bool showTimezone = false}) {
  final vn = at.toUtc().add(RenderDeliverySlot.vietnamOffset);
  String two(int value) => value.toString().padLeft(2, '0');
  final base =
      '${two(vn.day)}/${two(vn.month)}/${vn.year} ${two(vn.hour)}:${two(vn.minute)}';
  return showTimezone ? '$base (giờ Việt Nam)' : base;
}

/// Định dạng khung giờ giao cho Chi tiết đơn hàng theo giờ Việt Nam:
/// - `null`: giữ `'Chưa chọn khung giờ'`.
/// - Đúng mốc lịch chuẩn (`08`, `10`, `14` và phút, giây, mili, micro đều bằng `0`, kể cả đơn lịch sử):
///   hiển thị đủ ngày và khung 2 giờ (`dd/MM/yyyy · HH:mm–HH:mm (giờ Việt Nam)`).
/// - Ngoài lịch chuẩn: giữ định dạng giờ máy chủ (`dd/MM/yyyy HH:mm (giờ Việt Nam)`).
String formatOrderDeliverySlot(DateTime? deliverySlot) {
  if (deliverySlot == null) return 'Chưa chọn khung giờ';
  final matched = RenderDeliverySlot.tryFromServerTimestamp(deliverySlot);
  if (matched != null) return matched.windowLabelWithTimezone;
  return formatOrderDateTime(deliverySlot, showTimezone: true);
}

/// Bốn tab lọc đơn hàng khách hàng dựa trên trạng thái thực tế.
enum CustomerOrderTab {
  all('Tất cả'),
  inProgress('Chờ giao'),
  completed('Thành công'),
  cancelled('Đã hủy');

  const CustomerOrderTab(this.label);

  final String label;
}

/// Ánh xạ trạng thái đơn thực tế vào nhóm tab phù hợp.
/// Trạng thái chưa ánh xạ trả về `null` và vẫn hiển thị trong tab [CustomerOrderTab.all].
CustomerOrderTab? classifyOrderStatusTab(String rawStatus) {
  switch (rawStatus.trim().toLowerCase()) {
    case 'pending':
    case 'confirmed':
    case 'preparing':
    case 'ready':
    case 'shopping':
    case 'delivering':
      return CustomerOrderTab.inProgress;
    case 'delivered':
    case 'completed':
      return CustomerOrderTab.completed;
    case 'cancelled':
      return CustomerOrderTab.cancelled;
    default:
      return null;
  }
}

bool orderMatchesTab(ApiOrder order, CustomerOrderTab tab) {
  if (tab == CustomerOrderTab.all) return true;
  return classifyOrderStatusTab(order.status) == tab;
}

OrderBadgeVisual resolveOrderStatusVisual(String rawStatus) {
  final trimmed = rawStatus.trim();
  switch (trimmed.toLowerCase()) {
    case 'pending':
      return const OrderBadgeVisual(
        label: 'Chờ xác nhận',
        background: Color(0xFFFFF3DC),
        border: Color(0xFFF0D29C),
        foreground: Color(0xFF8A5200),
        icon: Icons.schedule_outlined,
      );
    case 'confirmed':
      return const OrderBadgeVisual(
        label: 'Đã xác nhận',
        background: Color(0xFFE3F2EE),
        border: Color(0xFFB0D8CE),
        foreground: Color(0xFF0F5E52),
        icon: Icons.verified_outlined,
      );
    case 'preparing':
      return const OrderBadgeVisual(
        label: 'Đang chuẩn bị',
        background: Color(0xFFFFF1D6),
        border: Color(0xFFEBC88A),
        foreground: Color(0xFF7D4E00),
        icon: Icons.kitchen_outlined,
      );
    case 'ready':
      return const OrderBadgeVisual(
        label: 'Sẵn sàng lấy hàng',
        background: Color(0xFFE7F3EB),
        border: Color(0xFFB4D9C2),
        foreground: Color(0xFF1D6040),
        icon: Icons.inventory_2_outlined,
      );
    case 'shopping':
      return const OrderBadgeVisual(
        label: 'Đang đi chợ',
        background: Color(0xFFE2F4E6),
        border: Color(0xFFA8D9B4),
        foreground: Color(0xFF175D34),
        icon: Icons.shopping_basket_outlined,
      );
    case 'delivering':
      return const OrderBadgeVisual(
        label: 'Đang giao hàng',
        background: Color(0xFFE4F0F8),
        border: Color(0xFFB3D2EA),
        foreground: Color(0xFF13507A),
        icon: Icons.local_shipping_outlined,
      );
    case 'delivered':
      return const OrderBadgeVisual(
        label: 'Đã giao',
        background: Color(0xFFDFF2E4),
        border: Color(0xFF9ACFA8),
        foreground: Color(0xFF14522E),
        icon: Icons.check_circle_outline,
      );
    case 'completed':
      return const OrderBadgeVisual(
        label: 'Hoàn thành',
        background: Color(0xFFDFF2E4),
        border: Color(0xFF9ACFA8),
        foreground: Color(0xFF14522E),
        icon: Icons.task_alt_outlined,
      );
    case 'cancelled':
      return const OrderBadgeVisual(
        label: 'Đã hủy',
        background: RenderDesignTokens.errorSurface,
        border: RenderDesignTokens.errorBorder,
        foreground: RenderDesignTokens.errorForeground,
        icon: Icons.cancel_outlined,
      );
    default:
      return OrderBadgeVisual(
        label: trimmed.isEmpty ? 'Chưa rõ' : trimmed,
        background: const Color(0xFFEEECE5),
        border: const Color(0xFFD6D1C4),
        foreground: const Color(0xFF4A4E47),
        icon: Icons.info_outline,
      );
  }
}

String formatPaymentMethodLabel(String rawMethod) =>
    rawMethod.trim().toLowerCase() == 'bank_transfer'
    ? 'Chuyển khoản QR'
    : 'Tiền mặt';

OrderBadgeVisual resolvePaymentMethodVisual(String rawMethod) {
  if (rawMethod.trim().toLowerCase() == 'bank_transfer') {
    return const OrderBadgeVisual(
      label: 'Chuyển khoản QR',
      background: Color(0xFFE4F0F8),
      border: Color(0xFFB3D2EA),
      foreground: Color(0xFF13507A),
      icon: Icons.qr_code_2_outlined,
    );
  }
  return const OrderBadgeVisual(
    label: 'Tiền mặt',
    background: Color(0xFFF6EFE2),
    border: Color(0xFFE2D3B8),
    foreground: Color(0xFF704B10),
    icon: Icons.payments_outlined,
  );
}

OrderBadgeVisual resolvePaymentStatusVisual(String rawStatus) {
  final trimmed = rawStatus.trim();
  switch (trimmed.toLowerCase()) {
    case 'pending':
      return const OrderBadgeVisual(
        label: 'Chờ thanh toán',
        background: Color(0xFFFFF3DC),
        border: Color(0xFFF0D29C),
        foreground: Color(0xFF8A5200),
        icon: Icons.payments_outlined,
      );
    case 'unpaid':
      return const OrderBadgeVisual(
        label: 'Chưa thanh toán',
        background: Color(0xFFF6EFE2),
        border: Color(0xFFE2D3B8),
        foreground: Color(0xFF704B10),
        icon: Icons.account_balance_wallet_outlined,
      );
    case 'paid':
      return const OrderBadgeVisual(
        label: 'Đã thanh toán',
        background: Color(0xFFE2F3E7),
        border: Color(0xFFA7D5B4),
        foreground: Color(0xFF155732),
        icon: Icons.check_circle_outline,
      );
    case 'failed':
      return const OrderBadgeVisual(
        label: 'Thanh toán thất bại',
        background: RenderDesignTokens.errorSurface,
        border: RenderDesignTokens.errorBorder,
        foreground: RenderDesignTokens.errorForeground,
        icon: Icons.error_outline,
      );
    case 'refunded':
      return const OrderBadgeVisual(
        label: 'Đã hoàn tiền',
        background: Color(0xFFECEFE9),
        border: Color(0xFFC9D1C5),
        foreground: Color(0xFF3E4E42),
        icon: Icons.replay_outlined,
      );
    default:
      return OrderBadgeVisual(
        label: trimmed.isEmpty ? 'Chưa rõ' : trimmed,
        background: const Color(0xFFEEECE5),
        border: const Color(0xFFD6D1C4),
        foreground: const Color(0xFF4A4E47),
        icon: Icons.info_outline,
      );
  }
}

// Chỉ giữ nội dung đã tải khi mất kết nối hoặc máy chủ tạm gián đoạn.
bool canKeepOrderData(Object error) =>
    error is CatalogFailure &&
    const {
      CatalogFailureKind.network,
      CatalogFailureKind.timeout,
      CatalogFailureKind.server,
    }.contains(error.kind);
bool isOrderSessionFailure(Object error) =>
    error is CatalogFailure &&
    (error.kind == CatalogFailureKind.unauthorized ||
        error.kind == CatalogFailureKind.staleSession);

String customerOrderErrorMessage(Object error, {required bool isDetail}) {
  if (error is CatalogFailure) {
    switch (error.kind) {
      case CatalogFailureKind.unauthorized:
        return 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';
      case CatalogFailureKind.staleSession:
        return 'Phiên đăng nhập đã thay đổi. Vui lòng quay lại và mở từ phiên hiện tại.';
      case CatalogFailureKind.forbidden:
        return isDetail
            ? 'Bạn không có quyền xem đơn hàng này.'
            : 'Bạn không có quyền xem danh sách đơn hàng này.';
      case CatalogFailureKind.notFound:
        return isDetail
            ? 'Không tìm thấy đơn hàng này.'
            : 'Không tìm thấy danh sách đơn hàng.';
      case CatalogFailureKind.timeout:
        return 'Tải đơn hàng quá thời gian chờ. Vui lòng thử lại.';
      case CatalogFailureKind.network:
        return 'Không kết nối được máy chủ đơn hàng. Vui lòng kiểm tra mạng.';
      case CatalogFailureKind.server:
        return 'Hệ thống đơn hàng đang gặp sự cố. Vui lòng thử lại sau.';
      case CatalogFailureKind.invalidResponse:
        return 'Dữ liệu đơn hàng chưa hợp lệ. Vui lòng thử lại sau.';
      case CatalogFailureKind.scopeMismatch:
        return 'Dữ liệu đơn hàng không thuộc tài khoản hoặc phạm vi đang xem.';
      case CatalogFailureKind.configuration:
      case CatalogFailureKind.unavailable:
        break;
    }
  }
  return isDetail
      ? 'Không tải được chi tiết đơn hàng. Vui lòng thử lại.'
      : 'Không tải được danh sách đơn hàng. Vui lòng thử lại.';
}

AppBar buildCustomerOrderAppBar(String title, {List<Widget>? actions}) =>
    AppBar(
      title: Text(
        title,
        style: const TextStyle(
          color: RenderDesignTokens.inkPrimary,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),
      actions: actions,
      backgroundColor: RenderDesignTokens.creamBackground,
      foregroundColor: RenderDesignTokens.inkPrimary,
      iconTheme: const IconThemeData(color: RenderDesignTokens.inkPrimary),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(
          height: 1,
          thickness: 1,
          color: RenderDesignTokens.hairlineDivider,
        ),
      ),
    );

/// Ranh giới phiên đăng nhập cho màn hình đơn hàng: lập tức che dữ liệu cũ khi mất phiên.
class CustomerOrderAccessBoundary extends StatelessWidget {
  const CustomerOrderAccessBoundary({
    super.key,
    required this.transport,
    required this.blocked,
    required this.title,
    required this.child,
  });

  final CatalogHttpClient transport;
  final bool blocked;
  final String title;
  final Widget child;

  Widget _buildBlocked(BuildContext context) => Scaffold(
    backgroundColor: RenderDesignTokens.creamBackground,
    appBar: buildCustomerOrderAppBar(title),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: CustomerOrderStateView(
              key: const ValueKey('customer_order_session_blocked'),
              icon: Icons.lock_outline_rounded,
              iconBackground: RenderDesignTokens.softCreamTint,
              iconColor: RenderDesignTokens.deepGreen,
              title: 'Phiên đăng nhập không còn hiệu lực',
              message:
                  'Thông tin đơn hàng đã được ẩn để bảo vệ tài khoản. Vui lòng quay lại và mở từ phiên khách hàng hiện tại.',
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: transport.session,
      builder: (context, _) =>
          (!blocked && transport.hasAccess) ? child : _buildBlocked(context),
    );
  }
}

class CustomerOrderPillBadge extends StatelessWidget {
  const CustomerOrderPillBadge({
    super.key,
    required this.visual,
    this.compact = false,
  });

  final OrderBadgeVisual visual;
  final bool compact;

  @override
  Widget build(BuildContext context) => RenderStatusPill(
    label: visual.label,
    icon: visual.icon,
    backgroundColor: visual.background,
    borderColor: visual.border,
    foregroundColor: visual.foreground,
    compact: compact,
  );
}

class CustomerOrderReadOnlyBanner extends StatelessWidget {
  const CustomerOrderReadOnlyBanner({
    super.key,
    required this.message,
    this.trailingLabel,
  });

  final String message;
  final String? trailingLabel;

  @override
  Widget build(BuildContext context) =>
      RenderInfoBanner(message: message, trailingLabel: trailingLabel);
}

class CustomerOrderStateView extends StatelessWidget {
  const CustomerOrderStateView({
    super.key,
    required this.icon,
    required this.iconBackground,
    required this.iconColor,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => RenderStatusStateView(
    icon: icon,
    iconBackground: iconBackground,
    iconColor: iconColor,
    title: title,
    message: message,
    action: action,
  );
}

class CustomerOrderCard extends StatelessWidget {
  const CustomerOrderCard({
    super.key,
    required this.order,
    required this.onTap,
    this.highlighted = false,
  });

  final ApiOrder order;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusVisual = resolveOrderStatusVisual(order.status);
    final paymentVisual = resolvePaymentStatusVisual(order.paymentStatus);
    final shortCode = formatShortOrderCode(order.id);

    return RenderSurfaceCard(
      backgroundColor: highlighted
          ? RenderDesignTokens.softGreenSurface
          : RenderDesignTokens.cardSurface,
      borderColor: highlighted
          ? RenderDesignTokens.deepGreen
          : RenderDesignTokens.cardBorder,
      borderWidth: highlighted ? 1.8 : 1,
      borderRadius: RenderDesignTokens.radiusCard,
      onTap: onTap,
      inkWellKey: ValueKey('customer_order_${order.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: RenderDesignTokens.softCreamTint,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: RenderDesignTokens.cardBorder),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      shortCode,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: RenderDesignTokens.deepGreenDark,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                        fontFeatures: RenderDesignTokens.tabularFigures,
                      ),
                    ),
                  ),
                ),
                CustomerOrderPillBadge(visual: statusVisual),
              ],
            ),
          ),
          if (highlighted) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: DecoratedBox(
                key: ValueKey('highlighted_order_badge_${order.id}'),
                decoration: BoxDecoration(
                  color: RenderDesignTokens.deepGreen,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: Text(
                    'Đơn vừa đặt',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.storefront_outlined,
                  size: 18,
                  color: RenderDesignTokens.deepGreen,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  order.marketName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: RenderDesignTokens.inkPrimary,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.schedule_outlined,
                    size: 15,
                    color: RenderDesignTokens.inkSecondary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      formatOrderDateTime(order.createdAt),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkSecondary,
                        fontFeatures: RenderDesignTokens.tabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
              if (order.itemCount != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.shopping_bag_outlined,
                      size: 15,
                      color: RenderDesignTokens.inkSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${order.itemCount} món',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkSecondary,
                        fontWeight: FontWeight.w500,
                        fontFeatures: RenderDesignTokens.tabularFigures,
                      ),
                    ),
                  ],
                ),
              CustomerOrderPillBadge(visual: paymentVisual, compact: true),
            ],
          ),
          if (order.deliverySlot != null) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.local_shipping_outlined,
                    size: 15,
                    color: RenderDesignTokens.deepGreen,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Giao: ${formatOrderDeliverySlot(order.deliverySlot)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: RenderDesignTokens.inkPrimary,
                      fontFeatures: RenderDesignTokens.tabularFigures,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (order.deliveryAddress.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.location_on_outlined,
                    size: 15,
                    color: RenderDesignTokens.inkSecondary,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    order.deliveryAddress,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: RenderDesignTokens.inkSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(
              height: 1,
              thickness: 1,
              color: RenderDesignTokens.hairlineDivider,
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Tổng cộng',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        formatOrderMoneyMinor(order.totalMinor),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: RenderDesignTokens.deepGreen,
                          fontWeight: FontWeight.w800,
                          fontFeatures: RenderDesignTokens.tabularFigures,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: RenderDesignTokens.deepGreen,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CustomerOrderSectionCard extends StatelessWidget {
  const CustomerOrderSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => RenderSurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RenderSectionHeader(title: title, icon: icon, trailing: trailing),
        child,
      ],
    ),
  );
}

class CustomerOrderInfoRow extends StatelessWidget {
  const CustomerOrderInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.tabular = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: RenderDesignTokens.inkSecondary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: RenderDesignTokens.inkPrimary,
                    height: 1.35,
                    fontFeatures: tabular
                        ? RenderDesignTokens.tabularFigures
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CustomerOrderMoneyRow extends StatelessWidget {
  const CustomerOrderMoneyRow({
    super.key,
    required this.label,
    required this.amountText,
    this.emphasize = false,
  });

  final String label;
  final String amountText;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            label,
            style:
                (emphasize
                        ? theme.textTheme.titleSmall
                        : theme.textTheme.bodyMedium)
                    ?.copyWith(
                      color: emphasize
                          ? RenderDesignTokens.inkPrimary
                          : RenderDesignTokens.inkSecondary,
                      fontWeight: emphasize ? FontWeight.w700 : FontWeight.w500,
                    ),
          ),
          Text(
            amountText,
            style:
                (emphasize
                        ? theme.textTheme.titleLarge
                        : theme.textTheme.bodyMedium)
                    ?.copyWith(
                      color: emphasize
                          ? RenderDesignTokens.deepGreen
                          : RenderDesignTokens.inkPrimary,
                      fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
                      fontFeatures: RenderDesignTokens.tabularFigures,
                    ),
          ),
        ],
      ),
    );
  }
}
