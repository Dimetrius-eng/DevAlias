import 'dart:async';
import 'dart:math' as math;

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
  const DevAliasApp({super.key, this.reduceMotion = false});

  final bool reduceMotion;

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
      home: DevAliasHomePage(forceReducedMotion: reduceMotion),
    );
  }
}

class DevAliasHomePage extends StatefulWidget {
  const DevAliasHomePage({super.key, this.forceReducedMotion = false});

  final bool forceReducedMotion;

  @override
  State<DevAliasHomePage> createState() => _DevAliasHomePageState();
}

class _DevAliasHomePageState extends State<DevAliasHomePage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final _unfinishedGameStore = createUnfinishedGameStore();
  SavedGame? _savedGame;
  Timer? _syncRetryTimer;
  var _isSynchronizingDictionary = false;
  late final AnimationController _introController;
  late final AnimationController _ambientController;
  late final AnimationController _pulseController;
  var _reduceMotion = false;
  var _animationModeInitialized = false;

  @override
  void initState() {
    super.initState();
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
    WidgetsBinding.instance.addObserver(this);
    _loadSavedGame();
    _synchronizeDictionaryInBackground();
    WidgetsBinding.instance.addPostFrameCallback((_) => _playHomeEntrance());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion =
        widget.forceReducedMotion ||
        MediaQuery.maybeOf(context)?.disableAnimations == true;
    if (_animationModeInitialized && _reduceMotion == reduceMotion) {
      return;
    }
    _animationModeInitialized = true;
    _reduceMotion = reduceMotion;
    if (_reduceMotion) {
      _introController.value = 1;
      _ambientController.stop();
      _pulseController.stop();
    } else {
      _ambientController.repeat();
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncRetryTimer?.cancel();
    _introController.dispose();
    _ambientController.dispose();
    _pulseController.dispose();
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
        .push(MaterialPageRoute<void>(builder: (context) => page))
        .then((_) => _playHomeEntrance());
  }

  void _playHomeEntrance() {
    if (!mounted || _reduceMotion) {
      return;
    }
    _introController.forward(from: 0);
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
    _playHomeEntrance();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: AnimatedBuilder(
          animation: Listenable.merge([
            _introController,
            _ambientController,
            _pulseController,
          ]),
          builder: (context, _) => LayoutBuilder(
            builder: (context, constraints) => SizedBox(
              height: constraints.maxHeight,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _HomeBackdrop(progress: _ambientController.value),
                  ),
                  Positioned(
                    top: 12,
                    right: 24,
                    child: IconButton.filledTonal(
                      tooltip: 'Обліковий запис',
                      onPressed: () => _openPage(context, const AccountPage()),
                      icon: const Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  Positioned(
                    top: constraints.maxHeight * .13,
                    left: 24,
                    right: 24,
                    child: Semantics(
                      label: 'Логотип DevAlias',
                      image: true,
                      child: _BrandHero(
                        drawProgress: Curves.easeOutCubic.transform(
                          _introController.value,
                        ),
                        scale:
                            1 +
                            Curves.easeInOut.transform(_pulseController.value) *
                                .024,
                      ),
                    ),
                  ),
                  Positioned(
                    top: constraints.maxHeight * .61,
                    left: 24,
                    right: 24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton.icon(
                          onPressed: () =>
                              _openPage(context, const GameSetupPage()),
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
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _openMoreMenu,
                          icon: const Icon(Icons.grid_view_rounded),
                          label: const Text('Ще можливості'),
                        ),
                      ],
                    ),
                  ),
                  const Positioned(
                    bottom: 18,
                    left: 24,
                    right: 24,
                    child: _CompanyMark(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandHero extends StatelessWidget {
  const _BrandHero({required this.drawProgress, required this.scale});

  final double drawProgress;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Transform.scale(
      scale: scale,
      child: SizedBox(
        height: 230,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: const Size.square(218),
              painter: _CodeMarkPainter(
                color: scheme.primary.withValues(alpha: .28),
                progress: drawProgress,
              ),
            ),
            Text(
              'DevAlias',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontSize: 46,
                letterSpacing: -1.8,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white
                    : AppTheme.ink,
                shadows: const [
                  Shadow(color: Color(0x99000000), blurRadius: 12),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompanyMark extends StatelessWidget {
  const _CompanyMark();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF667095)
        : const Color(0xFF536079);
    return Center(
      child: Semantics(
        label: 'Dimetrius Engine',
        child: SizedBox(
          width: 164,
          height: 32,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Positioned(
                bottom: 0,
                child: Text(
                  'DIMETRIUS',
                  style: TextStyle(
                    color: color,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                  ),
                ),
              ),
              Positioned(
                top: 0,
                right: -4,
                child: Text(
                  'engine',
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeBackdrop extends StatelessWidget {
  const _HomeBackdrop({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _HomeBackdropPainter(
          primary: Theme.of(context).colorScheme.primary,
          accent: Theme.of(context).colorScheme.secondary,
          isDark: Theme.of(context).brightness == Brightness.dark,
          progress: progress,
        ),
      ),
    );
  }
}

class _HomeBackdropPainter extends CustomPainter {
  const _HomeBackdropPainter({
    required this.primary,
    required this.accent,
    required this.isDark,
    required this.progress,
  });

  final Color primary;
  final Color accent;
  final bool isDark;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final top = Paint()
      ..color = isDark ? const Color(0xFF20365E) : const Color(0xFFDDF5F0);
    final lower = Paint()
      ..color = isDark ? const Color(0xFF111935) : Colors.white;
    final split = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * .55)
      ..quadraticBezierTo(
        size.width * .5,
        size.height * .68,
        0,
        size.height * .55,
      )
      ..close();
    canvas.drawRect(Offset.zero & size, lower);
    canvas.drawPath(split, top);
    final faint = Paint()
      ..color = primary.withValues(alpha: isDark ? .13 : .17);
    final line = Paint()
      ..color = primary.withValues(alpha: isDark ? .28 : .34)
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;
    final accentPaint = Paint()..color = accent.withValues(alpha: .2);
    final travelA = (progress * 1.28) % 1.28 - .14;
    final travelB = (progress * 1.08 + .46) % 1.28 - .14;
    final travelLine = (progress * 1.22 + .2) % 1.42 - .21;
    canvas.drawCircle(
      Offset(
        size.width * travelA,
        size.height * (.19 + math.sin(progress * math.pi * 2) * .035),
      ),
      26,
      faint,
    );
    canvas.drawCircle(
      Offset(
        size.width * travelB,
        size.height * (.34 + math.cos(progress * math.pi * 2) * .045),
      ),
      14,
      accentPaint,
    );
    canvas.drawLine(
      Offset(size.width * (travelLine - .18), size.height * .47),
      Offset(size.width * travelLine, size.height * .41),
      line,
    );
    canvas.drawLine(
      Offset(size.width * (1.15 - travelLine), size.height * .43),
      Offset(size.width * (.97 - travelLine), size.height * .37),
      line,
    );
    canvas.drawCircle(
      Offset(
        size.width * ((progress * 1.7 + .08) % 1.3 - .15),
        size.height * .43,
      ),
      4,
      faint,
    );
    canvas.drawCircle(
      Offset(
        size.width * ((progress * 1.45 + .74) % 1.3 - .15),
        size.height * .49,
      ),
      4,
      faint,
    );
  }

  @override
  bool shouldRepaint(_HomeBackdropPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.accent != accent ||
      oldDelegate.isDark != isDark ||
      oldDelegate.progress != progress;
}

class _CodeMarkPainter extends CustomPainter {
  const _CodeMarkPainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.width * .075
      ..strokeCap = StrokeCap.square
      ..style = PaintingStyle.stroke;
    final middle = size.width / 2;
    final top = size.height * .2;
    final bottom = size.height * .8;
    final left = size.width * .2;
    final right = size.width * .8;
    final paths = [
      Path()
        ..moveTo(size.width * .39, top)
        ..lineTo(left, size.height / 2),
      Path()
        ..moveTo(size.width * .61, top)
        ..lineTo(right, size.height / 2),
      Path()
        ..moveTo(middle + 14, top - 8)
        ..lineTo(middle - 14, bottom + 8),
      Path()
        ..moveTo(left, size.height / 2)
        ..lineTo(size.width * .39, bottom),
      Path()
        ..moveTo(right, size.height / 2)
        ..lineTo(size.width * .61, bottom),
    ];
    final visiblePaths = progress * paths.length;
    for (var index = 0; index < paths.length; index++) {
      final visiblePart = (visiblePaths - index).clamp(0.0, 1.0);
      if (visiblePart == 0) {
        continue;
      }
      final metric = paths[index].computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * visiblePart),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_CodeMarkPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.progress != progress;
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
