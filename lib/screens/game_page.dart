import 'dart:async';

import 'package:flutter/material.dart';

import '../data/completed_game_store.dart';
import '../data/unfinished_game_store.dart';
import '../domain/completed_game.dart';
import '../domain/game_settings.dart';
import '../domain/game_word.dart';
import '../domain/round_word_result.dart';
import '../domain/saved_game.dart';
import '../domain/team.dart';
import '../platform/game_feedback.dart';
import '../platform/native_game_core.dart';

class GamePage extends StatefulWidget {
  const GamePage({
    super.key,
    required this.settings,
    required this.words,
    this.nativeCoreVersion,
    this.initialGame,
  });

  final GameSettings settings;
  final List<GameWord> words;
  final int? nativeCoreVersion;
  final SavedGame? initialGame;

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  var _currentWordIndex = 0;
  var _roundIndex = 0;
  var _firstTeamScore = 0;
  var _secondTeamScore = 0;
  late List<int> _teamScores;
  late int _secondsRemaining;
  Timer? _roundTimer;
  var _isPaused = false;
  var _isRoundFinished = false;
  var _isGameFinished = false;
  var _lastActionWasGuess = false;
  final _roundHistory = <RoundWordResult>[];
  final _gameHistory = <RoundWordResult>[];
  final _completedRoundHistories = <List<RoundWordResult>>[];
  final _unfinishedGameStore = createUnfinishedGameStore();
  final _completedGameStore = createCompletedGameStore();
  NativeGameSession? _nativeSession;

  GameWord get _currentWord {
    final nativeWordId = _nativeSession?.currentWordId;
    if (nativeWordId != null) {
      return widget.words.firstWhere(
        (word) => word.id == nativeWordId,
        orElse: () => widget.words[_currentWordIndex],
      );
    }
    return widget.words[_currentWordIndex];
  }

  int get _activeTeamIndex => _roundIndex % widget.settings.teams.length;
  int get _teamRoundNumber => _roundIndex ~/ widget.settings.teams.length + 1;
  int get _savedRoundIndex => _roundIndex;
  bool get _isFinalRound =>
      _teamScores.any((score) => score >= widget.settings.targetScore);
  String get _activeTeamName => widget.settings.teams[_activeTeamIndex].name;
  int get _firstTeamDisplayedScore =>
      _nativeSession?.scoreForTeam(0) ?? _firstTeamScore;
  int get _secondTeamDisplayedScore =>
      _nativeSession?.scoreForTeam(1) ?? _secondTeamScore;
  int get _activeTeamScore => _teamScores[_activeTeamIndex];

  String get _formattedTime {
    final minutes = _secondsRemaining ~/ 60;
    final seconds = _secondsRemaining % 60;

    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    final savedGame = widget.initialGame;
    if (savedGame == null) {
      _teamScores = List.filled(widget.settings.teams.length, 0);
      _secondsRemaining = widget.settings.roundDuration.inSeconds;
      _createNativeSession();
    } else {
      _restoreSavedGame(savedGame);
    }
    _startTimer();
    _saveUnfinishedGame();
  }

  @override
  void dispose() {
    _roundTimer?.cancel();
    if (!_isGameFinished) {
      _saveUnfinishedGame();
    }
    _nativeSession?.dispose();
    super.dispose();
  }

  void _createNativeSession() {
    // The Dart loop is shared by every team count. The native core remains
    // available to the project but its legacy ABI is two-team only.
    if (widget.settings.teams.length >= 2) {
      return;
    }
    final session = NativeGameCore.instance.createSession(
      words: widget.words,
      roundsPerTeam: widget.settings.roundCount,
    );
    if (session != null && session.startTurn()) {
      _nativeSession = session;
      return;
    }

    session?.dispose();
    _nativeSession = null;
  }

  void _restoreSavedGame(SavedGame savedGame) {
    _currentWordIndex = widget.words.indexWhere(
      (word) => word.id == savedGame.currentWordId,
    );
    if (_currentWordIndex < 0) {
      _currentWordIndex = 0;
    }
    _roundIndex = savedGame.roundIndex;
    _firstTeamScore = savedGame.firstTeamScore;
    _secondTeamScore = savedGame.secondTeamScore;
    _teamScores = List<int>.from(savedGame.teamScores);
    while (_teamScores.length < widget.settings.teams.length) {
      _teamScores.add(0);
    }
    _secondsRemaining = savedGame.secondsRemaining;
    _isPaused = savedGame.isPaused;
    _isRoundFinished = savedGame.isRoundFinished;
    _roundHistory.addAll(savedGame.roundHistory);
    _gameHistory.addAll(savedGame.gameHistory);
    _completedRoundHistories.addAll(savedGame.completedRoundHistories);

    if (widget.settings.teams.length >= 2) {
      return;
    }

    final session = NativeGameCore.instance.createSession(
      words: widget.words,
      roundsPerTeam: widget.settings.roundCount,
    );
    if (session == null || !session.startTurn()) {
      session?.dispose();
      return;
    }

    for (final turnHistory in _completedRoundHistories) {
      if (!_replayActions(session, turnHistory) ||
          !session.finishTurn() ||
          !session.startTurn()) {
        session.dispose();
        return;
      }
    }

    if (!_replayActions(session, _roundHistory) ||
        session.currentWordId != savedGame.currentWordId ||
        session.scoreForTeam(0) != savedGame.firstTeamScore ||
        session.scoreForTeam(1) != savedGame.secondTeamScore) {
      session.dispose();
      return;
    }
    _nativeSession = session;
  }

  bool _replayActions(
    NativeGameSession session,
    List<RoundWordResult> results,
  ) {
    for (final result in results) {
      final accepted = result.wasGuessed
          ? session.guessWord()
          : session.skipWord();
      if (!accepted) {
        return false;
      }
    }
    return true;
  }

  void _startTimer() {
    _roundTimer?.cancel();
    _roundTimer = Timer.periodic(const Duration(seconds: 1), _tick);
  }

  void _tick(Timer timer) {
    if (_isPaused || _isRoundFinished) {
      return;
    }

    if (_secondsRemaining <= 1) {
      setState(() {
        _secondsRemaining = 0;
        _isRoundFinished = true;
      });
      unawaited(GameFeedback.roundFinished());
      timer.cancel();
      _saveUnfinishedGame();
      return;
    }

    setState(() => _secondsRemaining -= 1);
    _saveUnfinishedGame();
  }

  void _togglePause() {
    if (_isRoundFinished) {
      return;
    }

    setState(() => _isPaused = !_isPaused);
    _saveUnfinishedGame();
  }

  void _startNextRound() {
    final nativeSession = _nativeSession;
    if (nativeSession != null) {
      nativeSession.finishTurn();
      nativeSession.startTurn();
    }

    setState(() {
      _completedRoundHistories.add(List.unmodifiable(_roundHistory));
      _roundIndex += 1;
      _secondsRemaining = widget.settings.roundDuration.inSeconds;
      _isPaused = false;
      _isRoundFinished = false;
      _roundHistory.clear();
    });
    _startTimer();
    _saveUnfinishedGame();
  }

  void _showGameResult() {
    final nativeSession = _nativeSession;
    if (nativeSession != null && !nativeSession.isFinished) {
      nativeSession.finishTurn();
    }
    setState(() => _isGameFinished = true);
    unawaited(_saveCompletedGame());
    unawaited(_unfinishedGameStore.delete());
  }

  Future<void> _leaveGame() async {
    _roundTimer?.cancel();
    await _saveUnfinishedGame();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _saveCompletedGame() async {
    try {
      await _completedGameStore.save(
        CompletedGame(
          completedAt: DateTime.now(),
          firstTeamName: widget.settings.firstTeam.name,
          secondTeamName: widget.settings.secondTeam.name,
          firstTeamScore: _firstTeamDisplayedScore,
          secondTeamScore: _secondTeamDisplayedScore,
          teamNames: widget.settings.teams.map((team) => team.name).toList(),
          teamScores: _teamScores,
          history: _gameHistory,
        ),
      );
    } on Object {
      // A completed party remains visible even if history storage fails.
    }
  }

  void _restartGame() {
    setState(() {
      _currentWordIndex = 0;
      _roundIndex = 0;
      _firstTeamScore = 0;
      _secondTeamScore = 0;
      _teamScores = List.filled(widget.settings.teams.length, 0);
      _secondsRemaining = widget.settings.roundDuration.inSeconds;
      _isPaused = false;
      _isRoundFinished = false;
      _isGameFinished = false;
      _roundHistory.clear();
      _gameHistory.clear();
      _completedRoundHistories.clear();
    });
    _startTimer();
    _nativeSession?.dispose();
    _createNativeSession();
    _saveUnfinishedGame();
  }

  void _handleCard({required bool isGuessed}) {
    if (_isPaused || _isRoundFinished) {
      return;
    }

    unawaited(isGuessed ? GameFeedback.guessed() : GameFeedback.skipped());

    final wordResult = RoundWordResult(
      word: _currentWord,
      teamName: _activeTeamName,
      outcome: isGuessed ? WordOutcome.guessed : WordOutcome.skipped,
    );

    final nativeSession = _nativeSession;
    if (nativeSession != null) {
      final accepted = isGuessed
          ? nativeSession.guessWord()
          : nativeSession.skipWord();
      if (!accepted) {
        return;
      }
    }

    setState(() {
      _lastActionWasGuess = isGuessed;
      _roundHistory.add(wordResult);
      _gameHistory.add(wordResult);
      if (nativeSession == null && isGuessed) {
        _teamScores[_activeTeamIndex] += 1;
        _firstTeamScore = _teamScores[0];
        _secondTeamScore = _teamScores[1];
      }
      if (nativeSession == null) {
        _currentWordIndex = (_currentWordIndex + 1) % widget.words.length;
      }
    });
    _saveUnfinishedGame();
  }

  Future<void> _saveUnfinishedGame() {
    if (_isGameFinished) {
      return Future.value();
    }

    final snapshot = SavedGame(
      settings: widget.settings,
      words: widget.words,
      currentWordId: _currentWord.id,
      roundIndex: _savedRoundIndex,
      firstTeamScore: _firstTeamDisplayedScore,
      secondTeamScore: _secondTeamDisplayedScore,
      teamScores: _teamScores,
      secondsRemaining: _secondsRemaining,
      isPaused: _isPaused,
      isRoundFinished: _isRoundFinished,
      roundHistory: _roundHistory,
      gameHistory: _gameHistory,
      completedRoundHistories: _completedRoundHistories,
    );
    return _saveSnapshot(snapshot);
  }

  Future<void> _saveSnapshot(SavedGame snapshot) async {
    try {
      await _unfinishedGameStore.save(snapshot);
    } on Object {
      // A game remains playable if local storage is temporarily unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentWord = _currentWord;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: _leaveGame,
          tooltip: 'Вийти з гри',
        ),
        title: Text(
          'Хід $_teamRoundNumber • до ${widget.settings.targetScore}',
        ),
        actions: [
          IconButton(
            icon: Icon(
              _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            ),
            onPressed: _isRoundFinished ? null : _togglePause,
            tooltip: _isPaused ? 'Продовжити' : 'Пауза',
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Хід команди',
                style: Theme.of(context).textTheme.labelLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                '$_activeTeamName пояснює',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                widget.settings.teams
                    .asMap()
                    .entries
                    .map(
                      (entry) =>
                          '${entry.value.name}: ${_teamScores[entry.key]}',
                    )
                    .join('  •  '),
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _formattedTime,
                style: Theme.of(context).textTheme.displaySmall,
                textAlign: TextAlign.center,
              ),
              if (_isPaused)
                Text(
                  'Гра на паузі',
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: 32),
              Expanded(
                child: Dismissible(
                  key: ValueKey(currentWord.id),
                  direction: _isPaused || _isRoundFinished
                      ? DismissDirection.none
                      : DismissDirection.horizontal,
                  background: const _SwipeActionBackground(
                    alignment: Alignment.centerLeft,
                    icon: Icons.check_rounded,
                    label: 'Вгадано',
                  ),
                  secondaryBackground: const _SwipeActionBackground(
                    alignment: Alignment.centerRight,
                    icon: Icons.skip_next_rounded,
                    label: 'Пропущено',
                    isSkip: true,
                  ),
                  onDismissed: (direction) {
                    _handleCard(
                      isGuessed: direction == DismissDirection.startToEnd,
                    );
                  },
                  child: Card(
                    key: const ValueKey('game-card'),
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: SingleChildScrollView(
                        child: _isRoundFinished
                            ? _isGameFinished
                                  ? _GameFinishedContent(
                                      teams: widget.settings.teams,
                                      scores: _teamScores,
                                      history: List.unmodifiable(_gameHistory),
                                      onReplay: _restartGame,
                                      onReturnToSetup: () =>
                                          Navigator.of(context).pop(),
                                    )
                                  : _RoundFinishedContent(
                                      activeTeamName: _activeTeamName,
                                      activeTeamScore: _activeTeamScore,
                                      roundScore: _roundHistory
                                          .where((result) => result.wasGuessed)
                                          .length,
                                      results: List.unmodifiable(_roundHistory),
                                      lastWord: currentWord.term,
                                    )
                            : AnimatedSwitcher(
                                key: const ValueKey('word-transition'),
                                duration: const Duration(milliseconds: 260),
                                transitionBuilder: (child, animation) {
                                  final offset =
                                      Tween<Offset>(
                                        begin: Offset(
                                          _lastActionWasGuess ? -0.12 : 0.12,
                                          0,
                                        ),
                                        end: Offset.zero,
                                      ).animate(
                                        CurvedAnimation(
                                          parent: animation,
                                          curve: Curves.easeOut,
                                        ),
                                      );

                                  return FadeTransition(
                                    opacity: animation,
                                    child: SlideTransition(
                                      position: offset,
                                      child: child,
                                    ),
                                  );
                                },
                                child: Column(
                                  key: ValueKey(currentWord.id),
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'Термін',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      currentWord.term,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium
                                          ?.copyWith(fontSize: 40),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 20),
                                    Chip(
                                      label: Text(currentWord.category.label),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (_isRoundFinished && !_isGameFinished)
                FilledButton(
                  onPressed: _isFinalRound ? _showGameResult : _startNextRound,
                  child: Text(
                    _isFinalRound
                        ? 'Показати підсумок партії'
                        : 'Наступний раунд',
                  ),
                )
              else if (!_isRoundFinished)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isPaused
                            ? null
                            : () => _handleCard(isGuessed: false),
                        icon: const Icon(Icons.skip_next_rounded),
                        label: const Text('Пропущено'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isPaused
                            ? null
                            : () => _handleCard(isGuessed: true),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Вгадано'),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 16),
              if (widget.nativeCoreVersion != null)
                Text(
                  'C++ ядро v${widget.nativeCoreVersion} готове.',
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              if (widget.nativeCoreVersion != null) const SizedBox(height: 12),
              Text(
                'Свайп ліворуч — пропустити, праворуч — вгадано.',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwipeActionBackground extends StatelessWidget {
  const _SwipeActionBackground({
    required this.alignment,
    required this.icon,
    required this.label,
    this.isSkip = false,
  });

  final Alignment alignment;
  final IconData icon;
  final String label;
  final bool isSkip;

  @override
  Widget build(BuildContext context) {
    final color = isSkip
        ? Theme.of(context).colorScheme.errorContainer
        : Theme.of(context).colorScheme.primaryContainer;

    return Container(
      alignment: alignment,
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: alignment == Alignment.centerLeft
            ? [Icon(icon), const SizedBox(width: 8), Text(label)]
            : [Text(label), const SizedBox(width: 8), Icon(icon)],
      ),
    );
  }
}

class _RoundFinishedContent extends StatelessWidget {
  const _RoundFinishedContent({
    required this.activeTeamName,
    required this.activeTeamScore,
    required this.roundScore,
    required this.results,
    required this.lastWord,
  });

  final String activeTeamName;
  final int activeTeamScore;
  final int roundScore;
  final List<RoundWordResult> results;
  final String lastWord;

  String get _scoreLabel => roundScore == 1 ? 'бал' : 'балів';

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('Час вийшов', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        Text('Підсумок раунду', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('У раунді: +$roundScore $_scoreLabel'),
        const SizedBox(height: 8),
        Text('$activeTeamName: $activeTeamScore балів'),
        const SizedBox(height: 20),
        Text('Останній термін: $lastWord', textAlign: TextAlign.center),
        const SizedBox(height: 24),
        _RoundHistoryContent(results: results),
      ],
    );
  }
}

class _GameFinishedContent extends StatelessWidget {
  const _GameFinishedContent({
    required this.teams,
    required this.scores,
    required this.history,
    required this.onReplay,
    required this.onReturnToSetup,
  });

  final List<Team> teams;
  final List<int> scores;
  final List<RoundWordResult> history;
  final VoidCallback onReplay;
  final VoidCallback onReturnToSetup;

  String get _winnerText {
    final bestScore = scores.reduce(
      (left, right) => left > right ? left : right,
    );
    final winners = <String>[
      for (var index = 0; index < teams.length; index++)
        if (scores[index] == bestScore) teams[index].name,
    ];
    return winners.length == 1 ? '${winners.single} перемагає' : 'Нічия';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Партію завершено',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
        for (var index = 0; index < teams.length; index++)
          Text('${teams[index].name}: ${scores[index]}'),
        const SizedBox(height: 20),
        Text(_winnerText, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 28),
        OutlinedButton(
          onPressed: onReplay,
          child: const Text('Зіграти ще раз'),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: onReturnToSetup,
          child: const Text('До налаштувань'),
        ),
        const SizedBox(height: 28),
        Text('Історія слів', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        _GameHistoryContent(results: history),
      ],
    );
  }
}

class _RoundHistoryContent extends StatelessWidget {
  const _RoundHistoryContent({required this.results});

  final List<RoundWordResult> results;

  @override
  Widget build(BuildContext context) {
    final guessed = results.where((result) => result.wasGuessed).toList();
    final skipped = results.where((result) => !result.wasGuessed).toList();

    if (results.isEmpty) {
      return const Text('За цей раунд ще не оцінено жодного слова.');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Вгадані (${guessed.length})'),
        for (final result in guessed)
          _WordHistoryEntry(result: result, icon: Icons.check_rounded),
        const SizedBox(height: 12),
        Text('Пропущені (${skipped.length})'),
        for (final result in skipped)
          _WordHistoryEntry(result: result, icon: Icons.skip_next_rounded),
      ],
    );
  }
}

class _GameHistoryContent extends StatelessWidget {
  const _GameHistoryContent({required this.results});

  final List<RoundWordResult> results;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return const Text('Під час партії ще не оцінено жодного слова.');
    }

    return Column(
      children: [
        for (final result in results)
          _WordHistoryEntry(
            result: result,
            icon: result.wasGuessed
                ? Icons.check_rounded
                : Icons.skip_next_rounded,
            showTeamName: true,
          ),
      ],
    );
  }
}

class _WordHistoryEntry extends StatelessWidget {
  const _WordHistoryEntry({
    required this.result,
    required this.icon,
    this.showTeamName = false,
  });

  final RoundWordResult result;
  final IconData icon;
  final bool showTeamName;

  @override
  Widget build(BuildContext context) {
    final label = showTeamName
        ? '${result.word.term} — ${result.teamName}'
        : result.word.term;

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
        ],
      ),
    );
  }
}
