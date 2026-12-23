import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every line of [depth] legal moves. The totals for these positions are
/// published, so any wrong check, pin, castling, en passant or promotion rule
/// changes a number.
int _countLines(ChessBoard board, Player player, int depth) {
  final moves = allMoves(player, board, 1);
  if (depth == 1) return moves.length;
  var lines = 0;
  for (final move in moves) {
    push(move, board, promotionType: move.promotionType);
    lines += _countLines(board, oppositePlayer(player), depth - 1);
    pop(board);
  }
  return lines;
}

void main() {
  for (final (name, fen, depth, lines) in const [
    (
      'the starting position',
      'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
      3,
      8902,
    ),
    (
      'castling, pins and en passant',
      'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1',
      3,
      97862,
    ),
    (
      'en passant that would expose the king',
      '8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1',
      4,
      43238,
    ),
    (
      'promotions while in check',
      'r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1',
      3,
      9467,
    ),
    (
      'capturing promotions',
      'rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8',
      3,
      62379,
    ),
  ]) {
    test('counts every legal line for $name', () {
      final position = chessPositionFromFen(fen);
      expect(
        _countLines(position.board, position.activePlayer, depth),
        lines,
      );
    });
  }
}
