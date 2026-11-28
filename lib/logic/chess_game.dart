import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:async/async.dart';
import 'package:chess_room/logic/chess_piece_sprite.dart';
import 'package:chess_room/logic/chess_tip.dart';
import 'package:chess_room/logic/move_calculation/ai_move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move_meta.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/events.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flame/input.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'chess_board.dart';
import 'chess_piece.dart';
import 'move_calculation/move_classes/move.dart';

class _BoardRipple {
  final int tile;
  final Color color;
  final bool isImpact;
  double progress = 0.0;

  _BoardRipple({
    required this.tile,
    required this.color,
    this.isImpact = false,
  });
}

class ChessGame extends Game with TapDetector {
  late double width;
  late double tileSize;
  AppModel appModel;
  BuildContext context;
  ChessBoard board = ChessBoard();
  Map<ChessPiece, ChessPieceSprite> spriteMap = {};

  late CancelableOperation aiOperation;
  CancelableOperation<Move?>? tipOperation;
  List<int> validMoves = [];
  ChessPiece? selectedPiece;
  int? checkHintTile;
  Move? latestMove;
  Move? tipMove;
  int _aiRequestGeneration = 0;

  // Game feel visual juice (strictly visual, never alters board coordinates).
  double _shakeTrauma = 0.0;
  double _shakeTime = 0.0;
  final List<_BoardRipple> _ripples = [];

  // Cached board texture images for physical-material Premium themes.
  String? _loadedTextureTheme;
  ui.Image? _lightTileImage;
  ui.Image? _darkTileImage;

  ChessGame(this.appModel, this.context,
      {ChessBoard? restoredBoard, bool startAI = true}) {
    if (restoredBoard != null) board = restoredBoard;
    width = (MediaQuery.of(context).size.width - 44).clamp(240.0, 560.0);
    tileSize = width / 8;
    aiOperation = CancelableOperation.fromValue(null);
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
    latestMove = board.moveStack.isEmpty ? null : board.moveStack.last.move;
    if (kingInCheck(appModel.turn, board)) {
      checkHintTile = kingForPlayer(appModel.turn, board)?.tile;
    }
    if (startAI) startAIIfNeeded();
  }

  void _addTrauma(double amount) {
    _shakeTrauma = (_shakeTrauma + amount).clamp(0.0, 1.0);
  }

  void _spawnRipple(int tile, Color color, {bool isImpact = false}) {
    _ripples.add(_BoardRipple(tile: tile, color: color, isImpact: isImpact));
    if (_ripples.length > 6) {
      _ripples.removeAt(0);
    }
  }

  @override
  void onTapDown(TapDownInfo info) {
    if (!appModel.isGamePaused && !appModel.gameOver && !appModel.isAIsTurn) {
      _cancelTip();
      tipMove = null;
      var tile = _vector2ToTile(info.eventPosition.widget);
      if (tile < 0 || tile > 63) return;
      var touchedPiece = board.tiles[tile];
      if (touchedPiece == selectedPiece) {
        validMoves = [];
        selectedPiece = null;
      } else {
        if (selectedPiece != null &&
            touchedPiece != null &&
            touchedPiece.player == selectedPiece?.player) {
          if (validMoves.contains(tile)) {
            _movePiece(tile);
          } else {
            validMoves = [];
            _selectPiece(touchedPiece);
          }
        } else if (selectedPiece == null && touchedPiece != null) {
          _selectPiece(touchedPiece);
        } else {
          _movePiece(tile);
        }
      }
    }
  }

  @override
  void render(Canvas canvas) {
    canvas.save();
    if (_shakeTrauma > 0.001) {
      final shake = _shakeTrauma * _shakeTrauma;
      final dx = 4.0 * shake * math.sin(_shakeTime * 1.7);
      final dy = 3.0 * shake * math.sin(_shakeTime * 2.3);
      canvas.translate(dx, dy);
    }
    _drawBoard(canvas);
    if (appModel.showHints) {
      _drawLatestMove(canvas);
      _drawCheckHint(canvas);
    }
    _drawSelectedPieceHint(canvas);
    _drawRipples(canvas);
    _drawTipMove(canvas);
    _drawPieces(canvas);
    if (appModel.showHints) {
      _drawMoveHints(canvas);
    }
    canvas.restore();
  }

  @override
  void update(double t) {
    final dt = t.clamp(0.0, 0.05);
    if (_shakeTrauma > 0) {
      _shakeTrauma = math.max(0.0, _shakeTrauma - 2.6 * dt);
      _shakeTime += dt * 42.0;
    }
    if (_ripples.isNotEmpty) {
      for (final ripple in _ripples) {
        ripple.progress += dt / (ripple.isImpact ? 0.36 : 0.28);
      }
      _ripples.removeWhere((ripple) => ripple.progress >= 1.0);
    }
    for (var piece in board.player1Pieces + board.player2Pieces) {
      spriteMap[piece]?.update(dt, tileSize, appModel, piece);
    }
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
      }
      update(0);
    }
  }

  void _movePiece(int tile) {
    if (validMoves.contains(tile)) {
      validMoves = [];
      final move = Move(selectedPiece!.tile, tile);
      final review = _reviewForMove(move);
      var meta = push(move, board, getMeta: true);
      appModel.pushMoveReview(review);
      if (meta.took) {
        HapticFeedback.heavyImpact();
      } else {
        HapticFeedback.mediumImpact();
      }
      if (meta.promotion) {
        appModel.requestPromotion();
      }
      _moveCompletion(meta, changeTurn: !meta.promotion);
    }
  }

  void startAIIfNeeded() {
    if (appModel.isAIsTurn &&
        !appModel.gameOver &&
        !appModel.isGamePaused &&
        !board.tiles.any((piece) => piece?.type == ChessPieceType.promotion)) {
      _aiMove();
    }
  }

  bool _aiRequestIsCurrent(int generation) =>
      generation == _aiRequestGeneration &&
      identical(appModel.game, this) &&
      !appModel.gameOver &&
      !appModel.isGamePaused &&
      appModel.isAIsTurn;

  void _aiMove() async {
    final generation = ++_aiRequestGeneration;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!_aiRequestIsCurrent(generation)) return;
    var args = {};
    args['aiPlayer'] = appModel.aiTurn;
    args['aiDifficulty'] = appModel.aiDifficulty;
    args['board'] = board;
    aiOperation = CancelableOperation.fromFuture(
      compute(calculateAIMove, args),
    );
    aiOperation.value.then((move) {
      if (!_aiRequestIsCurrent(generation)) return;
      if (move == null) {
        appModel.endGame();
      } else {
        validMoves = [];
        final review = _reviewForMove(move);
        var meta = push(move, board, getMeta: true);
        appModel.pushMoveReview(review);
        HapticFeedback.lightImpact();
        _moveCompletion(meta, changeTurn: !meta.promotion);
        if (meta.promotion) {
          promote(move.promotionType);
        }
      }
    }).onError((error, stackTrace) {
      if (!_aiRequestIsCurrent(generation)) return;
      debugPrint('AI move calculation failed: $error');
      appModel.endGame();
    });
  }

  void cancelAIMove() {
    _aiRequestGeneration++;
    aiOperation.cancel();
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
      _moveCompletion(appModel.moveMetaList[appModel.moveMetaList.length - 2],
          clearRedo: false, undoing: true, changeTurn: false);
    } else {
      _undoOpeningMove();
    }
    unawaited(appModel.saveInProgressGame());
  }

  void _undoOpeningMove() {
    selectedPiece = null;
    validMoves = [];
    latestMove = null;
    checkHintTile = null;
    appModel.popMoveMeta();
    appModel.undoEndGame();
  }

  void redoMove() {
    final moveStackObject = board.redoStack.removeLast();
    appModel.pushMoveReview(_reviewForMove(moveStackObject.move));
    _moveCompletion(pushMSO(moveStackObject, board), clearRedo: false);
  }

  void redoTwoMoves() {
    var moveStackObject = board.redoStack.removeLast();
    appModel.pushMoveReview(_reviewForMove(moveStackObject.move));
    _moveCompletion(pushMSO(moveStackObject, board),
        clearRedo: false, updateMetaList: true);
    moveStackObject = board.redoStack.removeLast();
    appModel.pushMoveReview(_reviewForMove(moveStackObject.move));
    _moveCompletion(pushMSO(moveStackObject, board),
        clearRedo: false, updateMetaList: true);
  }

  MoveReviewRecord _reviewForMove(Move move) {
    final movedPiece = board.tiles[move.from];
    final reachesPromotionRank = move.to ~/ 8 == 0 || move.to ~/ 8 == 7;
    final analyzedMove = movedPiece?.type == ChessPieceType.pawn &&
            reachesPromotionRank &&
            move.promotionType == ChessPieceType.promotion
        ? Move(
            move.from,
            move.to,
            promotionType: ChessPieceType.queen,
          )
        : move;
    return MoveReviewRecord.analyze(
      board: board,
      playedMove: analyzedMove,
      player: appModel.turn,
      moveIndex: appModel.moveMetaList.length,
    );
  }

  void promote(ChessPieceType type) {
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
    latestMove = meta.move;
    checkHintTile = null;
    var oppositeTurn = oppositePlayer(appModel.turn);
    if (kingInCheck(oppositeTurn, board)) {
      meta.isCheck = true;
      var king = kingForPlayer(oppositeTurn, board);
      if (king != null) {
        checkHintTile = king.tile;
      }
    }
    if (hasNoLegalMoves(oppositeTurn, board)) {
      if (!meta.isCheck) {
        appModel.stalemate = true;
        meta.isStalemate = true;
      }
      meta.isCheck = false;
      meta.isCheckmate = true;
      appModel.endGame();
    }

    // Proportional game-feel juice on live moves.
    if (!undoing) {
      if (meta.isCheckmate) {
        _addTrauma(0.65);
        _spawnRipple(meta.move.to, AppColors.accentBright, isImpact: true);
        if (checkHintTile != null) {
          _spawnRipple(checkHintTile!, AppColors.error, isImpact: true);
        }
      } else if (meta.isCheck) {
        _addTrauma(0.42);
        if (checkHintTile != null) {
          _spawnRipple(checkHintTile!, AppColors.error, isImpact: true);
        }
      } else if (meta.took) {
        _addTrauma(0.28);
        _spawnRipple(meta.move.to, AppColors.accentBright, isImpact: true);
      } else {
        _spawnRipple(meta.move.to, AppColors.accent);
      }
    }

    if (undoing) {
      appModel.popMoveMeta();
      appModel.undoEndGame();
    } else if (updateMetaList) {
      appModel.pushMoveMeta(meta);
    }
    if (changeTurn) {
      appModel.changeTurn();
    }
    selectedPiece = null;
    if (appModel.isAIsTurn && clearRedo && changeTurn) {
      startAIIfNeeded();
    }
    unawaited(appModel.saveInProgressGame());
  }

  int _vector2ToTile(Vector2 vector2) {
    if (appModel.flip &&
        appModel.playingWithAI &&
        appModel.playerSide == Player.player2) {
      return (7 - (vector2.y / tileSize).floor()) * 8 +
          (7 - (vector2.x / tileSize).floor());
    } else {
      return (vector2.y / tileSize).floor() * 8 +
          (vector2.x / tileSize).floor();
    }
  }

  Future<void> showTip() async {
    if (appModel.gameOver ||
        appModel.isGamePaused ||
        appModel.isAIsTurn ||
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
      Future.wait([
        Flame.images.load(lightPath),
        Flame.images.load(darkPath),
      ]).then((images) {
        if (_loadedTextureTheme == expectedTheme) {
          _lightTileImage = images[0];
          _darkTileImage = images[1];
        }
      }).catchError((Object _) {});
    }
  }

  void _drawBoard(Canvas canvas) {
    _syncBoardTextures();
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
        canvas.drawRect(
          dst,
          Paint()
            ..color = isLight ? appModel.theme.lightTile : appModel.theme.darkTile,
        );
      }
    }

    if (hasTextures) {
      // Soft diagonal table sheen across the physical board surface.
      final fullBoard = Rect.fromLTWH(0, 0, width, width);
      final sheen = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0x16FFFFFF),
          Color(0x00FFFFFF),
          Color(0x18000000),
        ],
        stops: [0.0, 0.45, 1.0],
      );
      canvas.drawRect(fullBoard, Paint()..shader = sheen.createShader(fullBoard));
    }
  }

  void _drawPieces(Canvas canvas) {
    final allPieces = board.player1Pieces + board.player2Pieces;
    // Draw moving/selected pieces last so they glide cleanly over stationary pieces.
    final stationary = <ChessPiece>[];
    final elevated = <ChessPiece>[];
    for (final piece in allPieces) {
      final sprite = spriteMap[piece];
      if (piece == selectedPiece || (sprite?.isMoving ?? false)) {
        elevated.add(piece);
      } else {
        stationary.add(piece);
      }
    }
    for (final piece in [...stationary, ...elevated]) {
      final pieceSprite = spriteMap[piece];
      final loadedSprite = pieceSprite?.sprite;
      if (pieceSprite == null || loadedSprite == null) continue;

      final isSelected = piece == selectedPiece;
      final baseSize = tileSize - 4;
      final scale = pieceSprite.renderScale * (isSelected ? 1.07 : 1.0);
      final drawSize = baseSize * scale;
      final lift = pieceSprite.liftOffset + (isSelected ? -2.5 : 0.0);
      final centerX = pieceSprite.spriteX + tileSize / 2;
      final centerY = pieceSprite.spriteY + tileSize / 2;

      // Grounding ellipse shadow gives pieces tactile weight on the board.
      final shadowAlpha = (pieceSprite.isMoving || isSelected) ? 0.28 : 0.2;
      final shadowRadiusX = tileSize * (isSelected ? 0.30 : 0.27);
      final shadowRadiusY = tileSize * 0.11;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(centerX, pieceSprite.spriteY + tileSize * 0.86),
          width: shadowRadiusX * 2,
          height: shadowRadiusY * 2,
        ),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, shadowAlpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );

      loadedSprite.render(
        canvas,
        size: Vector2(drawSize, drawSize),
        position: Vector2(
          centerX - drawSize / 2,
          centerY - drawSize / 2 + lift,
        ),
      );
    }
  }

  void _drawMoveHints(Canvas canvas) {
    for (var tile in validMoves) {
      final cx = getXFromTile(tile, tileSize, appModel) + (tileSize / 2);
      final cy = getYFromTile(tile, tileSize, appModel) + (tileSize / 2);
      final targetPiece = board.tiles[tile];
      final isCapture = targetPiece != null &&
          selectedPiece != null &&
          targetPiece.player != selectedPiece!.player;

      if (isCapture) {
        // Classic hollow target ring around capturable enemy piece.
        canvas.drawCircle(
          Offset(cx, cy),
          tileSize * 0.42,
          Paint()
            ..color = appModel.theme.moveHint.withValues(alpha: 0.82)
            ..style = PaintingStyle.stroke
            ..strokeWidth = (tileSize * 0.085).clamp(3.0, 6.0),
        );
      } else {
        // Subtle halo + refined dot for empty legal destinations.
        canvas.drawCircle(
          Offset(cx, cy),
          tileSize * 0.165,
          Paint()..color = const Color(0x33000000),
        );
        canvas.drawCircle(
          Offset(cx, cy),
          tileSize * 0.145,
          Paint()..color = appModel.theme.moveHint.withValues(alpha: 0.88),
        );
      }
    }
  }

  void _drawRipples(Canvas canvas) {
    for (final ripple in _ripples) {
      final eased = 1.0 - math.pow(1.0 - ripple.progress, 2).toDouble();
      final alpha = (1.0 - ripple.progress).clamp(0.0, 1.0);
      final cx = getXFromTile(ripple.tile, tileSize, appModel) + tileSize / 2;
      final cy = getYFromTile(ripple.tile, tileSize, appModel) + tileSize / 2;
      final radius =
          tileSize * (ripple.isImpact ? (0.24 + 0.42 * eased) : (0.18 + 0.30 * eased));
      canvas.drawCircle(
        Offset(cx, cy),
        radius,
        Paint()
          ..color = ripple.color.withValues(alpha: alpha * (ripple.isImpact ? 0.72 : 0.45))
          ..style = PaintingStyle.stroke
          ..strokeWidth = (ripple.isImpact ? 3.5 : 2.2) * (1.0 - 0.5 * eased),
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
        toCenter.dy - fromCenter.dy, toCenter.dx - fromCenter.dx);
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
    final paint = Paint()..color = appModel.theme.latestMove.withValues(alpha: 0.55);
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
    canvas.drawRect(
      rect,
      Paint()..shader = gradient.createShader(rect),
    );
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
