import 'dart:async';

import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/in_progress_game.dart';
import 'package:chess_room/views/chess_view.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _board = find.byType(GameWidget<ChessGame>);
final _rematch = find.byKey(const ValueKey('rematch-button'));
final _review = find.byKey(const ValueKey('review-game-button'));
const _frame = Duration(milliseconds: 16);
const _mateMoves = ['f2f3', 'e7e5', 'g2g4', 'd8h4'];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'soundEnabled': false});
  });

  testWidgets('one tap starts a match and keeps the finished game once', (
    tester,
  ) async {
    final releaseHistory = Completer<void>();
    addTearDown(() {
      if (!releaseHistory.isCompleted) releaseHistory.complete();
    });
    final history = _HistoryStore(saveGate: releaseHistory.future);
    final unfinished = _UnfinishedStore();
    final model = AppModel(
      gameHistoryStore: history,
      inProgressGameStore: unfinished,
      now: () => DateTime.utc(2026),
    );
    final launchContext = await _mountApp(tester, model);
    model.setPlayerCount(2);
    model.setTimeLimit(5);
    model.newGame(launchContext, notify: false);
    final firstGame = model.game!;
    unawaited(
      Navigator.of(launchContext).push<void>(
        CupertinoPageRoute(builder: (_) => ChessView(appModel: model)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    for (var frame = 0; frame < 10 && !firstGame.isAttached; frame++) {
      await tester.pump(_frame);
    }
    expect(_rematch, findsNothing);

    for (final uci in _mateMoves) {
      final move = moveFromUci(uci);
      for (final tile in [move.from, move.to]) {
        final rect = tester.getRect(_board);
        await tester.tapAt(
          rect.topLeft +
              Offset(
                (tile % 8 + 0.5) * rect.width / 8,
                (tile ~/ 8 + 0.5) * rect.height / 8,
              ),
        );
        await tester.pump(_frame);
      }
    }
    expect(model.gameOver, isTrue);
    expect(_rematch, findsNothing);
    for (var frame = 0; frame < 40; frame++) {
      await tester.pump(_frame);
    }
    expect(_rematch, findsOneWidget);
    expect(_review, findsOneWidget);
    expect(history.saveCalls, 1);
    expect(history.games, isEmpty);
    final matchView = tester.state(find.byType(ChessView));
    final scroll = tester.state<ScrollableState>(
      find.ancestor(of: _rematch, matching: find.byType(Scrollable)),
    );
    // The result is in view from the start. Scroll a little, as a player who
    // looked at the share card would, but leave the button in reach.
    expect(scroll.position.pixels, 0);
    expect(_rematch.hitTestable(), findsOneWidget);
    scroll.position.jumpTo(20);
    await tester.pump();

    await tester.tap(_rematch);
    await tester.pump();
    releaseHistory.complete();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.state(find.byType(ChessView)), same(matchView));
    expect(model.game, isNot(same(firstGame)));
    expect(model.game!.board.moveCount, 0);
    expect(model.turn, Player.player1);
    expect(model.playingWithAI, isFalse);
    expect(model.gameOver, isFalse);
    expect(model.timer!.isActive, isTrue);
    expect(model.player1TimeLeft, const Duration(minutes: 5));
    expect(model.player2TimeLeft, const Duration(minutes: 5));
    expect(_rematch, findsNothing);
    expect(_review, findsNothing);
    expect(find.byType(CupertinoAlertDialog), findsNothing);
    final replacementScroll = tester.state<ScrollableState>(
      find.ancestor(of: _board, matching: find.byType(Scrollable)),
    );
    expect(replacementScroll.position.pixels, 0);
    expect(history.saveCalls, 1);
    expect(history.games.single.result, SavedGameResult.blackWin);
    expect(history.games.single.moves, _mateMoves);
    expect(unfinished.game!.moves, isEmpty);
    expect(unfinished.game!.sessionId, isNot(history.games.single.id));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('rematch reuses resumed AI settings and rejects a stale game', (
    tester,
  ) async {
    var now = DateTime.utc(2026);
    final unfinished = _UnfinishedStore(
      InProgressGame(
        playerCount: 1,
        aiDifficulty: 5,
        selectedSide: Player.random,
        playerSide: Player.player1,
        timeLimit: 7,
        turn: Player.player1,
        whiteTimeMs: 100,
        blackTimeMs: 420000,
        moves: [moveFromUci('e2e4'), moveFromUci('e7e5')],
        redoMoves: [],
        reviews: [],
      ),
    );
    final model = AppModel(
      inProgressGameStore: unfinished,
      gameHistoryStore: _HistoryStore(),
      now: () => now,
    );
    final context = await _mountApp(tester, model);
    expect(await model.resumeGame(context), isTrue);
    final finished = model.game!;
    now = now.add(const Duration(milliseconds: 101));
    await tester.pump(const Duration(milliseconds: 100));
    expect(model.gameOver, isTrue);

    model.setPlayerCount(2);
    model.setAIDifficulty(1);
    model.setPlayerSide(Player.player2);
    model.setTimeLimit(3);
    expect(model.rematch(context, finished), isTrue);
    await tester.pump();

    final replacement = model.game!;
    expect(replacement, isNot(same(finished)));
    expect(model.playingWithAI, isTrue);
    expect(model.aiDifficulty, 5);
    expect(model.selectedSide, Player.random);
    expect(model.playerSide, Player.player1);
    expect(model.timeLimit, 7);
    expect(model.player1TimeLeft, const Duration(minutes: 7));
    expect(model.player2TimeLeft, const Duration(minutes: 7));
    expect(unfinished.game!.playerSide, Player.player1);

    model.endGame();
    expect(model.rematch(context, finished), isFalse);
    expect(model.game, same(replacement));
  });
}

Future<BuildContext> _mountApp(WidgetTester tester, AppModel model) async {
  tester.view.physicalSize = const Size(390, 730);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(model.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  await tester.runAsync(
    () => Flame.images.loadAll([
      for (final color in ['white', 'black'])
        for (final piece in ChessPieceType.values)
          if (piece != ChessPieceType.promotion)
            'pieces/classic/${piece.name}_$color.png',
    ]),
  );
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
  return launchContext;
}

class _HistoryStore implements GameHistoryStore {
  final Future<void>? saveGate;
  final games = <SavedGame>[];
  int saveCalls = 0;

  _HistoryStore({this.saveGate});

  @override
  Future<List<SavedGame>> loadGames() async => List.of(games);

  @override
  Future<void> saveGame(SavedGame game) async {
    saveCalls++;
    await saveGate;
    games.add(game);
  }

  @override
  Future<void> deleteGame(String id) async {
    games.removeWhere((game) => game.id == id);
  }
}

class _UnfinishedStore implements InProgressGameStore {
  InProgressGame? game;

  _UnfinishedStore([this.game]);

  @override
  Future<InProgressGame?> load() async => game;

  @override
  Future<void> save(InProgressGame game) async => this.game = game;

  @override
  Future<void> clear() async => game = null;
}
