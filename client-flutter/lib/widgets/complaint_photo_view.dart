import 'package:flutter/material.dart';

import '../models/demo_complaint.dart';
import '../theme/app_theme.dart';

/// Định dạng dung lượng ảnh dễ đọc (B/KB/MiB), dùng cho huy hiệu ảnh minh chứng.
String formatComplaintPhotoSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
}

/// Thẻ ảnh minh chứng khiếu nại. `renderStyle == false` giữ nguyên giao diện Demo;
/// `renderStyle == true` dùng token Nhóm 0 (bo góc 12 dp, viền mảnh, huy hiệu
/// định dạng/dung lượng, nút phóng to và bỏ ảnh đạt 48 dp).
class ComplaintPhotoView extends StatelessWidget {
  const ComplaintPhotoView({
    super.key,
    required this.photo,
    this.onRemove,
    this.index = 0,
    this.enabled = true,
    this.previewTitle = 'Ảnh minh chứng · Demo',
    this.renderStyle = false,
  });
  final ComplaintPhoto photo;
  final VoidCallback? onRemove;
  final int index;
  final bool enabled;
  final String previewTitle;
  final bool renderStyle;

  void _openPreview(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(previewTitle)),
        body: SafeArea(
          child: Center(
            child: InteractiveViewer(
              child: Image.memory(
                photo.bytes,
                cacheWidth: 1024,
                errorBuilder: (_, error, stack) =>
                    const Text('Không hiển thị được ảnh.'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _thumbnail(BuildContext context) => InkWell(
    key: ValueKey('view_complaint_photo_$index'),
    onTap: !enabled ? null : () => _openPreview(context),
    child: Image.memory(
      photo.bytes,
      height: 110,
      width: 150,
      cacheWidth: 320,
      fit: BoxFit.cover,
      errorBuilder: (_, error, stack) => const SizedBox(
        height: 110,
        child: Center(child: Text('Ảnh không khả dụng')),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (renderStyle) return _buildRender(context);
    return SizedBox(
      width: 150,
      child: Column(
        children: [
          _thumbnail(context),
          Text('Ảnh ${index + 1} · ${photo.format}'),
          if (onRemove != null)
            TextButton(
              key: ValueKey('remove_complaint_photo_$index'),
              onPressed: onRemove,
              child: const Text('Bỏ ảnh'),
            ),
        ],
      ),
    );
  }

  Widget _buildRender(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 166,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: RenderDesignTokens.cardSurface,
          borderRadius: BorderRadius.circular(RenderDesignTokens.radiusControl),
          border: Border.all(color: RenderDesignTokens.cardBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Center(child: _thumbnail(context)),
              ),
              const SizedBox(height: 6),
              Text(
                'Ảnh ${index + 1} · ${photo.format}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: RenderDesignTokens.inkPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                formatComplaintPhotoSize(photo.bytes.length),
                key: ValueKey('complaint_photo_size_$index'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                  fontFeatures: RenderDesignTokens.tabularFigures,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: RenderDesignTokens.minTouchTarget,
                    height: RenderDesignTokens.minTouchTarget,
                    child: IconButton(
                      key: ValueKey('zoom_complaint_photo_$index'),
                      tooltip: 'Phóng to ảnh ${index + 1}',
                      onPressed: !enabled ? null : () => _openPreview(context),
                      icon: const Icon(
                        Icons.zoom_in_rounded,
                        color: RenderDesignTokens.deepGreen,
                      ),
                    ),
                  ),
                  if (onRemove != null)
                    TextButton(
                      key: ValueKey('remove_complaint_photo_$index'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(
                          RenderDesignTokens.minTouchTarget,
                          RenderDesignTokens.minTouchTarget,
                        ),
                        foregroundColor: RenderDesignTokens.errorForeground,
                      ),
                      onPressed: onRemove,
                      child: const Text('Bỏ ảnh'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
