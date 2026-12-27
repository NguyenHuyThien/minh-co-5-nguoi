import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Thẻ bề mặt chuẩn Render UI: hỗ trợ cả thẻ tĩnh lẫn thẻ nhấn được (`onTap`).
class RenderSurfaceCard extends StatelessWidget {
  const RenderSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(RenderDesignTokens.spaceLg),
    this.backgroundColor = RenderDesignTokens.cardSurface,
    this.borderColor = RenderDesignTokens.cardBorder,
    this.borderWidth = 1,
    this.borderRadius = RenderDesignTokens.radiusCard,
    this.onTap,
    this.inkWellKey,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final double borderRadius;
  final VoidCallback? onTap;
  final Key? inkWellKey;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    if (onTap == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: radius,
          border: Border.all(color: borderColor, width: borderWidth),
        ),
        child: Padding(padding: padding, child: child),
      );
    }
    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: borderColor, width: borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: inkWellKey,
        onTap: onTap,
        splashColor: RenderDesignTokens.softGreenSurface,
        highlightColor: RenderDesignTokens.softCreamTint,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Nhãn trạng thái dạng pill có biểu tượng + viền + văn bản (không chỉ dựa vào màu).
class RenderStatusPill extends StatelessWidget {
  const RenderStatusPill({
    super.key,
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.borderColor,
    required this.foregroundColor,
    this.compact = false,
  });

  final String label;
  final IconData icon;
  final Color backgroundColor;
  final Color borderColor;
  final Color foregroundColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final textStyle =
        (compact
                ? Theme.of(context).textTheme.labelSmall
                : Theme.of(context).textTheme.labelMedium)
            ?.copyWith(
              color: foregroundColor,
              fontWeight: FontWeight.w600,
              height: 1.2,
            );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(RenderDesignTokens.radiusPill),
        border: Border.all(color: borderColor),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: compact ? 3 : 5,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 13 : 15, color: foregroundColor),
            const SizedBox(width: 5),
            Flexible(child: Text(label, style: textStyle, softWrap: true)),
          ],
        ),
      ),
    );
  }
}

/// Tiêu đề phân mục chuẩn kèm biểu tượng, phụ trợ bên phải và đường ngăn tùy chọn.
class RenderSectionHeader extends StatelessWidget {
  const RenderSectionHeader({
    super.key,
    required this.title,
    required this.icon,
    this.trailing,
    this.showDivider = true,
  });

  final String title;
  final IconData icon;
  final Widget? trailing;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(icon, size: 19, color: RenderDesignTokens.deepGreen),
            const SizedBox(width: RenderDesignTokens.spaceSm),
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: RenderDesignTokens.inkPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
        if (showDivider)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: RenderDesignTokens.spaceMd),
            child: Divider(
              height: 1,
              thickness: 1,
              color: RenderDesignTokens.hairlineDivider,
            ),
          ),
      ],
    );
  }
}

/// Banner thông tin/nhắc trạng thái dùng chung trên nền xanh dịu hoặc ngữ nghĩa tùy chỉnh.
class RenderInfoBanner extends StatelessWidget {
  const RenderInfoBanner({
    super.key,
    required this.message,
    this.icon = Icons.shopping_basket_outlined,
    this.trailingLabel,
    this.backgroundColor = RenderDesignTokens.softGreenSurface,
    this.borderColor = RenderDesignTokens.softGreenBorder,
    this.iconColor = RenderDesignTokens.deepGreen,
    this.textColor = RenderDesignTokens.deepGreenDark,
  });

  final String message;
  final IconData icon;
  final String? trailingLabel;
  final Color backgroundColor;
  final Color borderColor;
  final Color iconColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RenderSurfaceCard(
      backgroundColor: backgroundColor,
      borderColor: borderColor,
      borderRadius: RenderDesignTokens.radiusBanner,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(icon, size: 18, color: iconColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: textColor,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (trailingLabel != null) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 28),
              child: Text(
                trailingLabel!,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: iconColor,
                  fontWeight: FontWeight.w600,
                  fontFeatures: RenderDesignTokens.tabularFigures,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Thẻ trạng thái tập trung (rỗng, lỗi, khóa phiên hoặc đang tải) có thể tái dùng toàn app.
class RenderStatusStateView extends StatelessWidget {
  const RenderStatusStateView({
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RenderSurfaceCard(
      borderRadius: RenderDesignTokens.radiusHero,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: iconBackground,
              shape: BoxShape.circle,
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Icon(icon, size: 30, color: iconColor),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: RenderDesignTokens.inkPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: RenderDesignTokens.spaceSm),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: RenderDesignTokens.inkSecondary,
              height: 1.4,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}

/// Hiển thị SnackBar phản hồi khi kéo làm mới danh mục thất bại nhưng dữ liệu cũ còn giữ lại.
void showRenderRefreshErrorSnackBar(BuildContext context, String message) {
  final renderTheme = AppTheme.isRenderTheme(context);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: renderTheme
            ? Row(
                children: [
                  const Icon(
                    Icons.wifi_off_outlined,
                    size: 18,
                    color: RenderDesignTokens.snackBarActionLight,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(message)),
                ],
              )
            : Text(message),
      ),
    );
}
