import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'render_check.dart';
import 'services/api_config.dart';
import 'services/auth_service.dart';
import 'services/catalog_http_client.dart';
import 'services/token_store.dart';
import 'state/session_controller.dart';

final renderOrigin = Uri.parse('https://minh-co-5-nguoi.onrender.com');

class RamTokens implements TokenStore {
  String? _value;
  @override
  Future<String?> read() async => _value;
  @override
  Future<void> write(String token) async {
    _value = token;
  }

  @override
  Future<void> clear() async {
    _value = null;
  }
}

class _LockedClient extends http.BaseClient {
  _LockedClient(this.inner, this.counts, this.tokens);
  final http.Client inner;
  final ProbeCounts counts;
  final RamTokens tokens;
  static final _path = RegExp(
    r'^/api/(markets|markets/[a-fA-F0-9-]{36}/areas|stalls|products|products/[a-fA-F0-9-]{36})$',
  );
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final uri = request.url;
    final path = uri.path;
    final login =
        request.method == 'POST' && path == '/api/auth/login' && !uri.hasQuery;
    final me = path == '/api/auth/me' && !uri.hasQuery;
    final health = path == '/health' && !uri.hasQuery;
    if (uri.origin != renderOrigin.origin ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        !(login ||
            request.method == 'GET' &&
                (me || health || _path.hasMatch(path)))) {
      throw StateError('Route');
    }
    final auth = request.headers['Authorization'];
    if (login || health) {
      if (auth != null || (login && counts.login != 0)) {
        throw StateError('Login');
      }
      if (login) counts.login++;
    } else {
      final token = await tokens.read();
      if (token == null || auth != 'Bearer $token') throw StateError('Bearer');
      counts.authenticated++;
      if (me) counts.me++;
    }
    request.followRedirects = false;
    request.maxRedirects = 0;
    final response = await inner.send(request);
    counts.httpCodes.update(
      response.statusCode,
      (n) => n + 1,
      ifAbsent: () => 1,
    );
    return response;
  }

  @override
  void close() => inner.close();
}

class RenderProbe {
  RenderProbe({http.Client Function()? transport})
    : _transport = transport ?? _newClient;
  static http.Client _newClient() =>
      IOClient(HttpClient()..findProxy = (_) => 'DIRECT');
  final http.Client Function() _transport;
  final counts = ProbeCounts();
  final _tokens = RamTokens();
  final _config = ApiConfig(
    baseUri: renderOrigin,
    timeout: const Duration(seconds: 60),
  );
  bool _started = false;
  bool _closed = false;
  SessionController? _session;
  CatalogHttpClient? _catalog;

  http.Client _client() => _LockedClient(_transport(), counts, _tokens);
  SessionController _createSession() => SessionController(
    auth: AuthService(client: _client(), config: _config),
    tokens: _tokens,
  );
  CatalogHttpClient _createCatalog(SessionController session) =>
      CatalogHttpClient(client: _client(), config: _config, session: session);

  Future<int> health() async {
    final client = _client();
    try {
      final response = await client
          .get(renderOrigin.resolve('/health'))
          .timeout(_config.timeout);
      return response.statusCode;
    } catch (_) {
      return 0;
    } finally {
      client.close();
    }
  }

  Future<void> run(String email, String password) async {
    if (_started || _closed) return;
    _started = true;
    try {
      final session = _session = _createSession();
      await session.restoreSession();
      if (_closed ||
          !await session.login(email: email.trim(), password: password)) {
        return;
      }
      if (_closed) return;
      final catalog = _catalog = _createCatalog(session);
      counts.details = await checkCustomer(session, catalog, counts: counts);
      counts.completed = 1;
    } catch (_) {
      counts.completed = 0;
    } finally {
      await finish();
    }
  }

  Future<void> finish() async {
    if (_closed) return;
    _closed = true;
    _catalog?.close();
    final session = _session;
    try {
      if (session != null) await session.logout();
    } finally {
      session?.dispose();
      await _tokens.clear();
      _session = null;
      _catalog = null;
      counts.cleared = 1;
    }
  }
}
