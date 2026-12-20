import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/ui_sound_player.dart';
import 'package:chess_room/views/components/settings_view/toggles.dart';
import 'package:chess_room/views/components/shared/menu_button.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('interface sounds follow the saved Sound setting immediately', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'soundEnabled': false});
    final sounds = _RecordingSoundPlayer();
    final model = AppModel(uiSoundPlayer: sounds);
    addTearDown(model.dispose);
    await model.initialization;

    var actions = 0;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: model,
        child: CupertinoApp(
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.delegate.supportedLocales,
          home: CupertinoPageScaffold(
            child: Consumer<AppModel>(
              builder: (context, model, child) => SingleChildScrollView(
                child: Column(
                  children: [
                    MenuButton(label: 'Enabled action', onTap: () => actions++),
                    const MenuButton(label: 'Disabled action', onTap: null),
                    Toggles(model),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final enabledAction = find.text('Enabled action');
    final soundSwitch = find.descendant(
      of: find.byKey(const ValueKey('settings-sound-toggle')),
      matching: find.byType(CupertinoSwitch),
    );

    await tester.tap(enabledAction);
    expect(actions, 1);
    expect(sounds.played, isEmpty);
    expect(sounds.preloads, 0);

    await tester.ensureVisible(soundSwitch);
    await tester.tap(soundSwitch);
    await tester.pumpAndSettle();
    expect(sounds.played, [UiSound.selection]);
    expect(sounds.preloads, 1);

    await tester.ensureVisible(enabledAction);
    await tester.tap(find.text('Disabled action'), warnIfMissed: false);
    expect(sounds.played, [UiSound.selection]);

    final gesture = await tester.startGesture(tester.getCenter(enabledAction));
    await tester.pump();
    expect(sounds.played, [UiSound.selection]);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(actions, 2);
    expect(sounds.played, [UiSound.selection, UiSound.tap]);

    await tester.ensureVisible(soundSwitch);
    await tester.tap(soundSwitch);
    await tester.pumpAndSettle();
    expect(sounds.stops, 1);
    expect(sounds.played, [UiSound.selection, UiSound.tap]);
    expect(
      (await SharedPreferences.getInstance()).getBool('soundEnabled'),
      false,
    );

    await tester.ensureVisible(enabledAction);
    await tester.tap(enabledAction);
    expect(actions, 3);
    expect(sounds.played, [UiSound.selection, UiSound.tap]);
  });
}

class _RecordingSoundPlayer implements UiSoundPlayer {
  final played = <UiSound>[];
  int preloads = 0;
  int stops = 0;

  @override
  void play(UiSound sound) => played.add(sound);

  @override
  void preload() => preloads++;

  @override
  void stop() => stops++;

  @override
  Future<void> dispose() async {}
}
