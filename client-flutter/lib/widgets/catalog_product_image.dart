import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/catalog_json.dart';

/// Biến thể hiển thị cho [CatalogProductImage] giữa danh mục thường, thẻ danh sách và chi tiết Render.
enum CatalogProductImageVariant { standard, thumbnail, hero }

/// Hiển thị ảnh sản phẩm công khai với khung kích thước ổn định, trạng thái đang tải,
/// lỗi tải ảnh và thiếu URL. Ảnh mạng dùng [NetworkImage] tách riêng khỏi HTTP client
/// phiên API (không gắn Bearer token, không gắn cookie phiên).
class CatalogProductImage extends StatelessWidget {
  const CatalogProductImage({
    super.key,
    this.url,
    this.provider,
    this.height = 160,
    this.width,
    this.variant = CatalogProductImageVariant.standard,
  });

  final String? url;

  /// Cho phép test trạng thái ảnh bằng MemoryImage, không tải ảnh mạng trong test.
  final ImageProvider? provider;
  final double height;
  final double? width;
  final CatalogProductImageVariant variant;

  /// Chỉ chấp nhận URL công khai HTTPS hợp lệ, không chứa thông tin đăng nhập trong URL.
  /// Phù hợp hợp đồng Backend/Supabase Storage và chính sách tắt cleartext trên Render UI.
  static String? resolvePublicUrl(String? rawUrl) {
    final normalized = CatalogJson.imageUrl(rawUrl);
    if (normalized == null) return null;
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.scheme != 'https') return null;
    return uri.toString();
  }

  int get _cacheWidth => switch (variant) {
    CatalogProductImageVariant.thumbnail => 240,
    CatalogProductImageVariant.hero => 900,
    CatalogProductImageVariant.standard => 600,
  };

  BoxFit get _fit => switch (variant) {
    CatalogProductImageVariant.thumbnail => BoxFit.cover,
    CatalogProductImageVariant.hero => BoxFit.contain,
    CatalogProductImageVariant.standard => BoxFit.contain,
  };

  BorderRadius get _borderRadius => switch (variant) {
    CatalogProductImageVariant.thumbnail => BorderRadius.circular(
      RenderDesignTokens.radiusControl,
    ),
    CatalogProductImageVariant.hero => BorderRadius.circular(
      RenderDesignTokens.radiusDialog,
    ),
    CatalogProductImageVariant.standard => BorderRadius.circular(
      RenderDesignTokens.radiusControl,
    ),
  };

  double? get _resolvedWidth => switch (variant) {
    CatalogProductImageVariant.thumbnail => width ?? height,
    CatalogProductImageVariant.hero => width ?? double.infinity,
    CatalogProductImageVariant.standard => width,
  };

  @override
  Widget build(BuildContext context) {
    final validUrl = resolvePublicUrl(url);
    final effectiveProvider =
        provider ?? (validUrl == null ? null : NetworkImage(validUrl));

    if (effectiveProvider == null) {
      return _buildFrame(child: _buildMissingState());
    }

    return _buildFrame(
      backgroundColor: variant == CatalogProductImageVariant.hero
          ? RenderDesignTokens.cardSurface
          : RenderDesignTokens.softCreamTint,
      child: Image(
        image: ResizeImage.resizeIfNeeded(_cacheWidth, null, effectiveProvider),
        fit: _fit,
        width: _resolvedWidth,
        height: height,
        filterQuality: FilterQuality.medium,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (frame == null && !wasSynchronouslyLoaded) {
            return _buildLoadingState(null);
          }
          return child;
        },
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return _buildLoadingState(loadingProgress);
        },
        errorBuilder: (context, error, stackTrace) => _buildErrorState(),
      ),
    );
  }

  Widget _buildFrame({
    required Widget child,
    Color backgroundColor = RenderDesignTokens.softCreamTint,
  }) {
    final radius = _borderRadius;
    return SizedBox(
      width: _resolvedWidth,
      height: height,
      child: Container(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: radius,
          boxShadow: variant == CatalogProductImageVariant.hero
              ? const [
                  BoxShadow(
                    color: Color(0x121B5E3A),
                    blurRadius: 14,
                    offset: Offset(0, 6),
                  ),
                ]
              : null,
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: RenderDesignTokens.cardBorder),
        ),
        child: ClipRRect(borderRadius: radius, child: child),
      ),
    );
  }

  static const _staticLoadingGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      RenderDesignTokens.softCreamTint,
      RenderDesignTokens.cardSurface,
      RenderDesignTokens.softCreamTint,
    ],
  );

  Widget _buildLoadingState(ImageChunkEvent? progress) {
    final total = progress?.expectedTotalBytes;
    final fraction = (total != null && total > 0)
        ? (progress!.cumulativeBytesLoaded / total).clamp(0.0, 1.0)
        : null;

    if (variant == CatalogProductImageVariant.thumbnail) {
      return Semantics(
        label: 'Đang tải ảnh sản phẩm',
        child: Container(
          decoration: const BoxDecoration(gradient: _staticLoadingGradient),
          alignment: Alignment.center,
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              key: const ValueKey('catalog_image_loading'),
              value: fraction,
              strokeWidth: 2.4,
              color: RenderDesignTokens.deepGreen,
            ),
          ),
        ),
      );
    }

    if (variant == CatalogProductImageVariant.hero) {
      return Semantics(
        label: 'Đang tải ảnh sản phẩm',
        child: Container(
          decoration: const BoxDecoration(gradient: _staticLoadingGradient),
          padding: const EdgeInsets.all(16),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 34,
                    height: 34,
                    child: CircularProgressIndicator(
                      key: const ValueKey('catalog_image_loading'),
                      value: fraction,
                      strokeWidth: 3,
                      color: RenderDesignTokens.deepGreen,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    fraction != null
                        ? 'Đang tải ảnh ${(fraction * 100).round()}%…'
                        : 'Đang tải ảnh sản phẩm…',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: RenderDesignTokens.inkSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(gradient: _staticLoadingGradient),
      alignment: Alignment.center,
      child: CircularProgressIndicator(
        key: const ValueKey('catalog_image_loading'),
        value: fraction,
        color: RenderDesignTokens.deepGreen,
      ),
    );
  }

  Widget _buildMissingState() {
    if (variant == CatalogProductImageVariant.thumbnail) {
      return Semantics(
        label: 'Chưa có ảnh sản phẩm',
        child: Container(
          color: RenderDesignTokens.softCreamTint,
          padding: const EdgeInsets.all(8),
          alignment: Alignment.center,
          child: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: RenderDesignTokens.softGreenSurface,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.inventory_2_outlined,
                      size: 22,
                      color: RenderDesignTokens.deepGreen,
                    ),
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Chưa có ảnh',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: RenderDesignTokens.inkSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (variant == CatalogProductImageVariant.hero) {
      return Container(
        color: RenderDesignTokens.softCreamTint,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: RenderDesignTokens.softGreenSurface,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Icon(
                      Icons.inventory_2_outlined,
                      size: 30,
                      color: RenderDesignTokens.deepGreen,
                    ),
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Chưa có ảnh sản phẩm',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: RenderDesignTokens.inkPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Gian hàng chưa cập nhật hình ảnh cho món này.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: RenderDesignTokens.inkSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return const Center(
      child: Padding(
        padding: EdgeInsets.all(12),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.inventory_2_outlined,
                color: RenderDesignTokens.deepGreen,
              ),
              SizedBox(height: 6),
              Text('Chưa có ảnh sản phẩm'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    if (variant == CatalogProductImageVariant.thumbnail) {
      return Semantics(
        label: 'Không tải được ảnh sản phẩm',
        child: Container(
          color: RenderDesignTokens.errorSurface,
          padding: const EdgeInsets.all(8),
          alignment: Alignment.center,
          child: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.broken_image_outlined,
                  size: 24,
                  color: RenderDesignTokens.errorForeground,
                ),
                SizedBox(height: 4),
                Text(
                  'Lỗi ảnh',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: RenderDesignTokens.errorForeground,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (variant == CatalogProductImageVariant.hero) {
      return Container(
        color: RenderDesignTokens.errorSurface,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: RenderDesignTokens.cardSurface,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(
                      Icons.broken_image_outlined,
                      size: 28,
                      color: RenderDesignTokens.errorForeground,
                    ),
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Không tải được ảnh sản phẩm',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: RenderDesignTokens.errorForeground,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Kiểm tra kết nối mạng hoặc thử tải lại trang.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: RenderDesignTokens.inkSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return const Center(
      child: Padding(
        padding: EdgeInsets.all(12),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.broken_image_outlined,
                color: RenderDesignTokens.errorForeground,
              ),
              SizedBox(height: 6),
              Text('Không tải được ảnh sản phẩm'),
            ],
          ),
        ),
      ),
    );
  }
}
