import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls/moves_undo_redo_row/move_list.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('black starts in its own column and advances the move number', (
    tester,
  ) async {
    final model = AppModel();
    addTearDown(model.dispose);
    await model.initialization;
    final board = ChessBoard();
    push(moveFromUci('e2e4'), board);
    for (final move in ['e7e5', 'g1f3', 'b8c6']) {
      model.pushMoveMeta(push(moveFromUci(move), board, getMeta: true));
    }

    await _show(tester, model, rows: 6, scale: 2);
    expect(find.text(S.current.Move_History), findsOneWidget);
    final white = tester.getCenter(find.text('Nf3'));
    final black = tester.getCenter(find.text('Nc6'));
    final opening = tester.getCenter(find.text('e5'));
    expect(white.dx, lessThan(black.dx));
    expect(white.dy, closeTo(black.dy, 1));
    expect(opening.dy, lessThan(white.dy));
    expect(opening.dx, closeTo(black.dx, 1));
    expect(tester.getSize(find.byType(ListView)).height, 60);
    expect(
      tester.widget<Text>(find.text('Nc6')).style!.color,
      AppColors.accentBright,
    );
    expect(find.text('1.'), findsOneWidget);
    expect(find.text('2.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _show(tester, model);
    expect(find.text('1...'), findsOneWidget);
    expect(find.text('2.'), findsOneWidget);
    expect(
      tester.getCenter(find.text('e5')).dx,
      lessThan(tester.getCenter(find.text('Nf3')).dx),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the latest move stays visible on layout changes and new moves', (
    tester,
  ) async {
    final model = AppModel();
    addTearDown(model.dispose);
    await model.initialization;
    final board = ChessBoard();
    for (final move in [
      'e2e4',
      'e7e5',
      'g1f3',
      'b8c6',
      'f1c4',
      'f8c5',
      'c2c3',
      'g8f6',
      'd2d4',
      'e5d4',
      'c3d4',
      'c5b4',
    ]) {
      model.pushMoveMeta(push(moveFromUci(move), board, getMeta: true));
    }

    final list = find.byType(ListView);
    bool visible(String san) =>
        find.text(san).evaluate().isNotEmpty &&
        tester.getRect(list).contains(tester.getCenter(find.text(san)));
    await _show(tester, model);
    expect(visible('Bb4'), isTrue);
    expect(model.moveListUpdated, isFalse);

    await _show(tester, model, rows: 2);
    expect(tester.getSize(list).height, 60);
    expect(visible('Bb4'), isTrue);
    await tester.drag(list, const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(visible('Bb4'), isFalse);
    model.pushMoveMeta(push(moveFromUci('b1c3'), board, getMeta: true));
    await _show(tester, model, rows: 2);
    expect(visible('Nc3'), isTrue);

    await _show(tester, model, scale: 2);
    expect(visible('Nc3'), isTrue);
    model.gameOver = true;
    model.stalemate = true;
    await _show(tester, model, scale: 2);
    expect(visible('½–½'), isTrue);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _show(
  WidgetTester tester,
  AppModel model, {
  int rows = 0,
  double scale = 1,
}) async {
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
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Center(
        child: SizedBox(width: 260, child: MoveList(model, visibleRows: rows)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
