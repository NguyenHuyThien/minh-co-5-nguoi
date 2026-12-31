import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'main.dart';
import 'screens/login_page.dart';
import 'services/catalog_http_client.dart';
import 'services/market_location_service.dart';
import 'services/render_ui_client.dart';
import 'services/token_store.dart';
import 'state/session_controller.dart';

/// Cờ build bật gửi POST /api/orders cho bản thử Render UI; mặc định tắt.
const bool renderUiOrderCreationBuildFlag = bool.fromEnvironment(
  'RENDER_UI_ALLOW_ORDER_CREATION',
  defaultValue: false,
);

void main() => runApp(
  buildRenderUi(
    clientFactory: createRenderDirectClient,
    allowOrderCreation: renderUiOrderCreationBuildFlag,
  ),
);

Widget buildRenderUi({
  required http.Client Function() clientFactory,
  MarketLocationService? locationService,
  bool allowOrderCreation = false,
  DateTime Function()? now,
  TokenStore? tokenStore,
}) => _RenderUiHost(
  clientFactory: clientFactory,
  locationService: locationService ?? const GeolocatorMarketLocationService(),
  allowOrderCreation: allowOrderCreation,
  now: now,
  tokenStore: tokenStore,
);

class _RenderUiHost extends StatefulWidget {
  const _RenderUiHost({
    required this.clientFactory,
    required this.locationService,
    required this.allowOrderCreation,
    this.now,
    this.tokenStore,
  });

  final http.Client Function() clientFactory;
  final MarketLocationService locationService;
  final bool allowOrderCreation;
  final DateTime Function()? now;
  final TokenStore? tokenStore;

  @override
  State<_RenderUiHost> createState() => _RenderUiHostState();
}

class _RenderUiHostState extends State<_RenderUiHost> {
  late final RenderSessionTokenStore _tokens = RenderSessionTokenStore(
    inner: widget.tokenStore ?? SharedPreferencesTokenStore(),
  );
  bool? _ready;
  RenderUiHttpClient? _healthClient;

  @override
  void initState() {
    super.initState();
    unawaited(_checkHealth());
  }

  Future<void> _checkHealth() async {
    if (_healthClient != null) return;
    final client = _healthClient = RenderUiHttpClient(
      inner: widget.clientFactory(),
      tokens: _tokens,
    );
    try {
      final ready = await checkRenderHealth(client);
      if (mounted) setState(() => _ready = ready);
    } finally {
      client.close();
      _healthClient = null;
    }
  }

  void _retryHealth() {
    if (_ready != false) return;
    setState(() => _ready = null);
    unawaited(_checkHealth());
  }

  SessionController _createSession() => SessionController(
    auth: RenderUiAuthService(
      client: RenderUiHttpClient(
        inner: widget.clientFactory(),
        tokens: _tokens,
      ),
      tokens: _tokens,
      config: renderUiApiConfig,
    ),
    tokens: _tokens,
    allowedRoles: renderUiAllowedRoles,
  );

  CatalogHttpClient _createCatalogClient(SessionController session) =>
      CatalogHttpClient(
        client: RenderUiHttpClient(
          inner: widget.clientFactory(),
          tokens: _tokens,
          allowOrderCreation: widget.allowOrderCreation,
        ),
        config: renderUiApiConfig,
        session: session,
        allowedRoles: renderUiAllowedRoles,
      );

  @override
  void dispose() {
    _healthClient?.close();
    _healthClient = null;
    _tokens.resetMemory();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MyApp(
    sessionFactory: _createSession,
    catalogClientFactory: _createCatalogClient,
    marketLocationService: widget.locationService,
    allowOrderCreation: widget.allowOrderCreation,
    now: widget.now,
    loginOptions: LoginViewOptions(
      hostLabel: renderUiOrigin.host,
      ready: _ready,
      retryHealth: _retryHealth,
    ),
  );
}
