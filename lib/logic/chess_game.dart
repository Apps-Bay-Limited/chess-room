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

import 'chess_board.dart';
import 'chess_piece.dart';
import 'move_calculation/move_classes/move.dart';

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

class _MoveArrival {
  final ChessPiece piece;
  final ChessPiece? castlePartner;
  final ChessPiece? capturedPiece;
  int? checkedKingTile;
  bool endsGame;
  bool promoted = false;
  double? impactAge;

  bool get castled => castlePartner != null;

  _MoveArrival({
    required this.piece,
    this.castlePartner,
    this.capturedPiece,
    this.checkedKingTile,
    required this.endsGame,
  });
}

class _PieceDrag {
  final ChessPiece piece;
  final Offset grabOffset;
  Offset position;

  _PieceDrag(this.piece, this.position, this.grabOffset);
}

class _CheckmateFinish {
  final ChessPiece piece;
  final ChessPiece? castlePartner;
  double? holdSeconds;

  _CheckmateFinish(this.piece, this.castlePartner);
}

class ChessGame extends Game {
  static const _captureFadeDuration = 0.14;
  static const _checkmateHoldSeconds = 0.2;
  static const _minimumAiReplyTime = Duration(milliseconds: 250);

  late double width;
  late double tileSize;
  AppModel appModel;
  BuildContext context;
  ChessBoard board = ChessBoard();
  Map<ChessPiece, ChessPieceSprite> spriteMap = {};

  CancelableOperation<Move?>? _aiOperation;
  CancelableOperation<Move?>? tipOperation;
  List<int> validMoves = [];
  ChessPiece? selectedPiece;
  int? checkHintTile;
  Move? latestMove;
  Move? tipMove;
  int _aiRequestGeneration = 0;

  final _checkmateRevealPending = ValueNotifier(false);
  _CheckmateFinish? _checkmateFinish;

  ValueListenable<bool> get checkmateRevealPending => _checkmateRevealPending;

  Player? get currentCheckedPlayer {
    final tile = checkHintTile;
    return tile == null ? null : board.tiles[tile]?.player;
  }

  bool _reduceMotion = false;
  double _selectionProgress = 1.0;
  _PieceDrag? _drag;
  final List<_MoveArrival> _arrivals = [];
  final List<_BoardRipple> _ripples = [];
  final List<String> _positionHistory = [];
  final Paint _restingShadow = Paint()
    ..color = const Color(0x33000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
  final Paint _elevatedShadow = Paint()
    ..color = const Color(0x48000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);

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
    _rebuildPositionHistory();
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
  }

  void finishAnimations() {
    _clearMoveFeedback();
    _finishCheckmateAfterBuild();
    _selectionProgress = 1;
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
    _arrivals.clear();
    _ripples.clear();
    _drag = null;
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
    _cancelTip();
    tipMove = null;
    final touchedPiece = board.tiles[tile];
    if (touchedPiece == selectedPiece) {
      validMoves = [];
      selectedPiece = null;
    } else if (validMoves.contains(tile)) {
      _movePiece(tile);
    } else if (touchedPiece?.player == appModel.turn) {
      _selectPiece(touchedPiece!);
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
    _cancelTip();
    tipMove = null;
    if (piece != selectedPiece) _selectPiece(piece);
    if (piece != selectedPiece || validMoves.isEmpty) return;
    _drag = _PieceDrag(piece, position, _tileCenter(piece.tile) - position);
  }

  void updateDrag(Offset position) {
    _drag?.position = position;
  }

  void endDrag(Offset position) {
    final drag = _drag;
    if (drag == null) return;
    drag.position = position;
    final target = _dragDestination(drag);
    if (target == null || !_acceptsBoardInput || selectedPiece != drag.piece) {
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
        duration: 0.16,
      );
    }
  }

  int? _dragDestination(_PieceDrag drag) {
    final tile = _tileAt(drag.position);
    if (tile == null || tile == drag.piece.tile) return null;
    if (validMoves.contains(tile)) return tile;
    final kingTile = drag.piece.tile;
    if (drag.piece.type != ChessPieceType.king ||
        tileToRow(tile) != tileToRow(kingTile) ||
        (tileToCol(tile) - tileToCol(kingTile)).abs() != 2) {
      return null;
    }
    // Dragging the king two squares and tapping its rook both castle.
    final rookTile = tileToRow(tile) * 8 + (tile < kingTile ? 0 : 7);
    return validMoves.contains(rookTile) ? rookTile : null;
  }

  Offset _dragSpriteOrigin(_PieceDrag drag) {
    final center = drag.position + drag.grabOffset;
    final lift = _reduceMotion ? 0.0 : tileSize * 0.15;
    return Offset(
      center.dx.clamp(0.0, width) - tileSize / 2,
      center.dy.clamp(0.0, width) - tileSize / 2 - lift,
    );
  }

  @override
  void render(Canvas canvas) {
    final highContrast = appModel.highContrastBoardCues;
    _drawBoard(canvas);
    if (appModel.showHints || _checkmateFinish != null) {
      _drawLatestMove(canvas);
      _drawCheckHint(canvas);
    }
    if (!highContrast) _drawSelectedPieceHint(canvas);
    _drawDropTarget(canvas);
    _drawTipMove(canvas);
    _drawCapturedPieces(canvas);
    _drawPieces(canvas);
    _drawRipples(canvas);
    if (highContrast) {
      final selected = selectedPiece;
      final checked = checkHintTile;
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
    _drawDraggedPiece(canvas);
  }

  @override
  void update(double t) {
    final dt = t.clamp(0.0, 0.05);
    if (_drag != null && !_acceptsBoardInput) cancelDrag();
    if (selectedPiece != null && _selectionProgress < 1) {
      _selectionProgress = (_selectionProgress + dt / 0.09).clamp(0.0, 1.0);
    }
    if (_ripples.isNotEmpty) {
      for (final ripple in _ripples) {
        ripple.progress += dt / (ripple.emphasized ? 0.29 : 0.19);
      }
      _ripples.removeWhere((ripple) => ripple.progress >= 1.0);
    }
    _updatePieces(dt);
    _updateArrivals(dt);
    _updateCheckmateFinish(t);
  }

  @override
  void onRemove() {
    _clearMoveFeedback();
    _finishCheckmateAfterBuild();
    _invalidateBoardPicture();
    super.onRemove();
  }

  void _updatePieces(double dt, {bool snap = false}) {
    for (final piece in board.player1Pieces.followedBy(board.player2Pieces)) {
      spriteMap[piece]?.update(
        dt,
        tileSize,
        appModel,
        piece,
        reduceMotion: snap || _reduceMotion,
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
          sprite!.update(dt, tileSize, appModel, victim, reduceMotion: false);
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
      (arrival) => (arrival.impactAge ?? 0) >= _captureFadeDuration,
    );
  }

  void _initSpritePositions() {
    for (var piece in spriteMap.keys) {
      spriteMap[piece]?.initSpritePosition(tileSize, appModel);
    }
  }

  void _selectPiece(ChessPiece piece) {
    if (piece.player == appModel.turn) {
      HapticFeedback.selectionClick();
      selectedPiece = piece;
      validMoves = movesForPiece(piece, board);
      if (validMoves.isEmpty) {
        selectedPiece = null;
      } else {
        _selectionProgress = _reduceMotion ? 1 : 0;
      }
    }
  }

  void _movePiece(int tile, {Offset? dropOrigin}) {
    if (validMoves.contains(tile)) {
      validMoves = [];
      if (!appModel.checkClockBeforeMove(this)) {
        selectedPiece = null;
        return;
      }
      final piece = selectedPiece!;
      final move = Move(piece.tile, tile);
      final review = _reviewForMove(move);
      var meta = push(move, board, getMeta: true);
      if (dropOrigin != null && !_reduceMotion) {
        spriteMap[piece]?.glideFrom(
          dropOrigin,
          destination: piece.tile,
          duration: 0.085,
        );
      }
      appModel.pushMoveReview(review);
      if (meta.promotion) {
        appModel.requestPromotion();
      }
      _moveCompletion(meta, changeTurn: !meta.promotion);
    }
  }

  void startAIIfNeeded() {
    if (_aiOperation == null &&
        identical(appModel.game, this) &&
        appModel.isAIsTurn &&
        !appModel.gameOver &&
        !appModel.isGamePaused &&
        !board.tiles.any((piece) => piece?.type == ChessPieceType.promotion)) {
      unawaited(_aiMove());
    }
  }

  bool _aiRequestIsCurrent(int generation) =>
      generation == _aiRequestGeneration &&
      identical(appModel.game, this) &&
      !appModel.gameOver &&
      !appModel.isGamePaused &&
      appModel.isAIsTurn;

  Future<void> _aiMove() async {
    final generation = ++_aiRequestGeneration;
    final replyBeat = Completer<void>();
    final timer = Timer(_minimumAiReplyTime, replyBeat.complete);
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
        validMoves = [];
        final review = _reviewForMove(move);
        final meta = push(move, board, getMeta: true);
        appModel.pushMoveReview(review);
        _moveCompletion(meta, changeTurn: !meta.promotion);
        if (meta.promotion) _completePromotion(move.promotionType);
      }
    } catch (error) {
      if (!_aiRequestIsCurrent(generation)) return;
      debugPrint('AI move calculation failed: $error');
      appModel.endGame();
    } finally {
      releaseBeat();
      if (identical(_aiOperation, operation)) _aiOperation = null;
    }
  }

  Future<Move?> _searchAiMove(int generation) async {
    if (kIsWeb) {
      // Web compute runs on the UI isolate. Let the new turn render first.
      await WidgetsBinding.instance.endOfFrame;
      if (!_aiRequestIsCurrent(generation)) return null;
    }
    return compute(calculateAIMove, {
      'aiPlayer': appModel.aiTurn,
      'aiDifficulty': appModel.aiDifficulty,
      'board': _positionForAi(),
    });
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
      ..moveCount = board.moveCount;
  }

  void cancelAIMove() {
    _aiRequestGeneration++;
    final operation = _aiOperation;
    _aiOperation = null;
    unawaited(operation?.cancel());
    _cancelTip();
  }

  void undoMove() {
    board.redoStack.add(pop(board));
    appModel.popMoveReview();
    if (appModel.moveMetaList.length > 1) {
      var meta = appModel.moveMetaList[appModel.moveMetaList.length - 2];
      _moveCompletion(meta, clearRedo: false, undoing: true);
    } else {
      _undoOpeningMove();
      appModel.changeTurn();
    }
    unawaited(appModel.saveInProgressGame());
  }

  void undoTwoMoves() {
    board.redoStack.add(pop(board));
    board.redoStack.add(pop(board));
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
      _undoOpeningMove();
    }
    unawaited(appModel.saveInProgressGame());
  }

  void _undoOpeningMove() {
    _clearMoveFeedback();
    _revealCheckmate();
    if (_reduceMotion) _updatePieces(0);
    selectedPiece = null;
    validMoves = [];
    latestMove = null;
    _updateCheckHint(Player.player1);
    appModel.popMoveMeta();
    appModel.undoEndGame();
    _rebuildPositionHistory();
  }

  void redoMove() {
    final moveStackObject = board.redoStack.removeLast();
    appModel.pushMoveReview(_reviewForMove(moveStackObject.move));
    _moveCompletion(pushMSO(moveStackObject, board), clearRedo: false);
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
    bool clearRedo = true,
    bool undoing = false,
    bool changeTurn = true,
    bool updateMetaList = true,
  }) {
    if (clearRedo) {
      board.redoStack = [];
    }
    validMoves = [];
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
      checkHintTile = null;
    } else {
      _updateCheckHint(nextPlayer);
    }
    var endedByAutoDraw = false;
    if (undoing) {
      _revealCheckmate();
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
        if (inCheck && !_reduceMotion) {
          _checkmateFinish = _CheckmateFinish(
            entry.movedPiece,
            entry.castled ? entry.takenPiece : null,
          );
          _checkmateRevealPending.value = true;
        }
        appModel.endGame(
          playHaptic: _checkmateFinish == null,
          playSound: false,
        );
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
          appModel.endGame(playSound: false);
        }
      }
    }

    if (_reduceMotion) _updatePieces(0);
    if (undoing || !clearRedo) {
      _clearMoveFeedback();
    } else if (updateMetaList) {
      _queueArrival(entry, meta, endedByAutoDraw: endedByAutoDraw);
    } else {
      _finishPromotion(entry, meta, endedByAutoDraw: endedByAutoDraw);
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
        addIncrement: !undoing && !meta.isCheckmate && !endedByAutoDraw,
      );
    }
    selectedPiece = null;
    if (appModel.isAIsTurn && clearRedo && changeTurn) {
      startAIIfNeeded();
    }
    unawaited(appModel.saveInProgressGame());
  }

  void _updateCheckHint(Player player) {
    checkHintTile = kingInCheck(player, board)
        ? kingForPlayer(player, board)?.tile
        : null;
  }

  void _updateCheckmateFinish(double dt) {
    final finish = _checkmateFinish;
    if (finish == null ||
        appModel.isGamePaused ||
        !identical(appModel.game, this)) {
      return;
    }
    final remaining = finish.holdSeconds;
    if (remaining == null) {
      if ((spriteMap[finish.piece]?.isMoving ?? false) ||
          (spriteMap[finish.castlePartner]?.isMoving ?? false)) {
        return;
      }
      finish.holdSeconds = _checkmateHoldSeconds;
      HapticFeedback.heavyImpact();
    } else if (remaining <= dt) {
      _revealCheckmate();
    } else {
      finish.holdSeconds = remaining - dt;
    }
  }

  void _finishCheckmateAfterBuild() {
    final finish = _checkmateFinish;
    if (finish == null) return;
    // Motion preferences can be applied while ChessBoardWidget is building.
    scheduleMicrotask(() {
      if (identical(finish, _checkmateFinish)) _revealCheckmate();
    });
  }

  void _revealCheckmate() {
    _checkmateFinish = null;
    _checkmateRevealPending.value = false;
  }

  Move _displayMove(MoveStackObject entry) =>
      entry.castled ? Move(entry.move.from, entry.movedPiece.tile) : entry.move;

  void _queueArrival(
    MoveStackObject entry,
    MoveMeta meta, {
    bool endedByAutoDraw = false,
  }) {
    final capturedPiece = entry.castled
        ? null
        : entry.enPassant
        ? entry.enPassantPiece
        : entry.takenPiece;
    final arrival = _MoveArrival(
      piece: entry.movedPiece,
      castlePartner: entry.castled ? entry.takenPiece : null,
      capturedPiece: capturedPiece,
      checkedKingTile: checkHintTile,
      endsGame: meta.isCheckmate || endedByAutoDraw,
    );
    if (_reduceMotion) {
      _landMove(arrival);
      return;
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

  void _finishPromotion(
    MoveStackObject entry,
    MoveMeta meta, {
    bool endedByAutoDraw = false,
  }) {
    final endsGame = meta.isCheckmate || endedByAutoDraw;
    for (final arrival in _arrivals) {
      if (arrival.piece == entry.movedPiece && arrival.impactAge == null) {
        arrival
          ..promoted = true
          ..endsGame = endsGame
          ..checkedKingTile = checkHintTile;
        return;
      }
    }
    if (!appModel.isGamePaused && identical(appModel.game, this)) {
      appModel.playUiSound(
        endsGame
            ? UiSound.gameOver
            : checkHintTile != null
            ? UiSound.pieceCheck
            : UiSound.piecePromote,
      );
    }
    if (_reduceMotion) return;
    spriteMap[entry.movedPiece]?.emphasizeLanding();
    _spawnRipple(
      entry.movedPiece.tile,
      AppColors.accentBright,
      emphasized: true,
    );
    _pulseCheckedKing(checkHintTile);
  }

  void _landMove(_MoveArrival arrival) {
    final capture = arrival.capturedPiece != null;
    final emphasized = capture || arrival.promoted || arrival.endsGame;
    if (!_reduceMotion) {
      if (emphasized) spriteMap[arrival.piece]?.emphasizeLanding();
      _spawnRipple(
        arrival.piece.tile,
        emphasized ? AppColors.accentBright : appModel.theme.moveHint,
        emphasized: emphasized,
      );
      if (arrival.checkedKingTile == checkHintTile) {
        _pulseCheckedKing(checkHintTile);
      }
    }
    if (appModel.isGamePaused || !identical(appModel.game, this)) return;
    final sound = arrival.endsGame
        ? UiSound.gameOver
        : arrival.checkedKingTile != null
        ? UiSound.pieceCheck
        : arrival.promoted
        ? UiSound.piecePromote
        : arrival.castled
        ? UiSound.pieceCastle
        : capture
        ? UiSound.pieceCapture
        : UiSound.pieceMove;
    appModel.playUiSound(sound);
    // Match completion already has its own tactile cue.
    if (arrival.endsGame) return;
    if (capture) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  void _pulseCheckedKing(int? tile) {
    if (tile != null) {
      _spawnRipple(tile, appModel.theme.checkHint, emphasized: true);
    }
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
    if (appModel.gameOver ||
        appModel.isGamePaused ||
        appModel.isAIsTurn ||
        _drag != null ||
        appModel.tipInProgress) {
      return;
    }
    final moveCount = board.moveCount;
    final turn = appModel.turn;
    final operation = CancelableOperation<Move?>.fromFuture(
      compute(calculateTipMove, {
        'board': board,
        'player': turn,
        'searchDepth': tipSearchDepth(appModel.aiDifficulty),
      }),
    );
    tipOperation = operation;
    appModel.setTipInProgress(true);

    final move = await operation.valueOrCancellation();
    if (tipOperation != operation) return;
    tipOperation = null;
    appModel.setTipInProgress(false);
    if (move == null ||
        appModel.gameOver ||
        appModel.turn != turn ||
        board.moveCount != moveCount) {
      return;
    }
    tipMove = move;
    selectedPiece = null;
    validMoves = [];
    _spawnRipple(move.to, AppColors.accentBright);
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

    if (Flame.images.containsKey(lightPath)) {
      _lightTileImage = Flame.images.fromCache(lightPath);
    }
    if (Flame.images.containsKey(darkPath)) {
      _darkTileImage = Flame.images.fromCache(darkPath);
    }
    if (_lightTileImage == null || _darkTileImage == null) {
      final expectedTheme = theme.name;
      Future.wait([Flame.images.load(lightPath), Flame.images.load(darkPath)])
          .then((images) {
            if (_loadedTextureTheme == expectedTheme) {
              _lightTileImage = images[0];
              _darkTileImage = images[1];
              _invalidateBoardPicture();
            }
          })
          .catchError((Object _) {});
    }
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

  void _drawCapturedPieces(Canvas canvas) {
    for (final arrival in _arrivals) {
      final victim = arrival.capturedPiece;
      if (victim == null) continue;
      final pose = spriteMap[victim];
      final sprite = pose?.sprite;
      if (pose == null || sprite == null) continue;
      final progress = (arrival.impactAge ?? 0) / _captureFadeDuration;
      final remaining = 1 - progress;
      final eased = 1 - remaining * remaining;
      final size = (tileSize - 4) * (1 - 0.28 * eased);
      final center = Offset(
        pose.spriteX + tileSize / 2,
        pose.spriteY +
            tileSize / 2 +
            tileSize * (0.13 * eased - 0.075 * pose.lift),
      );
      sprite.renderRect(
        canvas,
        Rect.fromCenter(center: center, width: size, height: size),
        overridePaint: Paint()
          ..color = Color.fromRGBO(255, 255, 255, remaining),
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

        final isSelected = piece == selectedPiece && !_reduceMotion;
        if ((pieceSprite.isElevated || isSelected) != elevated) continue;
        final selection = isSelected ? _selectionEase : 0.0;
        final lift = pieceSprite.lift;
        final settle = pieceSprite.settle;
        final baseSize = tileSize - 4;
        final size = baseSize * (1 + 0.07 * lift + 0.06 * selection);
        final center = Offset(
          pieceSprite.spriteX + tileSize / 2,
          pieceSprite.spriteY + tileSize / 2,
        );
        final drawHeight = size * (1 - settle);
        // Keep the base near the square as the piece compresses on contact.
        final drawCenter = center.translate(
          0,
          tileSize * (-0.075 * lift - 0.045 * selection) +
              (size - drawHeight) / 3,
        );

        canvas.drawOval(
          Rect.fromCenter(
            center: center.translate(0, tileSize * 0.36),
            width: tileSize * (0.54 + 0.06 * selection),
            height: tileSize * 0.22,
          ),
          elevated ? _elevatedShadow : _restingShadow,
        );
        loadedSprite.renderRect(
          canvas,
          Rect.fromCenter(
            center: drawCenter,
            width: size * (1 + 0.65 * settle),
            height: drawHeight,
          ),
        );
      }
    }
  }

  void _drawDropTarget(Canvas canvas) {
    final drag = _drag;
    if (drag == null) return;
    final tile = _tileAt(drag.position);
    if (tile == null || tile == drag.piece.tile) return;
    final legal = _dragDestination(drag) != null;
    final color = legal ? AppColors.accentBright : AppColors.error;
    final rect = Rect.fromCenter(
      center: _tileCenter(tile),
      width: tileSize,
      height: tileSize,
    );
    canvas.drawRect(rect, Paint()..color = color.withValues(alpha: 0.22));
    canvas.drawRect(
      rect.deflate(1.5),
      Paint()
        ..color = color.withValues(alpha: 0.9)
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );
  }

  void _drawDraggedPiece(Canvas canvas) {
    final drag = _drag;
    if (drag == null) return;
    final sprite = spriteMap[drag.piece]?.sprite;
    if (sprite == null) return;
    final origin = _dragSpriteOrigin(drag);
    final center = origin.translate(tileSize / 2, tileSize / 2);
    final size = (tileSize - 4) * (_reduceMotion ? 1 : 1.1);
    canvas.drawOval(
      Rect.fromCenter(
        center: center.translate(0, tileSize * 0.49),
        width: tileSize * 0.62,
        height: tileSize * 0.22,
      ),
      _elevatedShadow,
    );
    sprite.renderRect(
      canvas,
      Rect.fromCenter(center: center, width: size, height: size),
    );
  }

  double get _selectionEase {
    final remaining = 1 - _selectionProgress;
    return 1 - remaining * remaining;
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
    final selection = selectedPiece;
    if (selection == null) return;
    final reveal = 0.86 + 0.14 * _selectionEase;
    for (var tile in validMoves) {
      final center = _tileCenter(tile);
      final targetPiece = board.tiles[tile];
      // A legal diagonal pawn move to an empty square is en passant.
      final isCapture = targetPiece != null
          ? targetPiece.player != selection.player
          : selection.type == ChessPieceType.pawn &&
                tileToCol(tile) != tileToCol(selection.tile);

      if (appModel.highContrastBoardCues) {
        paintBoardCue(
          canvas,
          _cueRect(tile),
          isCapture ? BoardCue.capture : BoardCue.move,
        );
      } else if (isCapture) {
        // Classic hollow target ring around capturable enemy piece.
        canvas.drawCircle(
          center,
          tileSize * 0.42 * reveal,
          Paint()
            ..color = appModel.theme.moveHint.withValues(alpha: 0.82)
            ..style = PaintingStyle.stroke
            ..strokeWidth = (tileSize * 0.085).clamp(3.0, 6.0),
        );
      } else {
        // Subtle halo + refined dot for empty legal destinations.
        canvas.drawCircle(
          center,
          tileSize * 0.165 * reveal,
          Paint()..color = const Color(0x33000000),
        );
        canvas.drawCircle(
          center,
          tileSize * 0.145 * reveal,
          Paint()..color = appModel.theme.moveHint.withValues(alpha: 0.88),
        );
      }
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
    if (move == null) return;
    final fromX = getXFromTile(move.from, tileSize, appModel);
    final fromY = getYFromTile(move.from, tileSize, appModel);
    final toX = getXFromTile(move.to, tileSize, appModel);
    final toY = getYFromTile(move.to, tileSize, appModel);
    final fromCenter = Offset(fromX + tileSize / 2, fromY + tileSize / 2);
    final toCenter = Offset(toX + tileSize / 2, toY + tileSize / 2);

    canvas.drawRect(
      Rect.fromLTWH(fromX, fromY, tileSize, tileSize),
      Paint()..color = AppColors.accent.withValues(alpha: 0.45),
    );
    // Directional suggestion line from origin to destination.
    final angle = math.atan2(
      toCenter.dy - fromCenter.dy,
      toCenter.dx - fromCenter.dx,
    );
    final shorten = tileSize * 0.28;
    final lineEnd = Offset(
      toCenter.dx - math.cos(angle) * shorten,
      toCenter.dy - math.sin(angle) * shorten,
    );
    canvas.drawLine(
      fromCenter,
      lineEnd,
      Paint()
        ..color = AppColors.accentBright.withValues(alpha: 0.75)
        ..strokeWidth = (tileSize * 0.11).clamp(4.0, 7.0)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      toCenter,
      tileSize * 0.32,
      Paint()
        ..color = AppColors.accentBright.withValues(alpha: 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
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
    if (checkHintTile == null) return;
    final x = getXFromTile(checkHintTile!, tileSize, appModel);
    final y = getYFromTile(checkHintTile!, tileSize, appModel);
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
