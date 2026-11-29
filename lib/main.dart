import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/unfinished_game_store.dart';
import 'data/dictionary_cache.dart';
import 'data/dictionary_sync_service.dart';
import 'data/remote_dictionary_api.dart';
import 'domain/saved_game.dart';
import 'screens/account_page.dart';
import 'screens/leaderboard_page.dart';
import 'screens/online_rooms_page.dart';
import 'screens/game_page.dart';
import 'screens/game_history_page.dart';
import 'screens/game_setup_page.dart';
import 'screens/how_to_play_page.dart';
import 'screens/profile_page.dart';
import 'screens/privacy_policy_page.dart';
import 'screens/statistics_page.dart';
import 'screens/server_dictionary_page.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DevAliasApp());
}

class DevAliasApp extends StatelessWidget {
  const DevAliasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DevAlias',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      locale: const Locale('uk'),
      supportedLocales: const [Locale('uk')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: MediaQuery.of(context).textScaler
              .clamp(minScaleFactor: 0.8, maxScaleFactor: 1.5),
        ),
        child: child!,
      ),
      home: const DevAliasHomePage(),
    );
  }
}

class DevAliasHomePage extends StatefulWidget {
  const DevAliasHomePage({super.key});

  @override
  State<DevAliasHomePage> createState() => _DevAliasHomePageState();
}

class _DevAliasHomePageState extends State<DevAliasHomePage>
    with WidgetsBindingObserver {
  final _unfinishedGameStore = createUnfinishedGameStore();
  SavedGame? _savedGame;
  Timer? _syncRetryTimer;
  var _isSynchronizingDictionary = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSavedGame();
    _synchronizeDictionaryInBackground();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncRetryTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncRetryTimer?.cancel();
      _syncRetryTimer = null;
      _synchronizeDictionaryInBackground();
    }
  }

  Future<void> _synchronizeDictionaryInBackground() async {
    if (_isSynchronizingDictionary) {
      return;
    }
    RemoteDictionaryApi? api;
    try {
      api = RemoteDictionaryApi.fromEnvironment();
    } on FormatException {
      return;
    }
    if (api == null) {
      return;
    }
    _isSynchronizingDictionary = true;
    try {
      await DictionarySyncService(
        remoteSource: api,
        cache: const SqliteDictionaryCache(),
      ).synchronize();
    } on Object {
      // A missing server or network must never prevent the offline game.
      _scheduleDictionaryRetry();
    } finally {
      api.close();
      _isSynchronizingDictionary = false;
    }
  }

  void _scheduleDictionaryRetry() {
    if (_syncRetryTimer != null || !mounted) {
      return;
    }
    _syncRetryTimer = Timer(const Duration(seconds: 30), () {
      _syncRetryTimer = null;
      _synchronizeDictionaryInBackground();
    });
  }

  Future<void> _loadSavedGame() async {
    try {
      final savedGame = await _unfinishedGameStore.load();
      if (mounted) {
        setState(() => _savedGame = savedGame);
      }
    } on Object {
      // The normal "New game" path remains available if local data is bad.
    }
  }

  void _openPage(BuildContext context, Widget page) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (context) => page));
  }

  void _openMoreMenu() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _MoreMenu(
        onOpen: (page) {
          Navigator.of(sheetContext).pop();
          _openPage(context, page);
        },
      ),
    );
  }

  Future<void> _continueGame() async {
    final savedGame = _savedGame;
    if (savedGame == null) {
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => GamePage(
          settings: savedGame.settings,
          words: savedGame.words,
          initialGame: savedGame,
        ),
      ),
    );
    await _loadSavedGame();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: TweenAnimationBuilder<double>(
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          tween: Tween(begin: 0, end: 1),
          builder: (context, animationValue, child) {
            return Opacity(
              opacity: animationValue,
              child: Transform.translate(
                offset: Offset(0, 24 * (1 - animationValue)),
                child: child,
              ),
            );
          },
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton.filledTonal(
                    tooltip: 'Обліковий запис',
                    onPressed: () => _openPage(context, const AccountPage()),
                    icon: const Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 18),
                Semantics(
                  label: 'Логотип DevAlias',
                  image: true,
                  child: _DevAliasLogo(),
                ),
                const SizedBox(height: 22),
                Text(
                  'DevAlias',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 10),
                Text(
                  'Пояснюй IT-слова. Вгадуй. Перемагай.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 14),
                const _OfflinePill(),
                const SizedBox(height: 42),
                FilledButton.icon(
                  onPressed: () => _openPage(context, const GameSetupPage()),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Нова гра'),
                ),
                if (_savedGame != null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _continueGame,
                    icon: const Icon(Icons.play_circle_outline_rounded),
                    label: const Text('Продовжити гру'),
                  ),
                ],
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: _openMoreMenu,
                  icon: const Icon(Icons.grid_view_rounded),
                  label: const Text('Ще можливості'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OfflinePill extends StatelessWidget {
  const _OfflinePill();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: .13),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.offline_bolt_rounded, size: 17, color: color),
              const SizedBox(width: 7),
              Text(
                'Працює без інтернету',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoreMenu extends StatelessWidget {
  const _MoreMenu({required this.onOpen});

  final ValueChanged<Widget> onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Ще можливості',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Профіль, результати та гра з друзями.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            _MenuTile(
              icon: Icons.person_rounded,
              label: 'Мій профіль',
              onTap: () => onOpen(const ProfilePage()),
            ),
            _MenuTile(
              icon: Icons.history_rounded,
              label: 'Історія ігор',
              onTap: () => onOpen(const GameHistoryPage()),
            ),
            _MenuTile(
              icon: Icons.insights_rounded,
              label: 'Статистика',
              onTap: () => onOpen(const StatisticsPage()),
            ),
            _MenuTile(
              icon: Icons.meeting_room_rounded,
              label: 'Онлайн-кімната',
              onTap: () => onOpen(const OnlineRoomsPage()),
            ),
            _MenuTile(
              icon: Icons.emoji_events_rounded,
              label: 'Таблиця лідерів',
              onTap: () => onOpen(const LeaderboardPage()),
            ),
            _MenuTile(
              icon: Icons.cloud_sync_rounded,
              label: 'Серверний словник',
              onTap: () => onOpen(const ServerDictionaryPage()),
            ),
            const Divider(height: 28),
            _MenuTile(
              icon: Icons.help_outline_rounded,
              label: 'Як грати',
              onTap: () => onOpen(const HowToPlayPage()),
            ),
            _MenuTile(
              icon: Icons.privacy_tip_outlined,
              label: 'Політика приватності',
              onTap: () => onOpen(const PrivacyPolicyPage()),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

class _DevAliasLogo extends StatelessWidget {
  const _DevAliasLogo();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 112,
        height: 112,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          borderRadius: BorderRadius.circular(28),
        ),
        child: const Icon(
          Icons.terminal_rounded,
          color: Colors.white,
          size: 64,
        ),
      ),
    );
  }
}
