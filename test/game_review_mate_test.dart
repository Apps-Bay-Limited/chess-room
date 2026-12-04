import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter_test/flutter_test.dart';

const _fen = '7k/8/5KQ1/8/8/3r4/8/8 w - - 0 1';

void main() {
  test('a played checkmate is never treated as a material loss', () {
    final board = chessPositionFromFen(_fen).board;
    final mate = moveFromUci('g6g7');
    final review = MoveReviewRecord.analyze(
      board: board,
      playedMove: mate,
      player: Player.player1,
      moveIndex: 0,
    );

    expect(review.bestMove, mate);
    expect(review.evaluationLoss, 0);
    expect(MoveReviewRecord.biggestMistake([review]), isNull);
    expect(board.moveStack, isEmpty);
    expect(chessPositionToFen(board, Player.player1), _fen);
  });

  test('review recommends immediate mate over a higher material score', () {
    final board = chessPositionFromFen(_fen).board;
    final mate = moveFromUci('g6g7');
    final capture = moveFromUci('g6d3');

    push(mate, board);
    final mateMaterial = boardValue(board);
    pop(board);
    push(capture, board);
    final captureMaterial = boardValue(board);
    pop(board);
    expect(captureMaterial, greaterThan(mateMaterial));

    final review = MoveReviewRecord.analyze(
      board: board,
      playedMove: capture,
      player: Player.player1,
      moveIndex: 0,
    );

    expect(review.bestMove, mate);
    expect(review.evaluationLoss, greaterThanOrEqualTo(300));
    expect(
      MoveReviewRecord.isImmediateMate(board, mate, Player.player1),
      isTrue,
    );
    expect(
      MoveReviewRecord.isImmediateMate(board, capture, Player.player1),
      isFalse,
    );
    expect(
      MoveReviewRecord.isImmediateMate(board, mate, Player.player2),
      isFalse,
    );
    expect(
      MoveReviewRecord.isImmediateMate(board, Move(-1, 100), Player.player1),
      isFalse,
    );
    expect(board.moveStack, isEmpty);
    expect(chessPositionToFen(board, Player.player1), _fen);
  });
}
