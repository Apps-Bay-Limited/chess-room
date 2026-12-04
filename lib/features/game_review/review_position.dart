import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';

/// Older review snapshots omitted castling rights and the en passant square.
/// Replay the recorded game when available before falling back to the snapshot.
ChessPosition positionBeforeReviewMove(
  MoveReviewRecord record, {
  List<String> moves = const [],
  String initialFen = standardStartingFen,
  String? pgn,
}) {
  final fallback = chessPositionFromFen(record.positionBeforeFen);
  final ply = record.moveIndex;
  if (ply < 0 || (moves.isEmpty && pgn == null)) return fallback;

  ChessPosition? replay(Iterable<Move> prefix) {
    final initial = initialFen == standardStartingFen
        ? ChessPosition(ChessBoard(), Player.player1)
        : chessPositionFromFen(initialFen);
    final board = initial.board;
    var player = initial.activePlayer;
    for (final move in prefix) {
      final piece = board.tiles[move.from];
      if (piece == null ||
          piece.player != player ||
          !movesForPiece(piece, board).contains(move.to)) {
        return null;
      }
      final promotes =
          piece.type == ChessPieceType.pawn &&
          (move.to ~/ 8 == 0 || move.to ~/ 8 == 7);
      if (promotes && move.promotionType == ChessPieceType.promotion) {
        return null;
      }
      push(move, board, promotionType: move.promotionType);
      player = oppositePlayer(player);
    }

    final expected = record.positionBeforeFen
        .trim()
        .split(RegExp(r'\s+'))
        .first;
    if (player != record.player ||
        chessPositionToFen(board, player).split(' ').first != expected) {
      return null;
    }
    return ChessPosition(board, player);
  }

  try {
    if (moves.length >= ply) {
      final position = replay(moves.take(ply).map(moveFromUci));
      if (position != null) return position;
    }
  } on FormatException {
    // PGN may still contain the missing or invalid move.
  }

  if (pgn != null) {
    try {
      // Older replay lists could omit a promotion suffix recorded in the PGN.
      final parsedMoves = parsePgn(pgn).moves;
      if (parsedMoves.length >= ply) {
        final position = replay(parsedMoves.take(ply));
        if (position != null) return position;
      }
    } on FormatException {
      // The review snapshot is still available.
    }
  }
  return fallback;
}
