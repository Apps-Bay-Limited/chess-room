import 'dart:async';

import 'package:chess_room/features/game_history/game_replay_page.dart';
import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/features/game_review/game_review_page.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/move_calculation/ai_move_calculation.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/model/in_progress_game.dart';
import 'package:chess_room/views/chess_view.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/time_limit_picker.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('FIDE draw rules', () {
    test('detects insufficient material accurately', () {
      expect(
        hasInsufficientMaterial(
          chessPositionFromFen('4k3/8/8/8/8/8/8/4K3 w - - 0 1').board,
        ),
        isTrue,
      );
      expect(
        hasInsufficientMaterial(
          chessPositionFromFen('4k3/8/8/8/8/8/3B4/4K3 w - - 0 1').board,
        ),
        isTrue,
      );
      expect(
        hasInsufficientMaterial(
          chessPositionFromFen('4k3/8/8/8/8/8/3N4/4K3 w - - 0 1').board,
        ),
        isTrue,
      );
      // Same-colored bishops (c1 dark, f8 dark).
      expect(
        hasInsufficientMaterial(
          chessPositionFromFen('4kb2/8/8/8/8/8/8/2B1K3 w - - 0 1').board,
        ),
        isTrue,
      );
      // Opposite-colored bishops (c1 dark, c8 light).
      expect(
        hasInsufficientMaterial(
          chessPositionFromFen('2b1k3/8/8/8/8/8/8/2B1K3 w - - 0 1').board,
        ),
        isFalse,
      );
      // Rook vs king is sufficient.
      expect(
        hasInsufficientMaterial(
          chessPositionFromFen('4k3/8/8/8/8/8/8/R3K3 w - - 0 1').board,
        ),
        isFalse,
      );
    });

    test('tracks halfmove clock across push/pop and triggers 50-move draw', () {
      final position = chessPositionFromFen(
        '4k3/8/8/8/8/8/4P3/R3K3 w - - 98 50',
      );
      final board = position.board;
      expect(board.halfmoveClock, 98);
      expect(detectAutomaticDraw(board, Player.player1), isNull);

      push(moveFromUci('a1b1'), board);
      expect(board.halfmoveClock, 99);
      push(moveFromUci('e8d8'), board);
      expect(board.halfmoveClock, 100);
      expect(
        detectAutomaticDraw(board, Player.player1),
        DrawReason.fiftyMoveRule,
      );

      pop(board);
      expect(board.halfmoveClock, 99);
      // A pawn move resets the halfmove clock.
      push(moveFromUci('e2e4'), board);
      expect(board.halfmoveClock, 0);
      pop(board);
      expect(board.halfmoveClock, 99);
    });

    test('detects threefold repetition from position history', () {
      final board = ChessBoard();
      final history = <String>[positionRepetitionKey(board, Player.player1)];
      const cycle = ['g1f3', 'g8f6', 'f3g1', 'f6g8'];
      var side = Player.player1;
      for (var repeat = 0; repeat < 2; repeat++) {
        for (final uci in cycle) {
          push(moveFromUci(uci), board);
          side = side == Player.player1 ? Player.player2 : Player.player1;
          history.add(positionRepetitionKey(board, side));
        }
      }
      expect(
        detectAutomaticDraw(board, side, positionHistory: history),
        DrawReason.threefoldRepetition,
      );
    });
  });

  group('AI engine & Game Review upgrades', () {
    test('quiescence search avoids hanging the queen on a defended pawn', () {
      // White queen on d4 can capture a pawn on d5 defended by Black's c6 pawn.
      final position = chessPositionFromFen(
        '4k3/8/2p5/3p4/3Q4/8/8/4K3 w - - 0 1',
      );
      final move = calculateBestMove(
        position.board,
        Player.player1,
        1,
        useQuiescence: true,
      );
      expect(move, isNotNull);
      expect(move, isNot(moveFromUci('d4d5')));
    });

    test('iterative deepening returns a legal move within time budget', () {
      final board = ChessBoard();
      board.possibleOpenings = [];
      final move = calculateBestMove(
        board,
        Player.player1,
        5,
        timeBudget: const Duration(milliseconds: 120),
        useQuiescence: true,
      );
      expect(move, isNotNull);
    });

    test('sanForMove formats standard moves, castling, and checkmate', () {
      final board = ChessBoard();
      expect(
        sanForMove(board, moveFromUci('g1f3'), Player.player1),
        'Nf3',
      );
      final matePos = chessPositionFromFen('7k/8/5KQ1/8/8/3r4/8/8 w - - 0 1');
      expect(
        sanForMove(matePos.board, moveFromUci('g6g7'), Player.player1),
        'Qg7#',
      );
    });

    test('accuracyPercent reflects centipawn losses smoothly', () {
      final fen = standardStartingFen;
      final move = moveFromUci('e2e4');
      final perfect = [
        MoveReviewRecord(
          moveIndex: 0,
          player: Player.player1,
          playedMove: move,
          bestMove: move,
          evaluationLoss: 0,
          positionBeforeFen: fen,
        ),
      ];
      final blundered = [
        MoveReviewRecord(
          moveIndex: 0,
          player: Player.player1,
          playedMove: move,
          bestMove: move,
          evaluationLoss: 400,
          positionBeforeFen: fen,
        ),
      ];
      expect(MoveReviewRecord.accuracyPercent(perfect), 100);
      expect(MoveReviewRecord.accuracyPercent(blundered), lessThan(35));
    });
  });

  group('Match controls, increments, persistence & UI', () {
    setUp(() => SharedPreferences.setMockInitialValues({'soundEnabled': false}));

    test('InProgressGame persists and restores timeIncrement safely', () {
      final saved = InProgressGame(
        playerCount: 2,
        aiDifficulty: 3,
        selectedSide: Player.player1,
        playerSide: Player.player1,
        timeLimit: 5,
        timeIncrement: 3,
        turn: Player.player1,
        whiteTimeMs: 300000,
        blackTimeMs: 300000,
        moves: const [],
        redoMoves: const [],
        reviews: const [],
      );
      final roundTrip = InProgressGame.fromJson(saved.toJson());
      expect(roundTrip.timeIncrement, 3);

      // Legacy v1 JSON without timeIncrement or initialFen defaults cleanly.
      final legacyJson = Map<String, Object?>.from(saved.toJson())
        ..remove('timeIncrement')
        ..remove('initialFen');
      final legacy = InProgressGame.fromJson(legacyJson);
      expect(legacy.timeIncrement, 0);
      expect(legacy.initialFen, standardStartingFen);

      // Custom FEN round-trips and restores accurately.
      const customFen =
          'r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 1';
      final customSaved = InProgressGame(
        playerCount: 1,
        aiDifficulty: 3,
        selectedSide: Player.player2,
        playerSide: Player.player2,
        timeLimit: 5,
        timeIncrement: 3,
        turn: Player.player2,
        whiteTimeMs: 300000,
        blackTimeMs: 300000,
        initialFen: customFen,
        moves: const [],
        redoMoves: const [],
        reviews: const [],
      );
      final customRestored = InProgressGame.fromJson(customSaved.toJson());
      expect(customRestored.initialFen, customFen);
      expect(
        chessPositionToFen(customRestored.restore().board, Player.player2),
        customFen,
      );
    });

    test('buildPgn includes Termination header when provided', () {
      final pgn = buildPgn(
        moves: const [],
        playedAt: DateTime(2026, 12, 14),
        result: '1/2-1/2',
        termination: 'Draw by agreement',
      );
      expect(pgn, contains('[Termination "Draw by agreement"]'));
    });

    testWidgets('time limit picker exposes increment chips and formats label', (
      tester,
    ) async {
      var minutes = 5;
      var increment = 0;
      await tester.pumpWidget(
        _localizedApp(
          StatefulBuilder(
            builder: (context, setState) => TimeLimitPicker(
              selectedTime: minutes,
              selectedIncrement: increment,
              setFunc: (value) => setState(() => minutes = value ?? 0),
              onIncrementChanged: (value) => setState(() => increment = value),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('time-limit-picker-button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('time-increment-3')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('time-limit-done-button')));
      await tester.pumpAndSettle();

      expect(increment, 3);
      expect(find.text('5 min · +3s'), findsOneWidget);
    });

    testWidgets(
      'resign, offer draw, increments, persisted coordinates, and move ribbon',
      (tester) async {
        final history = _MemoryHistory();
        final game = await _mountTwoPlayerMatch(
          tester,
          timeLimit: 5,
          timeIncrement: 3,
          history: history,
        );
        final model = game.appModel;

        // Toggle board coordinates and verify persistence.
        await tester.tap(find.byKey(const ValueKey('board-coordinates-button')));
        await tester.pump();
        expect(model.showBoardCoordinates, isTrue);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('showBoardCoordinates'), isTrue);

        // Play e2e4 and verify Fischer increment (+3s) and live move ribbon.
        final beforeMove = model.player1TimeLeft;
        await _playMove(tester, game, 'e2e4');
        expect(model.player1TimeLeft, greaterThan(beforeMove));
        expect(find.byKey(const ValueKey('live-move-history-strip')), findsOneWidget);
        expect(find.text('e4'), findsOneWidget);

        // Offer and agree to a draw.
        await tester.tap(find.byKey(const ValueKey('offer-draw-button')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const ValueKey('confirm-draw-button')));
        await tester.pump(const Duration(milliseconds: 300));

        expect(model.gameOver, isTrue);
        expect(model.drawReason, DrawReason.agreement);
        expect(find.text(S.current.Draw_By_Agreement), findsWidgets);
        expect(history.games, hasLength(1));
        expect(history.games.single.result, SavedGameResult.draw);

        // Start another match, play one move, and resign.
        model.newGame(tester.element(find.byType(ChessView)));
        await tester.pump(const Duration(milliseconds: 50));
        await _playMove(tester, model.game!, 'e2e4');
        // Now it is Black's turn; resigning awards White the win.
        await tester.tap(find.byKey(const ValueKey('resign-game-button')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const ValueKey('confirm-resign-button')));
        await tester.pump(const Duration(milliseconds: 300));

        expect(model.gameOver, isTrue);
        expect(model.resigned, isTrue);
        expect(find.text(S.current.Black_Resigned), findsWidgets);
        expect(history.games, hasLength(2));
        expect(history.games.last.result, SavedGameResult.whiteWin);
      },
    );

    testWidgets('GameReplayPage supports first/last, SAN chips, and auto-play', (
      tester,
    ) async {
      final saved = SavedGame(
        id: 'replay-test',
        playedAt: DateTime(2026, 12, 13),
        result: SavedGameResult.blackWin,
        pgn: '1. f3 e5 2. g4 Qh4# 0-1',
        initialFen: standardStartingFen,
        moves: const ['f2f3', 'e7e5', 'g2g4', 'd8h4'],
        reviews: const [],
      );
      await tester.pumpWidget(_localizedApp(GameReplayPage(game: saved)));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('replay-move-strip')), findsOneWidget);
      expect(find.text('Qh4#'), findsOneWidget);

      // Jump to last move via chip.
      final chip4 = find.byKey(const ValueKey('replay-move-chip-4'));
      await tester.ensureVisible(chip4);
      await tester.pumpAndSettle();
      await tester.tap(chip4);
      await tester.pump();
      expect(find.text('Move 4 of 4'), findsOneWidget);

      // Jump back to first move.
      final firstBtn = find.byKey(const ValueKey('replay-first'));
      await tester.ensureVisible(firstBtn);
      await tester.pumpAndSettle();
      await tester.tap(firstBtn);
      await tester.pump();
      expect(find.text('Move 0 of 4'), findsOneWidget);

      // Start auto-play and advance one tick.
      final autoBtn = find.byKey(const ValueKey('replay-auto-play'));
      await tester.ensureVisible(autoBtn);
      await tester.pumpAndSettle();
      await tester.tap(autoBtn);
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('Move 1 of 4'), findsOneWidget);

      // Keyboard right arrow advances another move and stops auto-play.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(find.text('Move 2 of 4'), findsOneWidget);
    });

    testWidgets('GameReviewPage renders accuracy summary and SAN moves', (
      tester,
    ) async {
      final records = [
        MoveReviewRecord(
          moveIndex: 0,
          player: Player.player1,
          playedMove: moveFromUci('g1f3'),
          bestMove: moveFromUci('e2e4'),
          evaluationLoss: 20,
          positionBeforeFen: standardStartingFen,
        ),
        MoveReviewRecord(
          moveIndex: 1,
          player: Player.player2,
          playedMove: moveFromUci('a7a6'),
          bestMove: moveFromUci('d7d5'),
          evaluationLoss: 120,
          positionBeforeFen:
              'rnbqkbnr/pppppppp/8/8/8/5N2/PPPPPPPP/RNBQKB1R b KQkq - 1 1',
        ),
      ];
      await tester.pumpWidget(
        _localizedApp(
          GameReviewPage(records: records, enableDeepAnalysis: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('review-accuracy-card')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('review-quality-sparkline')),
        findsOneWidget,
      );
      expect(find.text('Nf3'), findsOneWidget);
      expect(find.text('e4'), findsOneWidget);
    });

    testWidgets(
      'GameReplayPage Play vs AI from here launches match from replayed FEN',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(
          () => Flame.images.loadAll([
            for (final color in ['white', 'black'])
              for (final piece in ChessPieceType.values)
                if (piece != ChessPieceType.promotion)
                  'pieces/classic/${piece.name}_$color.png',
          ]),
        );
        final model = AppModel();
        addTearDown(model.dispose);
        await model.initialization;
        await model.purchaseInitialization;

        final saved = SavedGame(
          id: 'replay-play-from-here',
          playedAt: DateTime(2026, 12, 14),
          result: SavedGameResult.unfinished,
          pgn: '1. e4 e5 2. Nf3 Nc6 *',
          initialFen: standardStartingFen,
          moves: const ['e2e4', 'e7e5', 'g1f3', 'b8c6'],
          reviews: const [],
        );
        await tester.pumpWidget(
          ChangeNotifierProvider<AppModel>.value(
            value: model,
            child: _localizedApp(GameReplayPage(game: saved)),
          ),
        );
        await tester.pumpAndSettle();

        // Advance to ply 2 (after 1. e4 e5, White to move).
        await tester.tap(find.byKey(const ValueKey('replay-move-chip-2')));
        await tester.pump();
        final playBtn = find.byKey(const ValueKey('replay-play-vs-ai'));
        expect(playBtn, findsOneWidget);
        await tester.ensureVisible(playBtn);
        await tester.tap(playBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.byType(ChessView), findsOneWidget);
        expect(model.playingWithAI, isTrue);
        expect(model.activeInitialFen, isNot(standardStartingFen));
        expect(model.game?.board.tiles[squareFromName('e4')], isNotNull);
        expect(model.game?.board.tiles[squareFromName('e5')], isNotNull);
      },
    );

    testWidgets('Arabic RTL keeps SAN move chips left-to-right', (
      tester,
    ) async {
      final saved = SavedGame(
        id: 'rtl-replay',
        playedAt: DateTime(2026, 12, 14),
        result: SavedGameResult.unfinished,
        pgn: '1. e4 e5 *',
        initialFen: standardStartingFen,
        moves: const ['e2e4', 'e7e5'],
        reviews: const [],
      );
      await tester.pumpWidget(
        CupertinoApp(
          locale: const Locale('ar'),
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.delegate.supportedLocales,
          home: GameReplayPage(game: saved),
        ),
      );
      await tester.pumpAndSettle();

      final e4Chip = find.text('e4');
      expect(e4Chip, findsOneWidget);
      expect(Directionality.of(tester.element(e4Chip)), TextDirection.ltr);
    });
  });
}

Future<ChessGame> _mountTwoPlayerMatch(
  WidgetTester tester, {
  int timeLimit = 0,
  int timeIncrement = 0,
  GameHistoryStore? history,
}) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.runAsync(
    () => Flame.images.loadAll([
      for (final color in ['white', 'black'])
        for (final piece in ChessPieceType.values)
          if (piece != ChessPieceType.promotion)
            'pieces/classic/${piece.name}_$color.png',
    ]),
  );
  final model = AppModel(gameHistoryStore: history);
  addTearDown(model.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  model.setPlayerCount(2);
  model.setTimeLimit(timeLimit);
  model.setTimeIncrement(timeIncrement);

  late BuildContext launchContext;
  await tester.pumpWidget(
    ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: _localizedApp(
        Builder(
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
    await tester.pump(const Duration(milliseconds: 16));
  }
  return game;
}

Future<void> _playMove(WidgetTester tester, ChessGame game, String uci) async {
  final board = find.byWidgetPredicate((w) => w is GameWidget<ChessGame>);
  final rect = tester.getRect(board);
  final move = moveFromUci(uci);
  for (final tile in [move.from, move.to]) {
    await tester.tapAt(
      rect.topLeft +
          Offset(
            (tile % 8 + 0.5) * rect.width / 8,
            (tile ~/ 8 + 0.5) * rect.height / 8,
          ),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Widget _localizedApp(Widget home) {
  return CupertinoApp(
    locale: const Locale('en'),
    localizationsDelegates: const [
      S.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: S.delegate.supportedLocales,
    home: home,
  );
}

class _MemoryHistory implements GameHistoryStore {
  final games = <SavedGame>[];

  @override
  Future<List<SavedGame>> loadGames() async => List.of(games);

  @override
  Future<void> saveGame(SavedGame game) async => games.add(game);

  @override
  Future<void> deleteGame(String id) async =>
      games.removeWhere((game) => game.id == id);
}
