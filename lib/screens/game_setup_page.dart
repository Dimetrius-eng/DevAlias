import 'dart:math';

import 'package:flutter/material.dart';

import '../data/dictionary_cache.dart';
import '../data/dictionary_sync_service.dart';
import '../domain/difficulty.dart';
import '../domain/game_settings.dart';
import '../domain/game_word.dart';
import '../domain/team.dart';
import '../domain/word_category.dart';
import '../platform/native_game_core.dart';
import 'game_page.dart';

class GameSetupPage extends StatefulWidget {
  const GameSetupPage({super.key});

  @override
  State<GameSetupPage> createState() => _GameSetupPageState();
}

class _GameSetupPageState extends State<GameSetupPage> {
  final _wordRepository = const OfflineFirstWordRepository(
    cache: SqliteDictionaryCache(),
  );
  final _random = Random();
  final List<String> _teamNames = [];
  int _roundDurationSeconds = 60;
  int _targetScore = 10;
  Difficulty _difficulty = Difficulty.medium;
  final Set<WordCategory> _selectedCategories = {WordCategory.generalIt};

  static const _teamAdjectives = [
    'Космічні',
    'Кодові',
    'Бітові',
    'Хмарні',
    'Швидкі',
    'Нічні',
  ];
  static const _teamNouns = [
    'Лисиці',
    'Єноти',
    'Комети',
    'Пікселі',
    'Кванти',
    'Дракони',
  ];
  static const _singleWordTeamNames = [
    'Кіберкоти',
    'Бітники',
    'Пікселі',
    'Квантики',
    'Кодоїди',
    'Нейрони',
    'Алгоритми',
    'Дебажники',
    'Хакатонці',
    'Компилятори',
    'Баголови',
    'Фаєрволи',
    'Метеори',
    'Робокоти',
    'Турбобайти',
  ];

  @override
  void initState() {
    super.initState();
    _teamNames.addAll([_nextTeamName(), _nextTeamName()]);
  }

  String _nextTeamName() {
    for (var attempt = 0; attempt < 20; attempt++) {
      final useSingleWord = _random.nextInt(4) != 0;
      final name = useSingleWord
          ? _singleWordTeamNames[_random.nextInt(_singleWordTeamNames.length)]
          : '${_teamAdjectives[_random.nextInt(_teamAdjectives.length)]} '
                '${_teamNouns[_random.nextInt(_teamNouns.length)]}';
      if (!_teamNames.contains(name)) return name;
    }
    return 'Команда ${_teamNames.length + 1}';
  }

  GameSettings get _gameSettings {
    return GameSettings(
      teams: _teamNames.map((name) => Team(name: name.trim())).toList(),
      roundDuration: Duration(seconds: _roundDurationSeconds),
      targetScore: _targetScore,
      difficulty: _difficulty,
      categories: _selectedCategories,
    );
  }

  Future<void> _startGame() async {
    final settings = _gameSettings;
    List<GameWord> words;
    try {
      words = await _wordRepository.loadForSettings(settings);
    } on Object {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не вдалося відкрити локальний словник.')),
      );
      return;
    }

    if (!mounted) {
      return;
    }

    if (words.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Для вибраних налаштувань поки немає слів.'),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => GamePage(
          settings: settings,
          words: words,
          nativeCoreVersion: NativeGameCore.instance.apiVersion,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = _gameSettings;

    return Scaffold(
      appBar: AppBar(title: const Text('Нова гра')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Налаштування гри',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Налаштуйте партію за хвилину.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            _SettingCard(
              icon: Icons.groups_rounded,
              title: 'Команди',
              action: IconButton(
                tooltip: 'Додати команду',
                onPressed: () =>
                    setState(() => _teamNames.add(_nextTeamName())),
                icon: const Icon(Icons.add_rounded),
              ),
              child: Column(
                children: [
                  for (var index = 0; index < _teamNames.length; index++) ...[
                    TextFormField(
                      key: ValueKey('team-$index'),
                      initialValue: _teamNames[index],
                      decoration: InputDecoration(
                        labelText: 'Команда ${index + 1}',
                        prefixIcon: Icon(Icons.groups_rounded),
                        suffixIcon: _teamNames.length > 2
                            ? IconButton(
                                tooltip: 'Видалити команду',
                                onPressed: () =>
                                    setState(() => _teamNames.removeAt(index)),
                                icon: const Icon(Icons.remove_circle_outline),
                              )
                            : null,
                      ),
                      textInputAction: index + 1 == _teamNames.length
                          ? TextInputAction.done
                          : TextInputAction.next,
                      onChanged: (value) => _teamNames[index] = value,
                    ),
                    if (index + 1 < _teamNames.length)
                      const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            _SettingCard(
              icon: Icons.timer_outlined,
              title: 'Час ходу: $_roundDurationSeconds с',
              child: Slider(
                min: 15,
                max: 120,
                divisions: 21,
                value: _roundDurationSeconds.toDouble(),
                label: '$_roundDurationSeconds с',
                onChanged: (value) =>
                    setState(() => _roundDurationSeconds = value.round()),
              ),
            ),
            const SizedBox(height: 16),
            _SettingCard(
              icon: Icons.emoji_events_outlined,
              title: 'Очок до перемоги: $_targetScore',
              child: Slider(
                min: 10,
                max: 200,
                divisions: 19,
                value: _targetScore.toDouble(),
                label: '$_targetScore',
                onChanged: (value) =>
                    setState(() => _targetScore = value.round()),
              ),
            ),
            const SizedBox(height: 16),
            _SettingCard(
              icon: Icons.tune_rounded,
              title: 'Складність',
              child: SegmentedButton<Difficulty>(
                segments: const [
                  ButtonSegment(value: Difficulty.easy, label: Text('Легка')),
                  ButtonSegment(
                    value: Difficulty.medium,
                    label: Text('Середня'),
                  ),
                  ButtonSegment(value: Difficulty.hard, label: Text('Важка')),
                ],
                selected: {_difficulty},
                onSelectionChanged: (selection) {
                  setState(() => _difficulty = selection.first);
                },
              ),
            ),
            const SizedBox(height: 16),
            _SettingCard(
              icon: Icons.category_outlined,
              title: 'Категорії',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: WordCategory.values.map((category) {
                  return FilterChip(
                    label: Text(category.label),
                    selected: _selectedCategories.contains(category),
                    onSelected: (isSelected) {
                      setState(() {
                        if (isSelected) {
                          _selectedCategories.add(category);
                        } else {
                          _selectedCategories.remove(category);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: settings.canStart ? _startGame : null,
              child: const Text('Почати гру'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingCard extends StatelessWidget {
  const _SettingCard({
    required this.icon,
    required this.title,
    required this.child,
    this.action,
  });

  final IconData icon;
  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(icon, color: color, size: 20),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (action case final Widget action) action,
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, child: child),
          ],
        ),
      ),
    );
  }
}
