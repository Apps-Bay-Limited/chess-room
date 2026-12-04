import 'package:chess_room/util/chess_clock.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls/timer_widget.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the last ten seconds display tenths until the clock expires', () {
    expect(formatChessClock(const Duration(seconds: 10)), '0:10');
    expect(formatChessClock(const Duration(milliseconds: 9999)), '0:09.9');
    expect(formatChessClock(const Duration(milliseconds: 9800)), '0:09.8');
    expect(formatChessClock(const Duration(milliseconds: 1)), '0:00.1');
    expect(formatChessClock(Duration.zero), '0:00.0');
  });

  test('longer times retain whole seconds and hour formatting', () {
    expect(formatChessClock(const Duration(milliseconds: 10001)), '0:11');
    expect(formatChessClock(const Duration(minutes: 5)), '5:00');
    expect(formatChessClock(const Duration(minutes: 90)), '1:30:00');
  });

  testWidgets('a narrow clock card displays localized tenths', (tester) async {
    final remaining = ValueNotifier(const Duration(seconds: 10));
    addTearDown(remaining.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        locale: const Locale('fr'),
        localizationsDelegates: GlobalCupertinoLocalizations.delegates,
        supportedLocales: const [Locale('fr')],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Center(
          child: SizedBox(
            width: 240,
            child: Row(
              children: [
                ValueListenableBuilder<Duration>(
                  valueListenable: remaining,
                  builder: (context, time, _) => TimerWidget(
                    timeLeft: time,
                    label: 'Blancs',
                    color: CupertinoColors.white,
                    isActive: true,
                  ),
                ),
                const TimerWidget(
                  timeLeft: Duration(minutes: 5),
                  label: 'Noirs',
                  color: CupertinoColors.black,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('0:10'), findsOneWidget);

    remaining.value = const Duration(milliseconds: 9900);
    await tester.pump();

    final clock = find.text('0:09,9');
    expect(clock, findsOneWidget);
    expect(tester.widget<Text>(clock).textDirection, TextDirection.ltr);
    expect(find.text('5:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
