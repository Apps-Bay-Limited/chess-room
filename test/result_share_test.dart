import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:chess_room/features/share_result/result_share_section.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final theme in ['AppsBay', 'Walnut Wood']) {
    testWidgets('a result shared at once shows every piece on $theme', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'soundEnabled': false,
        'themeName': theme,
      });
      final model = AppModel();
      addTearDown(model.dispose);
      await model.initialization;
      await model.purchaseInitialization;
      expect(model.theme.name, theme);
      model.setPlayerCount(2);
      model.setTimeLimit(0);
      Uint8List? shared;
      final section = GlobalKey<ResultShareSectionState>();
      late BuildContext launch;
      var showSection = false;
      late StateSetter rebuild;
      await tester.pumpWidget(
        ChangeNotifierProvider<AppModel>.value(
          value: model,
          child: CupertinoApp(
            localizationsDelegates: const [S.delegate],
            home: StatefulBuilder(
              builder: (context, setState) {
                launch = context;
                rebuild = setState;
                return showSection
                    ? SingleChildScrollView(
                        child: ResultShareSection(
                          key: section,
                          appModel: model,
                          shareOverride: (bytes) async => shared = bytes,
                        ),
                      )
                    : const SizedBox();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      model.newGame(launch);

      Future<Uint8List> share() async {
        shared = null;
        final sharing = section.currentState!.share();
        for (var i = 0; i < 400 && shared == null; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump();
        }
        await sharing;
        return shared!;
      }

      // The first frame of the card is also the moment the button is pressed.
      rebuild(() => showSection = true);
      await tester.pump();
      final atOnce = await share();
      final later = await share();
      expect(listEquals(atOnce, later), isTrue);

      // The black rook on its light square stands out from an empty one.
      final green = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(atOnce);
        final image = (await codec.getNextFrame()).image;
        final pixels = (await image.toByteData())!;
        final card = tester.getRect(find.byType(ResultCard));
        final scale = image.width / card.width;
        final rook = tester
            .getRect(find.byKey(const ValueKey('position-tile-0')))
            .shift(-card.topLeft);
        final row = (rook.center.dy * scale).round() * image.width;
        return [
          for (var x = rook.left + 6; x < rook.right - 6; x++)
            pixels.getUint8((row + (x * scale).round()) * 4 + 1),
        ];
      });
      expect(
        green!.reduce(math.max) - green.reduce(math.min),
        greaterThan(120),
      );
    });
  }
}
