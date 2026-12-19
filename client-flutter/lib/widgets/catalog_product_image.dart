import '../utils/catalog_json.dart';
import 'package:flutter/material.dart';

class CatalogProductImage extends StatelessWidget {
  const CatalogProductImage({
    super.key,
    this.url,
    this.provider,
    this.height = 160,
  });
  final String? url;
  // Cho phép test trạng thái ảnh bằng MemoryImage, không tải ảnh mạng trong test.
  final ImageProvider? provider;
  final double height;
  @override
  Widget build(BuildContext context) {
    final validUrl = CatalogJson.imageUrl(url);
    if (validUrl == null && provider == null) {
      return SizedBox(
        height: height,
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.inventory_2_outlined),
              Text('Chưa có ảnh sản phẩm'),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      height: height,
      child: Image(
        image: ResizeImage.resizeIfNeeded(
          600,
          null,
          provider ?? NetworkImage(validUrl!),
        ),
        fit: BoxFit.contain,
        frameBuilder: (context, child, frame, sync) => frame == null && !sync
            ? const Center(
                child: CircularProgressIndicator(
                  key: ValueKey('catalog_image_loading'),
                ),
              )
            : child,
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : const Center(
                child: CircularProgressIndicator(
                  key: ValueKey('catalog_image_loading'),
                ),
              ),
        errorBuilder: (context, error, stack) => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.broken_image_outlined),
              Text('Không tải được ảnh sản phẩm'),
            ],
          ),
        ),
      ),
    );
  }
}
