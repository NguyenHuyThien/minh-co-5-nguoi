import 'dart:async';

import 'package:flutter/material.dart';

import '../models/auth_user.dart';
import '../services/catalog_http_client.dart';
import '../state/cart_scope.dart';
import '../state/recently_viewed_controller.dart';
import '../state/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/render_ui_surfaces.dart';

/// Tab Cá nhân của khách hàng: hiển thị các trường hồ sơ thực từ phiên hiện có,
/// tùy chọn cục bộ trong phiên, hướng dẫn sử dụng hiện hành và xác thực/đăng xuất.
class RenderProfileTab extends StatefulWidget {
  const RenderProfileTab({
    super.key,
    required this.user,
    required this.session,
    required this.transport,
    required this.busy,
    this.onOpenOrders,
  });

  final AuthUser user;
  final SessionController session;
  final CatalogHttpClient transport;
  final bool busy;
  final VoidCallback? onOpenOrders;

  @override
  State<RenderProfileTab> createState() => _RenderProfileTabState();
}

class _RenderProfileTabState extends State<RenderProfileTab> {
  bool _rechecking = false;
  bool _confirmingLogout = false;

  String _roleLabel(String role) => switch (role) {
    'shopper' => 'Tài khoản người đi chợ hộ',
    'merchant' => 'Tài khoản tiểu thương',
    _ => 'Tài khoản khách hàng',
  };

  String _initials(String fullName) {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return switch (widget.user.role) {
        'shopper' => 'DC',
        'merchant' => 'TT',
        _ => 'KH',
      };
    }
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _recheckSession() async {
    if (_rechecking ||
        _confirmingLogout ||
        widget.busy ||
        widget.session.busy) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    final session = widget.session;
    setState(() => _rechecking = true);
    try {
      await session.restoreSession();
      if (session.status == SessionStatus.signedIn &&
          session.failure == null &&
          messenger != null &&
          messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Phiên đăng nhập đang hoạt động.')),
          );
      }
    } finally {
      if (mounted) setState(() => _rechecking = false);
    }
  }

  Future<void> _confirmLogout() async {
    if (_confirmingLogout ||
        _rechecking ||
        widget.busy ||
        widget.session.busy) {
      return;
    }
    setState(() => _confirmingLogout = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Row(
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: RenderDesignTokens.errorSurface,
                  shape: BoxShape.circle,
                ),
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(
                    Icons.logout_rounded,
                    size: 20,
                    color: RenderDesignTokens.errorForeground,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(child: Text('Đăng xuất tài khoản?')),
            ],
          ),
          content: Text(
            widget.user.role == 'customer'
                ? 'Giỏ hàng tạm, lịch sử đã xem và tùy chọn trong phiên hiện tại sẽ được xóa khi bạn đăng xuất.'
                : 'Phiên đăng nhập trên thiết bị này sẽ được xóa khi bạn đăng xuất.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              key: const ValueKey('confirm_session_logout'),
              style: FilledButton.styleFrom(
                backgroundColor: RenderDesignTokens.errorForeground,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Đăng xuất'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || widget.session.busy) return;
      unawaited(widget.session.logout());
    } finally {
      if (mounted) setState(() => _confirmingLogout = false);
    }
  }

  Widget _buildInfoRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    bool tabular = false,
  }) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: RenderDesignTokens.deepGreen),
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
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: RenderDesignTokens.inkPrimary,
                  fontFeatures: tabular
                      ? RenderDesignTokens.tabularFigures
                      : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHelpRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String description,
  }) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: RenderDesignTokens.deepGreen),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: RenderDesignTokens.inkPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = widget.user;
    final phone = user.phone?.trim();
    final isActive = user.status?.trim().toLowerCase() == 'active';
    final busy = widget.busy || _rechecking || _confirmingLogout;
    final cart = CartScope.maybeOfTransport(context, widget.transport);
    final recentlyViewed = RecentlyViewedScope.maybeOfTransport(
      context,
      widget.transport,
    );

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: RenderDesignTokens.maxContentWidth,
          ),
          child: SingleChildScrollView(
            key: const PageStorageKey('render_profile_tab_scroll'),
            padding: const EdgeInsets.fromLTRB(
              RenderDesignTokens.spaceLg,
              RenderDesignTokens.spaceMd,
              RenderDesignTokens.spaceLg,
              RenderDesignTokens.spaceXxl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RenderSurfaceCard(
                  borderColor: RenderDesignTokens.softGreenBorder,
                  borderRadius: RenderDesignTokens.radiusHero,
                  padding: const EdgeInsets.all(RenderDesignTokens.spaceLg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: RenderDesignTokens.softGreenSurface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: RenderDesignTokens.softGreenBorder,
                              ),
                            ),
                            child: SizedBox(
                              width: 52,
                              height: 52,
                              child: Center(
                                child: Text(
                                  _initials(user.fullName),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: RenderDesignTokens.deepGreen,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: RenderDesignTokens.spaceMd),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.fullName,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: RenderDesignTokens.inkPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    RenderStatusPill(
                                      label: _roleLabel(user.role),
                                      icon: Icons.verified_user_outlined,
                                      backgroundColor:
                                          RenderDesignTokens.softGreenSurface,
                                      borderColor:
                                          RenderDesignTokens.softGreenBorder,
                                      foregroundColor:
                                          RenderDesignTokens.deepGreen,
                                      compact: true,
                                    ),
                                    if (isActive)
                                      const RenderStatusPill(
                                        label: 'Đang hoạt động',
                                        icon: Icons.check_circle_outline,
                                        backgroundColor:
                                            RenderDesignTokens.softCreamTint,
                                        borderColor:
                                            RenderDesignTokens.cardBorder,
                                        foregroundColor:
                                            RenderDesignTokens.deepGreenDark,
                                        compact: true,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: RenderDesignTokens.spaceMd,
                        ),
                        child: Divider(
                          height: 1,
                          color: RenderDesignTokens.hairlineDivider,
                        ),
                      ),
                      _buildInfoRow(
                        context,
                        icon: Icons.email_outlined,
                        label: 'Email',
                        value: user.email,
                      ),
                      const SizedBox(height: RenderDesignTokens.spaceMd),
                      _buildInfoRow(
                        context,
                        icon: Icons.phone_outlined,
                        label: 'Số điện thoại',
                        value: (phone != null && phone.isNotEmpty)
                            ? phone
                            : 'Chưa cập nhật',
                        tabular: phone != null && phone.isNotEmpty,
                      ),
                    ],
                  ),
                ),
                if (cart != null) ...[
                  const SizedBox(height: RenderDesignTokens.spaceMd),
                  RenderSurfaceCard(
                    key: const ValueKey('profile_local_preferences_card'),
                    padding: const EdgeInsets.all(RenderDesignTokens.spaceLg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const RenderSectionHeader(
                          title: 'Tùy chọn phiên hiện tại',
                          icon: Icons.tune_rounded,
                          showDivider: false,
                        ),
                        const SizedBox(height: 6),
                        SwitchListTile(
                          key: const ValueKey('profile_confirm_delete_toggle'),
                          contentPadding: EdgeInsets.zero,
                          value: !cart.skipSingleDeleteConfirm,
                          onChanged: (askConfirm) =>
                              cart.setSkipSingleDeleteConfirm(!askConfirm),
                          title: Text(
                            'Hỏi xác nhận khi giảm món về 0',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: RenderDesignTokens.inkPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'Chỉ áp dụng cho phiên hiện tại và tự đặt lại khi đăng xuất hoặc đóng ứng dụng.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: RenderDesignTokens.inkSecondary,
                            ),
                          ),
                        ),
                        if (recentlyViewed != null &&
                            recentlyViewed.totalCount > 0) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: RenderDesignTokens.spaceSm,
                            ),
                            child: Divider(
                              height: 1,
                              color: RenderDesignTokens.hairlineDivider,
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey(
                              'profile_clear_recently_viewed',
                            ),
                            onPressed: () {
                              recentlyViewed.clear();
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Đã xóa lịch sử sản phẩm đã xem.',
                                    ),
                                  ),
                                );
                            },
                            icon: const Icon(Icons.history_toggle_off_rounded),
                            label: Text(
                              'Xóa lịch sử đã xem (${recentlyViewed.totalCount})',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: RenderDesignTokens.spaceMd),
                RenderSurfaceCard(
                  key: const ValueKey('profile_help_card'),
                  padding: const EdgeInsets.all(RenderDesignTokens.spaceLg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const RenderSectionHeader(
                        title: 'Hướng dẫn & hỗ trợ',
                        icon: Icons.help_outline_rounded,
                        showDivider: false,
                      ),
                      const SizedBox(height: 10),
                      if (user.role == 'shopper') ...[
                        _buildHelpRow(
                          context,
                          icon: Icons.assignment_turned_in_outlined,
                          title: 'Nhận và đi chợ cho đơn được gán',
                          description:
                              'Mở mục Đơn được gán để xem danh sách đơn của bạn. Khi đơn ở trạng thái Sẵn sàng lấy hàng, bạn có thể bắt đầu đi chợ.',
                        ),
                        const SizedBox(height: 10),
                        _buildHelpRow(
                          context,
                          icon: Icons.local_shipping_outlined,
                          title: 'Cập nhật tiến độ giao hàng',
                          description:
                              'Trong Chi tiết đơn, cập nhật tuần tự các bước Đang đi chợ → Đang giao → Đã giao theo đúng trạng thái máy chủ cho phép.',
                        ),
                      ] else if (user.role == 'merchant') ...[
                        _buildHelpRow(
                          context,
                          icon: Icons.storefront_outlined,
                          title: 'Gửi hồ sơ mở sạp',
                          description:
                              'Chọn chợ, khu vực và điền thông tin gian hàng dự kiến để gửi hồ sơ. Ban quản lý sẽ kiểm duyệt và gán vị trí sạp trống khi duyệt.',
                        ),
                        const SizedBox(height: 10),
                        _buildHelpRow(
                          context,
                          icon: Icons.fact_check_outlined,
                          title: 'Theo dõi kết quả xét duyệt',
                          description:
                              'Mở mục Hồ sơ của tôi để xem trạng thái Chờ duyệt, Đã duyệt (kèm mã sạp nếu đã gán) hoặc Từ chối cùng lý do từ Ban quản lý.',
                        ),
                      ] else ...[
                        _buildHelpRow(
                          context,
                          icon: Icons.location_on_outlined,
                          title: 'Địa chỉ & khung giờ giao',
                          description:
                              'Chọn chợ tại Trang chủ, thêm sản phẩm vào giỏ rồi nhập địa chỉ và chọn khung giờ giao theo giờ Việt Nam ở bước Xác nhận đặt đơn.',
                        ),
                        const SizedBox(height: 10),
                        _buildHelpRow(
                          context,
                          icon: Icons.receipt_long_outlined,
                          title: 'Theo dõi đơn & khiếu nại',
                          description:
                              'Xem trạng thái và lịch sử xử lý tại tab Đơn hàng. Với đơn đã giao, bạn có thể mở mục Khiếu nại ngay trong Chi tiết đơn.',
                        ),
                      ],
                      if (widget.onOpenOrders != null) ...[
                        const SizedBox(height: RenderDesignTokens.spaceMd),
                        OutlinedButton.icon(
                          key: const ValueKey('profile_open_orders'),
                          onPressed: busy ? null : widget.onOpenOrders,
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: Text(
                            user.role == 'shopper'
                                ? 'Mở Đơn được gán'
                                : user.role == 'merchant'
                                ? 'Mở Hồ sơ của tôi'
                                : 'Mở Đơn hàng của tôi',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: RenderDesignTokens.spaceMd),
                RenderSurfaceCard(
                  padding: const EdgeInsets.all(RenderDesignTokens.spaceLg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const RenderSectionHeader(
                        title: 'Phiên đăng nhập',
                        icon: Icons.shield_outlined,
                        showDivider: false,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Xác minh lại trạng thái đăng nhập hoặc thoát khỏi tài khoản trên thiết bị này.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: RenderDesignTokens.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: RenderDesignTokens.spaceMd),
                      OutlinedButton.icon(
                        key: const ValueKey('session_recheck'),
                        onPressed: busy ? null : _recheckSession,
                        icon: const Icon(Icons.verified_user_outlined),
                        label: Text(
                          _rechecking
                              ? 'Đang kiểm tra phiên…'
                              : 'Kiểm tra lại phiên',
                        ),
                      ),
                      const SizedBox(height: RenderDesignTokens.spaceSm),
                      OutlinedButton.icon(
                        key: const ValueKey('session_logout'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: RenderDesignTokens.errorForeground,
                          backgroundColor: RenderDesignTokens.errorSurface,
                          side: const BorderSide(
                            color: RenderDesignTokens.errorBorder,
                          ),
                        ),
                        onPressed: busy ? null : _confirmLogout,
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Đăng xuất'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
