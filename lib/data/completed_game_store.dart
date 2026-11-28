import 'dart:convert';
import 'dart:io' show Platform;

import '../domain/completed_game.dart';
import 'game_database.dart';

abstract interface class CompletedGameStore {
  Future<void> save(CompletedGame game);
  Future<List<CompletedGame>> loadAll();
  Future<List<StoredCompletedGame>> loadForSync();
}

class StoredCompletedGame {
  const StoredCompletedGame({required this.game, required this.syncId});
  final CompletedGame game;
  final String syncId;
}

CompletedGameStore createCompletedGameStore() {
  return Platform.isAndroid || Platform.isIOS
      ? SqliteCompletedGameStore()
      : const _NoOpCompletedGameStore();
}

class SqliteCompletedGameStore implements CompletedGameStore {
  static const _tableName = 'completed_game';

  @override
  Future<void> save(CompletedGame game) async {
    final database = await GameDatabase.instance;
    await database.insert(_tableName, {
      'payload': jsonEncode(game.toJson()),
      'completed_at': game.completedAt.millisecondsSinceEpoch,
      'sync_id':
          'game-${DateTime.now().microsecondsSinceEpoch}-${game.firstTeamScore}-${game.secondTeamScore}',
    });
  }

  @override
  Future<List<CompletedGame>> loadAll() async {
    final database = await GameDatabase.instance;
    final rows = await database.query(_tableName, orderBy: 'completed_at DESC');
    return rows.map(_gameFromRow).toList(growable: false);
  }

  @override
  Future<List<StoredCompletedGame>> loadForSync() async {
    final database = await GameDatabase.instance;
    final rows = await database.query(_tableName, orderBy: 'completed_at DESC');
    return rows
        .map(
          (row) => StoredCompletedGame(
            game: _gameFromRow(row),
            syncId: row['sync_id'] as String,
          ),
        )
        .toList(growable: false);
  }

  CompletedGame _gameFromRow(Map<String, Object?> row) {
    final payload = row['payload'];
    final id = row['id'];
    if (payload is! String || id is! int) {
      throw const FormatException('Completed game record is invalid.');
    }
    final decoded = jsonDecode(payload);
    if (decoded is! Map) {
      throw const FormatException('Completed game record is invalid.');
    }
    return CompletedGame.fromJson(Map<String, Object?>.from(decoded), id: id);
  }
}

class _NoOpCompletedGameStore implements CompletedGameStore {
  const _NoOpCompletedGameStore();

  @override
  Future<List<CompletedGame>> loadAll() async => const [];

  @override
  Future<List<StoredCompletedGame>> loadForSync() async => const [];

  @override
  Future<void> save(CompletedGame game) async {}
}
