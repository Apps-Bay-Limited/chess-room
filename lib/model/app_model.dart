import 'dart:async';
import 'dart:math';

import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move_meta.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/model/in_progress_game.dart';
import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/util/chess_clock.dart';
import 'package:chess_room/util/premium.dart';
import 'package:chess_room/util/premium_purchase_service.dart';
import 'package:chess_room/util/in_app_reviewer_helper.dart';
import 'package:chess_room/util/ui_sound_player.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_themes.dart';

const TIMER_ACCURACY_MS = 100;
const PIECE_THEMES = [
  'Classic',
  'Angular',
  '8-Bit',
  'Letters',
  'Video Chess',
  'Lewis Chessmen',
  'Mexico City',
  'Carved Wood',
  'Polished Marble',
];

class AppModel extends ChangeNotifier {
  final PremiumPurchaseService purchaseService;
  final PremiumUsageStore premiumUsageStore;
  final GameHistoryStore gameHistoryStore;
  final InProgressGameStore inProgressGameStore;
  final UiSoundPlayer? _uiSoundPlayer;
  final DateTime Function() _now;
  late final Future<void> purchaseInitialization;
  late final Future<void> initialization;
  InProgressGame? _pendingGame;
  Future<void> _persistenceQueue = Future<void>.value();
  bool _disposed = false;
  bool _soundSettingsLoaded = false;
  bool _notificationsSuppressed = false;
  bool _gamePaused = true;
  PremiumUsage _premiumUsage = const PremiumUsage();
  bool _gameSessionActive = false;
  int _gameRevision = 0;
  int _activePlayerCount = 1;
  int _activeAIDifficulty = 3;
  Player _activeSelectedSide = Player.player1;
  Player _activePlayerSide = Player.player1;
  int _activeTimeLimit = 0;
  int _activeTimeIncrement = 0;
  String _activeInitialFen = standardStartingFen;

  int playerCount = 1;
  int aiDifficulty = 3;
  Player selectedSide = Player.player1;
  Player playerSide = Player.player1;
  int timeLimit = 0;
  int timeIncrement = 0;
  String pieceTheme = 'Classic';
  String themeName = 'Green';
  bool showMoveHistory = true;
  bool showBoardCoordinates = false;
  bool allowUndoRedo = true;
  bool soundEnabled = true;
  bool moveHaptics = true;
  bool lowTimeHaptics = false;
  bool highContrastBoardCues = false;
  bool showHints = true;
  bool showTipButton = true;
  bool tipInProgress = false;
  bool flip = true;
  bool _currentGameSaved = false;
  String _currentGameId = '';

  ChessGame? game;
  Timer? timer;
  DateTime? _lastTick;
  bool gameOver = false;
  bool stalemate = false;
  DrawReason? drawReason;
  bool resigned = false;
  bool promotionRequested = false;
  bool moveListUpdated = false;
  Player turn = Player.player1;
  List<MoveMeta> moveMetaList = [];
  List<MoveReviewRecord> moveReviewRecords = [];
  Duration player1TimeLeft = Duration.zero;
  Duration player2TimeLeft = Duration.zero;

  List<String> get pieceThemes {
    var pieceThemes = List<String>.from(PIECE_THEMES);
    pieceThemes.sort();
    return pieceThemes;
  }

  static final _themeIndices = {
    for (var i = 0; i < themeList.length; i++) themeList[i].name: i,
  };

  AppTheme get theme => themeList[themeIndex];

  int get themeIndex => _themeIndices[themeName] ?? 0;

  int get pieceThemeIndex {
    var pieceThemeIndex = 0;
    pieceThemes.asMap().forEach((index, theme) {
      if (theme == pieceTheme) {
        pieceThemeIndex = index;
      }
    });
    return pieceThemeIndex;
  }

  Player get aiTurn {
    return oppositePlayer(playerSide);
  }

  bool get isAIsTurn {
    return playingWithAI && (turn == aiTurn);
  }

  /// Whether a match is currently active (used to avoid showing interruptive
  /// ads, like the app-open ad, over an in-progress game).
  bool get gameInProgress {
    return _gameSessionActive && game != null && !gameOver;
  }

  bool get hasResumableGame => _pendingGame != null;

  bool get isGamePaused => _gamePaused;

  bool get isDraw => stalemate || drawReason != null;

  /// Whether the finished match was decided by a clock running out.
  bool get lostOnTime =>
      gameOver &&
      !isDraw &&
      !resigned &&
      _activeTimeLimit > 0 &&
      (player1TimeLeft == Duration.zero || player2TimeLeft == Duration.zero);

  int get activeTimeIncrement => _activeTimeIncrement;

  String get activeInitialFen => _activeInitialFen;

  /// Uses the last setup selections rather than the settings of a restored
  /// match. Preparing a new match leaves its unfinished-game save untouched.
  Future<void> prepareQuickPlay() async {
    await initialization;
    final prefs = await SharedPreferences.getInstance();
    if (_disposed) return;
    playerCount = 1;
    _loadSetupOptions(prefs);
    notifyListeners();
  }

  bool get playingWithAI {
    return playerCount == 1;
  }

  bool get isPremium {
    return purchaseService.isPremium;
  }

  bool get canPurchasePremium {
    return purchaseService.isSupported;
  }

  /// The entitlement plus today's spent allowances, which is what every gated
  /// screen reads instead of inspecting limits itself.
  PremiumAccess get premiumAccess =>
      PremiumAccess(isPremium: isPremium, usage: _premiumUsage);

  /// Reloads the day's allowances, for screens returning to the foreground
  /// after midnight or after another screen spent one.
  Future<void> refreshPremiumUsage() async {
    try {
      final usage = await premiumUsageStore.load(_now());
      if (_disposed) return;
      _premiumUsage = usage;
      notifyListeners();
    } catch (_) {
      // A storage failure leaves the last known allowances in place rather
      // than locking a feature the player may still be entitled to use.
    }
  }

  /// Spends one library-puzzle allowance. Returns false when the free tier is
  /// out for today, which is the paywall's cue.
  Future<bool> consumeLibraryPuzzle() =>
      _consumeAllowance(PremiumDailyAllowance.libraryPuzzles);

  /// Spends one game-review allowance. Returns false when the free tier is
  /// out for today, which is the paywall's cue.
  Future<bool> consumeGameReview() =>
      _consumeAllowance(PremiumDailyAllowance.gameReviews);

  Future<bool> _consumeAllowance(PremiumDailyAllowance allowance) async {
    if (isPremium) return true;
    try {
      final usage = await premiumUsageStore.increment(allowance, _now());
      if (_disposed) return true;
      _premiumUsage = usage;
      notifyListeners();
    } catch (_) {
      // Never charge for a counter that could not be written; an unreadable
      // store must not block practice.
      return true;
    }
    return switch (allowance) {
      PremiumDailyAllowance.libraryPuzzles =>
        _premiumUsage.libraryPuzzles <= PremiumLimits.freeLibraryPuzzlesPerDay,
      PremiumDailyAllowance.gameReviews =>
        _premiumUsage.gameReviews <= PremiumLimits.freeGameReviewsPerDay,
    };
  }

  MoveReviewRecord? get biggestMistake => MoveReviewRecord.biggestMistake(
        moveReviewRecords,
        player: playingWithAI ? playerSide : null,
      );

  AppModel({
    PremiumPurchaseService? purchaseService,
    PremiumUsageStore? premiumUsageStore,
    GameHistoryStore? gameHistoryStore,
    InProgressGameStore? inProgressGameStore,
    UiSoundPlayer? uiSoundPlayer,
    DateTime Function()? now,
  })  : purchaseService = purchaseService ?? PremiumPurchaseService(),
        premiumUsageStore =
            premiumUsageStore ?? SharedPreferencesPremiumUsageStore(),
        gameHistoryStore =
            gameHistoryStore ?? SharedPreferencesGameHistoryStore(),
        inProgressGameStore =
            inProgressGameStore ?? SharedPreferencesInProgressGameStore(),
        _uiSoundPlayer = uiSoundPlayer,
        _now = now ?? DateTime.now {
    this.purchaseService.addListener(notifyListeners);
    initialization = _initialize();
    purchaseInitialization = this.purchaseService.init();
  }

  Future<void> _initialize() async {
    final revision = _gameRevision;
    try {
      await loadSharedPrefs();
    } catch (_) {
      // Invalid preferences must not prevent loading an otherwise valid game.
    }
    _soundSettingsLoaded = true;
    if (!_disposed && soundEnabled) _uiSoundPlayer?.preload();
    try {
      final pending = await inProgressGameStore.load();
      if (!_disposed && revision == _gameRevision) {
        _pendingGame = pending;
      }
    } catch (_) {
      // A storage failure must not prevent a new match from starting.
    }
    try {
      final usage = await premiumUsageStore.load(_now());
      if (!_disposed) _premiumUsage = usage;
    } catch (_) {
      // Unreadable counters read as unused, which keeps practice available.
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed && !_notificationsSuppressed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_uiSoundPlayer?.dispose());
    timer?.cancel();
    game?.cancelAIMove();
    purchaseService.removeListener(notifyListeners);
    purchaseService.dispose();
    super.dispose();
  }

  void newGame(BuildContext context, {bool notify = true}) {
    _startNewGame(context, notify: notify);
  }

  /// Starts a single-player match against the AI from an arbitrary FEN
  /// position (e.g. "Play vs AI from here" in Game Replay).
  void startFromPosition(
    BuildContext context, {
    required String fen,
    bool notify = true,
  }) {
    final position = chessPositionFromFen(fen);
    position.board.possibleOpenings = [];
    playerCount = 1;
    selectedSide = position.activePlayer;
    playerSide = position.activePlayer;
    _startNewGame(
      context,
      notify: notify,
      keepAssignedSide: true,
      initialBoard: position.board,
      initialTurn: position.activePlayer,
      initialFen: fen,
    );
  }

  bool rematch(BuildContext context, ChessGame finishedGame) {
    if (_disposed ||
        !context.mounted ||
        !_gameSessionActive ||
        !gameOver ||
        !identical(game, finishedGame)) {
      return false;
    }

    unawaited(_saveCurrentGame());
    playerCount = _activePlayerCount;
    aiDifficulty = _activeAIDifficulty;
    selectedSide = _activeSelectedSide;
    playerSide = _activePlayerSide;
    timeLimit = _activeTimeLimit;
    timeIncrement = _activeTimeIncrement;
    _startNewGame(context, keepAssignedSide: true);
    return true;
  }

  void _startNewGame(
    BuildContext context, {
    bool notify = true,
    bool keepAssignedSide = false,
    ChessBoard? initialBoard,
    Player initialTurn = Player.player1,
    String initialFen = standardStartingFen,
  }) {
    _gameRevision++;
    game?.cancelAIMove();
    timer?.cancel();
    tipInProgress = false;
    _currentGameSaved = false;
    _currentGameId = 'game-${_now().microsecondsSinceEpoch}-'
        '${Random.secure().nextInt(1 << 32)}';
    gameOver = false;
    stalemate = false;
    drawReason = null;
    resigned = false;
    moveMetaList = [];
    moveReviewRecords = [];
    player1TimeLeft = Duration(minutes: timeLimit);
    player2TimeLeft = Duration(minutes: timeLimit);
    if (!keepAssignedSide && selectedSide == Player.random) {
      playerSide =
          Random.secure().nextInt(2) == 0 ? Player.player1 : Player.player2;
    }
    turn = initialTurn;
    _activeInitialFen = initialFen;
    _captureActiveSettings();
    _gamePaused = false;
    _gameSessionActive = true;
    promotionRequested = false;
    final nextGame = ChessGame(this, context, restoredBoard: initialBoard);
    game = nextGame;
    _startTimer();
    nextGame.startAIIfNeeded();
    unawaited(saveInProgressGame());
    if (notify) {
      notifyListeners();
    }
  }

  void exitChessView({bool notify = true}) {
    _gameSessionActive = false;
    unawaited(pauseGame(notify: notify));
    if (notify) notifyListeners();
  }

  void _captureActiveSettings() {
    _activePlayerCount = playerCount;
    _activeAIDifficulty = aiDifficulty;
    _activeSelectedSide = selectedSide;
    _activePlayerSide = playerSide;
    _activeTimeLimit = timeLimit;
    _activeTimeIncrement = timeLimit > 0 ? timeIncrement : 0;
  }

  Future<bool> resumeGame(BuildContext context) async {
    await initialization;
    if (_disposed || !context.mounted) return false;
    final saved = _pendingGame;
    if (saved == null) return false;
    try {
      final restored = saved.restore();
      game?.cancelAIMove();
      timer?.cancel();
      _gameRevision++;
      _currentGameId = saved.sessionId ??
          'game-${_now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';
      playerCount = saved.playerCount;
      aiDifficulty = saved.aiDifficulty;
      selectedSide = saved.selectedSide;
      playerSide = saved.playerSide;
      timeLimit = saved.timeLimit;
      timeIncrement = saved.timeIncrement;
      _activeInitialFen = saved.initialFen;
      _captureActiveSettings();
      turn = saved.turn;
      player1TimeLeft = Duration(milliseconds: saved.whiteTimeMs);
      player2TimeLeft = Duration(milliseconds: saved.blackTimeMs);
      moveMetaList = restored.metadata;
      moveReviewRecords = List.of(saved.reviews);
      moveListUpdated = true;
      gameOver = false;
      stalemate = false;
      drawReason = null;
      resigned = false;
      _currentGameSaved = false;
      promotionRequested = restored.promotionPending;
      _gamePaused = true;
      _gameSessionActive = true;
      game = ChessGame(this, context, restoredBoard: restored.board);
      resumeGameSession();
      notifyListeners();
      return true;
    } catch (_) {
      await discardInProgressGame();
      return false;
    }
  }

  /// Stops the local match clock while the app or match is out of view.
  Future<void> pauseGame({bool notify = true}) {
    final previouslySuppressed = _notificationsSuppressed;
    _notificationsSuppressed = previouslySuppressed || !notify;
    try {
      if (!_gamePaused) _tickClock(warnLowTime: false);
      _gamePaused = true;
      timer?.cancel();
      timer = null;
      _lastTick = null;
      game?.cancelAIMove();
      return saveInProgressGame();
    } finally {
      _notificationsSuppressed = previouslySuppressed;
    }
  }

  void resumeGameSession() {
    if (_disposed || !_gameSessionActive || game == null || gameOver) return;
    if (!_gamePaused) return;
    _gamePaused = false;
    _startTimer();
    if (!promotionRequested) game?.startAIIfNeeded();
  }

  void _startTimer() {
    timer?.cancel();
    _lastTick = _now();
    if (_activeTimeLimit == 0) return;
    timer = Timer.periodic(
        const Duration(milliseconds: TIMER_ACCURACY_MS), (_) => _tickClock());
  }

  void _tickClock({bool warnLowTime = true}) {
    if (_gamePaused || gameOver || _lastTick == null) return;
    final now = _now();
    final elapsedMs = now.difference(_lastTick!).inMilliseconds;
    _lastTick = now;
    if (elapsedMs <= 0 || _activeTimeLimit == 0) return;
    final activePlayer = turn;
    final isWhite = activePlayer == Player.player1;
    final previousTime = isWhite ? player1TimeLeft : player2TimeLeft;
    final remainingTime = Duration(
      milliseconds: max(0, previousTime.inMilliseconds - elapsedMs),
    );
    if (isWhite) {
      player1TimeLeft = remainingTime;
    } else {
      player2TimeLeft = remainingTime;
    }
    if (player1TimeLeft == Duration.zero || player2TimeLeft == Duration.zero) {
      endGame();
      return;
    }
    // Settle every tick, but only rebuild the match when the clock changes
    // on screen (whole seconds until the final ten seconds).
    if (chessClockDisplayChanged(previousTime, remainingTime)) notifyListeners();
    if (warnLowTime &&
        lowTimeHaptics &&
        (_activePlayerCount != 1 || _activePlayerSide == activePlayer) &&
        previousTime >= chessClockTenthsThreshold &&
        remainingTime < chessClockTenthsThreshold) {
      unawaited(HapticFeedback.mediumImpact());
    }
  }

  Future<void> _queuePersistence(Future<void> Function() action) {
    final next = _persistenceQueue.then((_) async {
      await initialization;
      await action();
    });
    // Serialize snapshots and deletion, including when an earlier write fails.
    _persistenceQueue = next.catchError((Object _) {});
    return _persistenceQueue;
  }

  Future<void> saveInProgressGame() {
    final current = game;
    if (current == null || gameOver || _disposed) return _persistenceQueue;
    final saved = InProgressGame(
      sessionId: _currentGameId,
      playerCount: _activePlayerCount,
      aiDifficulty: _activeAIDifficulty,
      selectedSide: _activeSelectedSide,
      playerSide: _activePlayerSide,
      timeLimit: _activeTimeLimit,
      timeIncrement: _activeTimeIncrement,
      turn: turn,
      whiteTimeMs: player1TimeLeft.inMilliseconds,
      blackTimeMs: player2TimeLeft.inMilliseconds,
      initialFen: _activeInitialFen,
      moves: current.board.moveStack
          .map(InProgressGame.copyStackMove)
          .toList(growable: false),
      redoMoves: current.board.redoStack.reversed
          .map(InProgressGame.copyStackMove)
          .toList(growable: false),
      reviews: List.of(moveReviewRecords),
    );
    final changed = _pendingGame == null;
    _pendingGame = saved;
    if (changed) {
      scheduleMicrotask(() {
        if (!_disposed) notifyListeners();
      });
    }
    return _queuePersistence(() => inProgressGameStore.save(saved));
  }

  Future<void> discardInProgressGame() {
    _gameRevision++;
    _pendingGame = null;
    if (!_disposed) notifyListeners();
    return _queuePersistence(inProgressGameStore.clear);
  }

  void pushMoveMeta(MoveMeta meta) {
    moveMetaList.add(meta);
    moveListUpdated = true;
    notifyListeners();
  }

  void popMoveMeta() {
    moveMetaList.removeLast();
    moveListUpdated = true;
    notifyListeners();
  }

  void pushMoveReview(MoveReviewRecord record) {
    moveReviewRecords.add(record);
  }

  void popMoveReview() {
    if (moveReviewRecords.isNotEmpty) {
      moveReviewRecords.removeLast();
    }
  }

  void replaceLastMoveReview(MoveReviewRecord record) {
    if (moveReviewRecords.isNotEmpty) {
      moveReviewRecords[moveReviewRecords.length - 1] = record;
    }
  }

  void endGame({bool playHaptic = true, bool playSound = true}) {
    final newlyEnded = !gameOver;
    if (newlyEnded && playHaptic && moveHaptics) {
      HapticFeedback.heavyImpact();
    }
    if (newlyEnded && playSound) {
      playUiSound(UiSound.gameOver);
    }
    gameOver = true;
    timer?.cancel();
    _lastTick = null;
    game?.cancelAIMove();
    final completedGameId = _currentGameId;
    unawaited(discardInProgressGame());
    notifyListeners();
    scheduleMicrotask(() {
      if (gameOver && _currentGameId == completedGameId) {
        unawaited(_saveCurrentGame());
      }
    });
  }

  /// Ends the current match by resignation for the human player (1P) or active
  /// side (2P), recording the completed game in history.
  void resign() {
    if (_disposed || game == null || gameOver) return;
    _gamePaused = false;
    drawReason = null;
    stalemate = false;
    resigned = true;
    if (playingWithAI) {
      turn = playerSide;
    }
    endGame();
  }

  /// Ends the current match as a draw by mutual agreement.
  void agreeDraw() {
    if (_disposed || game == null || gameOver) return;
    _gamePaused = false;
    resigned = false;
    stalemate = false;
    drawReason = DrawReason.agreement;
    endGame();
  }

  Future<void> _saveCurrentGame() async {
    if (_currentGameSaved || moveMetaList.isEmpty) return;
    _currentGameSaved = true;
    final result = isDraw
        ? SavedGameResult.draw
        : turn == Player.player2
            ? SavedGameResult.whiteWin
            : SavedGameResult.blackWin;
    final playedAt = DateTime.now();
    final white = _activePlayerCount == 1 && _activePlayerSide == Player.player2
        ? 'Chess Room AI'
        : 'Player';
    final black = _activePlayerCount == 1 && _activePlayerSide == Player.player1
        ? 'Chess Room AI'
        : 'Player';
    final termination = _pgnTermination();
    final pgn = buildPgn(
      moves: moveMetaList,
      playedAt: playedAt,
      result: savedGameResultToPgn(result),
      white: white,
      black: black,
      initialFen: _activeInitialFen,
      termination: termination,
    );
    final gameRecord = SavedGame(
      id: _currentGameId,
      playedAt: playedAt,
      result: result,
      pgn: pgn,
      initialFen: _activeInitialFen,
      moves: (game?.board.moveStack.map(InProgressGame.copyStackMove) ??
              moveMetaList.map((meta) => meta.move))
          .map(moveToUci)
          .toList(growable: false),
      reviews: List<MoveReviewRecord>.unmodifiable(moveReviewRecords),
    );
    try {
      await gameHistoryStore.saveGame(gameRecord);
      await InAppReviewHelper.shared.recordCompletedGame(gameRecord.id);
    } catch (_) {
      if (_currentGameId == gameRecord.id) _currentGameSaved = false;
    }
  }

  String _pgnTermination() {
    if (resigned) return 'Resignation';
    if (isDraw) {
      return switch (drawReason) {
        DrawReason.insufficientMaterial => 'Insufficient material',
        DrawReason.threefoldRepetition => 'Threefold repetition',
        DrawReason.fiftyMoveRule => '50-move rule',
        DrawReason.agreement => 'Draw by agreement',
        DrawReason.stalemate || null => 'Stalemate',
      };
    }
    return lostOnTime ? 'Time forfeit' : 'Normal';
  }

  void undoEndGame() {
    final wasGameOver = gameOver;
    gameOver = false;
    stalemate = false;
    drawReason = null;
    resigned = false;
    _currentGameSaved = false;
    if (wasGameOver && _gameSessionActive && !_gamePaused) _startTimer();
    notifyListeners();
  }

  /// Settles the mover's clock before an input can change the position.
  bool checkClockBeforeMove(ChessGame expectedGame) {
    if (_disposed || _gamePaused || gameOver || !identical(game, expectedGame)) {
      return false;
    }
    _tickClock();
    return !_disposed &&
        !_gamePaused &&
        !gameOver &&
        identical(game, expectedGame);
  }

  void changeTurn({
    bool afterTerminalMove = false,
    bool addIncrement = false,
  }) {
    final advanceFromTerminalMove = gameOver && afterTerminalMove;
    _tickClock();
    if (gameOver && !advanceFromTerminalMove) return;
    if (addIncrement &&
        !gameOver &&
        _activeTimeLimit > 0 &&
        _activeTimeIncrement > 0) {
      final bonus = Duration(seconds: _activeTimeIncrement);
      if (turn == Player.player1) {
        player1TimeLeft += bonus;
      } else {
        player2TimeLeft += bonus;
      }
    }
    turn = oppositePlayer(turn);
    notifyListeners();
  }

  void requestPromotion() {
    promotionRequested = true;
    notifyListeners();
  }

  void setPlayerCount(int count) {
    playerCount = count;
    notifyListeners();
  }

  void setAIDifficulty(int difficulty) {
    aiDifficulty = difficulty;
    unawaited(_persistGameOption('aiDifficulty', difficulty));
    notifyListeners();
  }

  void setPlayerSide(Player side) {
    selectedSide = side;
    if (side != Player.random) {
      playerSide = side;
    }
    unawaited(_persistGameOption('selectedSide', side.name));
    notifyListeners();
  }

  void setTimeLimit(int duration) {
    timeLimit = duration;
    if (duration == 0) {
      timeIncrement = 0;
      unawaited(_persistGameOption('timeIncrement', 0));
    }
    unawaited(_persistGameOption('timeLimit', duration));
    notifyListeners();
  }

  void setTimeIncrement(int seconds) {
    final clamped = seconds.clamp(0, 60);
    timeIncrement = clamped;
    unawaited(_persistGameOption('timeIncrement', clamped));
    notifyListeners();
  }

  /// Premium themes are refused here as well as in the picker, so a selection
  /// cannot be applied from a stale view of the entitlement. A theme already
  /// stored by an earlier release is left in place rather than reset.
  void setTheme(int index) async {
    final name = themeList[index].name;
    if (!premiumAccess.isBoardThemeUnlocked(name)) return;
    themeName = name;
    final prefs = await SharedPreferences.getInstance();
    prefs.setString('themeName', themeName);
    notifyListeners();
  }

  void setPieceTheme(int index) async {
    final theme = pieceThemes[index];
    if (!premiumAccess.isPieceThemeUnlocked(theme)) return;
    pieceTheme = theme;
    final prefs = await SharedPreferences.getInstance();
    prefs.setString('pieceTheme', pieceTheme);
    notifyListeners();
  }

  void setShowMoveHistory(bool show) async {
    final prefs = await SharedPreferences.getInstance();
    showMoveHistory = show;
    prefs.setBool('showMoveHistory', show);
    notifyListeners();
  }

  Future<void> setShowBoardCoordinates(bool show) async {
    if (_disposed) return;
    showBoardCoordinates = show;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('showBoardCoordinates', show);
  }

  void setSoundEnabled(bool enabled) async {
    if (_disposed) return;
    soundEnabled = enabled;
    if (enabled) {
      _uiSoundPlayer?.preload();
    } else {
      _uiSoundPlayer?.stop();
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('soundEnabled', enabled);
  }

  Future<void> setMoveHaptics(bool enabled) async {
    if (_disposed) return;
    moveHaptics = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('moveHaptics', enabled);
  }

  Future<void> setLowTimeHaptics(bool enabled) async {
    if (_disposed) return;
    lowTimeHaptics = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('lowTimeHaptics', enabled);
  }

  Future<void> setHighContrastBoardCues(bool enabled) async {
    if (_disposed) return;
    highContrastBoardCues = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('highContrastBoardCues', enabled);
  }

  void playUiSound([UiSound sound = UiSound.tap]) {
    if (!_disposed && _soundSettingsLoaded && soundEnabled) {
      _uiSoundPlayer?.play(sound);
    }
  }

  void setShowHints(bool show) async {
    final prefs = await SharedPreferences.getInstance();
    showHints = show;
    prefs.setBool('showHints', show);
    notifyListeners();
  }

  void setShowTipButton(bool show) async {
    final prefs = await SharedPreferences.getInstance();
    showTipButton = show;
    await prefs.setBool('showTipButton', show);
    notifyListeners();
  }

  void setTipInProgress(bool inProgress) {
    if (tipInProgress == inProgress) return;
    tipInProgress = inProgress;
    if (!_disposed) notifyListeners();
  }

  void setFlipBoard(bool flip) async {
    final prefs = await SharedPreferences.getInstance();
    this.flip = flip;
    prefs.setBool('flip', flip);
    notifyListeners();
  }

  void setAllowUndoRedo(bool allow) async {
    final prefs = await SharedPreferences.getInstance();
    this.allowUndoRedo = allow;
    prefs.setBool('allowUndoRedo', allow);
    notifyListeners();
  }

  Future<void> _persistGameOption(String key, Object value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is int) await prefs.setInt(key, value);
    if (value is String) await prefs.setString(key, value);
  }

  Future<void> loadSharedPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (_disposed) return;
    themeName = prefs.getString('themeName') ?? 'AppsBay';
    final savedPieces = prefs.getString('pieceTheme') ?? 'Classic';
    pieceTheme = PIECE_THEMES.contains(savedPieces) ? savedPieces : 'Classic';
    showMoveHistory = prefs.getBool('showMoveHistory') ?? true;
    showBoardCoordinates = prefs.getBool('showBoardCoordinates') ?? false;
    soundEnabled = prefs.getBool('soundEnabled') ?? true;
    moveHaptics = prefs.getBool('moveHaptics') ?? true;
    lowTimeHaptics = prefs.getBool('lowTimeHaptics') ?? false;
    highContrastBoardCues = prefs.getBool('highContrastBoardCues') ?? false;
    showHints = prefs.getBool('showHints') ?? true;
    showTipButton = prefs.getBool('showTipButton') ?? true;
    flip = prefs.getBool('flip') ?? true;
    allowUndoRedo = prefs.getBool('allowUndoRedo') ?? true;
    if (game == null) _loadSetupOptions(prefs);
    notifyListeners();
  }

  void _loadSetupOptions(SharedPreferences prefs) {
    final difficulty = prefs.get('aiDifficulty');
    aiDifficulty = difficulty is int && const [1, 3, 5, 6].contains(difficulty)
        ? difficulty
        : 3;
    final side = prefs.get('selectedSide');
    selectedSide = Player.values.firstWhere((player) => player.name == side,
        orElse: () => Player.player1);
    if (selectedSide != Player.random) playerSide = selectedSide;
    final minutes = prefs.get('timeLimit');
    timeLimit = minutes is int && minutes >= 0 && minutes <= 90 ? minutes : 0;
    final increment = prefs.get('timeIncrement');
    timeIncrement =
        timeLimit > 0 && increment is int && increment >= 0 && increment <= 60
            ? increment
            : 0;
  }

  void update() {
    notifyListeners();
  }
}
