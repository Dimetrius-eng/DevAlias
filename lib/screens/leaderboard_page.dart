import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});
  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  late final Future<List<Map<String, dynamic>>> _entries = _load();
  Future<List<Map<String, dynamic>>> _load() async {
    const address = String.fromEnvironment('DEVALIAS_API_BASE_URL');
    final base = Uri.tryParse(address);
    if (base == null || base.host.isEmpty) {
      return [];
    }
    final response = await http
        .get(base.replace(path: '${base.path}/leaderboard'))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }
    return (jsonDecode(response.body) as List)
        .cast<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Таблиця лідерів')),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _entries,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final entries = snapshot.data!;
        if (entries.isEmpty) {
          return const Center(
            child: Text(
              'Рейтинг з’явиться після синхронізації завершених партій.',
            ),
          );
        }
        return ListView.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final e = entries[index];
            return ListTile(
              leading: Text('#${index + 1}'),
              title: Text(e['display_name'] as String),
              subtitle: Text('${e['games_played']} партій'),
              trailing: Text('${e['guessed_words']} вгадано'),
            );
          },
        );
      },
    ),
  );
}
