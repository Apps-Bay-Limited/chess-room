import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/move_calculation/ai_move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const forcedLosses = [
    ('1r4k1/8/8/8/8/2q5/8/K7 w - - 0 1', 'a1a2'),
    ('k7/8/2Q5/8/8/8/8/1R4K1 b - - 0 1', 'a8a7'),
  ];

  for (final (fen, onlyMove) in forcedLosses) {
    test('chooses $onlyMove even when mate is forced', () {
      final position = chessPositionFromFen(fen);
      final player = position.activePlayer;
      final board = position.board;
      final expected = moveFromUci(onlyMove);
      expect(allMoves(player, board, 3), [expected]);

      expect(
        calculateAIMove({
          'board': board,
          'aiPlayer': player,
          'aiDifficulty': 3,
        }),
        expected,
      );
    });
  }

  test('returns no move when the player is checkmated', () {
    final position = chessPositionFromFen('1r4k1/8/8/8/8/8/Kq6/8 w - - 0 1');
    final board = position.board;
    final player = position.activePlayer;
    expect(kingInCheck(player, board), isTrue);
    expect(hasNoLegalMoves(player, board), isTrue);
    expect(
      calculateAIMove({'board': board, 'aiPlayer': player, 'aiDifficulty': 3}),
      isNull,
    );
  });

  test('uses the opening book for a starting chessboard', () {
    final board = ChessBoard();
    final firstMoves = board.possibleOpenings.map((line) => line.first);
    expect(
      calculateAIMove({
        'board': board,
        'aiPlayer': Player.player1,
        'aiDifficulty': 3,
      }),
      isIn(firstMoves),
    );
  });
}
