import 'chess_board.dart';
import 'chess_piece.dart';
import 'move_calculation/move_calculation.dart';
import 'move_calculation/move_classes/move.dart';

/// Legal destinations as the player sees them, mapped to engine moves.
/// The engine encodes castling as a move onto the friendly partner.
class BoardMoveTargets {
  final Map<int, int> _targets;
  final Set<int> captures;

  const BoardMoveTargets.empty() : _targets = const {}, captures = const {};

  BoardMoveTargets(ChessPiece piece, ChessBoard board)
    : _targets = {},
      captures = {} {
    for (final target in movesForPiece(piece, board)) {
      final occupant = board.tiles[target];
      final destination =
          piece.type == ChessPieceType.king && occupant?.player == piece.player
          ? _kingLanding(piece.tile, target)
          : target;
      _targets[destination] = target;
      // A legal diagonal pawn move to an empty square is en passant.
      final capture = occupant != null
          ? occupant.player != piece.player
          : piece.type == ChessPieceType.pawn && target % 8 != piece.tile % 8;
      if (capture) captures.add(destination);
    }
  }

  Iterable<int> get squares => _targets.keys;

  /// Also accept tapping the rook when the king is selected.
  int? engineTarget(int square) =>
      _targets[square] ?? (_targets.containsValue(square) ? square : null);

  static int _kingLanding(int king, int rook) => king + (rook < king ? -2 : 2);

  /// A suggestion may have been generated from either partner. Always show
  /// the king's two-square move so it cannot be confused with a rook move.
  static Move displaySuggestion(Move move, ChessBoard board) {
    final from = board.tiles[move.from];
    final to = board.tiles[move.to];
    if (from == null || to == null || from.player != to.player) return move;
    final king = from.type == ChessPieceType.king ? from : to;
    final rook = from == king ? to : from;
    return Move(king.tile, _kingLanding(king.tile, rook.tile));
  }
}
