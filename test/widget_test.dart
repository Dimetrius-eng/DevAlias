import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:devalias/domain/difficulty.dart';
import 'package:devalias/domain/game_settings.dart';
import 'package:devalias/domain/game_word.dart';
import 'package:devalias/domain/round_word_result.dart';
import 'package:devalias/domain/saved_game.dart';
import 'package:devalias/domain/team.dart';
import 'package:devalias/domain/word_category.dart';
import 'package:devalias/data/theme_mode_store.dart';
import 'package:devalias/main.dart';
import 'package:devalias/screens/game_page.dart';
import 'package:devalias/screens/account_page.dart';
import 'package:devalias/screens/server_dictionary_page.dart';
import 'package:devalias/theme/app_theme.dart';

void main() {
  testWidgets('DevAlias start screen keeps the primary action focused', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const DevAliasApp(reduceMotion: true, enableAds: false),
    );
    await tester.pumpAndSettle();

    expect(find.text('DevAlias'), findsOneWidget);
    expect(find.text('Нова гра'), findsOneWidget);
    expect(find.text('DIMETRIUS'), findsOneWidget);
    expect(find.text('engine'), findsOneWidget);
    expect(find.text('Працює без інтернету'), findsNothing);
    expect(find.text('Пояснюй IT-слова. Вгадуй. Перемагай.'), findsNothing);
    expect(find.text('Ще можливості'), findsNothing);
    expect(find.text('Правила'), findsOneWidget);
    expect(find.text('Історія ігор'), findsNothing);
    expect(
      tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .theme
          ?.colorScheme
          .primary,
      AppTheme.light.colorScheme.primary,
    );

    await tester.tap(find.byTooltip('Ще можливості'));
    await tester.pumpAndSettle();

    expect(find.text('Налаштування'), findsOneWidget);
    expect(find.text('Мій профіль'), findsOneWidget);
    expect(find.text('Серверний словник'), findsOneWidget);
    expect(find.text('Як грати'), findsNothing);
  });

  testWidgets('New game page lets a player choose turn duration', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const DevAliasApp(reduceMotion: true, enableAds: false),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Нова гра'));
    await tester.pumpAndSettle();

    expect(find.text('Налаштування гри'), findsOneWidget);

    final slider = find.byType(Slider).first;
    await tester.drag(slider, const Offset(80, 0));
    await tester.pump();
    expect(find.textContaining('Час ходу:'), findsOneWidget);
  });

  testWidgets('Adding a team immediately generates its name', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const DevAliasApp(reduceMotion: true, enableAds: false),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Нова гра'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Додати команду'));
    await tester.pump();

    final newTeamField = find.byKey(const ValueKey('team-2'));
    expect(newTeamField, findsOneWidget);
    expect(
      tester.widget<TextFormField>(newTeamField).initialValue,
      isNot(equals('Команда 3')),
    );
  });

  testWidgets('Home menu offers system, light, and dark themes', (
    WidgetTester tester,
  ) async {
    final themeStore = MemoryThemeModeStore();
    await tester.pumpWidget(
      DevAliasApp(
        reduceMotion: true,
        enableAds: false,
        themeModeStore: themeStore,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Ще можливості'), findsOneWidget);
    await tester.tap(find.byTooltip('Ще можливості'));
    await tester.pumpAndSettle();

    expect(find.text('Тема: Системна'), findsOneWidget);
    await tester.tap(find.text('Тема: Системна'));
    await tester.pumpAndSettle();

    expect(find.text('Системна'), findsOneWidget);
    expect(find.text('Світла'), findsOneWidget);
    expect(find.text('Темна'), findsOneWidget);
    await tester.tap(find.text('Темна'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(themeStore.themeMode, ThemeMode.dark);
  });

  testWidgets('Game controls advance cards and count guessed terms', (
    WidgetTester tester,
  ) async {
    const firstTeamName = 'Кіберкоти';
    const secondTeamName = 'Бітники';
    final settings = GameSettings(
      firstTeam: const Team(name: firstTeamName),
      secondTeam: const Team(name: secondTeamName),
      roundDuration: const Duration(seconds: 60),
      roundCount: 1,
      difficulty: Difficulty.medium,
      categories: {WordCategory.generalIt},
    );
    const words = [
      GameWord(
        id: 'algorithm',
        term: 'Алгоритм',
        difficulty: Difficulty.medium,
        category: WordCategory.generalIt,
      ),
      GameWord(
        id: 'compiler',
        term: 'Компілятор',
        difficulty: Difficulty.medium,
        category: WordCategory.generalIt,
      ),
      GameWord(
        id: 'repository',
        term: 'Репозиторій',
        difficulty: Difficulty.medium,
        category: WordCategory.generalIt,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(settings: settings, words: words),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Хід 1 • до 10'), findsOneWidget);
    expect(find.text('$firstTeamName пояснює'), findsOneWidget);
    expect(find.text('Алгоритм'), findsOneWidget);
    expect(
      find.text('$firstTeamName: 0  •  $secondTeamName: 0'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('word-transition')), findsOneWidget);

    await tester.tap(find.text('Вгадано'));
    await tester.pumpAndSettle();

    expect(
      find.text('$firstTeamName: 1  •  $secondTeamName: 0'),
      findsOneWidget,
    );
    expect(find.text('Компілятор'), findsOneWidget);

    await tester.fling(
      find.byKey(const ValueKey('game-card')),
      const Offset(-500, 0),
      1000,
    );
    await tester.pumpAndSettle();

    expect(
      find.text('$firstTeamName: 1  •  $secondTeamName: 0'),
      findsOneWidget,
    );
    expect(find.text('Репозиторій'), findsOneWidget);

    await tester.fling(
      find.byKey(const ValueKey('game-card')),
      const Offset(500, 0),
      1000,
    );
    await tester.pumpAndSettle();

    expect(
      find.text('$firstTeamName: 2  •  $secondTeamName: 0'),
      findsOneWidget,
    );
    expect(find.text('Алгоритм'), findsOneWidget);
  });

  testWidgets('Round timer pauses and finishes with the last word', (
    WidgetTester tester,
  ) async {
    final settings = GameSettings(
      firstTeam: const Team(name: 'Команда 1'),
      secondTeam: const Team(name: 'Команда 2'),
      roundDuration: const Duration(seconds: 2),
      roundCount: 1,
      difficulty: Difficulty.medium,
      categories: {WordCategory.generalIt},
    );
    const words = [
      GameWord(
        id: 'test-word',
        term: 'Тестовий термін',
        difficulty: Difficulty.medium,
        category: WordCategory.generalIt,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(settings: settings, words: words),
      ),
    );

    expect(find.text('00:02'), findsOneWidget);

    await tester.tap(find.byTooltip('Пауза'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('Гра на паузі'), findsOneWidget);
    expect(find.text('00:02'), findsOneWidget);

    await tester.tap(find.byTooltip('Продовжити'));
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('Час вийшов'), findsOneWidget);
    expect(find.text('Останній термін: Тестовий термін'), findsOneWidget);
  });

  testWidgets('Saved game restores the exact visible turn state', (
    WidgetTester tester,
  ) async {
    final settings = GameSettings(
      firstTeam: const Team(name: 'Frontend'),
      secondTeam: const Team(name: 'Backend'),
      roundDuration: const Duration(seconds: 60),
      roundCount: 2,
      difficulty: Difficulty.medium,
      categories: {WordCategory.generalIt},
    );
    const words = [
      GameWord(
        id: 'first-word',
        term: 'Алгоритм',
        difficulty: Difficulty.medium,
        category: WordCategory.generalIt,
      ),
      GameWord(
        id: 'second-word',
        term: 'Контейнер',
        difficulty: Difficulty.medium,
        category: WordCategory.generalIt,
      ),
    ];
    final savedGame = SavedGame(
      settings: settings,
      words: words,
      currentWordId: 'second-word',
      roundIndex: 1,
      firstTeamScore: 1,
      secondTeamScore: 0,
      secondsRemaining: 37,
      isPaused: true,
      isRoundFinished: false,
      roundHistory: const [],
      gameHistory: [
        RoundWordResult(
          word: words[0],
          teamName: 'Frontend',
          outcome: WordOutcome.guessed,
        ),
      ],
      completedRoundHistories: [
        [
          RoundWordResult(
            word: words[0],
            teamName: 'Frontend',
            outcome: WordOutcome.guessed,
          ),
        ],
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(
          settings: settings,
          words: words,
          initialGame: savedGame,
        ),
      ),
    );

    expect(find.text('Хід 1 • до 10'), findsOneWidget);
    expect(find.text('Backend пояснює'), findsOneWidget);
    expect(find.text('Frontend: 1  •  Backend: 0'), findsOneWidget);
    expect(find.text('00:37'), findsOneWidget);
    expect(find.text('Гра на паузі'), findsOneWidget);
    expect(find.text('Контейнер'), findsOneWidget);
  });

  testWidgets('Round summary shows guessed and skipped word history', (
    WidgetTester tester,
  ) async {
    final settings = GameSettings(
      firstTeam: const Team(name: 'Команда 1'),
      secondTeam: const Team(name: 'Команда 2'),
      roundDuration: const Duration(seconds: 3),
      roundCount: 1,
      difficulty: Difficulty.medium,
      categories: {WordCategory.generalIt},
    );
    const words = [
      GameWord(
        id: 'first-word',
        term: 'Перше слово',
        difficulty: Difficulty.medium,
        category: WordCategory.generalIt,
      ),
      GameWord(
        id: 'second-word',
        term: 'Друге слово',
        difficulty: Difficulty.medium,
        category: WordCategory.generalIt,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(settings: settings, words: words),
      ),
    );
    await tester.tap(find.text('Вгадано'));
    await tester.pump();
    await tester.tap(find.text('Пропущено'));
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('Підсумок раунду'), findsOneWidget);
    expect(find.text('У раунді: +1 бал'), findsOneWidget);
    expect(find.text('Вгадані (1)'), findsOneWidget);
    expect(find.text('Пропущені (1)'), findsOneWidget);
    expect(find.text('Перше слово'), findsOneWidget);
    expect(find.text('Друге слово'), findsOneWidget);
  });

  testWidgets('Teams rotate until one reaches the target score', (
    WidgetTester tester,
  ) async {
    final settings = GameSettings(
      firstTeam: const Team(name: 'Команда 1'),
      secondTeam: const Team(name: 'Команда 2'),
      roundDuration: const Duration(seconds: 1),
      targetScore: 1,
      difficulty: Difficulty.medium,
      categories: {WordCategory.generalIt},
    );
    const words = [
      GameWord(
        id: 'test-word',
        term: 'Тестовий термін',
        difficulty: Difficulty.medium,
        category: WordCategory.generalIt,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(settings: settings, words: words),
      ),
    );
    await tester.tap(find.text('Вгадано'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Показати підсумок партії'));
    await tester.pump();

    expect(find.text('Партію завершено'), findsOneWidget);
    expect(find.text('Команда 1 перемагає'), findsOneWidget);
    expect(find.text('Історія слів'), findsOneWidget);
    expect(find.text('Тестовий термін — Команда 1'), findsOneWidget);

    final replayButton = find.text('Зіграти ще раз');
    await tester.ensureVisible(replayButton);
    await tester.tap(replayButton);
    await tester.pump();

    expect(find.text('Хід 1 • до 1'), findsOneWidget);
    expect(find.text('Команда 1 пояснює'), findsOneWidget);
    expect(find.text('Команда 1: 0  •  Команда 2: 0'), findsOneWidget);
    expect(find.text('00:01'), findsOneWidget);
  });

  testWidgets('How to play button opens the rules page', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const DevAliasApp(reduceMotion: true, enableAds: false),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Правила'));
    await tester.pumpAndSettle();

    expect(find.text('Правила DevAlias'), findsOneWidget);
  });

  testWidgets('Game history opens from the start screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const DevAliasApp(reduceMotion: true, enableAds: false),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ще можливості'));
    await tester.pumpAndSettle();
    final historyButton = find.text('Історія ігор');
    await tester.ensureVisible(historyButton);
    await tester.tap(historyButton);
    await tester.pumpAndSettle();

    expect(find.text('Історія ігор'), findsOneWidget);
    expect(
      find.textContaining('Тут з’являться завершені партії'),
      findsOneWidget,
    );
  });

  testWidgets('Statistics opens from the start screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const DevAliasApp(reduceMotion: true, enableAds: false),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ще можливості'));
    await tester.pumpAndSettle();
    final statisticsButton = find.text('Статистика');
    await tester.ensureVisible(statisticsButton);
    await tester.tap(statisticsButton);
    await tester.pumpAndSettle();

    expect(find.text('Ваш прогрес'), findsOneWidget);
    expect(find.text('Досягнення'), findsOneWidget);
  });

  testWidgets('Server dictionary page explains setup without an API address', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ServerDictionaryPage()));

    expect(find.text('Серверний словник'), findsOneWidget);
    expect(find.textContaining('Адресу API ще не задано'), findsOneWidget);
    expect(find.textContaining('DEVALIAS_API_BASE_URL'), findsOneWidget);
  });

  testWidgets('Account page explains API setup when no server is configured', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AccountPage()));
    await tester.pumpAndSettle();

    expect(find.text('Обліковий запис'), findsOneWidget);
    expect(find.textContaining('DEVALIAS_API_BASE_URL'), findsOneWidget);
  });

  testWidgets('Local profile opens from the start screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const DevAliasApp(reduceMotion: true, enableAds: false),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ще можливості'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Мій профіль'));
    await tester.pumpAndSettle();

    expect(find.text('Мій профіль'), findsOneWidget);
    expect(find.text('Оберіть аватар'), findsOneWidget);
    expect(find.text('Зберегти профіль'), findsOneWidget);
  });
}
