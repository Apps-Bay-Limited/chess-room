import 'dart:async';

import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/in_progress_game.dart';
import 'package:chess_room/views/chess_view.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _frame = Duration(milliseconds: 16);
final _gameWidget = find.byWidgetPredicate(
  (widget) => widget is GameWidget<ChessGame>,
);

void main() {
  testWidgets('a still board stops asking for frames', (tester) async {
    final game = await _mountBoard(tester);
    await _settle(tester, game);

    // The clock is off and nothing moves, so no frame should be pending.
    await tester.pump(const Duration(seconds: 1));
    expect(game.paused, isTrue);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('selecting, moving and capturing animate and then rest', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    for (final uci in ['e2e4', 'd7d5', 'e4d5']) {
      final move = moveFromUci(uci);
      final piece = game.board.tiles[move.from]!;
      await _settle(tester, game);

      await _tap(tester, game, move.from);
      expect(game.paused, isFalse, reason: 'selecting $uci');
      expect(game.selectedPiece, piece);
      await _settle(tester, game);

      await _tap(tester, game, move.to);
      expect(game.spriteMap[piece]!.isMoving, isTrue, reason: uci);
      await _settle(tester, game);
      _expectAtHome(game, piece);
    }
  });

  testWidgets('a rejected square clears its marker before the board rests', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    await _settle(tester, game);
    // The rook on a1 has no legal move.
    await _tap(tester, game, 56);
    expect(game.paused, isFalse);
    await tester.pump(const Duration(milliseconds: 100));
    expect(game.paused, isFalse, reason: 'the marker is still visible');
    await _settle(tester, game);
  });

  testWidgets('a held piece keeps the board awake until it is dropped', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    await _settle(tester, game);
    final pawn = game.board.tiles[52]!;
    final gesture = await tester.startGesture(_center(tester, game, 52));
    await gesture.moveTo(_center(tester, game, 44));
    await tester.pump(_frame);
    await tester.pump(const Duration(seconds: 1));
    expect(game.paused, isFalse);

    await gesture.moveTo(_center(tester, game, 36));
    await tester.pump(_frame);
    await gesture.up();
    await _settle(tester, game);
    expect(game.board.tiles[36], pawn);
    _expectAtHome(game, pawn);
  });

  testWidgets('undo, redo and a chosen promotion reach a resting board', (
    tester,
  ) async {
    final game = await _mountBoard(tester, fen: '7k/P7/8/8/8/8/8/K7 w - - 0 1');
    final pawn = game.board.tiles[8]!;
    await _settle(tester, game);
    await _tap(tester, game, 8);
    await _tap(tester, game, 0);
    for (var i = 0; i < 40; i++) {
      await tester.pump(_frame);
    }
    game.promote(ChessPieceType.queen);
    game.cancelAIMove(); // Keep the promotion as the last move.
    expect(game.paused, isFalse);
    await _settle(tester, game);
    expect(game.spriteMap[pawn]!.type, ChessPieceType.queen);

    game.undoMove();
    expect(game.paused, isFalse);
    await _settle(tester, game);
    _expectAtHome(game, pawn);
    expect(game.spriteMap[pawn]!.type, ChessPieceType.pawn);

    game.redoMove();
    game.cancelAIMove();
    expect(game.paused, isFalse);
    await _settle(tester, game);
    _expectAtHome(game, pawn);
    expect(game.spriteMap[pawn]!.type, ChessPieceType.queen);
  });

  testWidgets('board settings repaint a resting board', (tester) async {
    final game = await _mountBoard(tester);
    final model = game.appModel;
    final changes = <String, void Function()>{
      'theme': () => model.setTheme(1),
      'piece set': () => model.setPieceTheme(1),
      'hints': () => model.setShowHints(!model.showHints),
      'contrast': () => unawaited(model.setHighContrastBoardCues(true)),
      'reduced motion': () => game.setReducedMotion(true),
    };
    for (final MapEntry(key: name, value: change) in changes.entries) {
      await _settle(tester, game);
      change();
      await tester.idle();
      expect(game.paused, isFalse, reason: name);
    }
    await _settle(tester, game);
  });

  testWidgets('a failed AI search still answers and keeps the match', (
    tester,
  ) async {
    final original = ChessGame.aiSearch;
    ChessGame.aiSearch = _brokenSearch;
    addTearDown(() => ChessGame.aiSearch = original);
    final store = _MemoryStore();
    final history = _MemoryHistory();
    final game = await _mountBoard(
      tester,
      // Once White's king steps away, Black should simply take the queen.
      fen: '4k3/8/8/3q4/8/8/8/3QK3 w - - 0 1',
      store: store,
      history: history,
    );
    final model = game.appModel;
    await _tap(tester, game, 60);
    await _tap(tester, game, 53);
    expect(model.isAIsTurn, isTrue);

    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (game.board.moveCount == 1 && DateTime.now().isBefore(deadline)) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(_frame);
    }

    expect(game.board.moveStack.last.move, moveFromUci('d5d1'));
    expect(model.gameOver, isFalse);
    expect(model.isAIsTurn, isFalse);
    expect(history.games, isEmpty);
    await model.saveInProgressGame();
    expect(store.saved!.moves, hasLength(2));
    await _settle(tester, game);
  });
}

Move? _brokenSearch(Map args) => throw StateError('no memory');

/// Starts a two-player match, or a match against the AI when [fen] is given.
Future<ChessGame> _mountBoard(
  WidgetTester tester, {
  String? fen,
  InProgressGameStore? store,
  GameHistoryStore? history,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'soundEnabled': false});
  await tester.runAsync(
    () => Flame.images.loadAll([
      for (final color in ['white', 'black'])
        for (final piece in ChessPieceType.values)
          if (piece != ChessPieceType.promotion)
            'pieces/classic/${piece.name}_$color.png',
    ]),
  );
  final model = AppModel(
    inProgressGameStore: store,
    gameHistoryStore: history,
  );
  addTearDown(model.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  model
    ..setPlayerCount(2)
    ..setTimeLimit(0);

  late BuildContext launchContext;
  await tester.pumpWidget(
    ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: CupertinoApp(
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
  if (fen == null) {
    model.newGame(launchContext, notify: false);
  } else {
    model.startFromPosition(launchContext, fen: fen, notify: false);
  }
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
  return game;
}

/// Pumps until the board pauses itself, which must not take long.
Future<void> _settle(WidgetTester tester, ChessGame game) async {
  for (var frame = 0; frame < 90 && !game.paused; frame++) {
    // Images decode outside the fake clock.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(_frame);
  }
  expect(game.paused, isTrue, reason: 'the board never came to rest');
  expect(game.spriteMap.values.any((sprite) => sprite.isMoving), isFalse);
}

void _expectAtHome(ChessGame game, ChessPiece piece) {
  final sprite = game.spriteMap[piece]!;
  expect(sprite.spriteX, getXFromTile(piece.tile, game.tileSize, game.appModel));
  expect(sprite.spriteY, getYFromTile(piece.tile, game.tileSize, game.appModel));
}

Offset _center(WidgetTester tester, ChessGame game, int tile) {
  final board = tester.getRect(_gameWidget);
  final half = game.tileSize / 2;
  final x = getXFromTile(tile, game.tileSize, game.appModel) + half;
  final y = getYFromTile(tile, game.tileSize, game.appModel) + half;
  return board.topLeft + Offset(x, y) * (board.width / game.width);
}

Future<void> _tap(WidgetTester tester, ChessGame game, int tile) async {
  await tester.tapAt(_center(tester, game, tile));
  await tester.pump(_frame);
}

class _MemoryStore implements InProgressGameStore {
  InProgressGame? saved;

  @override
  Future<InProgressGame?> load() async => saved;

  @override
  Future<void> save(InProgressGame game) async => saved = game;

  @override
  Future<void> clear() async => saved = null;
}

class _MemoryHistory implements GameHistoryStore {
  final games = <SavedGame>[];

  @override
  Future<void> deleteGame(String id) async {}

  @override
  Future<List<SavedGame>> loadGames() async => games;

  @override
  Future<void> saveGame(SavedGame game) async => games.add(game);
}
