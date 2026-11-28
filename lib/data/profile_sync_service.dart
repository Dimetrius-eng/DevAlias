import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_api.dart';
import 'completed_game_store.dart';
import 'local_profile_store.dart';

class ProfileSyncService {
  ProfileSyncService({
    required this.baseUri,
    http.Client? client,
    CompletedGameStore? games,
    LocalProfileStore? profile,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _games = games ?? createCompletedGameStore(),
       _profile = profile ?? createLocalProfileStore();

  final Uri baseUri;
  final http.Client _client;
  final bool _ownsClient;
  final CompletedGameStore _games;
  final LocalProfileStore _profile;

  Future<int> synchronize(AuthSession session) async {
    final profile = await _profile.load();
    await _put('me/profile', session.accessToken, {
      'display_name': profile.displayName,
      'avatar_id': profile.avatar.name,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    final games = await _games.loadForSync();
    await _post('me/games', session.accessToken, {
      'games': games
          .map(
            (item) => {
              'client_game_id': item.syncId,
              'payload': item.game.toJson(),
              'completed_at': item.game.completedAt.toUtc().toIso8601String(),
            },
          )
          .toList(),
    });
    return games.length;
  }

  Future<void> _put(String path, String token, Object body) =>
      _send('PUT', path, token, body);
  Future<void> _post(String path, String token, Object body) =>
      _send('POST', path, token, body);
  Future<void> _send(
    String method,
    String path,
    String token,
    Object body,
  ) async {
    final uri = baseUri.replace(
      path:
          '${baseUri.path.endsWith('/') ? baseUri.path : '${baseUri.path}/'}$path',
    );
    final request = http.Request(method, uri)
      ..headers.addAll({
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
      })
      ..body = jsonEncode(body);
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(const Duration(seconds: 10)),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw RemoteAuthException('Sync failed: HTTP ${response.statusCode}.');
    }
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
