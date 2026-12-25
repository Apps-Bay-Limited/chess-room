import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:async/async.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece_sprite.dart';
import 'package:chess_room/logic/chess_tip.dart';
import 'package:chess_room/logic/move_calculation/ai_move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move_meta.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move_stack_object.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/board_cues.dart';
import 'package:chess_room/util/ui_sound_player.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'board_move_targets.dart';
import 'chess_board.dart';
import 'chess_piece.dart';
import 'move_calculation/move_classes/move.dart';
import 'move_feedback.dart';
import 'move_impact.dart';
import 'piece_drag.dart';
import 'piece_motion.dart';
import 'piece_painter.dart';
import 'special_move_effect.dart';

class _BoardRipple {
  final int tile;
  final Color color;
  final bool emphasized;
  double progress = 0.0;

  _BoardRipple({
    required this.tile,
    required this.color,
    required this.emphasized,
  });
}

ChessPiece? _victimOf(MoveStackObject entry) => entry.castled
    ? null
    : entry.enPassant
    ? entry.enPassantPiece
    : entry.takenPiece;

class _MoveArrival {
  final MoveStackObject entry;
  final Offset travel;
  int? checkedKingTile;
  UiSound? sound;
  double? impactAge;

  ChessPiece get piece => entry.movedPiece;
  bool get castled => entry.castled;
  ChessPiece? get castlePartner => castled ? entry.takenPiece : null;
  ChessPiece? get capturedPiece => _victimOf(entry);
  bool get striking => capturedPiece != null || checkedKingTile != null;
  // A promotion may also draw immediately (e.g. king and knight vs king).
  // Keep the transformation even when the draw owns the audio.
  double get secondBeat {
    final beat =
        sound?.secondBeat ??
        (entry.promotion ? UiSound.piecePromote.secondBeat : null);
    return (beat?.inMilliseconds ?? 0) / 1000;
  }

  double get removalDelay => entry.enPassant ? secondBeat : 0;

  _MoveArrival({
    required this.entry,
    required this.travel,
    this.checkedKingTile,
    required this.sound,
  });
}

/// The move that ended the match, from the moment it is made until the result
/// may be shown. [holdSeconds] starts counting once its pieces have landed.
class _FinalMove {
  final bool mate;
  double? holdSeconds;

  _FinalMove({required this.mate});
}

/// What the player may be told about the position. The rules are ahead of the
/// picture while the last move is still in the air.
typedef MatchCue = ({
  /// The side whose king is visibly in check.
  Player? checkedPlayer,

  /// The move that ended the match has come down on the board.
  bool finalMoveLanded,

  /// The AI has only just been handed the turn. Announcing that it thinks
  /// would flash by whenever it answers at once.
  bool quietReply,
});

class ChessGame extends Game {
  static const _captureFadeDuration = 0.14;
  static const _rejectionDuration = 0.32;
  // Leave the second beat visible before the result panel comes in.
  static const _resultHoldSeconds = 0.30;
  // Both count from the landing of the player's move.
  static const _minimumAiReplyTime = Duration(milliseconds: 250);
  static const _quietReplyTime = Duration(milliseconds: 600);
  // A short rest between two moves that are taken back or replayed together.
  static const _replayPauseSeconds = 0.05;

  late double width;
  late double tileSize;
  AppModel appModel;
  BuildContext context;
  ChessBoard board = ChessBoard();
  Map<ChessPiece, ChessPieceSprite> spriteMap = {};

  CancelableOperation<Move?>? _aiOperation;
  CancelableOperation<Move?>? tipOperation;
  BoardMoveTargets _targets = const BoardMoveTargets.empty();
  Iterable<int> get validMoves => _targets.squares;
  ChessPiece? selectedPiece;

  /// The checked king according to the rules, known as soon as a move is made.
  int? checkHintTile;

  /// The same king once the checking move has landed. This is what is drawn.
  int? _shownCheckTile;
  Move? latestMove;
  Move? tipMove;
  int _aiRequestGeneration = 0;

  /// Runs in a background isolate, so a replacement must be a static function.
  @visibleForTesting
  static Move? Function(Map) aiSearch = calculateAIMove;

  final _resultPending = ValueNotifier(false);
  _FinalMove? _finalMove;

  /// Whether the match is decided but its last move should be seen first.
  ValueListenable<bool> get resultPending => _resultPending;

  final _cue = ValueNotifier<MatchCue>((
    checkedPlayer: null,
    finalMoveLanded: false,
    quietReply: false,
  ));
  bool _quietReply = false;
  Timer? _thinkingNotice;

  ValueListenable<MatchCue> get cue => _cue;

  Player? get currentCheckedPlayer {
    final tile = checkHintTile;
    return tile == null ? null : board.tiles[tile]?.player;
  }

  bool _justWoke = false;
  bool _reduceMotion = false;
  PieceDrag? _drag;
  int? _rejectedTile;
  double _rejectionAge = 0;

  @visibleForTesting
  int? get rejectedTile => _rejectedTile;

  final List<_MoveArrival> _arrivals = [];
  MoveImpact? _impact;
  SpecialMoveEffect? _special;
  final _haptics = MoveHaptics();
  final List<_BoardRipple> _ripples = [];
  final List<String> _positionHistory = [];
  final Paint _restingShadow = Paint()
    ..color = const Color(0x33000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
  final Paint _elevatedShadow = elevatedPieceShadow();

  // Cached board texture images for physical-material Premium themes.
  String? _loadedTextureTheme;
  ui.Image? _lightTileImage;
  ui.Image? _darkTileImage;
  ui.Picture? _boardPicture;

  ChessGame(this.appModel, this.context, {ChessBoard? restoredBoard}) {
    if (restoredBoard != null) board = restoredBoard;
    width = (MediaQuery.of(context).size.width - 44).clamp(240.0, 560.0);
    tileSize = width / 8;
    _syncBoardTextures();
    // Undo can restore captured pieces, which also need a sprite after resume.
    final pieces = <ChessPiece>{
      ...board.player1Pieces,
      ...board.player2Pieces,
      for (final entry in [...board.moveStack, ...board.redoStack]) ...[
        entry.movedPiece,
        if (entry.takenPiece != null) entry.takenPiece!,
        if (entry.enPassantPiece != null) entry.enPassantPiece!,
      ],
    };
    for (var piece in pieces) {
      spriteMap[piece] = ChessPieceSprite(piece, appModel.pieceTheme);
    }
    _initSpritePositions();
    latestMove = board.moveStack.isEmpty
        ? null
        : _displayMove(board.moveStack.last);
    _updateCheckHint(appModel.turn);
    // A restored position has nothing in the air to wait for.
    _showCheck();
    _rebuildPositionHistory();
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await Future.wait(spriteMap.values.map((sprite) => sprite.ready));
  }

  void _rebuildPositionHistory() {
    _positionHistory.clear();
    if (board.moveStack.isEmpty) {
      _positionHistory.add(positionRepetitionKey(board, appModel.turn));
      return;
    }
    try {
      final start = appModel.activeInitialFen == standardStartingFen
          ? ChessPosition(ChessBoard(), Player.player1)
          : chessPositionFromFen(appModel.activeInitialFen);
      final replay = start.board;
      var side = start.activePlayer;
      _positionHistory.add(positionRepetitionKey(replay, side));
      for (final entry in board.moveStack) {
        final piece = replay.tiles[entry.move.from];
        if (piece == null) {
          _positionHistory
            ..clear()
            ..add(positionRepetitionKey(board, appModel.turn));
          return;
        }
        push(
          entry.move,
          replay,
          promotionType: entry.promotion
              ? entry.promotionType
              : ChessPieceType.promotion,
        );
        side = oppositePlayer(side);
        _positionHistory.add(positionRepetitionKey(replay, side));
      }
    } catch (_) {
      _positionHistory
        ..clear()
        ..add(positionRepetitionKey(board, appModel.turn));
    }
  }

  void setReducedMotion(bool value) {
    if (value == _reduceMotion) return;
    _reduceMotion = value;
    if (value) finishAnimations();
    _wake();
  }

  void finishAnimations() {
    _clearMoveFeedback();
    _finishCuesAfterBuild();
    _updatePieces(0, snap: true);
  }

  void _spawnRipple(int tile, Color color, {bool emphasized = false}) {
    if (_reduceMotion) return;
    _ripples.add(
      _BoardRipple(tile: tile, color: color, emphasized: emphasized),
    );
    if (_ripples.length > 6) {
      _ripples.removeAt(0);
    }
  }

  void _clearMoveFeedback() {
    _haptics.cancel();
    _impact = null;
    _special = null;
    _arrivals.clear();
    _ripples.clear();
    _drag = null;
    _rejectedTile = null;
  }

  void _rejectSquare(int tile) {
    _rejectedTile = tile;
    _rejectionAge = 0;
  }

  bool get _acceptsBoardInput =>
      identical(appModel.game, this) &&
      !appModel.isGamePaused &&
      !appModel.gameOver &&
      !appModel.isAIsTurn &&
      (board.moveStack.isEmpty ||
          board.moveStack.last.movedPiece.type != ChessPieceType.promotion);

  void tapSquareAt(Offset position) {
    if (!_acceptsBoardInput || _drag != null) return;
    final tile = _tileAt(position);
    if (tile == null) return;
    _wake();
    _rejectedTile = null;
    _cancelTip();
    // Keep the suggestion visible while the player follows it.
    if (tile != tipMove?.from || selectedPiece?.tile == tile) tipMove = null;
    final touchedPiece = board.tiles[tile];
    final target = _targets.engineTarget(tile);
    if (touchedPiece == selectedPiece) {
      _targets = const BoardMoveTargets.empty();
      selectedPiece = null;
    } else if (target != null) {
      _movePiece(target);
    } else if (touchedPiece?.player == appModel.turn) {
      _selectPiece(touchedPiece!);
    } else if (selectedPiece != null) {
      _rejectSquare(tile);
    }
  }

  bool canStartDrag(Offset position) {
    final piece = _dragCandidateAt(position);
    if (piece == null) return false;
    return piece == selectedPiece
        ? validMoves.isNotEmpty
        : movesForPiece(piece, board).isNotEmpty;
  }

  ChessPiece? _dragCandidateAt(Offset position) {
    if (!_acceptsBoardInput || _drag != null) return null;
    final tile = _tileAt(position);
    final piece = tile == null ? null : board.tiles[tile];
    return piece?.player == appModel.turn ? piece : null;
  }

  void startDrag(Offset position) {
    final piece = _dragCandidateAt(position);
    if (piece == null) return;
    _wake();
    _rejectedTile = null;
    _cancelTip();
    if (piece.tile != tipMove?.from) tipMove = null;
    if (piece != selectedPiece) _selectPiece(piece);
    if (piece != selectedPiece || validMoves.isEmpty) return;
    _drag = PieceDrag(piece, position, home: _tileCenter(piece.tile));
  }

  void updateDrag(Offset position) {
    final drag = _drag;
    if (drag == null) return;
    final tile = _tileAt(position);
    final legal = tile != null && _targets.engineTarget(tile) != null;
    drag.moveTo(position, tile: tile, square: legal ? _cueRect(tile) : null);
  }

  void endDrag(Offset position) {
    final drag = _drag;
    if (drag == null) return;
    drag.position = position;
    final target = _dragDestination(drag);
    if (!_acceptsBoardInput || selectedPiece != drag.piece) {
      cancelDrag();
      return;
    }
    if (target == null) {
      final tile = _tileAt(position);
      if (tile != null && tile != drag.piece.tile) _rejectSquare(tile);
      cancelDrag();
      return;
    }
    _drag = null;
    _movePiece(target, dropOrigin: _dragSpriteOrigin(drag));
  }

  void cancelDrag() {
    final drag = _drag;
    if (drag == null) return;
    _drag = null;
    if (!_reduceMotion) {
      spriteMap[drag.piece]?.glideFrom(
        _dragSpriteOrigin(drag),
        destination: drag.piece.tile,
        duration: PieceMotion.returnSeconds,
        fromDrag: true,
      );
    }
  }

  int? _dragDestination(PieceDrag drag) {
    final tile = _tileAt(drag.position);
    if (tile == null || tile == drag.piece.tile) return null;
    return _targets.engineTarget(tile);
  }

  Offset _dragCenter(PieceDrag drag) {
    final tile = _tileAt(drag.position);
    final legal = tile != null && _targets.engineTarget(tile) != null;
    return drag.centerOn(
      tileSize: tileSize,
      size: _dragSize,
      snap: legal ? _tileCenter(tile) : null,
      reduceMotion: _reduceMotion,
    );
  }

  Offset _dragSpriteOrigin(PieceDrag drag) =>
      _dragCenter(drag) - Offset(tileSize / 2, tileSize / 2);

  double get _dragSize =>
      (tileSize - 4) * (_reduceMotion ? 1 : PieceMotion.dragScale);

  @override
  void render(Canvas canvas) {
    final highContrast = appModel.highContrastBoardCues;
    _drawBoard(canvas);
    if (appModel.showHints || (_finalMove?.mate ?? false)) {
      _drawLatestMove(canvas);
      _drawCheckHint(canvas);
    }
    if (!highContrast) _drawSelectedPieceHint(canvas);
    _drawDropTarget(canvas);
    _drawCapturedPieces(canvas);
    _drawPieces(canvas);
    _drawRipples(canvas);
    _special?.paint(canvas, tileSize, _tileCenter);
    _impact?.paint(canvas, tileSize, appModel.theme.checkHint);
    if (highContrast) {
      final selected = selectedPiece;
      final checked = _shownCheckTile;
      if (selected != null) {
        paintBoardCue(canvas, _cueRect(selected.tile), BoardCue.selected);
      }
      if (checked != null) {
        paintBoardCue(canvas, _cueRect(checked), BoardCue.check);
      }
    }
    if (appModel.showHints) {
      _drawMoveHints(canvas);
    }
    _drawTipMove(canvas);
    _drawRejectedSquare(canvas);
    _drawDraggedPiece(canvas);
  }

  @override
  void onAttach() {
    super.onAttach();
    // Settings, turns, undo and promotion all reach the board this way.
    appModel.addListener(_wake);
    // Something may have changed while the board was off screen.
    _wake();
  }

  @override
  void onDetach() {
    appModel.removeListener(_wake);
    super.onDetach();
  }

  /// Restarts the frame loop after something visible may have changed.
  void _wake() {
    if (!paused) return;
    _justWoke = true;
    resumeEngine();
  }

  /// Nothing on the board will change until the next call to [_wake].
  bool get _isAtRest =>
      _drag == null &&
      _rejectedTile == null &&
      _impact == null &&
      _special == null &&
      _finalMove == null &&
      _shownCheckTile == checkHintTile &&
      _arrivals.isEmpty &&
      _ripples.isEmpty &&
      !board.player1Pieces
          .followedBy(board.player2Pieces)
          .any((piece) => spriteMap[piece]?.isBusy ?? false);

  @override
  void update(double t) {
    if (_justWoke) {
      _justWoke = false;
      // A restarted loop reports no elapsed time at first. Count one frame, so
      // a tap is answered as promptly as if the loop had been running.
      if (t == 0) t = 1 / 60;
    }
    _advance(t);
    // The frame for this update is still painted after pausing.
    if (_isAtRest) pauseEngine();
  }

  void _advance(double t) {
    final dt = t.clamp(0.0, 0.05);
    // Use elapsed time for the audio accents, even after a slow frame.
    if (_impact?.advance(t) ?? false) _impact = null;
    if (_special?.advance(t) ?? false) _special = null;
    if (_rejectedTile != null) {
      _rejectionAge += t;
      if (_rejectionAge >= _rejectionDuration) _rejectedTile = null;
    }
    final drag = _drag;
    if (drag != null) {
      if (!_acceptsBoardInput || selectedPiece != drag.piece) {
        cancelDrag();
      } else if (drag.advance(dt)) {
        appModel.playUiSound(UiSound.pieceGuide);
        if (appModel.moveHaptics) unawaited(HapticFeedback.selectionClick());
      }
    }
    if (_ripples.isNotEmpty) {
      for (final ripple in _ripples) {
        ripple.progress += dt / (ripple.emphasized ? 0.29 : 0.19);
      }
      _ripples.removeWhere((ripple) => ripple.progress >= 1.0);
    }
    _updatePieces(t);
    _updateArrivals(t);
    if (_shownCheckTile != checkHintTile && !_hasPiecesInFlight) _showCheck();
    _updateFinalMove(t);
  }

  bool get _hasPiecesInFlight => board.player1Pieces
      .followedBy(board.player2Pieces)
      .any((piece) => spriteMap[piece]?.isMoving ?? false);

  @override
  void onRemove() {
    _clearMoveFeedback();
    _finishCuesAfterBuild();
    _invalidateBoardPicture();
    super.onRemove();
  }

  void _updatePieces(double elapsed, {bool snap = false}) {
    // Cap travel so a slow frame cannot skip the whole move. Once landed,
    // the rebound and the victim's fade follow the impact's real clock.
    final glideDt = elapsed.clamp(0.0, 0.05);
    for (final piece in board.player1Pieces.followedBy(board.player2Pieces)) {
      final pose = spriteMap[piece];
      if (pose == null) continue;
      pose.update(
        pose.isMoving || pose.tile != piece.tile ? glideDt : elapsed,
        tileSize,
        appModel,
        piece,
        reduceMotion: snap || _reduceMotion,
        selected: piece == selectedPiece,
      );
    }
  }

  void _updateArrivals(double dt) {
    if (_arrivals.isEmpty) return;
    for (final arrival in _arrivals) {
      final victim = arrival.capturedPiece;
      if (victim != null) {
        final sprite = spriteMap[victim];
        if (sprite?.isMoving ?? false) {
          sprite!.update(
            dt.clamp(0.0, 0.05),
            tileSize,
            appModel,
            victim,
            reduceMotion: false,
          );
        }
      }
      final impactAge = arrival.impactAge;
      if (impactAge != null) {
        arrival.impactAge = impactAge + dt;
      } else if (!(spriteMap[arrival.piece]?.isMoving ?? false) &&
          !(spriteMap[arrival.castlePartner]?.isMoving ?? false)) {
        _landMove(arrival);
        arrival.impactAge = arrival.capturedPiece == null
            ? _captureFadeDuration
            : 0;
      }
    }
    _arrivals.removeWhere(
      (arrival) =>
          (arrival.impactAge ?? 0) >=
          _captureFadeDuration + arrival.removalDelay,
    );
  }

  void _initSpritePositions() {
    for (var piece in spriteMap.keys) {
      spriteMap[piece]?.initSpritePosition(tileSize, appModel);
    }
  }

  void _selectPiece(ChessPiece piece) {
    if (piece.player != appModel.turn) return;
    final targets = BoardMoveTargets(piece, board);
    if (targets.squares.isEmpty) {
      _rejectSquare(piece.tile);
      return;
    }
    _haptics.cancel();
    appModel.playUiSound(UiSound.pieceLift);
    if (appModel.moveHaptics) unawaited(HapticFeedback.selectionClick());
    selectedPiece = piece;
    _targets = targets;
  }

  void _movePiece(int tile, {Offset? dropOrigin}) {
    _targets = const BoardMoveTargets.empty();
    if (!appModel.checkClockBeforeMove(this)) {
      selectedPiece = null;
      return;
    }
    final piece = selectedPiece!;
    final move = Move(piece.tile, tile);
    final review = _reviewForMove(move);
    var meta = push(move, board, getMeta: true);
    appModel.pushMoveReview(review);
    if (meta.promotion) {
      appModel.requestPromotion();
    }
    _moveCompletion(meta, changeTurn: !meta.promotion, dropOrigin: dropOrigin);
  }

  void startAIIfNeeded() => _startAiMove();

  /// Lets the AI answer. [afterFlight] is how long the player's own move still
  /// travels, or null when there is no move to follow.
  void _startAiMove({double? afterFlight}) {
    if (_aiOperation == null &&
        identical(appModel.game, this) &&
        appModel.isAIsTurn &&
        !appModel.gameOver &&
        !appModel.isGamePaused &&
        !board.tiles.any((piece) => piece?.type == ChessPieceType.promotion)) {
      unawaited(_aiMove(afterFlight));
    }
  }

  bool _aiRequestIsCurrent(int generation) =>
      generation == _aiRequestGeneration &&
      identical(appModel.game, this) &&
      !appModel.gameOver &&
      !appModel.isGamePaused &&
      appModel.isAIsTurn;

  Future<void> _aiMove(double? afterFlight) async {
    final generation = ++_aiRequestGeneration;
    final replyBeat = Completer<void>();
    final landing = Duration(
      microseconds: ((afterFlight ?? 0) * Duration.microsecondsPerSecond)
          .round(),
    );
    final timer = Timer(landing + _minimumAiReplyTime, replyBeat.complete);
    _thinkingNotice?.cancel();
    _setQuietReply(afterFlight != null);
    if (_quietReply) {
      _thinkingNotice = Timer(landing + _quietReplyTime, () {
        if (_aiRequestIsCurrent(generation)) _setQuietReply(false);
      });
    }
    void releaseBeat() {
      timer.cancel();
      if (!replyBeat.isCompleted) replyBeat.complete();
    }

    final operation = CancelableOperation<Move?>.fromFuture(
      _searchAiMove(generation).then((move) async {
        await replyBeat.future;
        return move;
      }),
      onCancel: releaseBeat,
    );
    _aiOperation = operation;
    try {
      final move = await operation.valueOrCancellation();
      if (!_aiRequestIsCurrent(generation) ||
          !appModel.checkClockBeforeMove(this)) {
        return;
      }
      if (move == null) {
        appModel.endGame();
      } else {
        _targets = const BoardMoveTargets.empty();
        final review = _reviewForMove(move);
        final meta = push(move, board, getMeta: true);
        appModel.pushMoveReview(review);
        _moveCompletion(meta, changeTurn: !meta.promotion);
        if (meta.promotion) _completePromotion(move.promotionType);
      }
    } catch (error) {
      // The match stays saved. Ending it here would record a win nobody earned.
      debugPrint('AI move failed: $error');
      _setQuietReply(false);
    } finally {
      releaseBeat();
      if (identical(_aiOperation, operation)) {
        _aiOperation = null;
        _thinkingNotice?.cancel();
      }
    }
  }

  void _setQuietReply(bool value) {
    _quietReply = value;
    _updateCue();
  }

  Future<Move?> _searchAiMove(int generation) async {
    if (kIsWeb) {
      // Web compute runs on the UI isolate. Let the new turn render first.
      await WidgetsBinding.instance.endOfFrame;
      if (!_aiRequestIsCurrent(generation)) return null;
    }
    try {
      return await compute(aiSearch, {
        'aiPlayer': appModel.aiTurn,
        'aiDifficulty': appModel.aiDifficulty,
        'board': _positionForAi(),
        'history': List.of(_positionHistory),
      });
    } catch (error) {
      debugPrint('AI search failed, playing a simpler move: $error');
    }
    return _aiRequestIsCurrent(generation) ? _simpleAiMove() : null;
  }

  /// A one-move search takes about a millisecond and needs no isolate. If the
  /// engine itself is at fault, any legal move still keeps the match going.
  Move? _simpleAiMove() {
    try {
      return calculateBestMove(_positionForAi(), appModel.aiTurn, 1);
    } catch (error) {
      debugPrint('Simple AI search failed: $error');
      return allMoves(appModel.aiTurn, _positionForAi(), 1).firstOrNull;
    }
  }

  ChessBoard _positionForAi() {
    // Search makes and unmakes moves. Send only the current position to the
    // worker and keep the live position separate when web compute runs locally.
    final copies = <ChessPiece, ChessPiece>{
      for (final piece in board.player1Pieces.followedBy(board.player2Pieces))
        piece: ChessPiece(piece.id, piece.type, piece.player, piece.tile)
          ..moveCount = piece.moveCount,
    };
    List<ChessPiece> copyPieces(List<ChessPiece> pieces) => [
      for (final piece in pieces) copies[piece]!,
    ];

    return ChessBoard.empty()
      ..tiles = [for (final piece in board.tiles) copies[piece]]
      ..player1Pieces = copyPieces(board.player1Pieces)
      ..player2Pieces = copyPieces(board.player2Pieces)
      ..player1Rooks = copyPieces(board.player1Rooks)
      ..player2Rooks = copyPieces(board.player2Rooks)
      ..player1Queens = copyPieces(board.player1Queens)
      ..player2Queens = copyPieces(board.player2Queens)
      ..player1King = copies[board.player1King]
      ..player2King = copies[board.player2King]
      ..enPassantPiece = copies[board.enPassantPiece]
      ..possibleOpenings = List.of(board.possibleOpenings)
      ..halfmoveClock = board.halfmoveClock
      ..moveCount = board.moveCount;
  }

  void cancelAIMove() {
    _impact = null;
    _special = null;
    // Pause, rematch, replacement and disposal all cancel the current turn.
    _haptics.cancel();
    _thinkingNotice?.cancel();
    _aiRequestGeneration++;
    final operation = _aiOperation;
    _aiOperation = null;
    unawaited(operation?.cancel());
    _cancelTip();
  }

  void undoMove() {
    final standing = _standingVictims;
    final undone = pop(board);
    board.redoStack.add(undone);
    appModel.popMoveReview();
    if (appModel.moveMetaList.length > 1) {
      var meta = appModel.moveMetaList[appModel.moveMetaList.length - 2];
      _moveCompletion(meta, clearRedo: false, undoing: true);
    } else {
      _undoOpeningMove(changeTurn: true);
    }
    _playBack([undone], standing);
    unawaited(appModel.saveInProgressGame());
  }

  void undoTwoMoves() {
    final standing = _standingVictims;
    final undone = [pop(board), pop(board)];
    board.redoStack.addAll(undone);
    appModel.popMoveReview();
    appModel.popMoveReview();
    appModel.popMoveMeta();
    if (appModel.moveMetaList.length > 1) {
      _moveCompletion(
        appModel.moveMetaList[appModel.moveMetaList.length - 2],
        clearRedo: false,
        undoing: true,
        changeTurn: false,
      );
    } else {
      _undoOpeningMove(changeTurn: false);
    }
    _playBack(undone, standing);
    unawaited(appModel.saveInProgressGame());
  }

  /// Captured pieces that have not been hit yet, so they are still in view.
  Set<ChessPiece> get _standingVictims => {
    for (final arrival in _arrivals)
      if (arrival.impactAge == null) ?arrival.capturedPiece,
  };

  /// Walks the pieces of [undone] back, one move after the other. The board
  /// itself already holds the final position.
  void _playBack(List<MoveStackObject> undone, Set<ChessPiece> standing) {
    if (_reduceMotion) return;
    var delay = 0.0;
    for (final entry in undone) {
      final flight = _startFlight(entry, delay: delay);
      final victim = _victimOf(entry);
      if (victim != null && !standing.contains(victim)) {
        spriteMap[victim]?.appear(duration: flight, delay: delay);
      }
      delay += flight + _replayPauseSeconds;
    }
  }

  /// Plays the last [count] moves again after a redo, without any sound.
  void _playForward(int count) {
    if (_reduceMotion) return;
    var delay = 0.0;
    final moves = board.moveStack;
    for (final entry in moves.sublist(moves.length - count)) {
      delay += _startFlight(entry, delay: delay) + _replayPauseSeconds;
      // Keeps a captured piece in view until its capturer lands.
      _arrivals.add(_arrivalFor(entry, null));
    }
  }

  double _startFlight(MoveStackObject entry, {required double delay}) {
    final duration = _flightSeconds(entry);
    for (final piece in [
      entry.movedPiece,
      if (entry.castled) entry.takenPiece,
    ]) {
      final pose = spriteMap[piece];
      pose?.glideFrom(
        Offset(pose.spriteX, pose.spriteY),
        destination: piece!.tile,
        duration: duration,
        delay: delay,
      );
    }
    return duration;
  }

  double _flightSeconds(MoveStackObject entry) {
    final travel = _tileCenter(entry.move.to) - _tileCenter(entry.move.from);
    return PieceMotion.travelSeconds(
      math.max(travel.dx.abs(), travel.dy.abs()) / tileSize,
    );
  }

  void _undoOpeningMove({required bool changeTurn}) {
    _cancelTip();
    tipMove = null;
    _clearMoveFeedback();
    _showResult();
    if (_reduceMotion) _updatePieces(0);
    selectedPiece = null;
    _targets = const BoardMoveTargets.empty();
    latestMove = null;
    appModel.popMoveMeta();
    appModel.undoEndGame();
    if (changeTurn) appModel.changeTurn();
    _updateCheckHint(appModel.turn);
    _rebuildPositionHistory();
  }

  void redoMove() {
    final moveStackObject = board.redoStack.removeLast();
    appModel.pushMoveReview(_reviewForMove(moveStackObject.move));
    _moveCompletion(pushMSO(moveStackObject, board), clearRedo: false);
    _playForward(1);
  }

  void redoTwoMoves() {
    var moveStackObject = board.redoStack.removeLast();
    appModel.pushMoveReview(_reviewForMove(moveStackObject.move));
    _moveCompletion(
      pushMSO(moveStackObject, board),
      clearRedo: false,
      updateMetaList: true,
    );
    moveStackObject = board.redoStack.removeLast();
    appModel.pushMoveReview(_reviewForMove(moveStackObject.move));
    _moveCompletion(
      pushMSO(moveStackObject, board),
      clearRedo: false,
      updateMetaList: true,
    );
    _playForward(2);
  }

  MoveReviewRecord _reviewForMove(Move move) {
    final movedPiece = board.tiles[move.from];
    final reachesPromotionRank = move.to ~/ 8 == 0 || move.to ~/ 8 == 7;
    final analyzedMove =
        movedPiece?.type == ChessPieceType.pawn &&
            reachesPromotionRank &&
            move.promotionType == ChessPieceType.promotion
        ? Move(move.from, move.to, promotionType: ChessPieceType.queen)
        : move;
    return MoveReviewRecord.analyze(
      board: board,
      playedMove: analyzedMove,
      player: appModel.turn,
      moveIndex: appModel.moveMetaList.length,
    );
  }

  void promote(ChessPieceType type) {
    if (!appModel.checkClockBeforeMove(this)) return;
    _completePromotion(type);
  }

  void _completePromotion(ChessPieceType type) {
    if (appModel.moveReviewRecords.isNotEmpty) {
      final previousReview = appModel.moveReviewRecords.last;
      final position = chessPositionFromFen(previousReview.positionBeforeFen);
      appModel.replaceLastMoveReview(
        MoveReviewRecord.analyze(
          board: position.board,
          playedMove: Move(
            previousReview.playedMove.from,
            previousReview.playedMove.to,
            promotionType: type,
          ),
          player: previousReview.player,
          moveIndex: previousReview.moveIndex,
        ),
      );
    }
    board.moveStack.last.movedPiece.type = type;
    board.moveStack.last.promotionType = type;
    addPromotedPiece(board, board.moveStack.last);
    appModel.moveMetaList.last.promotionType = type;
    _moveCompletion(appModel.moveMetaList.last, updateMetaList: false);
  }

  void _moveCompletion(
    MoveMeta meta, {
    Offset? dropOrigin,
    bool clearRedo = true,
    bool undoing = false,
    bool changeTurn = true,
    bool updateMetaList = true,
  }) {
    // A fast AI reply can start during the final milliseconds of the
    // castling or promotion chord. Finish it until the reply lands.
    if (!appModel.isAIsTurn || undoing || !clearRedo) {
      _haptics.cancel();
      _special = null;
    }
    _impact = null;
    if (clearRedo) {
      board.redoStack = [];
    } else {
      _cancelTip();
    }
    _targets = const BoardMoveTargets.empty();
    tipMove = null;
    final entry = board.moveStack.last;
    latestMove = _displayMove(entry);
    final nextPlayer = changeTurn
        ? oppositePlayer(appModel.turn)
        : appModel.turn;
    final choosingPromotion =
        !undoing &&
        meta.promotion &&
        meta.promotionType == ChessPieceType.promotion;
    if (choosingPromotion) {
      _setCheckHint(null);
    } else {
      _updateCheckHint(nextPlayer);
    }
    var endedByAutoDraw = false;
    if (undoing) {
      _showResult();
      _rebuildPositionHistory();
    } else if (!choosingPromotion) {
      _positionHistory.add(positionRepetitionKey(board, nextPlayer));
      final inCheck = checkHintTile != null;
      final noLegalMoves = hasNoLegalMoves(nextPlayer, board);
      meta
        ..isCheck = inCheck && !noLegalMoves
        ..isCheckmate = noLegalMoves
        ..isStalemate = noLegalMoves && !inCheck;
      if (noLegalMoves) {
        appModel.stalemate = meta.isStalemate;
        appModel.drawReason = meta.isStalemate ? DrawReason.stalemate : null;
        _holdResult(mate: inCheck);
        // The landing owns both sound and haptics, even with reduced motion.
        appModel.endGame(playHaptic: false, playSound: false);
      } else {
        final autoDraw = detectAutomaticDraw(
          board,
          nextPlayer,
          positionHistory: _positionHistory,
        );
        if (autoDraw != null) {
          endedByAutoDraw = true;
          appModel.stalemate = false;
          appModel.drawReason = autoDraw;
          _holdResult(mate: false);
          appModel.endGame(playHaptic: false, playSound: false);
        }
      }
    }

    if (_reduceMotion) _updatePieces(0);
    if (undoing || !clearRedo) {
      _clearMoveFeedback();
    } else if (updateMetaList) {
      // A queen and a knight on the same square may give different results.
      _queueArrival(
        entry,
        choosingPromotion ? null : _moveSound(meta, entry, endedByAutoDraw),
        dropOrigin: dropOrigin,
      );
    } else {
      _finishPromotion(entry, _moveSound(meta, entry, endedByAutoDraw));
    }

    if (undoing) {
      appModel.popMoveMeta();
      appModel.undoEndGame();
    } else if (updateMetaList) {
      appModel.pushMoveMeta(meta);
    }
    if (changeTurn) {
      appModel.changeTurn(
        afterTerminalMove: !undoing && (meta.isCheckmate || endedByAutoDraw),
        // History navigation keeps elapsed time and previously earned bonuses.
        addIncrement:
            clearRedo && !undoing && !meta.isCheckmate && !endedByAutoDraw,
      );
    }
    selectedPiece = null;
    if (appModel.isAIsTurn && clearRedo && changeTurn) {
      // A promoted pawn has already arrived when its new piece is chosen.
      final landed = _reduceMotion || !updateMetaList;
      _startAiMove(
        afterFlight: landed
            ? 0
            : _moveFlightSeconds(
                entry,
                dropped: dropOrigin != null,
                striking: meta.took || meta.isCheck,
              ),
      );
    }
    unawaited(appModel.saveInProgressGame());
  }

  void _updateCheckHint(Player player) => _setCheckHint(
    kingInCheck(player, board) ? kingForPlayer(player, board)?.tile : null,
  );

  void _setCheckHint(int? tile) {
    checkHintTile = tile;
    // A check is news only once the move that gives it has landed.
    _shownCheckTile = _reduceMotion ? tile : null;
    _updateCue();
  }

  void _showCheck() {
    _shownCheckTile = checkHintTile;
    _updateCue();
  }

  void _updateCue() {
    final checked = _shownCheckTile;
    _cue.value = (
      checkedPlayer: checked == null ? null : board.tiles[checked]?.player,
      finalMoveLanded: _finalMove?.holdSeconds != null,
      quietReply: _quietReply,
    );
  }

  /// Keeps the result back until the last move has been seen.
  void _holdResult({required bool mate}) {
    if (_reduceMotion) return;
    _finalMove = _FinalMove(mate: mate);
    _resultPending.value = true;
  }

  void _updateFinalMove(double dt) {
    final finalMove = _finalMove;
    if (finalMove == null ||
        appModel.isGamePaused ||
        !identical(appModel.game, this)) {
      return;
    }
    final remaining = finalMove.holdSeconds;
    if (remaining == null) {
      if (_hasPiecesInFlight) return;
      finalMove.holdSeconds = _resultHoldSeconds;
      _updateCue();
    } else if (remaining <= dt) {
      _showResult();
    } else {
      finalMove.holdSeconds = remaining - dt;
    }
  }

  void _showResult() {
    _finalMove = null;
    _resultPending.value = false;
    _updateCue();
  }

  void _finishCuesAfterBuild() {
    final finalMove = _finalMove;
    if (finalMove == null && _shownCheckTile == checkHintTile) return;
    // Motion preferences can be applied while ChessBoardWidget is building.
    scheduleMicrotask(() {
      _showCheck();
      if (identical(finalMove, _finalMove)) _showResult();
    });
  }

  Move _displayMove(MoveStackObject entry) =>
      entry.castled ? Move(entry.move.from, entry.movedPiece.tile) : entry.move;

  UiSound _moveSound(MoveMeta meta, MoveStackObject entry, bool autoDraw) =>
      moveSound(
        capture: meta.took,
        castled: entry.castled,
        enPassant: entry.enPassant,
        promotion: meta.promotion,
        check: meta.isCheck,
        mate: meta.isCheckmate,
        // The engine also sets isCheckmate on stalemate (no legal moves).
        draw: autoDraw || meta.isStalemate,
      );

  _MoveArrival _arrivalFor(MoveStackObject entry, UiSound? sound) {
    return _MoveArrival(
      entry: entry,
      travel: _tileCenter(entry.movedPiece.tile) - _tileCenter(entry.move.from),
      checkedKingTile: checkHintTile,
      sound: sound,
    );
  }

  /// How long a newly made move is in the air before it lands.
  double _moveFlightSeconds(
    MoveStackObject entry, {
    required bool dropped,
    required bool striking,
  }) {
    if (entry.castled) return PieceMotion.castleSeconds;
    if (dropped) return PieceMotion.dropSeconds;
    if (!striking) return _flightSeconds(entry);
    final travel = _tileCenter(entry.move.to) - _tileCenter(entry.move.from);
    return PieceMotion.strikeSeconds(travel.distance / tileSize);
  }

  void _queueArrival(
    MoveStackObject entry,
    UiSound? sound, {
    Offset? dropOrigin,
  }) {
    final arrival = _arrivalFor(entry, sound);
    final capturedPiece = arrival.capturedPiece;
    if (_reduceMotion) {
      _landMove(arrival);
      return;
    }
    // Castle partners cross together. The rook settles on the second beat.
    if (arrival.castled || dropOrigin != null || arrival.striking) {
      final duration = _moveFlightSeconds(
        entry,
        dropped: dropOrigin != null,
        striking: arrival.striking,
      );
      for (final piece in [arrival.piece, ?arrival.castlePartner]) {
        final pose = spriteMap[piece]!;
        final released = piece == arrival.piece && dropOrigin != null;
        pose.glideFrom(
          released ? dropOrigin : Offset(pose.spriteX, pose.spriteY),
          destination: piece.tile,
          duration: duration,
          fromDrag: released,
          castling: arrival.castled,
          striking: arrival.striking && !arrival.castled,
        );
      }
    }
    // A new move can redirect a sprite or capture it while it is still gliding.
    _arrivals.removeWhere(
      (pending) =>
          pending.piece == arrival.piece ||
          pending.piece == arrival.castlePartner ||
          pending.piece == capturedPiece ||
          pending.castlePartner == arrival.piece ||
          (capturedPiece != null && pending.castlePartner == capturedPiece),
    );
    _arrivals.add(arrival);
  }

  void _finishPromotion(MoveStackObject entry, UiSound sound) {
    for (final arrival in _arrivals) {
      if (arrival.piece == entry.movedPiece && arrival.impactAge == null) {
        arrival
          ..sound = sound
          ..checkedKingTile = checkHintTile;
        return;
      }
    }
    _landMove(_arrivalFor(entry, sound));
  }

  SpecialMoveEffect? _specialEffect(_MoveArrival arrival) {
    final piece = arrival.piece;
    final partner = arrival.castlePartner;
    final beat = arrival.secondBeat;
    if (beat == 0) return null;
    if (partner != null) {
      final kingFirst = piece.type == ChessPieceType.king;
      return SpecialMoveEffect(
        SpecialMove.castle,
        kingFirst ? piece.tile : partner.tile,
        beat,
        secondary: kingFirst ? partner.tile : piece.tile,
      );
    }
    if (arrival.entry.promotion) {
      return SpecialMoveEffect(SpecialMove.promotion, piece.tile, beat);
    }
    if (arrival.entry.enPassant) {
      return SpecialMoveEffect(
        SpecialMove.enPassant,
        piece.tile,
        beat,
        secondary: arrival.capturedPiece!.tile,
        direction: arrival.travel.dx.sign,
      );
    }
    return null;
  }

  void _landMove(_MoveArrival arrival) {
    final sound = arrival.sound;
    // A fast reply can resolve a check before the checking piece lands.
    if (sound == null ||
        arrival.checkedKingTile != checkHintTile ||
        !_isCurrentMove(sound)) {
      return;
    }
    _playMoveFeedback(sound);
    if (_reduceMotion) return;

    final piece = arrival.piece;
    final special = _specialEffect(arrival);
    _special = special;
    final king = arrival.checkedKingTile;
    if (special != null) {
      if (special.kind != SpecialMove.promotion) {
        spriteMap[board.tiles[special.primary]]?.landQuietly();
      }
      if (king == null) return;
    }
    if (arrival.striking) {
      final mate = sound.endsMatch && sound.secondBeat != null;
      if (special == null) {
        spriteMap[piece]?.emphasizeLanding(striking: true, mate: mate);
      }
      _impact = MoveImpact(
        contact: _tileCenter(piece.tile),
        heading: arrival.travel.direction,
        capture: arrival.capturedPiece != null,
        kingOnly: special != null,
        king: king != null && sound.secondBeat != null
            ? _tileCenter(king)
            : null,
        mate: mate,
        secondBeat: sound.secondBeat,
      );
    } else if (sound == UiSound.pieceMove) {
      spriteMap[piece]?.landQuietly();
    } else {
      final emphasized = sound.endsMatch;
      if (emphasized) spriteMap[piece]?.emphasizeLanding();
      _spawnRipple(
        piece.tile,
        emphasized ? AppColors.accentBright : appModel.theme.moveHint,
        emphasized: emphasized,
      );
    }
  }

  bool _isCurrentMove(UiSound sound) =>
      !appModel.isGamePaused &&
      identical(appModel.game, this) &&
      appModel.gameOver == sound.endsMatch;

  void _playMoveFeedback(UiSound sound) {
    _haptics.cancel();
    appModel.playUiSound(sound);
    if (!appModel.moveHaptics) return;
    _haptics.play(
      sound,
      stillCurrent: () => appModel.moveHaptics && _isCurrentMove(sound),
    );
  }

  int? _tileAt(Offset position) {
    if (!(Offset.zero & Size.square(width)).contains(position)) return null;
    final row = (position.dy / tileSize).floor();
    final col = (position.dx / tileSize).floor();
    if (appModel.flip &&
        appModel.playingWithAI &&
        appModel.playerSide == Player.player2) {
      return (7 - row) * 8 + (7 - col);
    }
    return row * 8 + col;
  }

  Future<void> showTip() async {
    if (!_acceptsBoardInput || _drag != null || appModel.tipInProgress) return;
    _wake();
    _rejectedTile = null;
    if (tipMove != null) {
      tipMove = null;
      return;
    }
    final moveCount = board.moveCount;
    final turn = appModel.turn;
    final operation = CancelableOperation<Move?>.fromFuture(
      compute(calculateTipMove, {
        'board': _positionForAi(),
        'history': List.of(_positionHistory),
        'player': turn,
        'searchDepth': tipSearchDepth(appModel.aiDifficulty),
      }),
    );
    tipOperation = operation;
    appModel.setTipInProgress(true);
    try {
      final move = await operation.valueOrCancellation();
      if (tipOperation != operation ||
          move == null ||
          !_acceptsBoardInput ||
          appModel.turn != turn ||
          board.moveCount != moveCount) {
        return;
      }
      final suggestion = BoardMoveTargets.displaySuggestion(move, board);
      tipMove = suggestion;
      selectedPiece = null;
      _targets = const BoardMoveTargets.empty();
      _spawnRipple(suggestion.to, AppColors.accentBright);
    } catch (error) {
      debugPrint('Tip calculation failed: $error');
    } finally {
      if (tipOperation == operation) {
        tipOperation = null;
        appModel.setTipInProgress(false);
      }
    }
  }

  void _cancelTip() {
    tipOperation?.cancel();
    tipOperation = null;
    appModel.setTipInProgress(false);
  }

  void _syncBoardTextures() {
    final theme = appModel.theme;
    if (_loadedTextureTheme == theme.name) return;
    _loadedTextureTheme = theme.name;
    _invalidateBoardPicture();
    _lightTileImage = null;
    _darkTileImage = null;
    final lightPath = theme.lightTileTexture;
    final darkPath = theme.darkTileTexture;
    if (lightPath == null || darkPath == null) return;

    final expectedTheme = theme.name;
    Future.wait([Flame.images.load(lightPath), Flame.images.load(darkPath)])
        .then((images) {
          if (_loadedTextureTheme == expectedTheme) {
            _lightTileImage = images[0];
            _darkTileImage = images[1];
            _invalidateBoardPicture();
            _wake();
          }
        })
        .catchError((Object _) {});
  }

  void _drawBoard(Canvas canvas) {
    _syncBoardTextures();
    if (_boardPicture == null) {
      final recorder = ui.PictureRecorder();
      _paintBoard(Canvas(recorder));
      _boardPicture = recorder.endRecording();
    }
    canvas.drawPicture(_boardPicture!);
  }

  void _invalidateBoardPicture() {
    _boardPicture?.dispose();
    _boardPicture = null;
  }

  void _paintBoard(Canvas canvas) {
    final hasTextures = _lightTileImage != null && _darkTileImage != null;
    final imagePaint = Paint()..filterQuality = FilterQuality.medium;
    final bevelHighlight = Paint()
      ..color = const Color(0x1EFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final bevelShadow = Paint()
      ..color = const Color(0x28000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final lightPaint = Paint()..color = appModel.theme.lightTile;
    final darkPaint = Paint()..color = appModel.theme.darkTile;

    for (int tileNo = 0; tileNo < 64; tileNo++) {
      final col = tileNo % 8;
      final row = tileNo ~/ 8;
      final isLight = (row + col) % 2 == 0;
      final dst = Rect.fromLTWH(
        col * tileSize,
        row * tileSize,
        tileSize,
        tileSize,
      );

      if (hasTextures) {
        final tex = isLight ? _lightTileImage! : _darkTileImage!;
        final texW = tex.width.toDouble();
        final texH = tex.height.toDouble();
        // Sample a unique deterministic patch of the slab per square so
        // adjacent tiles exhibit natural wood grain / marble vein variation.
        final patch = math.min(texW, texH) * 0.44;
        final maxOffX = math.max(1.0, texW - patch);
        final maxOffY = math.max(1.0, texH - patch);
        final sx = ((col * 73 + row * 137) % 100) / 100.0 * maxOffX;
        final sy = ((row * 89 + col * 53) % 100) / 100.0 * maxOffY;
        canvas.drawImageRect(
          tex,
          Rect.fromLTWH(sx, sy, patch, patch),
          dst,
          imagePaint,
        );
        // Subtle physical tile inlay micro-bevel.
        canvas.drawLine(dst.topLeft, dst.topRight, bevelHighlight);
        canvas.drawLine(dst.topLeft, dst.bottomLeft, bevelHighlight);
        canvas.drawLine(dst.bottomLeft, dst.bottomRight, bevelShadow);
        canvas.drawLine(dst.topRight, dst.bottomRight, bevelShadow);
      } else {
        canvas.drawRect(dst, isLight ? lightPaint : darkPaint);
      }
    }

    if (hasTextures) {
      // Soft diagonal table sheen across the physical board surface.
      final fullBoard = Rect.fromLTWH(0, 0, width, width);
      final sheen = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x16FFFFFF), Color(0x00FFFFFF), Color(0x18000000)],
        stops: [0.0, 0.45, 1.0],
      );
      canvas.drawRect(
        fullBoard,
        Paint()..shader = sheen.createShader(fullBoard),
      );
    }
  }

  double get _pieceSize => tileSize - 4;

  void _drawCapturedPieces(Canvas canvas) {
    for (final arrival in _arrivals) {
      final victim = arrival.capturedPiece;
      if (victim == null) continue;
      final pose = spriteMap[victim];
      final sprite = pose?.sprite;
      if (pose == null || sprite == null) continue;
      final age = arrival.impactAge;
      final elapsed = (age ?? 0) - arrival.removalDelay;
      paintCapturedPiece(
        canvas,
        sprite,
        pose,
        tileSize: tileSize,
        size: _pieceSize,
        travel: arrival.travel,
        enPassant: arrival.entry.enPassant,
        progress: age == null || elapsed < 0
            ? 0
            : 0.07 + 0.93 * elapsed / _captureFadeDuration,
      );
    }
  }

  void _drawPieces(Canvas canvas) {
    final pieces = board.player1Pieces.followedBy(board.player2Pieces);
    // Draw lifted pieces over the resting pieces without sorting each frame.
    for (final elevated in const [false, true]) {
      for (final piece in pieces) {
        if (piece == _drag?.piece) continue;
        final pieceSprite = spriteMap[piece];
        final loadedSprite = pieceSprite?.sprite;
        if (pieceSprite == null || loadedSprite == null) continue;
        if (pieceSprite.isElevated != elevated) continue;

        final special = _special;
        paintPiece(
          canvas,
          special != null && special.showsPawn(piece.tile)
              ? pieceSprite.pawnSprite ?? loadedSprite
              : loadedSprite,
          pieceSprite,
          tileSize: tileSize,
          size: _pieceSize,
          shadow: _shadowPaint(
            elevated: elevated,
            opacity: pieceSprite.opacity,
          ),
          rim: castlingRim(piece.player),
          tilt: piece.tile == checkHintTile ? _impact?.kingTilt ?? 0 : 0,
          reshape: special == null
              ? null
              : (rect) => special.pose(piece.tile, rect, tileSize),
        );
      }
    }
  }

  Paint _shadowPaint({required bool elevated, required double opacity}) {
    final shadow = elevated ? _elevatedShadow : _restingShadow;
    if (opacity == 1) return shadow;
    return Paint.from(shadow)
      ..color = shadow.color.withValues(alpha: shadow.color.a * opacity);
  }

  void _drawDropTarget(Canvas canvas) {
    final drag = _drag;
    if (drag == null) return;
    final tile = _tileAt(drag.position);
    if (tile == drag.piece.tile) return;
    final sprite = spriteMap[drag.piece]?.sprite;
    if (sprite != null) {
      paintOriginGhost(canvas, sprite, _cueRect(drag.piece.tile).deflate(2));
    }
    if (tile == null) return;
    paintDropTarget(
      canvas,
      _cueRect(tile),
      legal: _dragDestination(drag) != null,
      pulse: _reduceMotion ? 0 : drag.pulse,
    );
  }

  void _drawDraggedPiece(Canvas canvas) {
    final drag = _drag;
    if (drag == null) return;
    final sprite = spriteMap[drag.piece]?.sprite;
    if (sprite == null) return;
    paintDraggedPiece(
      canvas,
      sprite,
      drag,
      center: _dragCenter(drag),
      tileSize: tileSize,
      size: _dragSize,
      reduceMotion: _reduceMotion,
    );
  }

  void _drawRejectedSquare(Canvas canvas) {
    final tile = _rejectedTile;
    if (tile == null) return;
    final remaining = _reduceMotion
        ? 1.0
        : 1 - _rejectionAge / _rejectionDuration;
    final opacity = (remaining * 1.6).clamp(0.0, 1.0);
    final rect = _cueRect(tile).deflate(tileSize * (0.06 + 0.05 * remaining));
    final outline = RRect.fromRectAndRadius(
      rect,
      Radius.circular(tileSize * 0.1),
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void mark(Color color, double width) {
      stroke
        ..color = color.withValues(alpha: opacity)
        ..strokeWidth = width;
      canvas.drawRRect(outline, stroke);
      // Keep the cross in a corner so the occupant stays recognizable.
      final corner = rect.topRight + Offset(-tileSize * 0.15, tileSize * 0.15);
      final arm = tileSize * 0.06;
      for (final dx in [-arm, arm]) {
        final delta = Offset(dx, arm);
        canvas.drawLine(corner - delta, corner + delta, stroke);
      }
    }

    if (appModel.highContrastBoardCues) {
      mark(const Color(0xFF101010), tileSize * 0.11);
      mark(const Color(0xFFFFFFFF), tileSize * 0.055);
    } else {
      mark(AppColors.error, tileSize * 0.055);
    }
  }

  Offset _tileCenter(int tile) {
    return Offset(
      getXFromTile(tile, tileSize, appModel) + tileSize / 2,
      getYFromTile(tile, tileSize, appModel) + tileSize / 2,
    );
  }

  Rect _cueRect(int tile) => Rect.fromCenter(
    center: _tileCenter(tile),
    width: tileSize,
    height: tileSize,
  );

  void _drawMoveHints(Canvas canvas) {
    final pickup = _reduceMotion
        ? 1.0
        : spriteMap[selectedPiece]?.pickup ?? 0.0;
    final reveal = 0.72 + 0.28 * pickup;
    for (final tile in validMoves) {
      if (tile == _drag?.target && !appModel.highContrastBoardCues) continue;
      paintMoveTarget(
        canvas,
        _cueRect(tile),
        capture: _targets.captures.contains(tile),
        highContrast: appModel.highContrastBoardCues,
        color: appModel.theme.moveHint,
        reveal: reveal,
      );
    }
  }

  void _drawRipples(Canvas canvas) {
    for (final ripple in _ripples) {
      final remaining = 1.0 - ripple.progress;
      final eased = 1.0 - remaining * remaining;
      final radius =
          tileSize * (0.36 + (ripple.emphasized ? 0.22 : 0.11) * eased);
      canvas.drawCircle(
        _tileCenter(ripple.tile),
        radius,
        Paint()
          ..color = ripple.color.withValues(
            alpha: remaining * (ripple.emphasized ? 0.75 : 0.42),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth =
              tileSize *
              (ripple.emphasized ? 0.061 : 0.042) *
              (1 - 0.55 * eased),
      );
    }
  }

  void _drawTipMove(Canvas canvas) {
    final move = tipMove;
    if (move == null || appModel.gameOver) return;
    paintMoveSuggestion(
      canvas,
      _cueRect(move.from),
      _tileCenter(move.to),
      highContrast: appModel.highContrastBoardCues,
    );
  }

  void _drawLatestMove(Canvas canvas) {
    if (latestMove == null) return;
    final paint = Paint()
      ..color = appModel.theme.latestMove.withValues(alpha: 0.55);
    canvas.drawRect(
      Rect.fromLTWH(
        getXFromTile(latestMove!.from, tileSize, appModel),
        getYFromTile(latestMove!.from, tileSize, appModel),
        tileSize,
        tileSize,
      ),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        getXFromTile(latestMove!.to, tileSize, appModel),
        getYFromTile(latestMove!.to, tileSize, appModel),
        tileSize,
        tileSize,
      ),
      paint,
    );
  }

  void _drawCheckHint(Canvas canvas) {
    final checked = _shownCheckTile;
    if (checked == null) return;
    final x = getXFromTile(checked, tileSize, appModel);
    final y = getYFromTile(checked, tileSize, appModel);
    final rect = Rect.fromLTWH(x, y, tileSize, tileSize);
    final gradient = RadialGradient(
      colors: [
        appModel.theme.checkHint.withValues(alpha: 0.95),
        appModel.theme.checkHint.withValues(alpha: 0.55),
        appModel.theme.checkHint.withValues(alpha: 0.08),
      ],
      stops: const [0.0, 0.6, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));
  }

  void _drawSelectedPieceHint(Canvas canvas) {
    if (selectedPiece == null) return;
    final x = getXFromTile(selectedPiece!.tile, tileSize, appModel);
    final y = getYFromTile(selectedPiece!.tile, tileSize, appModel);
    final rect = Rect.fromLTWH(x, y, tileSize, tileSize);
    canvas.drawRect(
      rect,
      Paint()..color = appModel.theme.moveHint.withValues(alpha: 0.45),
    );
    canvas.drawRect(
      rect.deflate(1.5),
      Paint()
        ..color = AppColors.accentBright.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }
}
