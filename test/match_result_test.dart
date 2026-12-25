import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/match_result.dart';
import 'package:chess_room/views/components/chess_view/match_result_panel.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'soundEnabled': false}));

  for (final locale in S.delegate.supportedLocales) {
    testWidgets('every ending has a title and a reason in $locale', (
      tester,
    ) async {
      final strings = await S.load(locale);
      final model = await _finishedMatch();
      for (final reason in DrawReason.values) {
        model.drawReason = reason;
        final result = MatchResult.of(model, strings);
        expect(result.outcome, MatchOutcome.draw);
        expect(result.winner, isNull);
        expect(result.title, isNotEmpty);
        expect(result.reason, isNotEmpty, reason: '$reason');
        expect(result.title, isNot(contains('·')));
      }
      model
        ..drawReason = null
        ..resigned = true;
      for (final loser in [Player.player1, Player.player2]) {
        model.turn = loser;
        final result = MatchResult.of(model, strings);
        expect(result.outcome, MatchOutcome.win);
        expect(result.winner, isNot(loser));
        expect(result.reason, isNotEmpty, reason: '$loser resigned');
      }
    });
  }

  testWidgets('the player against the AI is told whether they won', (
    tester,
  ) async {
    final strings = await S.load(const Locale('en'));
    final model = await _finishedMatch(players: 1);

    model.turn = Player.player2;
    var result = MatchResult.of(model, strings);
    expect(result.outcome, MatchOutcome.win);
    expect((result.title, result.reason), ('You Win!', 'Checkmate'));

    model.turn = Player.player1;
    result = MatchResult.of(model, strings);
    expect(result.outcome, MatchOutcome.loss);
    expect(result.winner, Player.player2);
    expect((result.title, result.reason), ('You Lose', 'Checkmate'));

    model.resigned = true;
    result = MatchResult.of(model, strings);
    expect(result.outcome, MatchOutcome.loss);
    expect((result.title, result.reason), ('You Lose', 'You resigned'));
  });

  testWidgets('the panel offers only what the match allows', (tester) async {
    final strings = await S.load(const Locale('en'));
    final model = await _finishedMatch();
    model.turn = Player.player2;
    final calls = <String>[];
    Rect? origin;
    Future<void> show({required bool full}) => tester.pumpWidget(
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
          home: Center(
            child: Builder(
              builder: (context) => SizedBox(
                width: 320,
                height: MatchResultPanel.heightOf(context),
                child: MatchResultPanel(
                  result: MatchResult.of(model, strings),
                  pieceTheme: 'Classic',
                  onRematch: () => calls.add('rematch'),
                  onReview: full ? () => calls.add('review') : null,
                  onUndo: full ? () => calls.add('undo') : null,
                  onShare: (rect) async {
                    calls.add('share');
                    origin = rect;
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final semantics = tester.ensureSemantics();
    await show(full: true);
    await tester.pumpAndSettle();
    expect(find.text('White wins!'), findsOneWidget);
    expect(find.text('Checkmate'), findsOneWidget);
    // Short labels on the buttons, the full wording for a screen reader.
    await tester.tap(find.bySemanticsLabel('Rematch'));
    await tester.tap(find.bySemanticsLabel('Review Game'));
    await tester.tap(find.bySemanticsLabel('Share Result'));
    await tester.tap(find.byTooltip('Undo move'));
    await tester.pumpAndSettle();
    expect(calls, ['rematch', 'review', 'share', 'undo']);
    expect(
      origin,
      tester.getRect(find.byKey(const ValueKey('share-from-panel-button'))),
    );
    for (final label in ['Rematch', 'Review Game', 'Share Result']) {
      final size = tester.getSemantics(find.bySemanticsLabel(label)).rect.size;
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
    }

    await show(full: false);
    await tester.pumpAndSettle();
    expect(find.text('Review'), findsNothing);
    expect(find.byTooltip('Undo move'), findsNothing);
    expect(find.text('Rematch'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}

Future<AppModel> _finishedMatch({int players = 2}) async {
  final model = AppModel();
  addTearDown(model.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  return model
    ..setPlayerCount(players)
    ..playerSide = Player.player1
    ..gameOver = true;
}
