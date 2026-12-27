import 'package:flutter/material.dart';

/// Hệ token thiết kế chung cho giao diện Render UI (chợ truyền thống hiện đại):
/// nền kem ấm, thẻ trắng viền mảnh, xanh lá đậm rõ thứ bậc và số liệu thẳng cột.
abstract final class RenderDesignTokens {
  // Màu bề mặt & đường viền
  static const creamBackground = Color(0xFFFBF8F1);
  static const cardSurface = Color(0xFFFFFFFF);
  static const softCreamTint = Color(0xFFF3EFE4);
  static const cardBorder = Color(0xFFE4DFD1);
  static const hairlineDivider = Color(0xFFEDE8DC);

  // Màu thương hiệu & điểm nhấn
  static const deepGreen = Color(0xFF1B5E3A);
  static const deepGreenDark = Color(0xFF13452A);
  static const softGreenSurface = Color(0xFFE7F3EB);
  static const softGreenBorder = Color(0xFFBBDAC6);

  // Màu chữ (đạt tương phản WCAG AA trên nền kem & nền trắng)
  static const inkPrimary = Color(0xFF1D2A22);
  static const inkSecondary = Color(0xFF536358);

  // Màu ngữ nghĩa trạng thái
  static const errorSurface = Color(0xFFFCEAE8);
  static const errorBorder = Color(0xFFF0BCB6);
  static const errorForeground = Color(0xFF9E2A22);

  static const warningSurface = Color(0xFFFFF3DC);
  static const warningBorder = Color(0xFFF0D29C);
  static const warningForeground = Color(0xFF8A5200);

  static const infoSurface = Color(0xFFE4F0F8);
  static const infoBorder = Color(0xFFB3D2EA);
  static const infoForeground = Color(0xFF13507A);

  static const snackBarActionLight = Color(0xFF9EE6BA);

  // Nhịp khoảng cách chuẩn (lưới 4 dp)
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 12;
  static const double spaceLg = 16;
  static const double spaceXl = 20;
  static const double spaceXxl = 24;

  // Bo góc chuẩn
  static const double radiusSm = 8;
  static const double radiusControl = 12;
  static const double radiusBanner = 14;
  static const double radiusCard = 16;
  static const double radiusDialog = 18;
  static const double radiusHero = 20;
  static const double radiusPill = 999;

  // Ràng buộc bố cục & khả năng tiếp cận (a11y)
  static const double maxContentWidth = 760;
  static const double maxAuthCardWidth = 460;
  static const double minTouchTarget = 48;

  // Số liệu căn thẳng cột cho giá VND, khoảng cách, khung giờ và mã đơn
  static const tabularFigures = [FontFeature.tabularFigures()];
}

class _RenderThemeMarker extends ThemeExtension<_RenderThemeMarker> {
  const _RenderThemeMarker();

  @override
  _RenderThemeMarker copyWith() => this;

  @override
  _RenderThemeMarker lerp(
    ThemeExtension<_RenderThemeMarker>? other,
    double t,
  ) => this;
}

/// Cấu hình Material 3 tập trung cho ứng dụng:
/// - [AppTheme.render] áp dụng cho entry thật `buildRenderUi` (`renderMode == true`),
///   gắn dấu [_RenderThemeMarker] để kích hoạt các khối giao diện chỉ dành cho Render UI.
/// - [AppTheme.demo] đồng bộ nền kem/thẻ/kiểu chữ sạch từ Nhóm 0 cho luồng Demo và 15.2
///   nhưng không gắn [_RenderThemeMarker] để giữ tách biệt tuyệt đối hành vi Demo/15.2.
abstract final class AppTheme {
  static bool isRenderTheme(BuildContext context) =>
      Theme.of(context).extension<_RenderThemeMarker>() != null;

  static ThemeData demo() => _buildTheme(renderMarker: false);

  static ThemeData render() => _buildTheme(renderMarker: true);

  static ThemeData _buildTheme({required bool renderMarker}) {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: RenderDesignTokens.deepGreen,
      brightness: Brightness.light,
    );
    final colorScheme = baseScheme.copyWith(
      primary: RenderDesignTokens.deepGreen,
      onPrimary: Colors.white,
      primaryContainer: RenderDesignTokens.softGreenSurface,
      onPrimaryContainer: RenderDesignTokens.deepGreenDark,
      secondary: RenderDesignTokens.deepGreenDark,
      onSecondary: Colors.white,
      secondaryContainer: RenderDesignTokens.softCreamTint,
      onSecondaryContainer: RenderDesignTokens.inkPrimary,
      surface: RenderDesignTokens.creamBackground,
      surfaceContainerLowest: RenderDesignTokens.cardSurface,
      surfaceContainerLow: RenderDesignTokens.softCreamTint,
      onSurface: RenderDesignTokens.inkPrimary,
      onSurfaceVariant: RenderDesignTokens.inkSecondary,
      outline: RenderDesignTokens.cardBorder,
      outlineVariant: RenderDesignTokens.hairlineDivider,
      error: RenderDesignTokens.errorForeground,
      onError: Colors.white,
      errorContainer: RenderDesignTokens.errorSurface,
      onErrorContainer: RenderDesignTokens.errorForeground,
    );

    final baseText = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
    ).textTheme;
    final textTheme = baseText.copyWith(
      headlineSmall: baseText.headlineSmall?.copyWith(
        color: RenderDesignTokens.inkPrimary,
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        color: RenderDesignTokens.inkPrimary,
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        color: RenderDesignTokens.inkPrimary,
        fontWeight: FontWeight.w700,
        height: 1.3,
      ),
      titleSmall: baseText.titleSmall?.copyWith(
        color: RenderDesignTokens.inkPrimary,
        fontWeight: FontWeight.w700,
        height: 1.3,
      ),
      bodyLarge: baseText.bodyLarge?.copyWith(
        color: RenderDesignTokens.inkPrimary,
        height: 1.4,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(
        color: RenderDesignTokens.inkPrimary,
        height: 1.4,
      ),
      bodySmall: baseText.bodySmall?.copyWith(
        color: RenderDesignTokens.inkSecondary,
        height: 1.35,
      ),
      labelLarge: baseText.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      labelMedium: baseText.labelMedium?.copyWith(fontWeight: FontWeight.w600),
    );

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RenderDesignTokens.radiusControl),
    );

    OutlineInputBorder inputBorder(Color color, {double width = 1}) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(RenderDesignTokens.radiusControl),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: RenderDesignTokens.creamBackground,
      textTheme: renderMarker ? textTheme : null,
      appBarTheme: AppBarTheme(
        backgroundColor: RenderDesignTokens.creamBackground,
        foregroundColor: RenderDesignTokens.inkPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        iconTheme: const IconThemeData(color: RenderDesignTokens.inkPrimary),
      ),
      cardTheme: CardThemeData(
        color: RenderDesignTokens.cardSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RenderDesignTokens.radiusCard),
          side: const BorderSide(color: RenderDesignTokens.cardBorder),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: RenderDesignTokens.deepGreen,
          foregroundColor: Colors.white,
          minimumSize: renderMarker
              ? const Size(
                  RenderDesignTokens.minTouchTarget,
                  RenderDesignTokens.minTouchTarget,
                )
              : null,
          shape: controlShape,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: RenderDesignTokens.deepGreen,
          side: const BorderSide(color: RenderDesignTokens.softGreenBorder),
          minimumSize: renderMarker
              ? const Size(
                  RenderDesignTokens.minTouchTarget,
                  RenderDesignTokens.minTouchTarget,
                )
              : null,
          shape: controlShape,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: RenderDesignTokens.deepGreen,
          minimumSize: renderMarker
              ? const Size(RenderDesignTokens.minTouchTarget, 44)
              : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: renderMarker
          ? IconButtonThemeData(
              style: IconButton.styleFrom(
                minimumSize: const Size(
                  RenderDesignTokens.minTouchTarget,
                  RenderDesignTokens.minTouchTarget,
                ),
              ),
            )
          : null,
      inputDecorationTheme: renderMarker
          ? InputDecorationTheme(
              filled: true,
              fillColor: RenderDesignTokens.softCreamTint,
              labelStyle: const TextStyle(
                color: RenderDesignTokens.inkSecondary,
              ),
              hintStyle: const TextStyle(
                color: RenderDesignTokens.inkSecondary,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              border: inputBorder(RenderDesignTokens.cardBorder),
              enabledBorder: inputBorder(RenderDesignTokens.cardBorder),
              focusedBorder: inputBorder(
                RenderDesignTokens.deepGreen,
                width: 1.6,
              ),
              errorBorder: inputBorder(RenderDesignTokens.errorForeground),
              focusedErrorBorder: inputBorder(
                RenderDesignTokens.errorForeground,
                width: 1.6,
              ),
            )
          : InputDecorationTheme(
              filled: true,
              fillColor: RenderDesignTokens.softCreamTint,
              border: inputBorder(RenderDesignTokens.cardBorder),
              enabledBorder: inputBorder(RenderDesignTokens.cardBorder),
              focusedBorder: inputBorder(
                RenderDesignTokens.deepGreen,
                width: 1.6,
              ),
            ),
      dialogTheme: DialogThemeData(
        backgroundColor: RenderDesignTokens.cardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RenderDesignTokens.radiusDialog),
          side: const BorderSide(color: RenderDesignTokens.cardBorder),
        ),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: RenderDesignTokens.inkPrimary,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: RenderDesignTokens.inkPrimary,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: RenderDesignTokens.inkPrimary,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        actionTextColor: RenderDesignTokens.snackBarActionLight,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(RenderDesignTokens.radiusControl),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: RenderDesignTokens.cardSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: RenderDesignTokens.softGreenSurface,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelMedium?.copyWith(
            color: selected
                ? RenderDesignTokens.deepGreen
                : RenderDesignTokens.inkSecondary,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? RenderDesignTokens.deepGreen
                : RenderDesignTokens.inkSecondary,
          );
        }),
      ),
      dividerTheme: const DividerThemeData(
        color: RenderDesignTokens.hairlineDivider,
        thickness: 1,
        space: 1,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: RenderDesignTokens.deepGreen,
        linearTrackColor: RenderDesignTokens.softGreenSurface,
        refreshBackgroundColor: RenderDesignTokens.cardSurface,
      ),
      extensions: renderMarker
          ? const <ThemeExtension<dynamic>>[_RenderThemeMarker()]
          : const <ThemeExtension<dynamic>>[],
    );
  }
}
