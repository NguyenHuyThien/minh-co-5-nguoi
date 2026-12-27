import 'package:flutter/material.dart';
import '../services/catalog_http_client.dart';
import '../theme/app_theme.dart';
import 'render_ui_surfaces.dart';

// F8: kéo làm mới HTTP; FutureBuilder của demo giữ nguyên hành vi.
class CatalogRefreshList<T> extends StatefulWidget {
  const CatalogRefreshList({
    super.key,
    required this.enabled,
    required this.future,
    required this.onRefresh,
    required this.builder,
    this.transport,
    this.listIncludesStatus = false,
  });

  final bool enabled;
  final Future<List<T>> future;
  final Future<List<T>> Function() onRefresh;
  final AsyncWidgetBuilder<List<T>> builder;
  final CatalogHttpClient? transport;
  // Danh sách sản phẩm chứa cả header/loading/rỗng/lỗi trong ListView.
  final bool listIncludesStatus;

  @override
  State<CatalogRefreshList<T>> createState() => _CatalogRefreshListState<T>();
}

class _CatalogRefreshListState<T> extends State<CatalogRefreshList<T>> {
  AsyncSnapshot<List<T>> _snapshot = const AsyncSnapshot.waiting();
  AsyncSnapshot<List<T>>? _refreshed;
  Future<void>? _pending;
  int _version = 0;

  @override
  void didUpdateWidget(covariant CatalogRefreshList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.future != widget.future ||
        oldWidget.transport != widget.transport ||
        oldWidget.enabled != widget.enabled) {
      _version++;
      _refreshed = null;
      _pending = null;
      _snapshot = const AsyncSnapshot.waiting();
    }
  }

  bool _current(int version) =>
      mounted && version == _version && (widget.transport?.hasAccess ?? true);

  Future<void> _refresh() {
    if (_pending != null) return _pending!;
    if (_snapshot.connectionState != ConnectionState.done) {
      // Kéo khi lượt tải đầu còn chờ không tạo thêm request.
      return widget.future.then<void>(
        (_) {},
        onError: (Object error, StackTrace stack) {},
      );
    }
    if (!(widget.transport?.hasAccess ?? true)) return Future.value();
    return _pending = _reload(_version);
  }

  Future<void> _reload(int version) async {
    try {
      final data = await Future<List<T>>.sync(widget.onRefresh);
      if (!_current(version)) return;
      setState(() {
        _refreshed = AsyncSnapshot.withData(ConnectionState.done, data);
      });
    } catch (error, stack) {
      if (!mounted) return;
      if (!_current(version)) return;
      if (_snapshot.hasData) {
        if (ModalRoute.of(context)?.isCurrent == false) return;
        showRenderRefreshErrorSnackBar(
          context,
          'Không làm mới được danh mục. Dữ liệu cũ được giữ lại.',
        );
      } else {
        setState(() {
          _refreshed = AsyncSnapshot.withError(
            ConnectionState.done,
            error,
            stack,
          );
        });
      }
    } finally {
      if (mounted && version == _version) _pending = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return FutureBuilder<List<T>>(
        future: widget.future,
        builder: widget.builder,
      );
    }
    return FutureBuilder<List<T>>(
      future: widget.future,
      builder: (context, snapshot) {
        _snapshot = _refreshed ?? snapshot;
        final body = widget.builder(context, _snapshot);
        final scrollable =
            widget.listIncludesStatus ||
            (_snapshot.hasData && _snapshot.data!.isNotEmpty);
        final renderTheme = AppTheme.isRenderTheme(context);
        return RefreshIndicator(
          key: ValueKey(_version),
          color: renderTheme ? RenderDesignTokens.deepGreen : null,
          backgroundColor: renderTheme ? RenderDesignTokens.cardSurface : null,
          onRefresh: _refresh,
          child: scrollable
              ? body
              : LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: body,
                    ),
                  ),
                ),
        );
      },
    );
  }
}
