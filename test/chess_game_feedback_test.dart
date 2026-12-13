import 'dart:async';

import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/ui_sound_player.dart';
import 'package:chess_room/views/chess_view.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _gameWidget = find.byWidgetPredicate(
  (widget) => widget is GameWidget<ChessGame>,
);
const _frame = Duration(milliseconds: 16);

void main() {
  testWidgets(
    'castling highlights the landing square and accepts a fast reply',
    (tester) async {
      final sounds = _RecordingSoundPlayer();
      final game = await _mountBoard(tester, sounds: sounds);
      for (final move in ['e2e4', 'a7a6', 'g1f3', 'a6a5', 'f1e2', 'b7b6']) {
        await _playMove(tester, game, move);
      }
      await _finishGlides(tester);
      sounds.played.clear();

      final king = game.board.tiles[squareFromName('e1')]!;
      final rook = game.board.tiles[squareFromName('h1')]!;
      await _playMove(tester, game, 'e1h1');

      expect(game.latestMove, moveFromUci('e1g1'));
      expect(game.board.moveStack.last.move, moveFromUci('e1h1'));
      expect(game.board.tiles[squareFromName('g1')], same(king));
      expect(game.board.tiles[squareFromName('f1')], same(rook));
      expect(game.spriteMap[king]!.isMoving, isTrue);
      expect(sounds.played, isEmpty);

      await _playMove(tester, game, 'g8f6');

      expect(game.latestMove, moveFromUci('g8f6'));
      expect(
        game.board.tiles[squareFromName('f6')]?.type,
        ChessPieceType.knight,
      );
      expect(sounds.played, isEmpty);
      await _finishGlides(tester);
      expect(sounds.played, [UiSound.pieceCastle, UiSound.pieceMove]);
    },
  );

  testWidgets('en passant renders the victim on its own square until undo', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    for (final move in ['e2e4', 'a7a6', 'e4e5', 'd7d5']) {
      await _playMove(tester, game, move);
    }
    await _finishGlides(tester);

    final victimTile = squareFromName('d5');
    final victim = game.board.tiles[victimTile]!;
    final movingPawn = game.board.tiles[squareFromName('e5')]!;
    await _playMove(tester, game, 'e5d6');

    expect(game.board.tiles[victimTile], isNull);
    expect(game.board.tiles[squareFromName('d6')], same(movingPawn));
    expect(game.appModel.moveMetaList.last.took, isTrue);
    expect(game.spriteMap[movingPawn]!.isMoving, isTrue);
    expect(_spritePaintsOn(game, victim, victimTile), 1);

    game.undoMove();
    await tester.pump(_frame);

    expect(game.board.tiles[victimTile], same(victim));
    expect(game.board.tiles[squareFromName('e5')], same(movingPawn));
    expect(_spritePaintsOn(game, victim, victimTile), 1);
  });

  testWidgets('contrast separates quiet moves and en passant captures', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    for (final move in ['e2e4', 'a7a6', 'e4e5', 'd7d5']) {
      await _playMove(tester, game, move);
    }
    final source = _squareRect(game, squareFromName('e5')).center / game.width;
    final board = tester.getRect(_gameWidget);
    await tester.tapAt(
      board.topLeft + Offset(source.dx * board.width, source.dy * board.height),
    );
    await tester.pump();

    expect(_cueWidthsAt(game, 'e6'), isEmpty);
    expect(_cueWidthsAt(game, 'd6'), isEmpty);
    await game.appModel.setHighContrastBoardCues(true);
    await tester.pump();

    final quietMark = _cueWidthsAt(game, 'e6');
    final captureMark = _cueWidthsAt(game, 'd6');
    expect(quietMark, hasLength(2));
    expect(captureMark, hasLength(2));
    expect(captureMark.first, greaterThan(quietMark.first));

    game.appModel.setShowHints(false);
    await tester.pump();
    expect(game.validMoves, contains(squareFromName('d6')));
    expect(_cueWidthsAt(game, 'd6'), isEmpty);
  });

  testWidgets('RTL check status follows the board with legal-move hints off', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      final game = await _mountBoard(
        tester,
        locale: const Locale('ar'),
        viewport: const Size(320, 820),
        textScaler: const TextScaler.linear(2),
        showHints: false,
      );
      final warning = find.text('الأسود في كش');
      expect(warning, findsNothing);

      for (final move in ['e2e4', 'd7d6', 'f1b5']) {
        await _playMove(tester, game, move);
      }
      expect(warning, findsOneWidget);
      expect(Directionality.of(tester.element(warning)), TextDirection.rtl);
      expect(find.bySemanticsLabel('دور الأسود. الأسود في كش'), findsOneWidget);
      expect(_cueWidthsAt(game, 'e8'), isEmpty);
      await game.appModel.setHighContrastBoardCues(true);
      await tester.pump();
      expect(_cueWidthsAt(game, 'e8'), hasLength(2));

      await _playMove(tester, game, 'c7c6');
      expect(warning, findsNothing);

      game.undoMove();
      await tester.pump(_frame);
      expect(warning, findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  const reducedMotionSettings = {
    'Android': FakeAccessibilityFeatures(disableAnimations: true),
    'iOS': FakeAccessibilityFeatures(reduceMotion: true),
  };
  for (final setting in reducedMotionSettings.entries) {
    testWidgets('${setting.key} reduced motion snaps pieces without a fade', (
      tester,
    ) async {
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final game = await _mountBoard(tester);
      final pawn = game.board.tiles[squareFromName('e2')]!;
      final sprite = game.spriteMap[pawn]!;
      await _playMove(tester, game, 'e2e4');
      expect(sprite.isMoving, isTrue);

      tester.platformDispatcher.accessibilityFeaturesTestValue = setting.value;
      await tester.pump(_frame);

      expect(sprite.isMoving, isFalse);
      expect(sprite.spriteY, _squareRect(game, squareFromName('e4')).top);
      expect(sprite.isElevated, isFalse);

      final victimTile = squareFromName('d5');
      final victim = game.board.tiles[squareFromName('d7')]!;
      await _playMove(tester, game, 'd7d5');
      await _playMove(tester, game, 'e4d5');

      final destination = _squareRect(game, victimTile);
      expect(sprite.isMoving, isFalse);
      expect(sprite.spriteX, destination.left);
      expect(sprite.spriteY, destination.top);
      expect(_spritePaintsOn(game, victim, victimTile), 0);
    });
  }
}

Future<ChessGame> _mountBoard(
  WidgetTester tester, {
  UiSoundPlayer? sounds,
  Locale locale = const Locale('en'),
  Size viewport = const Size(430, 932),
  TextScaler textScaler = TextScaler.noScaling,
  bool showHints = true,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({
    'soundEnabled': sounds != null,
    'showHints': showHints,
  });
  await tester.runAsync(
    () => Flame.images.loadAll([
      for (final color in ['white', 'black'])
        for (final piece in ChessPieceType.values)
          if (piece != ChessPieceType.promotion)
            'pieces/classic/${piece.name}_$color.png',
    ]),
  );
  final model = AppModel(uiSoundPlayer: sounds);
  addTearDown(model.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  model.setPlayerCount(2);

  late BuildContext matchContext;
  await tester.pumpWidget(
    ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: CupertinoApp(
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: child!,
        ),
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.delegate.supportedLocales,
        home: Builder(
          builder: (context) {
            matchContext = context;
            return const CupertinoPageScaffold(child: SizedBox.expand());
          },
        ),
      ),
    ),
  );
  model.newGame(matchContext, notify: false);
  unawaited(
    Navigator.of(matchContext).push<void>(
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
  expect(_gameWidget, findsOneWidget);
  return game;
}

Future<void> _finishGlides(WidgetTester tester) async {
  for (var frame = 0; frame < 20; frame++) {
    await tester.pump(_frame);
  }
}

Future<void> _playMove(WidgetTester tester, ChessGame game, String uci) async {
  final move = moveFromUci(uci);
  final previousMoveCount = game.board.moveCount;
  for (final tile in [move.from, move.to]) {
    final board = tester.getRect(_gameWidget);
    final center = _squareRect(game, tile).center / game.width;
    await tester.tapAt(
      board.topLeft + Offset(center.dx * board.width, center.dy * board.height),
    );
    await tester.pump(_frame);
  }
  expect(game.board.moveCount, previousMoveCount + 1, reason: 'Playing $uci');
}

Rect _squareRect(ChessGame game, int tile) => Rect.fromLTWH(
  getXFromTile(tile, game.tileSize, game.appModel),
  getYFromTile(tile, game.tileSize, game.appModel),
  game.tileSize,
  game.tileSize,
);

List<double> _cueWidthsAt(ChessGame game, String square) {
  final canvas = TestRecordingCanvas();
  game.render(canvas);
  final tile = _squareRect(game, squareFromName(square));
  return canvas.invocations
      .where((recorded) => recorded.invocation.memberName == #drawPath)
      .map((recorded) {
        final path = recorded.invocation.positionalArguments.first as Path;
        return path.getBounds();
      })
      .where((bounds) => tile.contains(bounds.center))
      .map((bounds) => bounds.width)
      .toList();
}

int _spritePaintsOn(ChessGame game, ChessPiece piece, int tile) {
  final canvas = TestRecordingCanvas();
  game.render(canvas);
  final image = game.spriteMap[piece]!.sprite!.image;
  final square = _squareRect(game, tile);
  return canvas.invocations.where((recorded) {
    final call = recorded.invocation;
    return call.memberName == #drawImageRect &&
        identical(call.positionalArguments[0], image) &&
        square.contains((call.positionalArguments[2] as Rect).center);
  }).length;
}

class _RecordingSoundPlayer implements UiSoundPlayer {
  final played = <UiSound>[];

  @override
  void play(UiSound sound) => played.add(sound);

  @override
  void preload() {}

  @override
  void stop() {}

  @override
  Future<void> dispose() async {}
}
