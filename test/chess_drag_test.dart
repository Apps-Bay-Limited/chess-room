import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/chess_view/chess_board_widget.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _boardWidget = find.byType(GameWidget<ChessGame>);
const _frame = Duration(milliseconds: 16);

void main() {
  testWidgets(
    'a fitted board previews a vertical piece drag and scrolls on empty squares',
    (tester) async {
      final (:game, :scroll) = await _mountBoard(tester);
      final pawn = game.board.tiles[squareFromName('e2')]!;
      final gesture = await tester.startGesture(
        _squareCenter(tester, game, 'e2'),
      );
      await gesture.moveTo(_squareCenter(tester, game, 'e4'));
      await tester.pump(_frame);

      expect(game.board.moveCount, 0);
      expect(scroll.offset, 0);
      final canvas = TestRecordingCanvas();
      game.render(canvas);
      final target = _logicalSquare(game, 'e4');
      final pawnImage = game.spriteMap[pawn]!.sprite!.image;
      expect(
        canvas.invocations.any((recorded) {
          final call = recorded.invocation;
          return call.memberName == #drawImageRect &&
              identical(call.positionalArguments[0], pawnImage) &&
              target.contains((call.positionalArguments[2] as Rect).center);
        }),
        isTrue,
      );
      expect(
        canvas.invocations.any((recorded) {
          final call = recorded.invocation;
          if (call.memberName != #drawRect) return false;
          final rect = call.positionalArguments[0] as Rect;
          final paint = call.positionalArguments[1] as Paint;
          return (rect.center - target.center).distance < 0.001 &&
              (rect.width - (target.width - 3)).abs() < 0.001 &&
              paint.style == PaintingStyle.stroke &&
              (paint.color.a - 0.9).abs() < 0.001 &&
              paint.color.withValues(alpha: 1).toARGB32() ==
                  AppColors.accentBright.toARGB32();
        }),
        isTrue,
        reason: 'A legal target has the gold outline beneath the lifted piece',
      );

      await gesture.up();
      await tester.pump(_frame);
      expect(game.board.tiles[squareFromName('e4')], same(pawn));
      expect(game.board.moveCount, 1);

      await tester.dragFrom(
        _squareCenter(tester, game, 'a3'),
        const Offset(0, -75),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(scroll.offset, greaterThan(0));
      expect(game.board.moveCount, 1);
    },
  );

  testWidgets('an illegal drop or pointer cancellation returns the piece', (
    tester,
  ) async {
    final (:game, scroll: _) = await _mountBoard(tester);
    final pawn = game.board.tiles[squareFromName('e2')]!;
    final sprite = game.spriteMap[pawn]!;

    final illegalDrag = await tester.startGesture(
      _squareCenter(tester, game, 'e2'),
    );
    await illegalDrag.moveTo(_squareCenter(tester, game, 'e5'));
    await illegalDrag.up();
    await tester.pump(_frame);
    expect(sprite.isMoving, isTrue);
    expect(game.board.moveCount, 0);

    for (var frame = 0; frame < 15; frame++) {
      await tester.pump(_frame);
    }
    expect(sprite.isMoving, isFalse);
    expect(sprite.spriteY, _logicalSquare(game, 'e2').top);

    final cancelledDrag = await tester.startGesture(
      _squareCenter(tester, game, 'e2'),
    );
    await cancelledDrag.moveTo(_squareCenter(tester, game, 'e4'));
    await cancelledDrag.cancel();
    await tester.pump(_frame);
    expect(game.board.tiles[squareFromName('e2')], same(pawn));
    expect(game.board.moveCount, 0);

    await tester.tapAt(_squareCenter(tester, game, 'e4'));
    await tester.pump(_frame);
    expect(game.board.tiles[squareFromName('e4')], same(pawn));
    expect(game.board.moveCount, 1);
  });

  testWidgets('dragging the king two squares castles', (tester) async {
    final (:game, scroll: _) = await _mountBoard(tester);
    for (final move in ['e2e4', 'a7a6', 'g1f3', 'a6a5', 'f1e2', 'b7b6']) {
      for (final name in [move.substring(0, 2), move.substring(2)]) {
        await tester.tapAt(_squareCenter(tester, game, name));
        await tester.pump(_frame);
      }
    }

    final king = game.board.tiles[squareFromName('e1')]!;
    final rook = game.board.tiles[squareFromName('h1')]!;
    final gesture = await tester.startGesture(
      _squareCenter(tester, game, 'e1'),
    );
    await gesture.moveTo(_squareCenter(tester, game, 'g1'));
    await gesture.up();
    await tester.pump(_frame);

    expect(game.board.tiles[squareFromName('g1')], same(king));
    expect(game.board.tiles[squareFromName('f1')], same(rook));
    expect(game.board.moveCount, 7);
  });

  testWidgets('flipped reduced-motion board drops on the mirrored square', (
    tester,
  ) async {
    final (:game, scroll: _) = await _mountBoard(
      tester,
      flipped: true,
      reducedMotion: true,
    );
    final pawn = game.board.tiles[squareFromName('e7')]!;
    final from = _squareCenter(tester, game, 'e7');
    final to = _squareCenter(tester, game, 'e5');
    expect(from.dy, greaterThan(to.dy));
    final gesture = await tester.startGesture(from);
    await gesture.moveTo(to);
    await gesture.up();
    await tester.pump(_frame);

    expect(game.board.tiles[squareFromName('e5')], same(pawn));
    final sprite = game.spriteMap[pawn]!;
    expect(sprite.isMoving, isFalse);
    expect(sprite.spriteY, _logicalSquare(game, 'e5').top);
    game.cancelAIMove();
    await tester.pump(const Duration(milliseconds: 600));
  });
}

Future<({ChessGame game, ScrollController scroll})> _mountBoard(
  WidgetTester tester, {
  bool flipped = false,
  bool reducedMotion = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(430, 620));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({
    'soundEnabled': false,
    'flip': flipped,
  });
  await tester.runAsync(
    () => Flame.images.loadAll([
      for (final color in ['white', 'black'])
        for (final piece in ChessPieceType.values)
          if (piece != ChessPieceType.promotion)
            'pieces/classic/${piece.name}_$color.png',
    ]),
  );
  final model = AppModel();
  final scroll = ScrollController();
  addTearDown(model.dispose);
  addTearDown(scroll.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  model.setPlayerCount(flipped ? 1 : 2);
  model.setTimeLimit(0);
  if (flipped) model.setPlayerSide(Player.player2);
  late BuildContext launchContext;
  await tester.pumpWidget(
    CupertinoApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
        child: child!,
      ),
      home: Builder(
        builder: (context) {
          launchContext = context;
          return SingleChildScrollView(
            controller: scroll,
            child: Column(
              children: [
                SizedBox(
                  width: 320,
                  child: ListenableBuilder(
                    listenable: model,
                    builder: (_, _) => ChessBoardWidget(model),
                  ),
                ),
                const SizedBox(height: 500),
              ],
            ),
          );
        },
      ),
    ),
  );
  model.newGame(launchContext);
  final game = model.game!;
  if (flipped) {
    game.cancelAIMove();
    model.changeTurn();
  }
  for (var frame = 0; frame < 10 && !game.isAttached; frame++) {
    await tester.pump(_frame);
  }
  expect(game.isAttached, isTrue);
  return (game: game, scroll: scroll);
}

Offset _squareCenter(WidgetTester tester, ChessGame game, String name) {
  final bounds = tester.getRect(_boardWidget);
  final center = _logicalSquare(game, name).center / game.width;
  return bounds.topLeft +
      Offset(center.dx * bounds.width, center.dy * bounds.height);
}

Rect _logicalSquare(ChessGame game, String name) {
  final tile = squareFromName(name);
  return Rect.fromLTWH(
    getXFromTile(tile, game.tileSize, game.appModel),
    getYFromTile(tile, game.tileSize, game.appModel),
    game.tileSize,
    game.tileSize,
  );
}
