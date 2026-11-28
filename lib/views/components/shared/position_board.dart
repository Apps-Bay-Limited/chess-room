import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/chess_piece_labels.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class PositionBoard extends StatelessWidget {
  final ChessBoard board;
  final String pieceTheme;
  final bool flipped;
  final int? selectedTile;
  final Set<int> highlightedTiles;
  final Color highlightColor;
  final ValueChanged<int>? onTileTap;

  const PositionBoard({
    super.key,
    required this.board,
    this.pieceTheme = 'Classic',
    this.flipped = false,
    this.selectedTile,
    this.highlightedTiles = const {},
    this.highlightColor = const Color(0x9994C973),
    this.onTileTap,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final theme = Provider.of<AppModel?>(context)?.theme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.boardFrame,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: (theme?.border ?? AppColors.accent).withValues(alpha: 0.35),
            width: 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x55000000),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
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
                final baseColor = (row + col).isEven
                    ? theme?.lightTile ?? const Color(0xffe7d4ad)
                    : theme?.darkTile ?? const Color(0xff8b6a42);
                final square = '${String.fromCharCode(97 + col)}${8 - row}';
                final label = strings == null
                    ? square
                    : piece == null
                        ? strings.Empty_Square(square)
                        : strings.Piece_On_Square(
                            chessPieceLabel(strings, piece.type, piece.player),
                            square);

                final tileColor = isSelected
                    ? Color.alphaBlend(const Color(0xB8F0C45A), baseColor)
                    : isHighlighted
                        ? Color.alphaBlend(highlightColor, baseColor)
                        : baseColor;

                return Semantics(
                  label: label,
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
                        border: isSelected
                            ? Border.all(
                                color: AppColors.accentBright,
                                width: 2,
                              )
                            : null,
                      ),
                      child: piece == null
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
}

String _fallbackPiece(ChessPieceType type, bool white) {
  const whitePieces = ['♙', '♖', '♘', '♗', '♔', '♕', '♙'];
  const blackPieces = ['♟', '♜', '♞', '♝', '♚', '♛', '♟'];
  return (white ? whitePieces : blackPieces)[type.index];
}
