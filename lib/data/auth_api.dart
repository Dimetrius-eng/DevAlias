import 'dart:convert';

import 'package:http/http.dart' as http;

class AccountUser {
  const AccountUser({
    required this.id,
    required this.email,
    required this.displayName,
    required this.role,
  });

  final int id;
  final String email;
  final String displayName;
  final String role;

  factory AccountUser.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final email = json['email'];
    final displayName = json['display_name'];
    final role = json['role'];
    if (id is! int ||
        email is! String ||
        displayName is! String ||
        role is! String) {
      throw const FormatException('API returned an invalid account.');
    }
    return AccountUser(
      id: id,
      email: email,
      displayName: displayName,
      role: role,
    );
  }
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.expiresAt,
    required this.user,
  });

  final String accessToken;
  final DateTime expiresAt;
  final AccountUser user;

  bool get isExpired => !expiresAt.isAfter(DateTime.now());

  Map<String, Object> toJson() => {
    'access_token': accessToken,
    'expires_at': expiresAt.toIso8601String(),
    'user': {
      'id': user.id,
      'email': user.email,
      'display_name': user.displayName,
      'role': user.role,
    },
  };

  factory AuthSession.fromJson(Map<String, Object?> json) {
    final token = json['access_token'];
    final expiresAt = json['expires_at'];
    final user = json['user'];
    if (token is! String || expiresAt is! String || user is! Map) {
      throw const FormatException('Saved account session is invalid.');
    }
    return AuthSession(
      accessToken: token,
      expiresAt: DateTime.parse(expiresAt),
      user: AccountUser.fromJson(Map<String, Object?>.from(user)),
    );
  }
}

class RemoteAuthException implements Exception {
  const RemoteAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthApi {
  AuthApi({required this.baseUri, http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final Uri baseUri;
  final http.Client _client;
  final bool _ownsClient;

  static AuthApi? fromEnvironment({http.Client? client}) {
    const value = String.fromEnvironment('DEVALIAS_API_BASE_URL');
    final address = value.trim();
    if (address.isEmpty) {
      return null;
    }
    final uri = Uri.tryParse(address);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const FormatException('DEVALIAS_API_BASE_URL is not a valid URL.');
    }
    return AuthApi(baseUri: uri, client: client);
  }

  Future<AuthSession> register({
    required String email,
    required String displayName,
    required String password,
  }) => _authenticate('auth/register', {
    'email': email,
    'display_name': displayName,
    'password': password,
  });

  Future<AuthSession> login({
    required String email,
    required String password,
  }) => _authenticate('auth/login', {'email': email, 'password': password});

  Future<AuthSession> _authenticate(
    String path,
    Map<String, String> body,
  ) async {
    final response = await _client
        .post(
          _endpoint(path),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw RemoteAuthException(_errorMessage(response));
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw const FormatException(
        'API returned an invalid authentication response.',
      );
    }
    final json = Map<String, Object?>.from(decoded);
    final token = json['access_token'];
    final expiresIn = json['expires_in'];
    final user = json['user'];
    if (token is! String || expiresIn is! int || user is! Map) {
      throw const FormatException(
        'API returned an incomplete authentication response.',
      );
    }
    return AuthSession(
      accessToken: token,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
      user: AccountUser.fromJson(Map<String, Object?>.from(user)),
    );
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }

  Uri _endpoint(String path) {
    final normalizedPath = baseUri.path.endsWith('/')
        ? '${baseUri.path}$path'
        : '${baseUri.path}/$path';
    return baseUri.replace(path: normalizedPath);
  }

  String _errorMessage(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['detail'] is String) {
        return decoded['detail'] as String;
      }
    } on FormatException {
      // A plain HTTP status remains useful when a proxy sends non-JSON data.
    }
    return 'Server returned HTTP ${response.statusCode}.';
  }
}
