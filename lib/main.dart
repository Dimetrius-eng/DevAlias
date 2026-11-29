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

class DevAliasApp extends StatefulWidget {
  const DevAliasApp({super.key, this.reduceMotion = false});

  final bool reduceMotion;

  @override
  State<DevAliasApp> createState() => _DevAliasAppState();
}

class _DevAliasAppState extends State<DevAliasApp> {
  ThemeMode _themeMode = ThemeMode.system;

  void _toggleTheme(Brightness currentBrightness) {
    setState(() {
      _themeMode = currentBrightness == Brightness.dark
          ? ThemeMode.light
          : ThemeMode.dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DevAlias',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _themeMode,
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
      home: DevAliasHomePage(
        forceReducedMotion: widget.reduceMotion,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class DevAliasHomePage extends StatefulWidget {
  const DevAliasHomePage({
    super.key,
    this.forceReducedMotion = false,
    this.onToggleTheme,
  });

  final bool forceReducedMotion;
  final ValueChanged<Brightness>? onToggleTheme;

  @override
  State<DevAliasHomePage> createState() => _DevAliasHomePageState();
}

class _DevAliasHomePageState extends State<DevAliasHomePage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const _ambientTimeline = Duration(days: 3650);
  static const _ambientCycleSeconds = 12;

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
      duration: const Duration(milliseconds: 1800),
    );
    _ambientController = AnimationController(
      vsync: this,
      duration: _ambientTimeline,
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    WidgetsBinding.instance.addObserver(this);
    _loadSavedGame();
    _synchronizeDictionaryInBackground();
    _scheduleInitialEntrance();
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
      if (_ambientController.isCompleted) {
        _ambientController.reset();
      }
      _ambientController.forward();
      _pulseController.repeat(reverse: true);
    }
  }

  void _scheduleInitialEntrance() {
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 280));
      _playHomeEntrance();
    });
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
                    child: _HomeBackdrop(
                      progress:
                          _ambientController.value *
                          _ambientTimeline.inSeconds /
                          _ambientCycleSeconds,
                    ),
                  ),
                  Positioned(
                    top: 12,
                    left: 24,
                    right: 24,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton.filledTonal(
                          tooltip:
                              Theme.of(context).brightness == Brightness.dark
                              ? 'Увімкнути світлу тему'
                              : 'Увімкнути темну тему',
                          onPressed: widget.onToggleTheme == null
                              ? null
                              : () => widget.onToggleTheme!(
                                  Theme.of(context).brightness,
                                ),
                          icon: Icon(
                            Theme.of(context).brightness == Brightness.dark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
                          ),
                        ),
                        IconButton.filledTonal(
                          tooltip: 'Обліковий запис',
                          onPressed: () =>
                              _openPage(context, const AccountPage()),
                          icon: const Icon(Icons.person_outline_rounded),
                        ),
                      ],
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
                                .075,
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
    return SizedBox(
      height: 230,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size.square(218),
            painter: _CodeMarkPainter(
              color: scheme.primary.withValues(
                alpha: .72 - (.42 * drawProgress),
              ),
              maskColor: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF20365E)
                  : const Color(0xFFEAF3FF),
              progress: drawProgress,
            ),
          ),
          Transform.scale(
            scale: scale,
            child: Text(
              'DevAlias',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontSize: 46,
                letterSpacing: -1.8,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white
                    : AppTheme.ink,
                shadows: Theme.of(context).brightness == Brightness.dark
                    ? const [Shadow(color: Color(0x99000000), blurRadius: 12)]
                    : null,
              ),
            ),
          ),
        ],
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
      ..color = isDark ? const Color(0xFF20365E) : const Color(0xFFEAF3FF);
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
    final logoSafeArea = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            size.width * .16,
            size.height * .22,
            size.width * .68,
            size.height * .33,
          ),
          const Radius.circular(44),
        ),
      );
    canvas.save();
    canvas.clipPath(split);

    for (var meteorIndex = 0; meteorIndex < _meteors.length; meteorIndex++) {
      final meteor = _meteors[meteorIndex];
      final cycle = (progress * meteor.speed + meteor.phase) % 1;
      final head = Offset.lerp(
        Offset(size.width * meteor.start.dx, size.height * meteor.start.dy),
        Offset(size.width * meteor.end.dx, size.height * meteor.end.dy),
        cycle,
      )!;
      final visibleLength = cycle < .68
          ? meteor.length
          : meteor.length * (1 - (cycle - .68) / .32);
      final tailProgress = math.max(0.0, cycle - visibleLength);
      final tail = Offset.lerp(
        Offset(size.width * meteor.start.dx, size.height * meteor.start.dy),
        Offset(size.width * meteor.end.dx, size.height * meteor.end.dy),
        tailProgress,
      )!;
      _paintCodeStream(
        canvas: canvas,
        tail: tail,
        head: head,
        streamIndex: meteorIndex,
        color: primary.withValues(
          alpha: isDark ? meteor.opacity + .1 : meteor.opacity + .16,
        ),
      );
    }

    for (var index = 0; index < 28; index++) {
      final seed = index * .173;
      final x = ((progress * (.72 + (index % 5) * .09) + seed) % 1.32) - .16;
      final y =
          .07 +
          ((index * .137) % .48) +
          math.sin((progress + seed) * math.pi * 2) * .024;
      final point = Offset(size.width * x, size.height * y);
      if (logoSafeArea.contains(point)) {
        continue;
      }
      final radius = 2 + (index % 4) * .75;
      final color = index % 5 == 0 ? accent : primary;
      canvas.drawCircle(
        point,
        radius,
        Paint()..color = color.withValues(alpha: isDark ? .24 : .3),
      );
    }
    canvas.restore();
  }

  void _paintCodeStream({
    required Canvas canvas,
    required Offset tail,
    required Offset head,
    required int streamIndex,
    required Color color,
  }) {
    const characters = 'abcdefghijklmnopqrstuvwxyz0123456789{}[]<>/#@*+=;';
    final delta = head - tail;
    final distance = delta.distance;
    if (distance < 12) {
      return;
    }
    final glyphCount = math.min(34, math.max(7, (distance / 18).floor()));
    final angle = math.atan2(delta.dy, delta.dx);
    final changingSeed = (progress * 26).floor();
    for (var glyphIndex = 0; glyphIndex < glyphCount; glyphIndex++) {
      final fraction = glyphCount == 1 ? .5 : glyphIndex / (glyphCount - 1);
      final point = Offset.lerp(tail, head, fraction)!;
      final character =
          characters[(changingSeed + streamIndex * 17 + glyphIndex * 11) %
              characters.length];
      final painter = TextPainter(
        text: TextSpan(
          text: character,
          style: TextStyle(
            color: color,
            fontSize: 8.5 + (streamIndex % 3),
            fontWeight: FontWeight.w700,
            fontFamily: 'monospace',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(point.dx, point.dy);
      canvas.rotate(angle);
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_HomeBackdropPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.accent != accent ||
      oldDelegate.isDark != isDark ||
      oldDelegate.progress != progress;
}

class _MeteorSpec {
  const _MeteorSpec({
    required this.start,
    required this.end,
    required this.speed,
    required this.phase,
    required this.length,
    required this.opacity,
    required this.width,
  });

  final Offset start;
  final Offset end;
  final double speed;
  final double phase;
  final double length;
  final double opacity;
  final double width;
}

const _meteors = <_MeteorSpec>[
  _MeteorSpec(
    start: Offset(-.3, .06),
    end: Offset(1.3, .31),
    speed: 1.00,
    phase: .02,
    length: .82,
    opacity: .44,
    width: 1.4,
  ),
  _MeteorSpec(
    start: Offset(1.3, .1),
    end: Offset(-.3, .37),
    speed: .83,
    phase: .36,
    length: .76,
    opacity: .32,
    width: 1.1,
  ),
  _MeteorSpec(
    start: Offset(-.28, .48),
    end: Offset(1.28, .18),
    speed: .92,
    phase: .62,
    length: .8,
    opacity: .38,
    width: 1.3,
  ),
  _MeteorSpec(
    start: Offset(1.3, .49),
    end: Offset(-.3, .2),
    speed: 1.15,
    phase: .12,
    length: .73,
    opacity: .4,
    width: 1.5,
  ),
  _MeteorSpec(
    start: Offset(-.3, .26),
    end: Offset(1.3, .54),
    speed: .74,
    phase: .78,
    length: .85,
    opacity: .3,
    width: 1.0,
  ),
  _MeteorSpec(
    start: Offset(1.28, .28),
    end: Offset(-.28, .55),
    speed: .96,
    phase: .52,
    length: .79,
    opacity: .36,
    width: 1.2,
  ),
  _MeteorSpec(
    start: Offset(-.3, .13),
    end: Offset(1.3, .07),
    speed: 1.22,
    phase: .21,
    length: .7,
    opacity: .34,
    width: 1.0,
  ),
  _MeteorSpec(
    start: Offset(1.3, .42),
    end: Offset(-.3, .12),
    speed: .88,
    phase: .68,
    length: .77,
    opacity: .4,
    width: 1.3,
  ),
  _MeteorSpec(
    start: Offset(-.3, .54),
    end: Offset(1.3, .39),
    speed: 1.08,
    phase: .44,
    length: .81,
    opacity: .36,
    width: 1.1,
  ),
  _MeteorSpec(
    start: Offset(1.3, .58),
    end: Offset(-.3, .44),
    speed: .79,
    phase: .9,
    length: .84,
    opacity: .3,
    width: 1.0,
  ),
];

class _CodeMarkPainter extends CustomPainter {
  const _CodeMarkPainter({
    required this.color,
    required this.maskColor,
    required this.progress,
  });

  final Color color;
  final Color maskColor;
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
      final visiblePath = metric.extractPath(0, metric.length * visiblePart);
      canvas.drawPath(
        visiblePath,
        Paint()
          ..color = maskColor
          ..strokeWidth = size.width * .098
          ..strokeCap = StrokeCap.square
          ..style = PaintingStyle.stroke,
      );
      canvas.drawPath(visiblePath, paint);
    }
  }

  @override
  bool shouldRepaint(_CodeMarkPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.maskColor != maskColor ||
      oldDelegate.progress != progress;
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
