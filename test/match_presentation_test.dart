import 'dart:async';
import 'dart:io';

import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/chess_piece_sprite.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/in_progress_game.dart';
import 'package:chess_room/views/chess_view.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls/match_material.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls/timer_widget.dart';
import 'package:chess_room/views/components/chess_view/game_tip_button.dart';
import 'package:chess_room/views/components/chess_view/match_result_panel.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _frame = Duration(milliseconds: 16);
final _board = find.byType(GameWidget<ChessGame>);
final _panel = find.byType(MatchResultPanel);
final _rematch = find.byKey(const ValueKey('rematch-button'));

/// A short game with captures and a check that ends in a smothered mate.
const _smotheredMate = [
  'e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'c6d4', 'f3e5', 'd8g5', //
  'e5f7', 'g5g2', 'h1f1', 'g2e4', 'c4e2', 'd4f3',
];

void main() {
  const layouts = {
    'a small phone': (Size(375, 667), Locale('en'), 1.0, 5),
    'a phone': (Size(390, 844), Locale('en'), 1.0, 5),
    'an untimed match in Chinese': (Size(390, 844), Locale('zh'), 1.0, 0),
    'a narrow phone in Spanish': (Size(360, 640), Locale('es'), 1.35, 5),
    'large Arabic text': (Size(320, 820), Locale('ar'), 2.0, 5),
    'a phone on its side': (Size(844, 390), Locale('en'), 1.0, 5),
    'a tablet in French': (Size(1024, 1366), Locale('fr'), 1.0, 5),
  };
  for (final MapEntry(key: name, value: layout) in layouts.entries) {
    testWidgets('the board never moves during a match on $name', (
      tester,
    ) async {
      final (size, locale, textScale, minutes) = layout;
      final game = await _mountMatch(
        tester,
        size: size,
        locale: locale,
        textScale: textScale,
        minutes: minutes,
      );
      final home = tester.getRect(_board);
      Future<void> pumpAndCheck(int frames, String step) async {
        for (var frame = 0; frame < frames; frame++) {
          await tester.pump(const Duration(milliseconds: 32));
          expect(tester.getRect(_board), home, reason: '$step, frame $frame');
        }
      }

      for (final uci in _smotheredMate.take(12)) {
        await _play(tester, game, uci);
        await pumpAndCheck(6, uci);
      }
      expect(game.currentCheckedPlayer, Player.player1);
      game.undoMove();
      await pumpAndCheck(8, 'undo');
      game.redoMove();
      await pumpAndCheck(8, 'redo');
      for (final uci in _smotheredMate.skip(12)) {
        await _play(tester, game, uci);
        await pumpAndCheck(6, uci);
      }
      expect(game.appModel.gameOver, isTrue);
      await pumpAndCheck(30, 'result');

      final panel = tester.getRect(_panel);
      expect(panel.overlaps(home), isFalse);
      expect((Offset.zero & size).contains(panel.topLeft), isTrue);
      expect((Offset.zero & size).contains(panel.bottomRight), isTrue);
      expect(_rematch.hitTestable(), findsOneWidget);

      await tester.tap(_rematch);
      await pumpAndCheck(20, 'rematch');
      expect(game.appModel.gameOver, isFalse);
      expect(_panel, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the first capture waits until the clock has made room', (
    tester,
  ) async {
    final game = await _mountMatch(tester, minutes: 5);
    for (final uci in ['e2e4', 'd7d5']) {
      await _play(tester, game, uci);
      await _settle(tester);
    }
    final card = find.byType(TimerWidget).first;
    final time = find.descendant(of: card, matching: find.textContaining(':'));
    final captures = find.descendant(
      of: card,
      matching: find.byType(CapturedMaterial),
    );
    final clock = tester.getRect(time);
    await _play(tester, game, 'e4d5');
    double opacity() => tester
        .widgetList<FadeTransition>(
          find.ancestor(of: captures, matching: find.byType(FadeTransition)),
        )
        .fold(1, (value, fade) => value * fade.opacity.value);
    for (var frame = 0; frame < 20; frame++) {
      if (opacity() > 0) {
        expect(
          tester.getRect(time).bottom,
          lessThanOrEqualTo(tester.getRect(captures).top),
          reason: 'frame $frame',
        );
      }
      await tester.pump(_frame);
    }
    expect(opacity(), 1);
    expect(tester.getRect(time).top, lessThan(clock.top));
  });

  testWidgets('a check is announced once the checking piece has landed', (
    tester,
  ) async {
    final game = await _mountMatch(tester);
    for (final uci in ['e2e4', 'd7d6']) {
      await _play(tester, game, uci);
      await _settle(tester);
    }
    final bishop = _spriteAt(game, 'f1');
    final warning = find.text(S.current.Black_In_Check);
    await _play(tester, game, 'f1b5');
    // The rules know at once, and so does a screen reader.
    expect(game.currentCheckedPlayer, Player.player2);
    var frames = 0;
    for (; bishop.isMoving; frames++) {
      expect(warning, findsNothing);
      expect(game.cue.value.checkedPlayer, isNull);
      await tester.pump(_frame);
    }
    expect(frames, greaterThan(5));
    await tester.pump(_frame);
    expect(warning, findsOneWidget);
    expect(game.cue.value.checkedPlayer, Player.player2);

    await _play(tester, game, 'c7c6');
    await tester.pump(_frame);
    expect(warning, findsNothing);
  });

  testWidgets('the AI answers after the move has landed, without a flash', (
    tester,
  ) async {
    _replaceSearch(_instantReply);
    final game = await _mountMatch(tester, players: 1);
    final model = game.appModel;
    final pawn = _spriteAt(game, 'e2');
    final thinking = find.text(S.current.AI_is_thinking);
    await _play(tester, game, 'e2e4');
    expect(model.isAIsTurn, isTrue);
    // The answer is ready before the pawn has moved at all.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );

    var flight = Duration.zero;
    while (pawn.isMoving) {
      await tester.pump(_frame);
      flight += _frame;
      expect(game.board.moveCount, 1);
      expect(thinking, findsNothing);
    }
    expect(flight.inMilliseconds, inInclusiveRange(100, 200));
    var pause = Duration.zero;
    while (game.board.moveCount == 1 && pause < const Duration(seconds: 1)) {
      await tester.pump(_frame);
      pause += _frame;
      expect(thinking, findsNothing);
      expect(find.text(S.current.Your_Turn), findsOneWidget);
    }
    expect(pause.inMilliseconds, inInclusiveRange(220, 300));
    await _settle(tester);
    expect(thinking, findsNothing);
  });

  testWidgets('a longer search is announced after a short while', (
    tester,
  ) async {
    _replaceSearch(_slowReply);
    final game = await _mountMatch(tester, players: 1);
    final thinking = find.text(S.current.AI_is_thinking);
    await _play(tester, game, 'e2e4');
    var waited = Duration.zero;
    while (thinking.evaluate().isEmpty && waited < const Duration(seconds: 2)) {
      await tester.pump(_frame);
      waited += _frame;
    }
    expect(waited.inMilliseconds, inInclusiveRange(700, 820));
    expect(find.byType(CupertinoActivityIndicator), findsOneWidget);

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 900)),
    );
    await _settle(tester);
    expect(game.board.moveCount, 2);
    expect(thinking, findsNothing);
  });

  testWidgets('undo and redo against the AI show one move after the other', (
    tester,
  ) async {
    final game = await _mountMatch(
      tester,
      players: 1,
      moves: ['e2e4', 'd7d5', 'e4d5', 'd8d5'],
    );
    final pawn = game.board.moveStack[2].movedPiece;
    final queen = game.board.moveStack[3].movedPiece;
    final pawnSprite = game.spriteMap[pawn]!;
    final queenSprite = game.spriteMap[queen]!;
    bool inTheAir(ChessPieceSprite sprite) =>
        sprite.isMoving && sprite.isElevated;
    double column(ChessPieceSprite sprite) => sprite.spriteX / game.tileSize;

    game.undoTwoMoves();
    // The position is final at once. Only the pieces take their time.
    expect(game.board.tiles[squareFromName('e4')], same(pawn));
    expect(game.board.tiles[squareFromName('d8')], same(queen));
    final order = <String>[];
    void note() {
      final moving = [
        if (inTheAir(queenSprite)) 'queen',
        if (inTheAir(pawnSprite)) 'pawn',
      ];
      expect(moving.length, lessThan(2), reason: 'both in the air');
      if (moving.isNotEmpty && order.lastOrNull != moving.single) {
        order.add(moving.single);
      }
    }

    var opacity = 0.0;
    for (var frame = 0; frame < 40; frame++) {
      await tester.pump(_frame);
      note();
      if (inTheAir(queenSprite)) {
        // The pawn comes back where it was taken, and only then steps back.
        expect(column(pawnSprite), closeTo(3, 0.01));
        expect(pawnSprite.opacity, greaterThanOrEqualTo(opacity));
        opacity = pawnSprite.opacity;
      }
    }
    expect(order, ['queen', 'pawn']);
    expect(pawnSprite.opacity, 1);
    expect(column(pawnSprite), closeTo(4, 0.01));

    order.clear();
    game.redoTwoMoves();
    for (var frame = 0; frame < 40; frame++) {
      await tester.pump(_frame);
      note();
    }
    expect(order, ['pawn', 'queen']);
    expect(game.board.tiles[squareFromName('d5')], same(queen));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a move made during the playback takes over', (tester) async {
    final game = await _mountMatch(
      tester,
      players: 1,
      moves: ['e2e4', 'e7e5', 'g1f3', 'b8c6'],
    );
    _replaceSearch(_knightReply);
    final knight = _spriteAt(game, 'f3');
    game.undoTwoMoves();
    await tester.pump(_frame);
    expect(knight.isMoving, isTrue);
    await _play(tester, game, 'g1h3');
    await _pump(tester, 20);
    expect(knight.isMoving, isFalse);
    expect(Offset(knight.spriteX, knight.spriteY), _corner(game, 'h3'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await _settle(tester);
    expect(game.latestMove, moveFromUci('b8c6'));
  });

  testWidgets('the ending unfolds in order: landing, reason, result', (
    tester,
  ) async {
    final game = await _mountMatch(tester, minutes: 5);
    for (final uci in ['f2f3', 'e7e5', 'g2g4']) {
      await _play(tester, game, uci);
      await _settle(tester);
    }
    final queen = _spriteAt(game, 'd8');
    final reason = find.text(S.current.Theme_Checkmate);
    await _play(tester, game, 'd8h4');
    expect(game.appModel.gameOver, isTrue);
    while (queen.isMoving) {
      expect(find.text(S.current.Blacks_Turn), findsOneWidget);
      expect(reason, findsNothing);
      expect(_panel, findsNothing);
      await tester.pump(_frame);
    }
    await tester.pump(_frame);
    expect(reason, findsOneWidget);
    expect(_panel, findsNothing);
    // The controls keep their place. Only their actions are gone.
    expect(tester.widget<GameTipButton>(_tipButton).onTap, isNull);
    // The score waits as well.
    expect(find.text('0–1'), findsNothing);

    var hold = Duration.zero;
    while (_panel.evaluate().isEmpty && hold < const Duration(seconds: 1)) {
      await tester.pump(_frame);
      hold += _frame;
    }
    expect(hold.inMilliseconds, inInclusiveRange(250, 340));
    await _settle(tester);
    expect(_inPanel(S.current.Black_Wins), findsOneWidget);
    expect(_inPanel(S.current.Theme_Checkmate), findsOneWidget);
    expect(find.text('0–1'), findsOneWidget);
    expect(find.text(S.current.Move_Count(2)), findsWidgets);
    expect(_tipButton, findsNothing);
  });

  testWidgets('a stalemate is held like a checkmate, a resignation is not', (
    tester,
  ) async {
    final game = await _mountMatch(
      tester,
      fen: '7k/8/5KQ1/8/8/8/8/8 w - - 0 1',
    );
    // Stepping to f7 leaves the king no square and no check.
    await _play(tester, game, 'f6f7');
    expect(game.appModel.stalemate, isTrue);
    expect(_panel, findsNothing);
    await _pump(tester, 45);
    expect(_inPanel('Draw'), findsOneWidget);
    expect(_inPanel('Stalemate'), findsOneWidget);

    await tester.tap(find.byTooltip(S.current.Undo_Move));
    await _settle(tester);
    expect(game.appModel.gameOver, isFalse);
    expect(_panel, findsNothing);

    game.appModel.resign();
    await tester.pump();
    expect(_inPanel('Black wins'), findsOneWidget);
    expect(_inPanel('White resigned'), findsOneWidget);
    await _settle(tester);
  });

  testWidgets('scrolling down does not hide the result', (tester) async {
    final game = await _mountMatch(tester, size: const Size(375, 560));
    for (final uci in ['f2f3', 'e7e5', 'g2g4']) {
      await _play(tester, game, uci);
      await _settle(tester);
    }
    await _play(tester, game, 'd8h4');
    final position = tester
        .state<ScrollableState>(
          find.ancestor(of: _board, matching: find.byType(Scrollable)),
        )
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    expect(position.pixels, greaterThan(0));
    await _pump(tester, 60);
    expect(position.pixels, 0);
    expect(_rematch.hitTestable(), findsOneWidget);
  });
}

final _tipButton = find.byKey(const ValueKey('game-tip-button'));

Finder _inPanel(String text) =>
    find.descendant(of: _panel, matching: find.text(text));

Offset _corner(ChessGame game, String name) {
  final tile = squareFromName(name);
  return Offset(tile % 8, (tile ~/ 8).toDouble()) * game.tileSize;
}

ChessPieceSprite _spriteAt(ChessGame game, String square) =>
    game.spriteMap[game.board.tiles[squareFromName(square)]!]!;

void _replaceSearch(Move? Function(Map) search) {
  final original = ChessGame.aiSearch;
  ChessGame.aiSearch = search;
  addTearDown(() => ChessGame.aiSearch = original);
}

Move? _instantReply(Map _) => moveFromUci('e7e5');

Move? _knightReply(Map _) => moveFromUci('b8c6');

/// Runs in its own isolate, so it can simply sleep.
Move? _slowReply(Map _) {
  sleep(const Duration(milliseconds: 500));
  return moveFromUci('e7e5');
}

Future<void> _play(WidgetTester tester, ChessGame game, String uci) async {
  final move = moveFromUci(uci);
  final before = game.board.moveCount;
  for (final tile in [move.from, move.to]) {
    game.tapSquareAt(Offset(tile % 8 + 0.5, tile ~/ 8 + 0.5) * game.tileSize);
  }
  await tester.pump();
  expect(game.board.moveCount, before + 1, reason: uci);
}

Future<void> _pump(WidgetTester tester, int frames) async {
  for (var frame = 0; frame < frames; frame++) {
    await tester.pump(_frame);
  }
}

Future<void> _settle(WidgetTester tester) => _pump(tester, 40);

Future<ChessGame> _mountMatch(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
  int minutes = 0,
  int players = 2,
  String? fen,
  List<String>? moves,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
    inProgressGameStore: _MemoryStore(
      moves == null
          ? null
          : InProgressGame(
              playerCount: players,
              aiDifficulty: 1,
              selectedSide: Player.player1,
              playerSide: Player.player1,
              timeLimit: 0,
              turn: Player.player1,
              whiteTimeMs: 0,
              blackTimeMs: 0,
              moves: moves.map(moveFromUci).toList(),
              redoMoves: const [],
              reviews: const [],
            ),
    ),
  );
  addTearDown(model.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  model
    ..setPlayerCount(players)
    ..setPlayerSide(Player.player1)
    ..setTimeLimit(minutes);

  late BuildContext launchContext;
  await tester.pumpWidget(
    ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: CupertinoApp(
        locale: locale,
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
  if (moves != null) {
    expect(await model.resumeGame(launchContext), isTrue);
  } else if (fen != null) {
    model.startFromPosition(launchContext, fen: fen, notify: false);
    model.setPlayerCount(players);
  } else {
    model.newGame(launchContext, notify: false);
  }
  unawaited(
    Navigator.of(launchContext).push<void>(
      CupertinoPageRoute(builder: (_) => ChessView(appModel: model)),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  final game = model.game!;
  for (var frame = 0; frame < 20 && !game.isAttached; frame++) {
    await tester.pump(_frame);
  }
  expect(game.isAttached, isTrue);
  return game;
}

class _MemoryStore implements InProgressGameStore {
  InProgressGame? saved;

  _MemoryStore(this.saved);

  @override
  Future<InProgressGame?> load() async => saved;

  @override
  Future<void> save(InProgressGame game) async => saved = game;

  @override
  Future<void> clear() async => saved = null;
}
