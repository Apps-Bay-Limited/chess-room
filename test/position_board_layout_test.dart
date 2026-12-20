import 'package:chess_room/features/daily_puzzle/daily_puzzle.dart';
import 'package:chess_room/features/daily_puzzle/daily_puzzle_page.dart';
import 'package:chess_room/features/game_history/game_replay_page.dart';
import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/features/game_review/game_review_page.dart';
import 'package:chess_room/features/game_review/turning_point_page.dart';
import 'package:chess_room/features/opening_trainer/opening_course.dart';
import 'package:chess_room/features/opening_trainer/opening_trainer_page.dart';
import 'package:chess_room/features/puzzle_library/puzzle_library_page.dart';
import 'package:chess_room/features/puzzle_library/themed_puzzle.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:chess_room/views/components/shared/position_board_layout.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _insets = EdgeInsets.fromLTRB(32, 16, 16, 18);
final _board = find.byType(PositionBoard);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('resizing an opening keeps the hint, selected piece and line', (
    tester,
  ) async {
    await _mount(
      tester,
      OpeningSessionPage(
        course: openingCourses.first,
        progressStore: SharedPreferencesOpeningProgressStore(),
      ),
      size: const Size(390, 844),
    );
    final hint = find.byKey(const ValueKey('opening-hint'));
    expect(
      tester.getBottomLeft(_board).dy,
      lessThan(tester.getTopLeft(hint).dy),
    );
    await tester.tap(hint);
    await tester.pumpAndSettle();
    await _tap(tester, 'e2');
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    _expectFullBoard(tester);
    expect(tester.getTopRight(_board).dx, lessThan(tester.getTopLeft(hint).dx));
    expect(
      tester.widget<PositionBoard>(_board).selectedTile,
      squareFromName('e2'),
    );
    expect(
      tester.widget<PositionBoard>(_board).suggestion,
      moveFromUci('e2e4'),
    );
    await _tap(tester, 'e4');
    tester.view.physicalSize = const Size(320, 680);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('opening-board-1')), findsOneWidget);
    expect(tester.widget<PositionBoard>(_board).board.moveStack, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short split window can reveal every rank at once', (
    tester,
  ) async {
    await _mount(
      tester,
      DailyPuzzlePage(puzzle: dailyPuzzles.first),
      size: const Size(500, 350),
    );
    await tester.ensureVisible(_board);
    await tester.pumpAndSettle();
    _expectFullBoard(tester);
    final hint = find.byKey(const ValueKey('daily-puzzle-hint'));
    await tester.ensureVisible(hint);
    await tester.pumpAndSettle();
    await tester.tap(hint);
    await tester.pumpAndSettle();
    final highlights = tester.widget<PositionBoard>(_board).highlightedTiles;
    expect(highlights, isNotEmpty);
    tester.view.physicalSize = const Size(940, 540);
    await tester.pumpAndSettle();
    _expectFullBoard(tester);
    expect(tester.widget<PositionBoard>(_board).highlightedTiles, highlights);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'RTL practice and review controls scroll independently of the board',
    (tester) async {
      final records = [
        MoveReviewRecord(
          moveIndex: 0,
          player: Player.player1,
          playedMove: moveFromUci('e2e4'),
          bestMove: moveFromUci('d2d4'),
          evaluationLoss: 200,
          positionBeforeFen: standardStartingFen,
        ),
        MoveReviewRecord(
          moveIndex: 1,
          player: Player.player2,
          playedMove: moveFromUci('e7e5'),
          bestMove: moveFromUci('c7c5'),
          evaluationLoss: 0,
          positionBeforeFen:
              'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1',
        ),
      ];
      for (final (page, action) in [
        (DailyPuzzlePage(puzzle: dailyPuzzles.first), 'daily-puzzle-hint'),
        (
          PuzzleSessionPage(
            theme: PuzzleTheme.fork,
            progressStore: SharedPreferencesPuzzleLibraryProgressStore(),
          ),
          'library-puzzle-hint',
        ),
        (GameReviewPage(records: records), 'review-next-move'),
        (
          TurningPointPage(
            record: records.first,
            createPosition: () => chessPositionFromFen(standardStartingFen),
            pieceTheme: 'Classic',
          ),
          'turning-point-retry',
        ),
        (
          GameReplayPage(game: SavedGame.fromPgn('1. e4 e5 2. Nf3 Nc6 *')),
          'replay-next',
        ),
      ]) {
        await _mount(tester, page, locale: const Locale('ar'), scale: 2);
        _expectFullBoard(tester);
        final boardRect = tester.getRect(_board);
        if (page is TurningPointPage) {
          await _tap(tester, 'e2');
          await _tap(tester, 'e4');
        }
        final button = find.byKey(ValueKey(action));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(
          tester.getTopRight(button).dx,
          lessThan(boardRect.left),
          reason: action,
        );
        expect(tester.getRect(_board), boardRect, reason: action);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: action);
        expect(tester.getRect(_board), boardRect, reason: action);
        if (page is GameReviewPage || page is GameReplayPage) {
          tester.view.physicalSize = const Size(360, 740);
          await tester.pumpAndSettle();
          final position = tester.widget<PositionBoard>(_board);
          if (page is GameReviewPage) {
            expect(position.flipped, isTrue);
          } else {
            expect(position.board.moveStack, hasLength(1));
          }
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
}

Future<void> _mount(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(640, 360),
  Locale locale = const Locale('en'),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    CupertinoApp(
      locale: locale,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.delegate.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          padding: _insets,
          viewPadding: _insets,
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

void _expectFullBoard(WidgetTester tester) {
  final bounds = tester.getRect(find.byType(PositionBoardLayout));
  final rect = tester.getRect(_board);
  expect(bounds.intersect(rect), rect);
  expect(rect.width, rect.height);
  expect(rect.width, greaterThan(200));
  expect(rect.left, greaterThanOrEqualTo(_insets.left));
  expect(
    rect.right,
    lessThanOrEqualTo(tester.view.physicalSize.width - _insets.right),
  );
}

Future<void> _tap(WidgetTester tester, String square) async {
  final tile = squareFromName(square);
  await tester.tap(find.byKey(ValueKey('position-tile-$tile')));
  await tester.pumpAndSettle();
}
