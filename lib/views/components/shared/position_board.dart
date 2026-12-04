import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/chess_piece_labels.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/board_cues.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class PositionBoard extends StatelessWidget {
  final ChessBoard board;
  final String pieceTheme;
  final bool flipped;
  final int? selectedTile;
  final Set<int>? legalMoveTiles;
  final Set<int> captureTiles;
  final int? checkedTile;
  final Set<int> highlightedTiles;
  final Color highlightColor;
  final ValueChanged<int>? onTileTap;

  const PositionBoard({
    super.key,
    required this.board,
    this.pieceTheme = 'Classic',
    this.flipped = false,
    this.selectedTile,
    this.legalMoveTiles,
    this.captureTiles = const {},
    this.checkedTile,
    this.highlightedTiles = const {},
    this.highlightColor = const Color(0x9994C973),
    this.onTileTap,
  });

  @override
  Widget build(BuildContext context) {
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
    final destinations = showMoveCues
        ? legalMoveTiles ??
              (highContrast && onTileTap != null && selectedPiece != null
                  ? movesForPiece(selectedPiece, board).toSet()
                  : const <int>{})
        : const <int>{};
    final checked = highContrast
        ? checkedTile ?? (onTileTap == null ? null : _checkedKingTile())
        : null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AspectRatio(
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
          // Chess files keep their physical order in every locale. Only the
          // explicit flipped setting rotates the board for the other player.
          child: Directionality(
            textDirection: TextDirection.ltr,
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
                final isSelected = selectedTile == tile;
                final isHighlighted = highlightedTiles.contains(tile);
                final isMove = destinations.contains(tile);
                final isCapture =
                    highContrast &&
                    showMoveCues &&
                    (captureTiles.contains(tile) ||
                        (isMove && _capturesOn(selectedPiece, piece, tile)));
                final isChecked = checked == tile;
                final cue = highContrast
                    ? switch ((isSelected, isCapture, isMove, isHighlighted)) {
                        (true, _, _, _) => BoardCue.selected,
                        (_, true, _, _) => BoardCue.capture,
                        (_, _, true, _) => BoardCue.move,
                        (_, _, _, true) => BoardCue.highlighted,
                        _ => null,
                      }
                    : null;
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
                    : isHighlighted || isMove
                    ? highlightColor
                    : null;
                final tileColor = overlayColor == null
                    ? baseColor
                    : Color.alphaBlend(overlayColor, baseColor);

                // Vary alignment per square so textured wood/stone tiles do
                // not look mechanically identical.
                final alignX = -0.8 + ((col * 37 + row * 73) % 10) * 0.16;
                final alignY = -0.8 + ((row * 53 + col * 29) % 10) * 0.16;

                final sprite = piece == null
                    ? null
                    : AnimatedScale(
                        scale: isSelected && !reduceMotion ? 1.08 : 1.0,
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 130),
                        curve: Curves.easeOutBack,
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Image.asset(
                            'assets/images/pieces/${formatPieceTheme(pieceTheme)}/'
                            '${pieceTypeToString(piece.type)}_'
                            '${piece.player == Player.player1 ? 'white' : 'black'}.png',
                            fit: BoxFit.contain,
                            excludeFromSemantics: true,
                            errorBuilder: (context, error, stackTrace) =>
                                Center(
                                  child: Text(
                                    _fallbackPiece(
                                      piece.type,
                                      piece.player == Player.player1,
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
                            onTileTap!(tile);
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
                                image: AssetImage('assets/images/$textureRel'),
                                fit: BoxFit.cover,
                                alignment: Alignment(alignX, alignY),
                                colorFilter: overlayColor == null
                                    ? null
                                    : ColorFilter.mode(
                                        overlayColor,
                                        BlendMode.srcATop,
                                      ),
                              ),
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
                      child: cue == null && !isChecked
                          ? sprite
                          : CustomPaint(
                              foregroundPainter: _BoardCuePainter(
                                cue,
                                isChecked,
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
    );
  }

  int? _checkedKingTile() {
    for (final player in const [Player.player1, Player.player2]) {
      if (kingInCheck(player, board)) return kingForPlayer(player, board)?.tile;
    }
    return null;
  }

  bool _capturesOn(ChessPiece? selected, ChessPiece? target, int tile) {
    if (selected == null) return false;
    if (target != null) return target.player != selected.player;
    return selected.type == ChessPieceType.pawn &&
        tile % 8 != selected.tile % 8;
  }
}

class _BoardCuePainter extends CustomPainter {
  final BoardCue? cue;
  final bool checked;

  const _BoardCuePainter(this.cue, this.checked);

  @override
  void paint(Canvas canvas, Size size) {
    final tile = Offset.zero & size;
    final marker = cue;
    if (marker != null) paintBoardCue(canvas, tile, marker);
    if (checked) paintBoardCue(canvas, tile, BoardCue.check);
  }

  @override
  bool shouldRepaint(_BoardCuePainter oldDelegate) =>
      cue != oldDelegate.cue || checked != oldDelegate.checked;
}

String _fallbackPiece(ChessPieceType type, bool white) {
  const whitePieces = ['♙', '♖', '♘', '♗', '♔', '♕', '♙'];
  const blackPieces = ['♟', '♜', '♞', '♝', '♚', '♛', '♟'];
  return (white ? whitePieces : blackPieces)[type.index];
}
