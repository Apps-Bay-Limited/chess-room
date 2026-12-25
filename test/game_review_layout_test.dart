import 'package:chess_room/features/game_review/game_review_page.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

final _board = find.byType(PositionBoard);
final _previous = find.byKey(const ValueKey('review-previous-move'));
final _next = find.byKey(const ValueKey('review-next-move'));

/// The texts about the move on the board.
final _card = find
    .ancestor(
      of: find.textContaining(RegExp(r'^Move \d+ of')),
      matching: find.byType(GameCard),
    )
    .first;

/// Every class of move, with texts of different lengths.
final _records = _review([
  ('e2e4', 'd2d4', 0),
  ('e7e5', 'c7c5', 60),
  ('g1f3', 'f1c4', 180),
  ('b8c6', 'g8f6', 900),
  ('f1c4', 'f1b5', 20),
  ('g8f6', 'f8c5', 75),
  ('d2d3', 'e1h1', 320),
  ('f8c5', 'd7d5', 0),
  ('e1h1', 'e1h1', 0),
  ('e8h8', 'd7d6', 130),
]);

void main() {
  for (final (screen, size) in const [
    ('a small phone', Size(375, 667)),
    ('a narrow phone', Size(360, 640)),
    ('a tall phone', Size(390, 844)),
    ('a phone on its side', Size(844, 390)),
    ('a tablet', Size(820, 1180)),
    ('a tablet on its side', Size(1024, 768)),
  ]) {
    testWidgets('the review opens on the whole board on $screen', (
      tester,
    ) async {
      await _mount(tester, GameReviewPage(records: _records), size: size);
      final page = Rect.fromLTRB(
        0,
        tester.getRect(find.byType(CupertinoNavigationBar)).bottom,
        size.width,
        size.height,
      );
      final board = tester.getRect(_board);
      final button = tester.getRect(_next);
      expect(page.expandToInclude(board), page);
      expect(page.expandToInclude(button), page);
      if (size.height > size.width) {
        expect(board.top - page.top, lessThanOrEqualTo(12));
        expect(button.top, inInclusiveRange(board.bottom, board.bottom + 40));
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final (layout, size) in const [
    ('below the board', Size(375, 667)),
    ('beside the board', Size(1024, 768)),
  ]) {
    testWidgets('texts $layout do not move it or the controls', (tester) async {
      await _mount(tester, GameReviewPage(records: _records), size: size);
      final board = tester.getRect(_board);
      final button = tester.getRect(_next);
      final heights = <double>{};
      for (var i = 1; i < 5; i++) {
        for (final control in [_next, find.text('Played').first]) {
          await tester.tap(control);
          await tester.pumpAndSettle();
          expect(tester.getRect(_board), board);
          expect(tester.getRect(_next), button);
          heights.add(tester.getSize(_card).height);
        }
      }
      expect(heights, hasLength(greaterThan(1)));
      expect(find.textContaining('Move 5 of 10'), findsOneWidget);
    });
  }

  testWidgets('an arrow marks the best move only', (tester) async {
    await _mount(tester, GameReviewPage(records: _records));
    PositionBoard board() => tester.widget(_board);
    expect(board().suggestion, moveFromUci('d2d4'));
    expect(board().highlightedTiles, _squares('d2', 'd4'));
    final best = board().highlightColor;

    await tester.tap(find.text('Played').first);
    await tester.pumpAndSettle();
    expect(board().suggestion, isNull);
    expect(board().highlightedTiles, _squares('e2', 'e4'));
    expect(board().highlightColor, isNot(best));

    // The next move opens on its best move again.
    await tester.tap(_next);
    await tester.pumpAndSettle();
    expect(board().suggestion, moveFromUci('c7c5'));
    expect(board().highlightColor, best);
  });

  testWidgets('castling points to where the king goes', (tester) async {
    await _mount(tester, GameReviewPage(records: _records));
    PositionBoard board() => tester.widget(_board);
    Future<void> show(int move) async {
      while (find.textContaining('Move $move of').evaluate().isEmpty) {
        await tester.tap(_next);
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    await show(7);
    expect(board().suggestion, moveFromUci('e1g1'));
    expect(board().highlightedTiles, _squares('e1', 'g1'));
    expect(find.text('O-O'), findsOneWidget);
    expect(find.text('e1 → g1'), findsOneWidget);

    await show(10);
    await tester.tap(find.text('Played').first);
    await tester.pumpAndSettle();
    expect(board().highlightedTiles, _squares('e8', 'g8'));
    expect(find.text('e8 → g8'), findsOneWidget);
  });

  testWidgets('a best move that cannot be played gets no arrow', (
    tester,
  ) async {
    await _mount(
      tester,
      GameReviewPage(records: _review([('e2e4', 'a1a5', 40)])),
    );
    expect(tester.widget<PositionBoard>(_board).suggestion, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the timeline follows the move on the board', (tester) async {
    await _mount(tester, GameReviewPage(records: _records));
    final timeline = tester.getRect(
      find
          .ancestor(
            of: find.byKey(const ValueKey('review-timeline-0')),
            matching: find.byType(ListView),
          )
          .first,
    );
    Rect chip(int index) =>
        tester.getRect(find.byKey(ValueKey('review-timeline-$index')));
    for (var i = 1; i < _records.length; i++) {
      await tester.tap(_next);
      await tester.pumpAndSettle();
      expect(timeline.expandToInclude(chip(i)), timeline);
    }
    for (var i = _records.length - 2; i >= 0; i--) {
      await tester.tap(_previous);
      await tester.pumpAndSettle();
      expect(timeline.expandToInclude(chip(i)), timeline);
    }
  });

  testWidgets('the step buttons point the way of the language', (tester) async {
    IconData arrow(Finder button) => tester
        .widget<Icon>(find.descendant(of: button, matching: find.byType(Icon)))
        .icon!;
    final page = GameReviewPage(records: _records);
    await _mount(tester, page);
    expect(
      tester.getCenter(_previous).dx,
      lessThan(tester.getCenter(_next).dx),
    );
    expect(arrow(_previous), CupertinoIcons.chevron_left);
    expect(arrow(_next), CupertinoIcons.chevron_right);
    expect(tester.widget<PositionBoard>(_board).flipped, isFalse);

    await _mount(tester, page, locale: const Locale('ar'));
    expect(
      tester.getCenter(_previous).dx,
      greaterThan(tester.getCenter(_next).dx),
    );
    expect(arrow(_previous), CupertinoIcons.chevron_right);
    expect(arrow(_next), CupertinoIcons.chevron_left);
  });

  testWidgets('the ends of a game disable a step', (tester) async {
    await _mount(tester, GameReviewPage(records: _records.sublist(0, 2)));
    bool enabled(Finder button) => tester
        .widget<CupertinoButton>(
          find.descendant(of: button, matching: find.byType(CupertinoButton)),
        )
        .enabled;
    expect((enabled(_previous), enabled(_next)), (false, true));
    await tester.tap(_next);
    await tester.pumpAndSettle();
    expect((enabled(_previous), enabled(_next)), (true, false));

    // A single move has nowhere to step to.
    await _mount(tester, GameReviewPage(record: _records.first));
    expect(_previous, findsNothing);
    expect(_next, findsNothing);
    expect(find.text('Best move'), findsNWidgets(2));
  });

  for (final locale in S.delegate.supportedLocales) {
    testWidgets('large text fits a narrow screen in $locale', (tester) async {
      await _mount(
        tester,
        GameReviewPage(records: _records),
        size: const Size(320, 568),
        locale: locale,
        scale: 2,
      );
      await tester.ensureVisible(_next);
      await tester.pumpAndSettle();
      final board = tester.getRect(_board);
      for (var i = 1; i < 4; i++) {
        await tester.tap(_next);
        await tester.pump();
        expect(tester.getRect(_board), board);
      }
      expect(tester.takeException(), isNull);
    });
  }
}

Set<int> _squares(String from, String to) => {
  squareFromName(from),
  squareFromName(to),
};

/// The review of a game: for each move what was played, what was best and
/// what it cost.
List<MoveReviewRecord> _review(List<(String, String, int)> moves) {
  final board = ChessBoard();
  var player = Player.player1;
  final records = <MoveReviewRecord>[];
  for (final (played, best, loss) in moves) {
    final move = moveFromUci(played);
    records.add(
      MoveReviewRecord(
        moveIndex: records.length,
        player: player,
        playedMove: move,
        bestMove: moveFromUci(best),
        evaluationLoss: loss,
        positionBeforeFen: chessPositionToFen(board, player),
      ),
    );
    push(move, board, promotionType: move.promotionType);
    player = oppositePlayer(player);
  }
  return records;
}

Future<void> _mount(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(375, 667),
  Locale locale = const Locale('en'),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    CupertinoApp(
      key: UniqueKey(),
      locale: locale,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.delegate.supportedLocales,
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}
