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

/// Every legal move for [player], best guesses first.
///
/// Castling is listed once, as the king moving onto its rook. A rook moving
/// onto its king describes the same move and would only be searched twice.
List<Move> allMoves(Player player, ChessBoard board, int aiDifficulty) {
  return pseudoLegalMoves(player, board)
      .where((move) => !_leavesKingInCheck(player, move, board))
      .toList(growable: false);
}

/// Moves that follow the piece rules but may leave the mover's king in check.
///
/// The search tests each move for check only when it reaches it, because most
/// positions are refuted by one of the first few moves. [first] is tried
/// before everything else, and [killers] ahead of the other quiet moves.
List<Move> pseudoLegalMoves(
  Player player,
  ChessBoard board, {
  bool tacticalOnly = false,
  Move? first,
  List<Move?> killers = const [],
}) {
  final moves = <MoveAndValue>[];
  void add(ChessPiece piece, Move move) {
    var score = _moveOrderScore(piece, move, board);
    if (first != null && _sameMove(move, first)) {
      score = 1 << 30;
    } else if (board.tiles[move.to] == null) {
      for (final killer in killers) {
        if (killer != null && _sameMove(move, killer)) {
          score += 5000;
          break;
        }
      }
    }
    moves.add(MoveAndValue(move, score));
  }

  for (final piece in piecesForPlayer(player, board)) {
    final isPawn = piece.type == ChessPieceType.pawn;
    for (final tile in _destinations(piece, board, rookCastling: false)) {
      final promotes = isPawn && (tile < 8 || tile > 55);
      if (tacticalOnly && !promotes) {
        final target = board.tiles[tile];
        final captures = target != null
            ? target.player != player
            : isPawn && tile % 8 != piece.tile % 8; // En passant.
        if (!captures) continue;
      }
      if (!promotes) {
        add(piece, Move(piece.tile, tile));
      } else if (tacticalOnly) {
        add(piece, Move(piece.tile, tile, promotionType: ChessPieceType.queen));
      } else {
        for (final promotion in PROMOTIONS) {
          add(piece, Move(piece.tile, tile, promotionType: promotion));
        }
      }
    }
  }
  moves.sort((a, b) => b.value.compareTo(a.value));
  return [for (final entry in moves) entry.move!];
}

/// [Move] equality ignores the promotion piece, which matters here.
bool _sameMove(Move a, Move b) =>
    a.from == b.from && a.to == b.to && a.promotionType == b.promotionType;

bool _leavesKingInCheck(Player player, Move move, ChessBoard board) {
  push(move, board, promotionType: move.promotionType);
  final check = kingInCheck(player, board);
  pop(board);
  return check;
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

List<int> movesForPiece(ChessPiece piece, ChessBoard board) {
  return _destinations(piece, board)
    ..removeWhere((move) => _movePutsKingInCheck(piece, move, board));
}

List<int> _destinations(
  ChessPiece piece,
  ChessBoard board, {
  bool rookCastling = true,
}) =>
    switch (piece.type) {
      ChessPieceType.pawn => _pawnMoves(piece, board),
      ChessPieceType.knight => _knightMoves(piece, board),
      ChessPieceType.bishop => _bishopMoves(piece, board),
      ChessPieceType.rook => [
          ..._movesFromDirections(piece, board, ROOK_MOVES, true),
          if (rookCastling) ..._rookCastleMove(piece, board),
        ],
      ChessPieceType.queen => _queenMoves(piece, board),
      ChessPieceType.king => _kingMoves(piece, board),
      ChessPieceType.promotion => [],
    };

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

List<int> _queenMoves(ChessPiece queen, ChessBoard board) {
  return _movesFromDirections(queen, board, KING_QUEEN_MOVES, true);
}

List<int> _kingMoves(ChessPiece king, ChessBoard board) {
  return _movesFromDirections(king, board, KING_QUEEN_MOVES, false) +
      _kingCastleMoves(king, board);
}

List<int> _rookCastleMove(ChessPiece rook, ChessBoard board) {
  final king = kingForPlayer(rook.player, board);
  return king != null && _canCastle(king, rook, board) ? [king.tile] : [];
}

List<int> _kingCastleMoves(ChessPiece king, ChessBoard board) {
  if (king.moveCount != 0) return [];
  return [
    for (final rook in rooksForPlayer(king.player, board))
      if (_canCastle(king, rook, board)) rook.tile,
  ];
}

bool _canCastle(ChessPiece king, ChessPiece rook, ChessBoard board) {
  if (rook.moveCount != 0 || king.moveCount != 0) return false;

  final step = rook.tile < king.tile ? -1 : 1;
  final transit = king.tile + step;
  for (var tile = transit; tile != rook.tile; tile += step) {
    if (board.tiles[tile] != null) return false;
  }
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

/// Looks outward from the king for an attacker, instead of generating every
/// enemy move. The search asks this question at each move it makes.
bool kingInCheck(Player player, ChessBoard board) {
  final king = kingForPlayer(player, board);
  if (king == null) return false;
  final row = tileToRow(king.tile);
  final col = tileToCol(king.tile);

  bool attackedFrom(int row, int col, ChessPieceType type) {
    if (!_inBounds(row, col)) return false;
    final piece = board.tiles[_rowColToTile(row, col)];
    return piece != null && piece.player != player && piece.type == type;
  }

  final pawnRow = row + (player == Player.player1 ? -1 : 1);
  if (attackedFrom(pawnRow, col - 1, ChessPieceType.pawn) ||
      attackedFrom(pawnRow, col + 1, ChessPieceType.pawn)) {
    return true;
  }
  for (final jump in KNIGHT_MOVES) {
    if (attackedFrom(row + jump.up, col + jump.right, ChessPieceType.knight)) {
      return true;
    }
  }
  for (final direction in KING_QUEEN_MOVES) {
    final slider = direction.up == 0 || direction.right == 0
        ? ChessPieceType.rook
        : ChessPieceType.bishop;
    var nextRow = row + direction.up;
    var nextCol = col + direction.right;
    var adjacent = true;
    while (_inBounds(nextRow, nextCol)) {
      final piece = board.tiles[_rowColToTile(nextRow, nextCol)];
      if (piece != null) {
        if (piece.player != player &&
            (piece.type == slider ||
                piece.type == ChessPieceType.queen ||
                (adjacent && piece.type == ChessPieceType.king))) {
          return true;
        }
        break;
      }
      nextRow += direction.up;
      nextCol += direction.right;
      adjacent = false;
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
