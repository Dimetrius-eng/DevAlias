import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'auth_api.dart';

abstract class AuthSessionStore {
  Future<AuthSession?> load();
  Future<void> save(AuthSession session);
  Future<void> clear();
}

class SecureAuthSessionStore implements AuthSessionStore {
  SecureAuthSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'devalias.auth_session.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<AuthSession?> load() async {
    final value = await _storage.read(key: _key);
    if (value == null) {
      return null;
    }
    final decoded = jsonDecode(value);
    if (decoded is! Map) {
      throw const FormatException('Saved account session is invalid.');
    }
    return AuthSession.fromJson(Map<String, Object?>.from(decoded));
  }

  @override
  Future<void> save(AuthSession session) {
    return _storage.write(key: _key, value: jsonEncode(session.toJson()));
  }

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
