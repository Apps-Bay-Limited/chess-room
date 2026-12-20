import 'package:chess_room/features/opening_trainer/opening_course.dart';
import 'package:chess_room/features/opening_trainer/opening_trainer_page.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('friendly taps change or clear selection without a mistake', (
    tester,
  ) async {
    await _start(tester, openingCourses.first);
    await _tapSquare(tester, 'e2');
    await _tapSquare(tester, 'e2');
    expect(_board(tester).selectedTile, isNull);
    expect(find.text(S.current.Opening_Try_Again), findsNothing);

    await _tapSquare(tester, 'd2');
    await _tapSquare(tester, 'e2');
    expect(_board(tester).selectedTile, squareFromName('e2'));
    expect(find.text(S.current.Opening_Try_Again), findsNothing);
    await _tapSquare(tester, 'e4');
    expect(_board(tester).selectedTile, isNull);
    expect(find.byKey(const ValueKey('opening-board-1')), findsOneWidget);
  });

  testWidgets('hints explain only the requested move and reset on restart', (
    tester,
  ) async {
    const course = OpeningCourse(
      id: OpeningId.italian,
      moves: ['e2e4', 'e7e5'],
    );
    await _start(tester, course, locale: const Locale('zh'));
    final strings = S.current;
    final hint = find.byKey(const ValueKey('opening-hint'));
    final white = {squareFromName('e2'), squareFromName('e4')};
    final black = {squareFromName('e7'), squareFromName('e5')};
    expect(find.text(strings.Puzzle_Hint), findsOneWidget);
    expect(_board(tester).highlightedTiles, isEmpty);

    await _tapSquare(tester, 'd2');
    await _tapSquare(tester, 'd4');
    expect(find.text(strings.Opening_Try_Again), findsOneWidget);
    await tester.tap(hint);
    await tester.pumpAndSettle();
    expect(find.text(strings.Opening_Try_Again), findsNothing);
    expect(find.textContaining('白兵'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('e2 → e4')), findsOneWidget);
    expect(_board(tester).suggestion, moveFromUci('e2e4'));
    expect(_board(tester).highlightedTiles, white);
    expect(_board(tester).board.moveStack, isEmpty);

    await _tapSquare(tester, 'e2');
    await _tapSquare(tester, 'e4');
    expect(find.text(strings.Puzzle_Hint), findsOneWidget);
    expect(_board(tester).highlightedTiles, white);
    await tester.tap(hint);
    await tester.pumpAndSettle();
    expect(find.textContaining('黑兵'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('e7 → e5')), findsOneWidget);
    expect(_board(tester).suggestion, moveFromUci('e7e5'));
    expect(_board(tester).highlightedTiles, black);
    await tester.tap(hint);
    await tester.pumpAndSettle();
    expect(_board(tester).highlightedTiles, white);

    await tester.tap(hint);
    await tester.pumpAndSettle();
    await _tapSquare(tester, 'e7');
    await _tapSquare(tester, 'e5');
    expect(hint, findsNothing);
    expect(_board(tester).onTileTap, isNull);
    expect(find.text(strings.Opening_Complete), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('restart-opening')));
    await tester.pumpAndSettle();
    expect(find.text(strings.Puzzle_Hint), findsOneWidget);
    expect(_board(tester).highlightedTiles, isEmpty);
    expect(_board(tester).board.moveStack, isEmpty);
  });
}

Future<void> _start(
  WidgetTester tester,
  OpeningCourse course, {
  Locale locale = const Locale('en'),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(375, 812);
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
      home: OpeningSessionPage(
        course: course,
        progressStore: SharedPreferencesOpeningProgressStore(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

PositionBoard _board(WidgetTester tester) =>
    tester.widget<PositionBoard>(find.byType(PositionBoard));

Future<void> _tapSquare(WidgetTester tester, String square) async {
  final tile = squareFromName(square);
  await tester.tap(find.byKey(ValueKey('position-tile-$tile')));
  await tester.pumpAndSettle();
}
