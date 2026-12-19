import 'package:flutter/material.dart';
import '../services/catalog_http_client.dart';

class CatalogAccessBoundary extends StatelessWidget {
  const CatalogAccessBoundary({
    super.key,
    required this.transport,
    required this.child,
  });
  final CatalogHttpClient? transport;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (transport == null) return child;
    return ListenableBuilder(
      listenable: transport!.session,
      builder: (context, _) => transport!.hasAccess
          ? child
          : Scaffold(
              appBar: AppBar(title: const Text('Danh mục')),
              body: const SafeArea(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Phiên danh mục đã thay đổi. Vui lòng quay lại và mở từ phiên hiện tại.',
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
