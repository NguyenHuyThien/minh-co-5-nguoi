import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/auth_service.dart';
import 'package:dichoho/services/token_store.dart';
import 'package:dichoho/state/session_controller.dart';

// Chỉ fixture cho test, không phải token/JWT dùng trong ứng dụng.
const fixtureToken = 'fixture-access-token';
Map<String, dynamic> userJson({
  String id = 'user-1',
  String role = 'customer',
  String? status = 'active',
}) => {
  'id': id,
  'email': '$id@example.invalid',
  'full_name': 'Trịnh Thanh Toàn',
  'phone': null,
  'role': role,
  'status': status,
};
http.Response jsonResponse(Object body, [int status = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

class MemoryTokenStore implements TokenStore {
  String? token;
  bool failRead = false;
  bool failWrite = false;
  bool failClear = false;
  bool partialWrite = false;
  int reads = 0;
  int writes = 0;
  int clears = 0;
  Completer<void>? writeGate;
  @override
  Future<String?> read() async {
    reads++;
    if (failRead) throw StateError('fixture read failure');
    return token;
  }

  @override
  Future<void> write(String value) async {
    writes++;
    await writeGate?.future;
    if (partialWrite) token = value;
    if (failWrite) throw StateError('fixture write failure');
    token = value;
  }

  @override
  Future<void> clear() async {
    clears++;
    if (failClear) throw StateError('fixture clear failure');
    token = null;
  }
}

AuthService fixtureAuth(
  FutureOr<http.Response> Function(http.Request) handler, {
  Duration timeout = const Duration(seconds: 1),
}) => AuthService(
  client: MockClient((request) async => handler(request)),
  config: ApiConfig(
    baseUri: Uri.parse('https://fixture.example.invalid/'),
    timeout: timeout,
  ),
);
SessionController fixtureSession(
  MemoryTokenStore tokens,
  FutureOr<http.Response> Function(http.Request) handler, {
  void Function()? clear,
  Duration timeout = const Duration(seconds: 1),
  Set<String> allowedRoles = const {'customer'},
}) => SessionController(
  auth: fixtureAuth(handler, timeout: timeout),
  tokens: tokens,
  onClearApiState: clear,
  allowedRoles: allowedRoles,
);
