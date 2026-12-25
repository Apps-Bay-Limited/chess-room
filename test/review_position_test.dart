import 'package:chess_room/features/game_review/game_review_page.dart';
import 'package:chess_room/features/game_review/review_position.dart';
import 'package:chess_room/features/game_review/turning_point_page.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const _captureHistory = ['e2e4', 'a7a6', 'e4e5', 'd7d5', 'e5e6'];
const _enPassantFen =
    'rnbqkbnr/1pp1pppp/p7/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 1';
const _legacyCaptureFen =
    'rnbqkbnr/1pp1pppp/p7/3pP3/8/8/PPPP1PPP/RNBQKBNR w - - 0 1';

void main() {
  test('FEN snapshots retain castling rights and en passant', () {
    final board = chessPositionFromFen(_enPassantFen).board;
    expect(chessPositionToFen(board, Player.player1), _enPassantFen);
    expect(board.enPassantPiece?.tile, squareFromName('d5'));
    expect(
      movesForPiece(board.tiles[squareFromName('e5')]!, board),
      contains(squareFromName('d6')),
    );
  });

  test('castling considers attacks only along the king’s route', () {
    final queenSide = chessPositionFromFen(
      '1r5k/8/8/8/8/8/8/R3K3 w Q - 0 1',
    ).board;
    expect(
      movesForPiece(queenSide.player1King!, queenSide),
      contains(squareFromName('a1')),
    );

    final kingSide = chessPositionFromFen(
      '7k/8/8/8/8/8/4p3/4K2R w K - 0 1',
    ).board;
    expect(
      movesForPiece(kingSide.player1King!, kingSide),
      isNot(contains(squareFromName('h1'))),
    );
  });

  test('older review snapshots recover rights from their recorded moves', () {
    final position = positionBeforeReviewMove(
      _enPassantRecord(),
      moves: _captureHistory,
    );
    expect(
      chessPositionToFen(position.board, position.activePlayer),
      _enPassantFen,
    );
  });

  test('PGN restores a promotion omitted from an older replay list', () {
    const initial = '7k/P7/8/8/8/8/8/7K w - - 0 1';
    final record = MoveReviewRecord(
      moveIndex: 1,
      player: Player.player2,
      playedMove: moveFromUci('h8h7'),
      bestMove: moveFromUci('h8g7'),
      evaluationLoss: 30,
      positionBeforeFen: 'N6k/8/8/8/8/8/8/7K b - - 0 1',
    );
    final position = positionBeforeReviewMove(
      record,
      moves: const ['a7a8', 'h8h7'],
      initialFen: initial,
      pgn: '[FEN "$initial"]\n\n1. a8=N Kh7 *',
    );
    expect(
      position.board.tiles[squareFromName('a8')]?.type,
      ChessPieceType.knight,
    );
    expect(
      position.board.moveStack.single.promotionType,
      ChessPieceType.knight,
    );
  });

  testWidgets('review opens the human turning point with its original rights', (
    tester,
  ) async {
    final human = _enPassantRecord();
    final opponent = MoveReviewRecord(
      moveIndex: 1,
      player: Player.player2,
      playedMove: moveFromUci('a7a6'),
      bestMove: moveFromUci('e7e5'),
      evaluationLoss: 500,
      positionBeforeFen:
          'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b - - 0 1',
    );
    await tester.pumpWidget(
      CupertinoApp(
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.delegate.supportedLocales,
        home: GameReviewPage(
          records: [opponent, human],
          moves: _captureHistory,
          reviewPlayer: Player.player1,
        ),
      ),
    );
    final retryButton = find.byKey(
      const ValueKey('review-retry-turning-point'),
    );
    await tester.ensureVisible(retryButton);
    await tester.pumpAndSettle();
    await tester.tap(retryButton);
    await tester.pumpAndSettle();

    final retry = tester.widget<TurningPointPage>(
      find.byType(TurningPointPage),
    );
    expect(retry.record.moveIndex, human.moveIndex);
    expect(retry.record.player, human.player);
    final original = retry.createPosition();
    expect(
      chessPositionToFen(original.board, original.activePlayer),
      _enPassantFen,
    );
    expect(retry.createPosition().board, isNot(same(original.board)));
  });

  testWidgets('an older review does not turn a played mate into a retry', (
    tester,
  ) async {
    final record = MoveReviewRecord(
      moveIndex: 0,
      player: Player.player1,
      playedMove: moveFromUci('g6g7'),
      bestMove: moveFromUci('g6d3'),
      evaluationLoss: 500,
      positionBeforeFen: '7k/8/5KQ1/8/8/3r4/8/8 w - - 0 1',
    );
    await tester.pumpWidget(
      CupertinoApp(
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.delegate.supportedLocales,
        home: GameReviewPage(record: record),
      ),
    );

    expect(
      find.byKey(const ValueKey('review-retry-turning-point')),
      findsNothing,
    );
  });
}

MoveReviewRecord _enPassantRecord() => MoveReviewRecord(
  moveIndex: 4,
  player: Player.player1,
  playedMove: moveFromUci('e5e6'),
  bestMove: moveFromUci('e5d6'),
  evaluationLoss: 100,
  positionBeforeFen: _legacyCaptureFen,
);
