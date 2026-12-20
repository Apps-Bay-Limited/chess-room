import 'package:chess_room/features/daily_puzzle/daily_puzzle.dart';
import 'package:chess_room/features/daily_puzzle/daily_puzzle_page.dart';
import 'package:chess_room/features/game_history/game_replay_page.dart';
import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/features/game_review/game_review_page.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/util/ads_manager.dart';
import 'package:chess_room/views/chess_view.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:chess_room/views/main_menu_view.dart';
import 'package:chess_room/views/settings_view.dart';
import 'package:chess_room/views/single_player_page.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'release_smoke_test.dart' as smoke;

Future<void> _capture(
  IntegrationTestWidgetsFlutterBinding binding,
  String name,
) async {
  // Allow the live test binding to finish painting tap feedback before the
  // native capture. Do not wait for settle while a Flame match is running.
  for (var i = 0; i < 8; i++) {
    await binding.pump(const Duration(milliseconds: 20));
  }
  const channel = MethodChannel('com.appsbay.chess_room/store_capture');
  final result = await channel.invokeMethod<Object?>('capture');
  final bytes = result is Uint8List
      ? result.toList(growable: false)
      : List<int>.from(result! as List);
  binding.reportData ??= <String, dynamic>{};
  binding.reportData!['screenshots'] ??= <dynamic>[];
  (binding.reportData!['screenshots'] as List<dynamic>).add({
    'screenshotName': name,
    'bytes': bytes,
  });
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('capture v1.9 feature screenshots', (tester) async {
    final previousAdsFlag = AdsManager.disableAllAdsForScreenshot;
    AdsManager.disableAllAdsForScreenshot = true;
    // Keep the real device's saved match, preferences and daily streak intact.
    SharedPreferences.setMockInitialValues({'soundEnabled': false});
    final prefs = await SharedPreferences.getInstance();
    final model = smoke.SmokeAppModel(smoke.SmokeGameStore(prefs));
    try {
      await Flame.images.loadAll([
        for (final color in ['white', 'black'])
          for (final piece in ChessPieceType.values)
            if (piece != ChessPieceType.promotion)
              'pieces/classic/${piece.name}_$color.png',
      ]);
      await model.initialization;
      await model.purchaseInitialization;
      model.themeName = 'AppsBay';
      model.pieceTheme = 'Classic';
      model.setPlayerCount(2);
      model.setTimeLimit(5);
      model.setTimeIncrement(3);
      await model.setShowBoardCoordinates(true);
      model.setShowMoveHistory(true);

      await tester.pumpWidget(
        _app(model, const MainMenuView(initializeServices: false)),
      );
      await tester.pumpAndSettle();
      await _capture(binding, '00-home');

      await tester.pumpWidget(
        _app(
          model,
          DailyPuzzlePage(
            puzzle: dailyPuzzles.firstWhere((p) => p.mateIn == 2),
            progressStore: smoke.SmokePuzzleStore(prefs),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _checkPositionBoard(tester);
      await _capture(binding, '00b-daily-puzzle');

      // 1. Setup screen with Fischer increment picker open.
      await tester.pumpWidget(_app(model, const SinglePlayerView()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('time-limit-picker-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('time-increment-3')));
      await tester.pumpAndSettle();
      await _capture(binding, '01-setup-increment-picker');
      await tester.tap(find.byKey(const ValueKey('time-limit-done-button')));
      await tester.pumpAndSettle();

      // 2. Active 2P match with Resign, Offer Draw, coordinates, and live move strip.
      late BuildContext launchContext;
      await tester.pumpWidget(
        _app(
          model,
          Builder(
            builder: (context) {
              launchContext = context;
              return const CupertinoPageScaffold(child: SizedBox.expand());
            },
          ),
        ),
      );
      await tester.pump();
      model.newGame(launchContext, notify: false);
      Navigator.of(launchContext).push<void>(
        CupertinoPageRoute(builder: (_) => ChessView(appModel: model)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final game = model.game!;
      for (final move in ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5', 'a7a6']) {
        await _playMove(tester, game, move);
      }
      await tester.pump(const Duration(milliseconds: 500));
      expect(game.board.moveStack, hasLength(6));
      await _capture(binding, '02-active-match-controls-and-moves');

      // 3. Draw by agreement confirmation -> finished match state.
      await tester.tap(find.byKey(const ValueKey('offer-draw-button')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('confirm-draw-button')));
      await tester.pump(const Duration(milliseconds: 600));
      await _capture(binding, '03-match-draw-agreement-result');

      // 4. Upgraded Game Review with Accuracy summary & SAN notation.
      final reviewRecords = List<MoveReviewRecord>.of(model.moveReviewRecords);
      final deepRaw = analyzeGameReviewRecords(
        reviewRecords.map((r) => r.toJson()).toList(),
      );
      final deepRecords = deepRaw.map(MoveReviewRecord.fromJson).toList();
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pumpWidget(
        _app(
          model,
          GameReviewPage(
            records: deepRecords,
            pieceTheme: model.pieceTheme,
            moves: const ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5', 'a7a6'],
            reviewPlayer: Player.player1,
            enableDeepAnalysis: false,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await _checkPositionBoard(tester);
      await _capture(binding, '04-game-review-accuracy-san');
      await tester.ensureVisible(
        find.byKey(const ValueKey('review-next-move')),
      );
      await tester.pump(const Duration(milliseconds: 350));
      await _capture(binding, '04b-game-review-san-comparison');

      // 5. Upgraded Game Replay with SAN move strip & transport controls.
      final sampleSaved = SavedGame(
        id: 'v19-replay-sample',
        playedAt: DateTime(2026, 12, 13, 18, 0),
        result: SavedGameResult.whiteWin,
        pgn: '1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Ba4 Nf6 5. O-O *',
        initialFen: standardStartingFen,
        moves: const [
          'e2e4',
          'e7e5',
          'g1f3',
          'b8c6',
          'f1b5',
          'a7a6',
          'b5a4',
          'g8f6',
          'e1h1',
        ],
        reviews: deepRecords,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pumpWidget(
        _app(model, GameReplayPage(game: sampleSaved, pieceTheme: 'Classic')),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final lastBtn = find.byKey(const ValueKey('replay-last'));
      await tester.ensureVisible(lastBtn);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(lastBtn);
      await tester.pump(const Duration(milliseconds: 400));
      await _checkPositionBoard(tester);
      await _capture(binding, '05-game-replay-autoplay-strip');

      // 6. Settings with persisted Board Coordinates & Move List toggles.
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pumpWidget(_app(model, SettingsView(appModel: model)));
      await tester.pump(const Duration(milliseconds: 500));
      await _capture(binding, '06-settings-new-toggles');

      // 7. 1-Player vs AI match layout (White · Medium clock + 4-icon toolbar).
      model.setPlayerCount(1);
      model.setAIDifficulty(3);
      model.setPlayerSide(Player.player1);
      model.setTimeLimit(5);
      model.setTimeIncrement(3);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pumpWidget(
        _app(
          model,
          Builder(
            builder: (context) {
              launchContext = context;
              return const CupertinoPageScaffold(child: SizedBox.expand());
            },
          ),
        ),
      );
      await tester.pump();
      model.startFromPosition(
        launchContext,
        fen: 'r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 1',
        notify: false,
      );
      await tester.pumpWidget(_app(model, ChessView(appModel: model)));
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      await _capture(binding, '07-one-player-ai-match');

      // 8. Arabic RTL verification (Game Review + Sparkline + LTR SAN notation).
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pumpWidget(
        _app(
          model,
          GameReviewPage(
            records: deepRecords,
            pieceTheme: model.pieceTheme,
            moves: const ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5', 'a7a6'],
            reviewPlayer: Player.player1,
            enableDeepAnalysis: false,
          ),
          locale: const Locale('ar'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await _capture(binding, '08-arabic-rtl-review');
    } finally {
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      AdsManager.disableAllAdsForScreenshot = previousAdsFlag;
    }
  });
}

Future<void> _checkPositionBoard(WidgetTester tester) async {
  // Flutter's Image.asset decode can finish after pumpAndSettle, especially
  // on the first puzzle. Flame's separate image cache does not cover it.
  final position = find.byType(PositionBoard);
  final count = tester
      .widget<PositionBoard>(position)
      .board
      .tiles
      .whereType<ChessPiece>()
      .length;
  final pieces = find.descendant(
    of: position,
    matching: find.byWidgetPredicate((w) => w is RawImage && w.image != null),
  );
  expect(count, greaterThan(0));
  for (var i = 0; i < 100 && pieces.evaluate().length < count; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(pieces, findsNWidgets(count), reason: 'All pieces must be visible');
  final view = tester.view;
  if (view.physicalSize.width <= view.physicalSize.height) return;
  final safe = EdgeInsets.fromViewPadding(
    view.padding,
    view.devicePixelRatio,
  ).deflateRect(Offset.zero & (view.physicalSize / view.devicePixelRatio));
  final board = tester.getRect(position);
  expect(safe.inflate(.5).contains(board.topLeft), isTrue);
  expect(safe.inflate(.5).contains(board.bottomRight), isTrue);
}

Widget _app(AppModel model, Widget home, {Locale locale = const Locale('en')}) {
  return ChangeNotifierProvider<AppModel>.value(
    value: model,
    child: CupertinoApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.delegate.supportedLocales,
      home: home,
    ),
  );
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
    await tester.pump(const Duration(milliseconds: 60));
  }
  await tester.pump(const Duration(milliseconds: 280));
}
