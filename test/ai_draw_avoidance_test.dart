import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/move_calculation/ai_move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/move_calculation/search_memory.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Difficulty 3 used to repeat positions here until the game was drawn.
  for (final (name, fen) in const [
    ('queen', '8/8/8/3k4/8/8/8/3QK3 w - - 0 1'),
    ('rook', '8/8/8/3k4/8/8/8/3RK3 w - - 0 1'),
  ]) {
    test('Medium mates a bare king with a $name', () {
      final position = chessPositionFromFen(fen);
      final board = position.board;
      var player = position.activePlayer;
      final history = [positionRepetitionKey(board, player)];

      while (!hasNoLegalMoves(player, board)) {
        expect(
          detectAutomaticDraw(board, player, positionHistory: history),
          isNull,
          reason: 'drawn after ${history.length - 1} moves',
        );
        // No time budget, so a slow machine plays the same game.
        final move = evaluatePosition(
          board,
          player,
          searchDepth: 5,
          history: history,
        ).move!;
        push(move, board, promotionType: move.promotionType);
        player = oppositePlayer(player);
        history.add(positionRepetitionKey(board, player));
      }

      expect(player, Player.player2);
      expect(kingInCheck(player, board), isTrue);
    });
  }

  test('the winning side turns away from a position it has already had', () {
    const fen = '8/8/8/3k4/8/8/8/3QK3 w - - 8 20';
    final position = chessPositionFromFen(fen);
    final board = position.board;
    final preferred = evaluatePosition(
      board,
      Player.player1,
      searchDepth: 2,
    ).move!;
    push(preferred, board);
    final repeated = positionRepetitionKey(board, Player.player2);
    pop(board);

    final next = evaluatePosition(
      board,
      Player.player1,
      searchDepth: 2,
      history: [
        repeated,
        // Any reversible moves will do between the two occurrences.
        '8/8/8/2k5/8/8/8/3QK3 w - -',
        '8/8/8/2k5/8/8/8/2Q1K3 b - -',
        positionRepetitionKey(board, Player.player1),
      ],
    );

    expect(next.move, isNot(preferred));
    expect(next.value, greaterThan(500));
  });

  test('the losing side heads for the repetition', () {
    // Black is a queen down, and the king has already stood on a7.
    final board = chessPositionFromFen('1k6/8/8/8/8/8/8/3QK3 b - - 8 20').board;
    push(moveFromUci('b8a7'), board);
    final repeated = positionRepetitionKey(board, Player.player1);
    pop(board);

    final best = evaluatePosition(
      board,
      Player.player2,
      searchDepth: 3,
      history: [
        repeated,
        '8/k7/8/8/8/8/8/2Q1K3 b - -',
        '1k6/8/8/8/8/8/8/2Q1K3 w - -',
        positionRepetitionKey(board, Player.player2),
      ],
    );

    expect(best.move, moveFromUci('b8a7'));
    expect(best.value, 0);
  });

  test('positions that differ in rights or side to move are not repeats', () {
    int hashOf(String fen) {
      final position = chessPositionFromFen(fen);
      return positionHash(position.board, position.activePlayer);
    }

    const pieces = 'r3k2r/8/8/8/8/8/8/R3K2R';
    final hashes = {
      for (final rest in ['w KQkq', 'b KQkq', 'w Qkq', 'w KQ', 'w -'])
        hashOf('$pieces $rest - 0 1'),
    };
    expect(hashes, hasLength(5));

    // An en passant square matters only when a pawn can use it.
    expect(
      hashOf('4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1'),
      isNot(hashOf('4k3/8/8/3pP3/8/8/8/4K3 w - - 0 1')),
    );
    expect(
      hashOf('4k3/8/8/3p4/8/8/8/4K3 w - d6 0 1'),
      hashOf('4k3/8/8/3p4/8/8/8/4K3 w - - 0 1'),
    );
  });

  test('each difficulty looks further ahead than the one before', () {
    final depths = [1, 3, 5, 6].map((level) => aiSearchLimits(level).depth);
    expect(depths, orderedEquals([1, 3, 5, 20]));
    expect(aiSearchLimits(6).selective, isTrue);
    expect(aiSearchLimits(5).selective, isFalse);
  });

  test('a selective search still finds a forced mate in two', () {
    const fen = '7R/5qk1/8/8/K3nb2/8/8/4N3 b - - 0 1';
    final position = chessPositionFromFen(fen);
    final result = evaluatePosition(
      position.board,
      position.activePlayer,
      searchDepth: 5,
      selective: true,
    );
    expect(result.move, moveFromUci('f7c4'));
    expect(result.value, lessThan(-29000));
    // Passing the turn inside the search must leave the board as it was.
    expect(
      chessPositionToFen(position.board, position.activePlayer),
      chessPositionToFen(
        chessPositionFromFen(fen).board,
        position.activePlayer,
      ),
    );
  });
}
