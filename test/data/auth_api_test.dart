import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:devalias/data/auth_api.dart';

void main() {
  test('register sends credentials and reads the session response', () async {
    final client = MockClient((request) async {
      expect(request.url.toString(), 'http://localhost:8000/auth/register');
      expect(request.method, 'POST');
      expect(jsonDecode(request.body), {
        'email': 'player@example.com',
        'display_name': 'Player',
        'password': 'safe-pass-42',
      });
      return http.Response(
        '{"access_token":"token","expires_in":1800,"user":'
        '{"id":7,"email":"player@example.com",'
        '"display_name":"Player","role":"player"}}',
        201,
        headers: const {'content-type': 'application/json'},
      );
    });
    final api = AuthApi(
      baseUri: Uri.parse('http://localhost:8000'),
      client: client,
    );

    final session = await api.register(
      email: 'player@example.com',
      displayName: 'Player',
      password: 'safe-pass-42',
    );

    expect(session.accessToken, 'token');
    expect(session.user.id, 7);
    expect(session.user.role, 'player');
    expect(session.isExpired, isFalse);
  });

  test('login exposes the server error without storing a session', () async {
    final client = MockClient(
      (request) async => http.Response(
        '{"detail":"Incorrect email or password."}',
        401,
        headers: const {'content-type': 'application/json'},
      ),
    );
    final api = AuthApi(
      baseUri: Uri.parse('http://localhost:8000'),
      client: client,
    );

    expect(
      api.login(email: 'player@example.com', password: 'wrong-pass'),
      throwsA(
        isA<RemoteAuthException>().having(
          (error) => error.message,
          'message',
          'Incorrect email or password.',
        ),
      ),
    );
  });
}
