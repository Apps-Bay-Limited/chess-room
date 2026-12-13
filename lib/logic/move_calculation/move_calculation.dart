import 'package:chess_room/logic/move_calculation/move_classes/direction.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move_and_value.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/views/components/chess_view/promotion_dialog.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';

import '../chess_board.dart';
import '../chess_piece.dart';
import 'move_classes/move.dart';

const PAWN_DIAGONALS_1 = [DOWN_LEFT, DOWN_RIGHT];
const PAWN_DIAGONALS_2 = [UP_LEFT, UP_RIGHT];
const KNIGHT_MOVES = [
  Direction(1, 2),
  Direction(-1, 2),
  Direction(1, -2),
  Direction(-1, -2),
  Direction(2, 1),
  Direction(-2, 1),
  Direction(2, -1),
  Direction(-2, -1)
];
const BISHOP_MOVES = [UP_RIGHT, DOWN_RIGHT, DOWN_LEFT, UP_LEFT];
const ROOK_MOVES = [UP, RIGHT, DOWN, LEFT];
const KING_QUEEN_MOVES = [UP, UP_RIGHT, RIGHT, DOWN_RIGHT, DOWN, DOWN_LEFT, LEFT, UP_LEFT];

List<Move> allMoves(Player player, ChessBoard board, int aiDifficulty) {
  final moves = <MoveAndValue>[];
  final pieces = List<ChessPiece>.from(piecesForPlayer(player, board));
  for (final piece in pieces) {
    final tiles = movesForPiece(piece, board);
    for (final tile in tiles) {
      if (piece.type == ChessPieceType.pawn &&
          (tileToRow(tile) == 0 || tileToRow(tile) == 7)) {
        for (final promotion in PROMOTIONS) {
          final move = Move(piece.tile, tile, promotionType: promotion);
          moves.add(MoveAndValue(move, _moveOrderScore(piece, move, board)));
        }
      } else {
        final move = Move(piece.tile, tile);
        moves.add(MoveAndValue(move, _moveOrderScore(piece, move, board)));
      }
    }
  }
  moves.sort((a, b) => b.value.compareTo(a.value));
  return moves.map((move) => move.move!).toList(growable: false);
}

/// Generates only tactical moves (captures, en passant, queen promotions),
/// ordered by MVV-LVA for quiescence search.
List<Move> tacticalMoves(Player player, ChessBoard board) {
  final moves = <MoveAndValue>[];
  final pieces = List<ChessPiece>.from(piecesForPlayer(player, board));
  for (final piece in pieces) {
    final tiles = movesForPiece(piece, board);
    for (final tile in tiles) {
      final target = board.tiles[tile];
      final isCapture = target != null && target.player != piece.player;
      final isEnPassant =
          target == null &&
          piece.type == ChessPieceType.pawn &&
          tileToCol(tile) != tileToCol(piece.tile);
      final isPromotion =
          piece.type == ChessPieceType.pawn &&
          (tileToRow(tile) == 0 || tileToRow(tile) == 7);
      if (!isCapture && !isEnPassant && !isPromotion) continue;
      final move = isPromotion
          ? Move(piece.tile, tile, promotionType: ChessPieceType.queen)
          : Move(piece.tile, tile);
      moves.add(MoveAndValue(move, _moveOrderScore(piece, move, board)));
    }
  }
  moves.sort((a, b) => b.value.compareTo(a.value));
  return moves.map((move) => move.move!).toList(growable: false);
}

int _moveOrderScore(ChessPiece piece, Move move, ChessBoard board) {
  var score = 0;
  final target = board.tiles[move.to];
  if (target != null && target.player != piece.player) {
    // MVV-LVA: prioritize capturing valuable pieces with less valuable attackers.
    score += 10000 + target.value.abs() * 10 - piece.value.abs();
  } else if (target == null &&
      piece.type == ChessPieceType.pawn &&
      tileToCol(move.to) != tileToCol(piece.tile)) {
    score += 10900; // En passant capture.
  } else if (target != null && target.player == piece.player) {
    score += 60; // Castling.
  }

  switch (move.promotionType) {
    case ChessPieceType.queen:
      score += 9000;
      break;
    case ChessPieceType.rook:
      score += 4000;
      break;
    case ChessPieceType.knight:
    case ChessPieceType.bishop:
      score += 3000;
      break;
    default:
      break;
  }

  // Slight tie-breaker favoring central squares.
  final row = tileToRow(move.to);
  final col = tileToCol(move.to);
  final centerDist = (row - 3.5).abs() + (col - 3.5).abs();
  score += (8 - centerDist.round()) * 4;
  return score;
}

List<int> movesForPiece(ChessPiece piece, ChessBoard board, {bool legal = true}) {
  List<int> moves;
  switch (piece.type) {
    case ChessPieceType.pawn:
      {
        moves = _pawnMoves(piece, board);
      }
      break;
    case ChessPieceType.knight:
      {
        moves = _knightMoves(piece, board);
      }
      break;
    case ChessPieceType.bishop:
      {
        moves = _bishopMoves(piece, board);
      }
      break;
    case ChessPieceType.rook:
      {
        moves = _rookMoves(piece, board, legal);
      }
      break;
    case ChessPieceType.queen:
      {
        moves = _queenMoves(piece, board);
      }
      break;
    case ChessPieceType.king:
      {
        moves = _kingMoves(piece, board, legal);
      }
      break;
    default:
      {
        moves = [];
      }
  }
  if (legal) {
    moves.removeWhere((move) => _movePutsKingInCheck(piece, move, board));
  }
  return moves;
}

List<int> _pawnMoves(ChessPiece pawn, ChessBoard board) {
  List<int> moves = [];
  var offset = pawn.player == Player.player1 ? -8 : 8;
  var firstTile = pawn.tile + offset;
  // One square forward
  if (board.tiles[firstTile] == null && _inBounds(tileToRow(firstTile), tileToCol(firstTile))) {
    moves.add(firstTile);
    // Two squares forward from starting position
    var startRow = pawn.player == Player.player1 ? 6 : 1;
    if (tileToRow(pawn.tile) == startRow) {
      var secondTile = pawn.tile + 2 * offset;
      if (board.tiles[secondTile] == null && board.tiles[firstTile] == null && _inBounds(tileToRow(secondTile), tileToCol(secondTile))) {
        moves.add(secondTile);
      }
    }
  }
  // Diagonal attacks
  moves.addAll(_pawnDiagonalAttacks(pawn, board));
  return moves;
}

List<int> _pawnDiagonalAttacks(ChessPiece pawn, ChessBoard board) {
  List<int> moves = [];
  var diagonals = pawn.player == Player.player1 ? PAWN_DIAGONALS_1 : PAWN_DIAGONALS_2;
  for (var diagonal in diagonals) {
    var row = tileToRow(pawn.tile) + diagonal.up;
    var col = tileToCol(pawn.tile) + diagonal.right;
    if (_inBounds(row, col)) {
      var takenPiece = board.tiles[_rowColToTile(row, col)];
      if (takenPiece != null && takenPiece.player == oppositePlayer(pawn.player)) {
        moves.add(_rowColToTile(row, col));
      } else if (_canTakeEnPassant(pawn.player, _rowColToTile(row, col), board)) {
        moves.add(_rowColToTile(row, col));
      }
    }
  }
  return moves;
}

bool _canTakeEnPassant(Player pawnPlayer, int diagonal, ChessBoard board) {
  var offset = (pawnPlayer == Player.player1) ? 8 : -8;
  var takenPiece = board.tiles[diagonal + offset];
  return takenPiece != null && 
         takenPiece.player != pawnPlayer &&
         takenPiece == board.enPassantPiece;
}

List<int> _knightMoves(ChessPiece knight, ChessBoard board) {
  return _movesFromDirections(knight, board, KNIGHT_MOVES, false);
}

List<int> _bishopMoves(ChessPiece bishop, ChessBoard board) {
  return _movesFromDirections(bishop, board, BISHOP_MOVES, true);
}

List<int> _rookMoves(ChessPiece rook, ChessBoard board, bool legal) {
  return _movesFromDirections(rook, board, ROOK_MOVES, true) + _rookCastleMove(rook, board, legal);
}

List<int> _queenMoves(ChessPiece queen, ChessBoard board) {
  return _movesFromDirections(queen, board, KING_QUEEN_MOVES, true);
}

List<int> _kingMoves(ChessPiece king, ChessBoard board, bool legal) {
  return _movesFromDirections(king, board, KING_QUEEN_MOVES, false) +
      _kingCastleMoves(king, board, legal);
}

List<int> _rookCastleMove(ChessPiece rook, ChessBoard board, bool legal) {
  if (!legal || !kingInCheck(rook.player, board)) {
    var king = kingForPlayer(rook.player, board);
    if (king != null && _canCastle(king, rook, board, legal)) {
      return [king.tile];
    }
  }
  return [];
}

List<int> _kingCastleMoves(ChessPiece king, ChessBoard board, bool legal) {
  List<int> moves = [];
  if (!legal || !kingInCheck(king.player, board)) {
    for (var rook in rooksForPlayer(king.player, board)) {
      if (_canCastle(king, rook, board, legal)) {
        moves.add(rook.tile);
      }
    }
  }
  return moves;
}

bool _canCastle(ChessPiece king, ChessPiece rook, ChessBoard board, bool legal) {
  if (rook.moveCount != 0 || king.moveCount != 0) return false;

  final step = rook.tile < king.tile ? -1 : 1;
  final transit = king.tile + step;
  for (var tile = transit; tile != rook.tile; tile += step) {
    if (board.tiles[tile] != null) return false;
  }
  if (!legal) return true;
  // The usual legal-move filter checks the king on its final square. Put the
  // king on the transit square here so pawn attacks are evaluated correctly.
  return !kingInCheck(king.player, board) &&
      !_movePutsKingInCheck(king, transit, board);
}

List<int> _movesFromDirections(
    ChessPiece piece, ChessBoard board, List<Direction> directions, bool repeat) {
  List<int> moves = [];
  for (var direction in directions) {
    var row = tileToRow(piece.tile);
    var col = tileToCol(piece.tile);
    do {
      row += direction.up;
      col += direction.right;
      if (_inBounds(row, col)) {
        var possiblePiece = board.tiles[_rowColToTile(row, col)];
        if (possiblePiece == null) {
          moves.add(_rowColToTile(row, col));
        } else if (possiblePiece.player != piece.player) {
          // print('Capture possible: ${piece.type} at ${piece.tile} can capture ${possiblePiece.type} at ${_rowColToTile(row, col)} (player: ${possiblePiece.player})');
          moves.add(_rowColToTile(row, col));
          break;
        } else {
          break;
        }
      }
      if (!repeat) {
        break;
      }
    } while (_inBounds(row, col));
  }
  return moves;
}

bool _movePutsKingInCheck(ChessPiece piece, int move, ChessBoard board) {
  push(Move(piece.tile, move), board);
  var check = kingInCheck(piece.player, board);
  pop(board);
  return check;
}

bool kingInCheck(Player player, ChessBoard board) {
  var king = kingForPlayer(player, board);
  if (king != null) {
    for (var piece in piecesForPlayer(oppositePlayer(player), board)) {
      if (movesForPiece(piece, board, legal: false).contains(king.tile)) {
        return true;
      }
    }
  }
  return false;
}

/// True when [player] has no legal moves — this is checkmate if their king
/// is in check, or stalemate otherwise; callers must check kingInCheck too.
bool hasNoLegalMoves(Player player, ChessBoard board) {
  for (var piece in piecesForPlayer(player, board)) {
    if (movesForPiece(piece, board).isNotEmpty) {
      return false;
    }
  }
  return true;
}

bool _inBounds(int row, int col) {
  return row >= 0 && row < 8 && col >= 0 && col < 8;
}

int _rowColToTile(int row, int col) {
  return row * 8 + col;
}
