import '../utils/catalog_future.dart';
import 'package:flutter/material.dart';
import '../models/market.dart';
import '../models/product.dart';
import '../models/catalog_failure.dart';
import '../services/catalog_services.dart';
import '../utils/currency_formatter.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/catalog_product_image.dart';

class CatalogProductDetailPage extends StatefulWidget {
  const CatalogProductDetailPage({
    super.key,
    required this.market,
    required this.productId,
    required this.service,
    this.stallId,
  });
  final Market market;
  final String productId;
  final String? stallId;
  final ProductService service;
  @override
  State<CatalogProductDetailPage> createState() =>
      _CatalogProductDetailPageState();
}

class _CatalogProductDetailPageState extends State<CatalogProductDetailPage> {
  late Future<Product> _product;
  Future<Product> _load() => widget.service.getProduct(
    id: widget.productId,
    marketId: widget.market.id,
    stallId: widget.stallId,
  );
  @override
  void initState() {
    super.initState();
    _product = observeCatalogLoad(_load());
  }

  @override
  void didUpdateWidget(covariant CatalogProductDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.market.id != widget.market.id ||
        oldWidget.productId != widget.productId ||
        oldWidget.stallId != widget.stallId ||
        oldWidget.service != widget.service) {
      _product = observeCatalogLoad(_load());
    }
  }

  @override
  Widget build(BuildContext context) => CatalogAccessBoundary(
    transport: widget.service.transport,
    child: Scaffold(
      appBar: AppBar(title: const Text('Chi tiết sản phẩm')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: FutureBuilder<Product>(
              future: _product,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const CircularProgressIndicator();
                }
                if (snapshot.hasError) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          snapshot.error is CatalogFailure
                              ? (snapshot.error as CatalogFailure).message
                              : 'Không tải được chi tiết sản phẩm.',
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _product = observeCatalogLoad(_load());
                          }),
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  );
                }
                final product = snapshot.data!;
                return ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    const Text(
                      'Danh mục chỉ đọc. Giỏ hàng và đơn demo được giữ riêng.',
                    ),
                    CatalogProductImage(url: product.imageUrl),
                    Text(
                      product.name,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(
                      'Giá: ${formatVnd(product.priceVnd)} / ${product.unit}',
                    ),
                    Text(product.inStock ? 'Còn hàng' : 'Hết hàng'),
                    Text('Chợ: ${widget.market.name}'),
                    Text('Gian hàng: ${product.stallName}'),
                    if (product.description.isNotEmpty)
                      Text(product.description),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
