import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'render_ui_surfaces.dart';

/// Khối khung chờ tĩnh theo token nền kem, không chạy animation vô hạn gây cản
/// kiểm thử tự động và giữ bố cục ổn định trên màn hẹp.
class RenderSkeletonBox extends StatelessWidget {
  const RenderSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = RenderDesignTokens.radiusSm,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: RenderDesignTokens.softCreamTint,
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: RenderDesignTokens.hairlineDivider),
          ),
        ),
      ),
    );
  }
}

/// Skeleton danh sách sản phẩm khớp hình học với [RenderProductCard].
class RenderProductListSkeleton extends StatelessWidget {
  const RenderProductListSkeleton({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải danh sách sản phẩm',
      child: Column(
        key: const ValueKey('products_skeleton'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < itemCount; i++)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 5, 16, 5),
              child: RenderSurfaceCard(
                padding: EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RenderSkeletonBox(
                      width: 84,
                      height: 84,
                      borderRadius: RenderDesignTokens.radiusControl,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RenderSkeletonBox(height: 16),
                          SizedBox(height: 8),
                          RenderSkeletonBox(width: 110, height: 14),
                          SizedBox(height: 8),
                          RenderSkeletonBox(width: 140, height: 12),
                          SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              RenderSkeletonBox(
                                width: 76,
                                height: 24,
                                borderRadius: RenderDesignTokens.radiusPill,
                              ),
                              RenderSkeletonBox(
                                width: 44,
                                height: 44,
                                borderRadius: RenderDesignTokens.radiusControl,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Skeleton lưới khu vực cho tab Danh mục.
class RenderCategoryGridSkeleton extends StatelessWidget {
  const RenderCategoryGridSkeleton({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải khu vực của chợ',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 560 ? 3 : 2;
          final rowCount = (itemCount + columns - 1) ~/ columns;
          return Column(
            key: const ValueKey('category_areas_skeleton'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var row = 0; row < rowCount; row++) ...[
                if (row > 0) const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var col = 0; col < columns; col++) ...[
                      if (col > 0) const SizedBox(width: 10),
                      Expanded(
                        child: row * columns + col < itemCount
                            ? const RenderSurfaceCard(
                                padding: EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    RenderSkeletonBox(
                                      width: 40,
                                      height: 40,
                                      borderRadius:
                                          RenderDesignTokens.radiusControl,
                                    ),
                                    SizedBox(height: 10),
                                    RenderSkeletonBox(height: 16),
                                    SizedBox(height: 6),
                                    RenderSkeletonBox(width: 96, height: 12),
                                    SizedBox(height: 14),
                                    RenderSkeletonBox(width: 82, height: 12),
                                  ],
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Skeleton danh sách đơn giản cho danh sách khu vực / gian hàng dạng thẻ dọc.
class RenderDirectoryListSkeleton extends StatelessWidget {
  const RenderDirectoryListSkeleton({
    super.key,
    this.itemCount = 4,
    this.label = 'Đang tải danh mục',
  });

  final int itemCount;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Column(
        key: const ValueKey('directory_list_skeleton'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < itemCount; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: RenderSurfaceCard(
                padding: EdgeInsets.all(14),
                child: Row(
                  children: [
                    RenderSkeletonBox(
                      width: 44,
                      height: 44,
                      borderRadius: RenderDesignTokens.radiusControl,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RenderSkeletonBox(height: 16),
                          SizedBox(height: 6),
                          RenderSkeletonBox(width: 130, height: 12),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Skeleton danh sách đơn hàng khớp bố cục [CustomerOrderCard].
class RenderOrderListSkeleton extends StatelessWidget {
  const RenderOrderListSkeleton({super.key, this.itemCount = 3});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải đơn hàng của bạn',
      child: Column(
        key: const ValueKey('orders_skeleton'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < itemCount; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: RenderSurfaceCard(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        RenderSkeletonBox(width: 92, height: 24),
                        RenderSkeletonBox(
                          width: 102,
                          height: 24,
                          borderRadius: RenderDesignTokens.radiusPill,
                        ),
                      ],
                    ),
                    SizedBox(height: 12),
                    RenderSkeletonBox(width: 180, height: 18),
                    SizedBox(height: 8),
                    RenderSkeletonBox(width: 150, height: 14),
                    SizedBox(height: 8),
                    RenderSkeletonBox(height: 14),
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Divider(
                        height: 1,
                        color: RenderDesignTokens.hairlineDivider,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        RenderSkeletonBox(width: 76, height: 14),
                        RenderSkeletonBox(width: 96, height: 18),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Skeleton chi tiết đơn hàng.
class RenderOrderDetailSkeleton extends StatelessWidget {
  const RenderOrderDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải chi tiết đơn hàng',
      child: const Column(
        key: ValueKey('order_detail_skeleton'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RenderSurfaceCard(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    RenderSkeletonBox(width: 120, height: 22),
                    RenderSkeletonBox(
                      width: 96,
                      height: 26,
                      borderRadius: RenderDesignTokens.radiusPill,
                    ),
                  ],
                ),
                SizedBox(height: 14),
                RenderSkeletonBox(width: 170, height: 14),
                SizedBox(height: 10),
                RenderSkeletonBox(height: 14),
                SizedBox(height: 10),
                RenderSkeletonBox(width: 190, height: 14),
              ],
            ),
          ),
          SizedBox(height: 14),
          RenderSurfaceCard(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RenderSkeletonBox(width: 130, height: 16),
                SizedBox(height: 14),
                RenderSkeletonBox(height: 16),
                SizedBox(height: 8),
                RenderSkeletonBox(width: 150, height: 14),
                SizedBox(height: 14),
                RenderSkeletonBox(height: 16),
                SizedBox(height: 8),
                RenderSkeletonBox(width: 120, height: 14),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
