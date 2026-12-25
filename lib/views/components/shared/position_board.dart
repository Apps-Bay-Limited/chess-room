import 'dart:async';

import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/board_move_targets.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/chess_piece_labels.dart';
import 'package:chess_room/logic/chess_piece_sprite.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/logic/move_feedback.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/board_cues.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/board_drag_recognizer.dart';
import 'package:chess_room/views/components/shared/position_board_stage.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flame/components.dart' show Sprite;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

/// A position outside a match: in a puzzle, a lesson, a replay or a review.
class PositionBoard extends StatefulWidget {
  final ChessBoard board;
  final String pieceTheme;
  final bool flipped;
  final int? selectedTile;
  final Move? suggestion;
  final BoardMoveTargets? moveTargets;
  final int? checkedTile;
  final Set<int> highlightedTiles;
  final Color highlightColor;

  /// Called for a tapped square. Dragging a piece calls it for the square the
  /// piece comes from, and then for the one it is dropped on. The piece hangs
  /// over that square until a returned future completes.
  final FutureOr<void> Function(int tile)? onTileTap;

  /// The side whose pieces can be dragged while [onTileTap] is set.
  final Player? movablePlayer;

  /// Whether a change of one move is played on the board, with its sound.
  /// Leave this off while a page restores what was played before.
  final bool animateMoves;

  const PositionBoard({
    super.key,
    required this.board,
    this.pieceTheme = 'Classic',
    this.flipped = false,
    this.selectedTile,
    this.suggestion,
    this.moveTargets,
    this.checkedTile,
    this.highlightedTiles = const {},
    this.highlightColor = const Color(0x9994C973),
    this.onTileTap,
    this.movablePlayer,
    this.animateMoves = false,
  });

  @override
  State<PositionBoard> createState() => _PositionBoardState();
}

class _PositionBoardState extends State<PositionBoard>
    with SingleTickerProviderStateMixin {
  // A rest between taking one move back and playing another in its place.
  static const _swapPauseSeconds = 0.05;

  final _areaKey = GlobalKey();
  final _haptics = MoveHaptics();
  late final BoardStage _stage;
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;

  /// The position of the last update, and how it came about.
  late List<BoardPiece?> _position;
  late int _moveCount;
  BoardStep? _lastStep;

  /// What the squares show. Lags behind while a swap takes a move back.
  late List<BoardPiece?> _shown;
  VoidCallback? _afterTakeBack;
  double _pause = 0;

  BoardMoveTargets _dragTargets = const BoardMoveTargets.empty();

  @override
  void initState() {
    super.initState();
    _stage = BoardStage(onLanded: _giveFeedback, onGuide: _guide);
    _ticker = createTicker(_tick);
    _remember(widget.board);
    _shown = _position;
    _stage
      ..flipped = widget.flipped
      ..selected = widget.selectedTile;
    if (widget.animateMoves) unawaited(_loadSprites());
  }

  @override
  void didUpdateWidget(PositionBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sameTheme = widget.pieceTheme == oldWidget.pieceTheme;
    if (!sameTheme || widget.flipped != oldWidget.flipped) _settle();
    // A move that comes with a turn of the board is seen from its new side.
    _stage.flipped = widget.flipped;
    if (!sameTheme) _stage.sprites = const {};
    if (widget.animateMoves && !(sameTheme && oldWidget.animateMoves)) {
      unawaited(_loadSprites());
    }
    _followBoard(
      asMove: sameTheme && widget.animateMoves && oldWidget.animateMoves,
    );
    final selected = widget.selectedTile;
    if (selected != null && selected != oldWidget.selectedTile) {
      _haptics.cancel();
      playUiSound(context, sound: UiSound.pieceLift);
    }
    _stage.selected = selected;
    if (_stage.isDragging && widget.onTileTap == null) _returnHeldPiece();
  }

  @override
  void dispose() {
    _haptics.cancel();
    _ticker.dispose();
    _stage.dispose();
    super.dispose();
  }

  Future<void> _loadSprites() async {
    final theme = widget.pieceTheme;
    final sprites = <BoardPiece, Sprite>{};
    try {
      await Future.wait([
        for (final type in ChessPieceType.values)
          if (type != ChessPieceType.promotion)
            for (final player in [Player.player1, Player.player2])
              ChessPieceSprite.load(theme, type, player).then(
                (sprite) => sprites[(type: type, player: player)] = sprite,
              ),
      ]);
    } catch (error) {
      // The squares fall back to a letter, and moves to a plain change.
      debugPrint('Practice board pieces failed to load: $error');
      return;
    }
    if (mounted && theme == widget.pieceTheme) _stage.sprites = sprites;
  }

  void _remember(ChessBoard board) {
    final moves = board.moveStack;
    _position = snapshotOf(board);
    _moveCount = moves.length;
    _lastStep = moves.isEmpty ? null : BoardStep.of(moves.last);
  }

  /// Shows a changed position. One move forward or back, or one move in place
  /// of another, is played on the board. Anything else simply appears.
  void _followBoard({required bool asMove}) {
    final before = _position;
    final moveCount = _moveCount;
    final undone = _lastStep;
    _remember(widget.board);
    final step = _lastStep;
    if (listEquals(before, _position)) {
      if (moveCount == _moveCount) _lastStep = undone;
      return;
    }

    if (_afterTakeBack != null) _settle(before);
    final origin = step?.undo(_position);
    final previous = undone?.undo(before);
    final moves = _moveCount - moveCount;
    if (asMove && moves == 1 && listEquals(origin, before)) {
      _shown = _position;
      _playStep(step!);
    } else if (asMove &&
        _canAnimate &&
        moves == -1 &&
        listEquals(previous, _position)) {
      _shown = _position;
      _takeBack(undone!);
    } else if (asMove &&
        _canAnimate &&
        moves == 0 &&
        previous != null &&
        listEquals(previous, origin)) {
      _shown = previous;
      _takeBack(undone!);
      _pause = _swapPauseSeconds;
      _afterTakeBack = () {
        _shown = _position;
        _playStep(step!);
      };
    } else {
      _settle();
    }
  }

  bool get _canAnimate => _stage.isReady && !_stage.reduceMotion;

  /// Ends every animation at [position], or else at the current one.
  void _settle([List<BoardPiece?>? position]) {
    _afterTakeBack = null;
    _shown = position ?? _position;
    _stage.clear();
  }

  void _playStep(BoardStep step) {
    final board = widget.board;
    final opponent = oppositePlayer(step.player);
    final king = kingInCheck(opponent, board)
        ? kingForPlayer(opponent, board)
        : null;
    final stuck = hasNoLegalMoves(opponent, board);
    final sound = moveSound(
      capture: step.victim != null,
      castled: step.castled,
      enPassant: step.enPassant,
      promotion: step.promotion,
      check: king != null,
      mate: king != null && stuck,
      draw: king == null && stuck,
    );
    if (!_canAnimate) {
      _stage.clear();
      _giveFeedback(sound);
      return;
    }
    _prepare(step.flights.first.after);
    _stage.play(
      step,
      sound: sound,
      checkedKing: king == null
          ? null
          : (tile: king.tile, piece: _position[king.tile]!),
    );
    _run();
  }

  void _takeBack(BoardStep step) {
    _prepare(step.flights.first.before);
    final victim = step.victim;
    if (victim != null) _prepare(victim.piece);
    _stage.takeBack(step);
    _run();
  }

  /// Has the picture of a piece ready by the time its square shows it.
  void _prepare(BoardPiece piece) => unawaited(
    precacheImage(
      pieceImage(widget.pieceTheme, piece),
      context,
      onError: (_, _) {},
    ),
  );

  void _run() {
    if (_ticker.isActive) return;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final seconds =
        (elapsed - _lastTick).inMicroseconds / Duration.microsecondsPerSecond;
    _lastTick = elapsed;
    final covered = _stage.covered;
    final inFlight = _stage.inFlight;
    _stage.advance(seconds);
    final next = _afterTakeBack;
    if (next != null && !_stage.inFlight && (_pause -= seconds) <= 0) {
      _afterTakeBack = null;
      setState(next);
    } else if (inFlight != _stage.inFlight ||
        !setEquals(covered, _stage.covered)) {
      setState(() {});
    }
    if (!_stage.isBusy && _afterTakeBack == null) _ticker.stop();
  }

  bool get _hapticsEnabled => context.read<AppModel?>()?.moveHaptics ?? true;

  void _giveFeedback(UiSound sound) {
    playUiSound(context, sound: sound);
    // A replay is watched, not played.
    if (widget.movablePlayer != null && _hapticsEnabled) _haptics.play(sound);
  }

  void _guide() {
    playUiSound(context, sound: UiSound.pieceGuide);
    if (_hapticsEnabled) unawaited(HapticFeedback.selectionClick());
  }

  Offset _onStage(Offset position) =>
      position *
      (8 * BoardStage.tileSize / _areaKey.currentContext!.size!.width);

  ChessPiece? _pieceToDrag(Offset position) {
    if (widget.onTileTap == null ||
        _afterTakeBack != null ||
        _stage.isHolding ||
        !_stage.isReady) {
      return null;
    }
    final tile = _stage.tileAt(_onStage(position));
    final piece = tile == null ? null : widget.board.tiles[tile];
    return piece != null && piece.player == widget.movablePlayer ? piece : null;
  }

  bool _canStartDrag(Offset position) {
    final piece = _pieceToDrag(position);
    return piece != null && movesForPiece(piece, widget.board).isNotEmpty;
  }

  void _startDrag(Offset position) {
    final piece = _pieceToDrag(position);
    if (piece == null) return;
    final selected = widget.selectedTile;
    if (selected != piece.tile) {
      // Clear the old selection first. With a king selected, its own rook
      // would otherwise be taken for the place to castle to.
      if (selected != null) widget.onTileTap!(selected);
      widget.onTileTap!(piece.tile);
      if (_hapticsEnabled) unawaited(HapticFeedback.selectionClick());
    }
    _dragTargets = BoardMoveTargets(piece, widget.board);
    setState(() => _stage.pickUp(piece, _onStage(position)));
    _run();
  }

  bool _isDragTarget(int tile) => _dragTargets.engineTarget(tile) != null;

  void _updateDrag(Offset position) =>
      _stage.moveHeldPiece(_onStage(position), legal: _isDragTarget);

  /// Ends the drag at [position], or takes it back where that is null.
  Future<void> _endDrag(Offset? position) async {
    if (!_stage.isDragging) return;
    final onTileTap = widget.onTileTap;
    final tile = position == null ? null : _stage.tileAt(_onStage(position));
    if (onTileTap != null && tile != null && _isDragTarget(tile)) {
      _updateDrag(position!);
      _stage.release();
      await onTileTap(tile);
      // The move that was accepted, if any, has taken the piece on by then.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_stage.isHolding || _stage.isDragging) return;
    }
    setState(_returnHeldPiece);
  }

  void _returnHeldPiece() {
    _stage.returnHeldPiece();
    _run();
  }

  @override
  Widget build(BuildContext context) {
    final board = widget.board;
    final flipped = widget.flipped;
    final selectedTile = widget.selectedTile;
    final suggestion = widget.suggestion;
    final highlightedTiles = widget.highlightedTiles;
    final onTileTap = widget.onTileTap;
    final strings = S.maybeOf(context);
    final model = Provider.of<AppModel?>(context);
    final theme = model?.theme;
    final highContrast = model?.highContrastBoardCues ?? false;
    final showMoveCues = model?.showHints ?? true;
    final selected = selectedTile;
    final selectedPiece =
        selected != null && selected >= 0 && selected < board.tiles.length
        ? board.tiles[selected]
        : null;
    final targets = showMoveCues && onTileTap != null && selectedPiece != null
        ? widget.moveTargets ?? BoardMoveTargets(selectedPiece, board)
        : const BoardMoveTargets.empty();
    final checked = highContrast
        ? widget.checkedTile ?? (onTileTap == null ? null : _checkedKingTile())
        : null;
    final reduceMotion = reduceMotionOf(context);
    _stage.reduceMotion = reduceMotion;
    final covered = _stage.covered;
    final inFlight = _stage.inFlight;

    final boardView = AspectRatio(
      aspectRatio: 1,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: theme?.frameColor ?? AppColors.boardFrame,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: (theme?.border ?? AppColors.accent).withValues(alpha: 0.42),
            width: 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x60000000),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: _buildArea(
            checkColor: theme?.checkHint ?? AppColors.error,
            squares: CustomPaint(
              // The next move is not pointed out before this one is made.
              foregroundPainter: suggestion == null || inFlight
                  ? null
                  : _SuggestionPainter(suggestion, flipped, highContrast),
              child: GridView.builder(
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 8,
                ),
                itemCount: 64,
                itemBuilder: (context, visualIndex) {
                  final tile = flipped ? 63 - visualIndex : visualIndex;
                  final row = tile ~/ 8;
                  final col = tile % 8;
                  final piece = board.tiles[tile];
                  final shown = covered.contains(tile) ? null : _shown[tile];
                  final isSelected = selectedTile == tile;
                  final isHighlighted = highlightedTiles.contains(tile);
                  final isMove = targets.squares.contains(tile);
                  final isCapture = targets.captures.contains(tile);
                  final isChecked = checked == tile;
                  // Like the match board, warn once the piece has landed.
                  final showCheck = isChecked && !inFlight;
                  final cue = switch ((
                    isSelected,
                    isCapture,
                    isMove,
                    isHighlighted,
                  )) {
                    (true, _, _, _) when highContrast => BoardCue.selected,
                    (_, true, _, _) => BoardCue.capture,
                    (_, _, true, _) => BoardCue.move,
                    (_, _, _, true) when highContrast => BoardCue.highlighted,
                    _ => null,
                  };
                  final isLight = (row + col).isEven;
                  final baseColor = isLight
                      ? theme?.lightTile ?? const Color(0xffe7d4ad)
                      : theme?.darkTile ?? const Color(0xff8b6a42);
                  final textureRel = isLight
                      ? theme?.lightTileTexture
                      : theme?.darkTileTexture;
                  final square = '${String.fromCharCode(97 + col)}${8 - row}';
                  final label = strings == null
                      ? square
                      : piece == null
                      ? strings.Empty_Square(square)
                      : strings.Piece_On_Square(
                          chessPieceLabel(strings, piece.type, piece.player),
                          square,
                        );

                  final cueLabel = switch (cue) {
                    BoardCue.capture => strings?.Board_Cue_Capture,
                    BoardCue.move => strings?.Board_Cue_Legal_Move,
                    _ => null,
                  };
                  final overlayColor = highContrast
                      ? null
                      : isSelected
                      ? const Color(0xA8F0C45A)
                      : isHighlighted
                      ? widget.highlightColor
                      : null;
                  final tileColor = overlayColor == null
                      ? baseColor
                      : Color.alphaBlend(overlayColor, baseColor);

                  // Vary alignment per square so textured wood/stone tiles do
                  // not look mechanically identical.
                  final alignX = -0.8 + ((col * 37 + row * 73) % 10) * 0.16;
                  final alignY = -0.8 + ((row * 53 + col * 29) % 10) * 0.16;

                  final sprite = shown == null
                      ? null
                      : AnimatedScale(
                          scale: isSelected && !reduceMotion ? 1.08 : 1.0,
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 130),
                          curve: Curves.easeOutBack,
                          child: Padding(
                            padding: const EdgeInsets.all(
                              BoardStage.pieceMargin,
                            ),
                            child: Image(
                              image: pieceImage(widget.pieceTheme, shown),
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                              errorBuilder: (context, error, stackTrace) =>
                                  Center(
                                    child: Text(
                                      _fallbackPiece(
                                        shown.type,
                                        shown.player == Player.player1,
                                      ),
                                      style: const TextStyle(fontSize: 24),
                                    ),
                                  ),
                            ),
                          ),
                        );

                  return Semantics(
                    label: [
                      label,
                      ?cueLabel,
                      if (isChecked && strings != null) strings.Board_Cue_Check,
                    ].join('. '),
                    button: onTileTap != null,
                    selected: isSelected,
                    child: GestureDetector(
                      key: ValueKey('position-tile-$tile'),
                      behavior: HitTestBehavior.opaque,
                      onTap: onTileTap == null
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              onTileTap(tile);
                            },
                      child: AnimatedContainer(
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 140),
                        curve: Curves.easeOutCubic,
                        decoration: BoxDecoration(
                          color: tileColor,
                          image: textureRel == null
                              ? null
                              : DecorationImage(
                                  image: _textureImage(textureRel),
                                  fit: BoxFit.cover,
                                  alignment: Alignment(alignX, alignY),
                                  colorFilter: overlayColor == null
                                      ? null
                                      : ColorFilter.mode(
                                          overlayColor,
                                          BlendMode.srcATop,
                                        ),
                                ),
                        ),
                        // Above the piece, so that it does not shrink it.
                        foregroundDecoration: BoxDecoration(
                          border: isSelected && !highContrast
                              ? Border.all(
                                  color: AppColors.accentBright,
                                  width: 2,
                                )
                              : textureRel != null
                              ? const Border(
                                  top: BorderSide(
                                    color: Color(0x1CFFFFFF),
                                    width: 0.5,
                                  ),
                                  left: BorderSide(
                                    color: Color(0x1CFFFFFF),
                                    width: 0.5,
                                  ),
                                  right: BorderSide(
                                    color: Color(0x26000000),
                                    width: 0.5,
                                  ),
                                  bottom: BorderSide(
                                    color: Color(0x26000000),
                                    width: 0.5,
                                  ),
                                )
                              : null,
                        ),
                        child: cue == null && !showCheck
                            ? sprite
                            : CustomPaint(
                                foregroundPainter: _BoardCuePainter(
                                  cue,
                                  showCheck,
                                  highContrast,
                                  theme?.moveHint ?? AppColors.success,
                                ),
                                child: sprite,
                              ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    // Only the explicit flipped setting rotates chess files, even in RTL.
    return Directionality(textDirection: TextDirection.ltr, child: boardView);
  }

  Widget _buildArea({required Color checkColor, required Widget squares}) {
    return RawGestureDetector(
      key: _areaKey,
      excludeFromSemantics: true,
      gestures: {
        BoardDragRecognizer:
            GestureRecognizerFactoryWithHandlers<BoardDragRecognizer>(
              BoardDragRecognizer.new,
              (recognizer) => recognizer
                ..canStart = _canStartDrag
                ..onStart = ((event) => _startDrag(event.localPosition))
                ..onUpdate = ((event) => _updateDrag(event.localPosition))
                ..onCancel = (() => _endDrag(null))
                ..onEnd = ((_) => _endDrag(recognizer.releasePosition)),
            ),
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          squares,
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: _StagePainter(_stage, checkColor)),
            ),
          ),
        ],
      ),
    );
  }

  int? _checkedKingTile() {
    final board = widget.board;
    for (final player in const [Player.player1, Player.player2]) {
      if (kingInCheck(player, board)) return kingForPlayer(player, board)?.tile;
    }
    return null;
  }
}

/// Has every picture of a board ready. Until then its squares may be empty in
/// an image that is made of it.
Future<void> precachePositionBoard(
  BuildContext context, {
  required ChessBoard board,
  required String pieceTheme,
}) {
  final theme = context.read<AppModel?>()?.theme;
  return Future.wait([
    for (final piece in snapshotOf(board).nonNulls.toSet())
      precacheImage(pieceImage(pieceTheme, piece), context),
    for (final texture in [theme?.lightTileTexture, theme?.darkTileTexture])
      if (texture != null) precacheImage(_textureImage(texture), context),
  ]);
}

ImageProvider _textureImage(String texture) =>
    AssetImage('assets/images/$texture');

/// The picture of a piece, at the size every board draws it.
ImageProvider pieceImage(String theme, BoardPiece piece) => ResizeImage(
  AssetImage(
    'assets/images/pieces/${formatPieceTheme(theme)}/'
    '${pieceTypeToString(piece.type)}_'
    '${piece.player == Player.player1 ? 'white' : 'black'}.png',
  ),
  width: ChessPieceSprite.imageWidth,
);

class _StagePainter extends CustomPainter {
  final BoardStage stage;
  final Color checkColor;

  _StagePainter(this.stage, this.checkColor) : super(repaint: stage);

  @override
  void paint(Canvas canvas, Size size) => stage.paint(canvas, size, checkColor);

  @override
  bool shouldRepaint(_StagePainter oldDelegate) =>
      stage != oldDelegate.stage || checkColor != oldDelegate.checkColor;
}

class _SuggestionPainter extends CustomPainter {
  final Move move;
  final bool flipped;
  final bool highContrast;

  const _SuggestionPainter(this.move, this.flipped, this.highContrast);

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width / 8;
    Rect square(int tile) {
      final index = flipped ? 63 - tile : tile;
      return Rect.fromLTWH(index % 8 * side, index ~/ 8 * side, side, side);
    }

    paintMoveSuggestion(
      canvas,
      square(move.from),
      square(move.to).center,
      highContrast: highContrast,
    );
  }

  @override
  bool shouldRepaint(_SuggestionPainter oldDelegate) =>
      move != oldDelegate.move ||
      flipped != oldDelegate.flipped ||
      highContrast != oldDelegate.highContrast;
}

class _BoardCuePainter extends CustomPainter {
  final BoardCue? cue;
  final bool checked;

  final bool highContrast;
  final Color moveColor;

  const _BoardCuePainter(
    this.cue,
    this.checked,
    this.highContrast,
    this.moveColor,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final tile = Offset.zero & size;
    final marker = cue;
    if (marker == BoardCue.move || marker == BoardCue.capture) {
      paintMoveTarget(
        canvas,
        tile,
        capture: marker == BoardCue.capture,
        highContrast: highContrast,
        color: moveColor,
      );
    } else if (marker != null) {
      paintBoardCue(canvas, tile, marker);
    }
    if (checked) paintBoardCue(canvas, tile, BoardCue.check);
  }

  @override
  bool shouldRepaint(_BoardCuePainter oldDelegate) =>
      cue != oldDelegate.cue ||
      checked != oldDelegate.checked ||
      highContrast != oldDelegate.highContrast ||
      moveColor != oldDelegate.moveColor;
}

String _fallbackPiece(ChessPieceType type, bool white) {
  const whitePieces = ['♙', '♖', '♘', '♗', '♔', '♕', '♙'];
  const blackPieces = ['♟', '♜', '♞', '♝', '♚', '♛', '♟'];
  return (white ? whitePieces : blackPieces)[type.index];
}
