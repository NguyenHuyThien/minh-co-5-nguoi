import 'package:shared_preferences/shared_preferences.dart';
import '../models/auth_failure.dart';

abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class SharedPreferencesTokenStore implements TokenStore {
  SharedPreferencesTokenStore({Future<SharedPreferences> Function()? load})
    : _load = load ?? SharedPreferences.getInstance;
  static const key = 'dichoho.auth.token';
  final Future<SharedPreferences> Function() _load;
  @override
  Future<String?> read() async => (await _load()).getString(key);
  @override
  Future<void> write(String token) async {
    if (token.isEmpty || !await (await _load()).setString(key, token)) {
      throw AuthFailure.storage;
    }
  }

  @override
  Future<void> clear() async {
    if (!await (await _load()).remove(key)) throw AuthFailure.storage;
  }
}
