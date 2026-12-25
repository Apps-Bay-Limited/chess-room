import 'dart:async';

import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/views/chess_view.dart';
import 'package:chess_room/views/components/chess_view/game_tip_button.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _frame = Duration(milliseconds: 16);
final _board = find.byWidgetPredicate(
  (widget) => widget is GameWidget<ChessGame>,
);
final _review = find.byKey(const ValueKey('review-game-button'));
final _tip = find.byKey(const ValueKey('game-tip-button'));

void main() {
  testWidgets('checkmate locks the match and holds the landed position', (
    tester,
  ) async {
    final game = await _mountMatch(tester, timed: true);
    final model = game.appModel;
    expect(model.timer?.isActive, isTrue);
    expect(_tip, findsOneWidget);

    await _playFoolsMate(tester, game);

    final queen = game.board.tiles[squareFromName('h4')]!;
    final sprite = game.spriteMap[queen]!;
    expect(model.gameOver, isTrue);
    expect(model.timer?.isActive ?? false, isFalse);
    // The button stays, so the board does not move up, but it is off.
    expect(tester.widget<GameTipButton>(_tip).onTap, isNull);
    expect(sprite.isMoving, isTrue);
    expect(_review, findsNothing);
    expect(find.text(S.current.Black_Wins), findsNothing);
    expect(find.text(S.current.Theme_Checkmate), findsNothing);

    for (var frame = 0; frame < 20 && sprite.isMoving; frame++) {
      await tester.pump(_frame);
      expect(_review, findsNothing);
    }
    expect(sprite.isMoving, isFalse);
    await _pumpFrames(tester, 6);
    expect(_review, findsNothing);
    expect(find.text(S.current.Theme_Checkmate), findsOneWidget);
    expect(find.text(S.current.Black_Wins), findsNothing);

    await _pumpFrames(tester, 24);
    expect(_review, findsOneWidget);
    expect(find.text(S.current.Black_Wins), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion shows the checkmate result immediately', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final game = await _mountMatch(tester);

    await _playFoolsMate(tester, game);

    expect(game.appModel.gameOver, isTrue);
    expect(_review, findsOneWidget);
    expect(find.text(S.current.Black_Wins), findsWidgets);
  });

  testWidgets('undo during the checkmate presentation clears the result', (
    tester,
  ) async {
    final game = await _mountMatch(tester);
    await _playFoolsMate(tester, game);
    expect(game.appModel.gameOver, isTrue);
    expect(_review, findsNothing);

    await tester.tap(find.byTooltip(S.current.Undo_Move));
    await _pumpFrames(tester, 32);

    expect(game.appModel.gameOver, isFalse);
    expect(game.board.moveCount, 3);
    expect(_review, findsNothing);
    expect(find.text(S.current.Black_Wins), findsNothing);

    await _playMove(tester, game, 'd8h4');
    expect(_review, findsNothing);
    await _pumpFrames(tester, 32);
    expect(_review, findsOneWidget);
  });

  testWidgets('a replacement match clears the pending checkmate result', (
    tester,
  ) async {
    final game = await _mountMatch(tester);
    await _playFoolsMate(tester, game);
    expect(_review, findsNothing);
    final model = game.appModel;

    model.newGame(tester.element(find.byType(ChessView)));
    await _pumpFrames(tester, 32);

    expect(model.game, isNot(same(game)));
    expect(model.game!.board.moveCount, 0);
    expect(model.gameOver, isFalse);
    expect(_review, findsNothing);
    expect(find.text(S.current.Black_Wins), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('running out of time shows the result without a hold', (
    tester,
  ) async {
    var now = DateTime.utc(2026);
    final game = await _mountMatch(tester, timed: true, now: () => now);
    await _playMove(tester, game, 'e2e4');
    expect(game.appModel.gameOver, isFalse);

    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(seconds: 1));

    expect(game.appModel.gameOver, isTrue);
    expect(_review, findsOneWidget);
    expect(find.text(S.current.White_Wins), findsWidgets);
    expect(find.text(S.current.Time_Ran_Out), findsOneWidget);
    expect(find.text(S.current.Theme_Checkmate), findsNothing);
  });

  testWidgets('a move received after the flag leaves the position intact', (
    tester,
  ) async {
    var now = DateTime.utc(2026);
    final history = _RecordedHistory();
    final game = await _mountMatch(
      tester,
      timed: true,
      now: () => now,
      history: history,
    );
    final model = game.appModel;
    await _playMove(tester, game, 'e2e4');

    final from = squareFromName('d7');
    final pawn = game.board.tiles[from];
    await _tapTile(tester, from);
    expect(game.selectedPiece, same(pawn));

    // The tap arrives after the flag, with no intervening periodic tick.
    now = now.add(const Duration(minutes: 5));
    await _tapTile(tester, squareFromName('d6'));
    await tester.pump();

    expect(model.gameOver, isTrue);
    expect(model.turn, Player.player2);
    expect(game.board.tiles[from], same(pawn));
    expect(game.board.moveCount, 1);
    expect(find.text(S.current.White_Wins), findsWidgets);
    expect(history.games, hasLength(1));
    final saved = history.games.single;
    expect(saved.result, SavedGameResult.whiteWin);
    expect(saved.moves, ['e2e4']);
  });

  testWidgets('a flag found at turn handoff keeps the mover as the loser', (
    tester,
  ) async {
    var now = DateTime.utc(2026);
    final game = await _mountMatch(tester, timed: true, now: () => now);
    final model = game.appModel;
    await _playMove(tester, game, 'e2e4');

    now = now.add(const Duration(minutes: 5));
    model.changeTurn();
    await tester.pump();

    expect(model.gameOver, isTrue);
    expect(model.turn, Player.player2);
    expect(find.text(S.current.White_Wins), findsWidgets);
  });
}

Future<ChessGame> _mountMatch(
  WidgetTester tester, {
  bool timed = false,
  DateTime Function()? now,
  GameHistoryStore? history,
}) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({'soundEnabled': false});
  await tester.runAsync(
    () => Flame.images.loadAll([
      for (final color in ['white', 'black'])
        for (final piece in ChessPieceType.values)
          if (piece != ChessPieceType.promotion)
            'pieces/classic/${piece.name}_$color.png',
    ]),
  );
  final model = AppModel(now: now, gameHistoryStore: history);
  addTearDown(model.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  model.setPlayerCount(2);
  if (timed) model.setTimeLimit(5);

  late BuildContext launchContext;
  await tester.pumpWidget(
    ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: CupertinoApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.delegate.supportedLocales,
        home: Builder(
          builder: (context) {
            launchContext = context;
            return const CupertinoPageScaffold(child: SizedBox.expand());
          },
        ),
      ),
    ),
  );
  model.newGame(launchContext, notify: false);
  unawaited(
    Navigator.of(launchContext).push<void>(
      CupertinoPageRoute(builder: (_) => ChessView(appModel: model)),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  final game = model.game!;
  for (var frame = 0; frame < 10 && !game.isAttached; frame++) {
    await tester.pump(_frame);
  }
  expect(game.isAttached, isTrue);
  expect(_board, findsOneWidget);
  return game;
}

Future<void> _playFoolsMate(WidgetTester tester, ChessGame game) async {
  for (final move in ['f2f3', 'e7e5', 'g2g4', 'd8h4']) {
    await _playMove(tester, game, move);
  }
}

Future<void> _playMove(WidgetTester tester, ChessGame game, String uci) async {
  final move = moveFromUci(uci);
  final previousMoveCount = game.board.moveCount;
  for (final tile in [move.from, move.to]) {
    await _tapTile(tester, tile);
    await tester.pump(_frame);
  }
  expect(game.board.moveCount, previousMoveCount + 1, reason: 'Playing $uci');
}

Future<void> _tapTile(WidgetTester tester, int tile) async {
  final rect = tester.getRect(_board);
  await tester.tapAt(
    rect.topLeft +
        Offset(
          (tile % 8 + 0.5) * rect.width / 8,
          (tile ~/ 8 + 0.5) * rect.height / 8,
        ),
  );
}

Future<void> _pumpFrames(WidgetTester tester, int count) async {
  for (var frame = 0; frame < count; frame++) {
    await tester.pump(_frame);
  }
}

class _RecordedHistory implements GameHistoryStore {
  final games = <SavedGame>[];

  @override
  Future<List<SavedGame>> loadGames() async => List.of(games);

  @override
  Future<void> saveGame(SavedGame game) async => games.add(game);

  @override
  Future<void> deleteGame(String id) async =>
      games.removeWhere((game) => game.id == id);
}
