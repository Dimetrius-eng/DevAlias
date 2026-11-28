import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/auth_session_store.dart';

class OnlineRoomsPage extends StatefulWidget {
  const OnlineRoomsPage({super.key});

  @override
  State<OnlineRoomsPage> createState() => _OnlineRoomsPageState();
}

class _OnlineRoomsPageState extends State<OnlineRoomsPage> {
  final _code = TextEditingController();
  String? _result;
  String? _error;
  var _loading = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _call(String path, [Map<String, String>? body]) async {
    const address = String.fromEnvironment('DEVALIAS_API_BASE_URL');
    final base = Uri.tryParse(address);
    final session = await SecureAuthSessionStore().load();
    if (base == null ||
        base.host.isEmpty ||
        session == null ||
        session.isExpired) {
      setState(
        () => _error =
            'Спершу увійдіть в акаунт і запустіть застосунок з адресою API.',
      );
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await http
          .post(
            base.replace(path: '${base.path}/$path'),
            headers: {
              'authorization': 'Bearer ${session.accessToken}',
              'content-type': 'application/json',
            },
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final value = jsonDecode(response.body) as Map<String, dynamic>;
      setState(() => _result = 'Код кімнати: ${value['invite_code']}');
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = 'Не вдалося підключитися: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Онлайн-кімната')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Гра з друзями', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _loading ? null : () => _call('rooms'),
          icon: const Icon(Icons.add_circle_outline),
          label: const Text('Створити кімнату'),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Код запрошення'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _loading
              ? null
              : () => _call('rooms/join', {'invite_code': _code.text.trim()}),
          child: const Text('Приєднатися'),
        ),
        if (_result != null)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              _result!,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 24),
        const Text('Реальний обмін ходами почнеться в Уроці 37.'),
      ],
    ),
  );
}
