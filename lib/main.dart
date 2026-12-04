import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'data/unfinished_game_store.dart';
import 'data/theme_mode_store.dart';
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
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const DevAliasApp());
}

class DevAliasApp extends StatefulWidget {
  const DevAliasApp({
    super.key,
    this.reduceMotion = false,
    this.enableAds = true,
    this.themeModeStore,
  });

  final bool reduceMotion;
  final bool enableAds;
  final ThemeModeStore? themeModeStore;

  @override
  State<DevAliasApp> createState() => _DevAliasAppState();
}

class _DevAliasAppState extends State<DevAliasApp> {
  ThemeMode _themeMode = ThemeMode.system;
  late final ThemeModeStore _themeModeStore;
  var _showStartup = true;
  var _hasSelectedTheme = false;

  @override
  void initState() {
    super.initState();
    _themeModeStore = widget.themeModeStore ?? SecureThemeModeStore();
    _loadThemeMode();
    if (widget.reduceMotion) {
      _showStartup = false;
    } else {
      Timer(const Duration(milliseconds: 780), () {
        if (mounted) {
          setState(() => _showStartup = false);
        }
      });
    }
    if (widget.enableAds && (Platform.isAndroid || Platform.isIOS)) {
      unawaited(MobileAds.instance.initialize());
    }
  }

  Future<void> _loadThemeMode() async {
    try {
      final themeMode = await _themeModeStore.load();
      if (mounted && !_hasSelectedTheme) {
        setState(() => _themeMode = themeMode);
      }
    } on Object {
      // A missing secure-storage service must not block app startup.
    }
  }

  void _setThemeMode(ThemeMode themeMode) {
    setState(() {
      _hasSelectedTheme = true;
      _themeMode = themeMode;
    });
    unawaited(_saveThemeMode(themeMode));
  }

  Future<void> _saveThemeMode(ThemeMode themeMode) async {
    try {
      await _themeModeStore.save(themeMode);
    } on Object {
      // The visible choice remains active even if device storage is unavailable.
    }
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
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 640),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: _startupTransition,
        child: _showStartup
            ? const _StartupScreen(key: ValueKey('startup'))
            : DevAliasHomePage(
                key: const ValueKey('home'),
                forceReducedMotion: widget.reduceMotion,
                adsEnabled: widget.enableAds,
                themeMode: _themeMode,
                onThemeModeChanged: _setThemeMode,
              ),
      ),
    );
  }

  Widget _startupTransition(Widget child, Animation<double> animation) {
    final isStartup = child.key == const ValueKey('startup');
    if (isStartup) {
      return AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, splash) {
          final leaving = 1 - animation.value;
          return Opacity(
            opacity: animation.value,
            child: Transform.scale(
              scale: 1 + leaving * .08,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: leaving * 10,
                  sigmaY: leaving * 10,
                ),
                child: splash,
              ),
            ),
          );
        },
      );
    }
    return FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween<double>(begin: 1.035, end: 1).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: child,
      ),
    );
  }
}

class _StartupScreen extends StatefulWidget {
  const _StartupScreen({super.key});

  @override
  State<_StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<_StartupScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark
        ? const Color(0xFF111935)
        : const Color(0xFFF7FBFF);
    final markColor = isDark
        ? Theme.of(context).colorScheme.primary
        : const Color(0xFFF57C00);
    return ColoredBox(
      color: background,
      child: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final progress = Curves.easeOutCubic.transform(_controller.value);
            return Transform.scale(
              scale: .82 + progress * .18,
              child: Opacity(
                opacity: progress,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomPaint(
                      size: const Size.square(128),
                      painter: _CodeMarkPainter(
                        color: markColor.withValues(alpha: .9),
                        maskColor: background,
                        progress: progress,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'DevAlias',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            color: isDark ? Colors.white : AppTheme.ink,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.2,
                          ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class DevAliasHomePage extends StatefulWidget {
  const DevAliasHomePage({
    super.key,
    this.forceReducedMotion = false,
    this.adsEnabled = true,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
  });

  final bool forceReducedMotion;
  final bool adsEnabled;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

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
        .then((_) {
          _loadSavedGame();
          _playHomeEntrance();
        });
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
        themeMode: widget.themeMode,
        onThemeModeChanged: widget.onThemeModeChanged,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        body: AnimatedBuilder(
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
                  SafeArea(
                    child: Stack(
                      children: [
                        Positioned(
                          top: 12,
                          left: 24,
                          right: 24,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: IconButton.filledTonal(
                              tooltip: 'Ще можливості',
                              onPressed: _openMoreMenu,
                              icon: const Icon(Icons.grid_view_rounded),
                            ),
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
                                  Curves.easeInOut.transform(
                                        _pulseController.value,
                                      ) *
                                      .075,
                            ),
                          ),
                        ),
                        Positioned(
                          top: constraints.maxHeight * .58,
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
                                  icon: const Icon(
                                    Icons.play_circle_outline_rounded,
                                  ),
                                  label: const Text('Продовжити гру'),
                                ),
                              ],
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _openPage(context, const HowToPlayPage()),
                                icon: const Icon(Icons.help_outline_rounded),
                                label: const Text('Правила'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: widget.adsEnabled ? 8 : 18,
                            ),
                            child: const _CompanyMark(),
                          ),
                          if (widget.adsEnabled) const _HomeBannerAd(),
                        ],
                      ),
                    ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 230,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size.square(218),
            painter: _CodeMarkPainter(
              color: (isDark ? scheme.primary : const Color(0xFFF57C00))
                  .withValues(
                    alpha: isDark
                        ? .72 - (.42 * drawProgress)
                        : .72 - (.12 * drawProgress),
                  ),
              maskColor: isDark
                  ? const Color(0xFF20365E)
                  : const Color(0xFFCFE8FF),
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
                color: isDark ? Colors.white : AppTheme.ink,
                shadows: isDark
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
        : const Color(0xFF3B6F9E);
    return Center(
      child: Semantics(
        label: 'Dimetrius Engine',
        child: SizedBox(
          width: 190,
          height: 34,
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
                right: 4,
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

class _HomeBannerAd extends StatefulWidget {
  const _HomeBannerAd();

  @override
  State<_HomeBannerAd> createState() => _HomeBannerAdState();
}

class _HomeBannerAdState extends State<_HomeBannerAd> {
  BannerAd? _banner;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_banner == null) {
      _loadBanner();
    }
  }

  void _loadBanner() {
    final adUnitId = _AdMobIds.bannerAdUnitId;
    if (adUnitId == null) {
      return;
    }
    final banner = BannerAd(
      adUnitId: adUnitId,
      request: const AdRequest(),
      size: AdSize.banner,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted && identical(ad, _banner)) {
            setState(() {});
          }
        },
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    );
    final previousBanner = _banner;
    _banner = banner;
    previousBanner?.dispose();
    banner.load();
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    return SizedBox(
      height: banner?.size.height.toDouble() ?? 50,
      child: ColoredBox(
        color: Colors.white,
        child: banner == null
            ? const SizedBox.shrink()
            : Center(
                child: SizedBox(
                  width: banner.size.width.toDouble(),
                  height: banner.size.height.toDouble(),
                  child: AdWidget(ad: banner),
                ),
              ),
      ),
    );
  }
}

abstract final class _AdMobIds {
  static const _configuredBanner = String.fromEnvironment(
    'DEVALIAS_ADMOB_BANNER_ID',
  );

  static String? get bannerAdUnitId {
    if (Platform.isAndroid) {
      if (_configuredBanner.isNotEmpty) {
        return _configuredBanner;
      }
      return kDebugMode ? 'ca-app-pub-3940256099942544/9214589741' : null;
    }
    return null;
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
      ..color = isDark ? const Color(0xFF20365E) : const Color(0xFFCFE8FF);
    final lower = Paint()
      ..color = isDark ? const Color(0xFF111935) : const Color(0xFFF7FBFF);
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
    canvas.save();
    canvas.clipPath(split);
    for (
      var columnIndex = 0;
      columnIndex < _matrixColumns.length;
      columnIndex++
    ) {
      _paintMatrixColumn(
        canvas: canvas,
        size: size,
        column: _matrixColumns[columnIndex],
        columnIndex: columnIndex,
        color: primary,
        isDark: isDark,
      );
    }
    canvas.restore();
  }

  void _paintMatrixColumn({
    required Canvas canvas,
    required Size size,
    required _MatrixColumnSpec column,
    required int columnIndex,
    required Color color,
    required bool isDark,
  }) {
    // Straight vertical streams are the fixed matrix-rain variant.
    const characters = 'abcdefghijklmnopqrstuvwxyz0123456789{}[]<>/#@*+=;:|~';
    final fall = (progress * column.speed + column.phase) % 1;
    final headY = (-.36 + fall * 1.76) * size.height;
    final changingSeed = (progress * 120).floor();
    for (var glyphIndex = 0; glyphIndex < column.length; glyphIndex++) {
      final y = headY - glyphIndex * column.spacing;
      final x = column.x * size.width;
      final strength = 1 - glyphIndex / (column.length + 2);
      final character =
          characters[(changingSeed + columnIndex * 17 + glyphIndex * 11) %
              characters.length];
      final painter = TextPainter(
        text: TextSpan(
          text: character,
          style: TextStyle(
            color:
                (glyphIndex == 0 && !isDark
                        ? const Color(0xFFFFF0C7)
                        : glyphIndex == 0
                        ? Color.lerp(color, Colors.white, .42)!
                        : color)
                    .withValues(
                      alpha: glyphIndex == 0
                          ? (isDark ? .9 : .98)
                          : (isDark ? .1 : .2) + strength * (isDark ? .52 : .6),
                    ),
            fontSize: column.fontSize,
            fontWeight: FontWeight.w700,
            fontFamily: 'monospace',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, Offset(x - painter.width / 2, y - painter.height));
    }
  }

  @override
  bool shouldRepaint(_HomeBackdropPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.accent != accent ||
      oldDelegate.isDark != isDark ||
      oldDelegate.progress != progress;
}

class _MatrixColumnSpec {
  const _MatrixColumnSpec({
    required this.x,
    required this.speed,
    required this.phase,
    required this.length,
    required this.spacing,
    required this.fontSize,
  });

  final double x;
  final double speed;
  final double phase;
  final int length;
  final double spacing;
  final double fontSize;
}

final _matrixColumns = List<_MatrixColumnSpec>.generate(24, (index) {
  return _MatrixColumnSpec(
    x: .025 + index * .041 + (index.isEven ? .004 : 0),
    speed: .78 + (index % 5) * .045,
    phase: index / 24,
    length: 22 + (index % 4) * 4,
    spacing: 10 + (index % 3) * 1.4,
    fontSize: 9.5 + (index % 3),
  );
});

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
  const _MoreMenu({
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.onOpen,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;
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
            Text('Налаштування', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 14),
            _MenuTile(
              icon: Icons.person_outline_rounded,
              label: 'Обліковий запис',
              onTap: () => onOpen(const AccountPage()),
            ),
            const Divider(height: 28),
            _MenuTile(
              icon: _themeIcon,
              label: 'Тема: $_themeLabel',
              onTap: () => _showThemePicker(context),
            ),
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
              icon: Icons.privacy_tip_outlined,
              label: 'Політика приватності',
              onTap: () => onOpen(const PrivacyPolicyPage()),
            ),
          ],
        ),
      ),
    );
  }

  String get _themeLabel => switch (themeMode) {
    ThemeMode.system => 'Системна',
    ThemeMode.light => 'Світла',
    ThemeMode.dark => 'Темна',
  };

  IconData get _themeIcon => switch (themeMode) {
    ThemeMode.system => Icons.brightness_auto_rounded,
    ThemeMode.light => Icons.light_mode_rounded,
    ThemeMode.dark => Icons.dark_mode_rounded,
  };

  Future<void> _showThemePicker(BuildContext context) async {
    final selection = await showModalBottomSheet<ThemeMode>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Text(
              'Тема оформлення',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            RadioGroup<ThemeMode>(
              groupValue: themeMode,
              onChanged: (value) => Navigator.of(context).pop(value),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final option in ThemeMode.values)
                    RadioListTile<ThemeMode>(
                      value: option,
                      title: Text(switch (option) {
                        ThemeMode.system => 'Системна',
                        ThemeMode.light => 'Світла',
                        ThemeMode.dark => 'Темна',
                      }),
                      secondary: Icon(switch (option) {
                        ThemeMode.system => Icons.brightness_auto_rounded,
                        ThemeMode.light => Icons.light_mode_rounded,
                        ThemeMode.dark => Icons.dark_mode_rounded,
                      }),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (selection != null) {
      onThemeModeChanged?.call(selection);
    }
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
