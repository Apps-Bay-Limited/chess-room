import 'package:async/async.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/in_progress_game.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/flame.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('undoing the opening restores hints and repetition tracking', (
    tester,
  ) async {
    final game = await _startMatch(tester);
    _play(game, 'e2e4');
    game.tipMove = moveFromUci('e7e5');
    game.undoMove();
    expect(game.tipMove, isNull);
    expect(game.appModel.turn, Player.player1);

    for (var cycle = 0; cycle < 2; cycle++) {
      expect(game.appModel.gameOver, isFalse);
      for (final uci in ['g1f3', 'g8f6', 'f3g1', 'f6g8']) {
        _play(game, uci);
      }
    }
    expect(game.appModel.drawReason, DrawReason.threefoldRepetition);
  });

  testWidgets(
    'undo and redo cancel any outstanding hint for the old position',
    (tester) async {
      final game = await _startMatch(tester);
      _play(game, 'e2e4');
      _play(game, 'd7d5');

      for (final navigate in [game.undoMove, game.redoMove]) {
        final hint = CancelableCompleter<Move?>();
        game.tipOperation = hint.operation;
        game.appModel.setTipInProgress(true);
        navigate();
        expect(hint.operation.isCanceled, isTrue);
        expect(game.appModel.tipInProgress, isFalse);
      }
    },
  );

  testWidgets('redo never awards the same Fischer increment twice', (
    tester,
  ) async {
    final game = await _startMatch(tester, timed: true);
    final model = game.appModel;
    _play(game, 'e2e4');
    _play(game, 'c7c5');
    const afterMove = Duration(minutes: 5, seconds: 3);
    expect(model.player1TimeLeft, afterMove);
    expect(model.player2TimeLeft, afterMove);
    game.undoMove();
    game.redoMove();
    game.undoTwoMoves();
    game.redoTwoMoves();
    expect(model.player1TimeLeft, afterMove);
    expect(model.player2TimeLeft, afterMove);
    _play(game, 'g1f3');
    expect(model.player1TimeLeft, const Duration(minutes: 5, seconds: 6));
    await model.pauseGame();
  });

  testWidgets('undo restores check for Black in a resumed custom position', (
    tester,
  ) async {
    final game = await _startMatch(
      tester,
      saved: InProgressGame(
        initialFen: '4k3/8/8/8/8/8/8/4R1K1 b - - 0 1',
        playerCount: 1,
        aiDifficulty: 3,
        selectedSide: Player.player2,
        playerSide: Player.player2,
        timeLimit: 0,
        turn: Player.player2,
        whiteTimeMs: 0,
        blackTimeMs: 0,
        moves: [moveFromUci('e8d8'), moveFromUci('g1f1')],
        redoMoves: const [],
        reviews: const [],
      ),
    );
    expect(game.currentCheckedPlayer, isNull);
    game.undoTwoMoves();
    expect(game.appModel.turn, Player.player2);
    expect(game.currentCheckedPlayer, Player.player2);
    game.redoTwoMoves();
    expect(game.currentCheckedPlayer, isNull);
  });
}

Future<ChessGame> _startMatch(
  WidgetTester tester, {
  InProgressGame? saved,
  bool timed = false,
}) async {
  SharedPreferences.setMockInitialValues({'soundEnabled': false});
  await tester.runAsync(
    () => Flame.images.loadAll([
      for (final color in ['white', 'black'])
        for (final type in ChessPieceType.values)
          if (type != ChessPieceType.promotion)
            'pieces/classic/${type.name}_$color.png',
    ]),
  );
  if (saved != null) await SharedPreferencesInProgressGameStore().save(saved);
  final model = AppModel(now: () => DateTime(2026, 1, 1));
  addTearDown(model.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  await tester.pumpWidget(
    const MediaQuery(
      data: MediaQueryData(size: Size(420, 820)),
      child: SizedBox(),
    ),
  );
  final context = tester.element(find.byType(SizedBox));
  if (saved == null) {
    model.setPlayerCount(2);
    if (timed) {
      model.setTimeLimit(5);
      model.setTimeIncrement(3);
    }
    model.newGame(context);
  } else {
    expect(await model.resumeGame(context), isTrue);
  }
  return model.game!;
}

void _play(ChessGame game, String uci) {
  final move = moveFromUci(uci);
  final before = game.board.moveCount;
  for (final tile in [move.from, move.to]) {
    game.tapSquareAt(Offset(tile % 8 + 0.5, tile ~/ 8 + 0.5) * game.tileSize);
  }
  expect(game.board.moveCount, before + 1, reason: uci);
}
