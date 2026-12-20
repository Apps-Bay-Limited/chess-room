import 'dart:async';

import 'package:chess_room/views/main_menu_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'generated/l10n.dart';
import 'logic/chess_piece_sprite.dart';
import 'model/app_model.dart';
import 'util/ads_manager.dart';
import 'util/app_design.dart';
import 'util/ui_sound_player.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (menuOrientations.isNotEmpty) {
    unawaited(SystemChrome.setPreferredOrientations(menuOrientations));
  }

  AdsManager.logReleaseConfigurationStatus();

  runApp(
    ChangeNotifierProvider(
      create: (context) {
        final model = AppModel(uiSoundPlayer: UiSoundPlayer());
        unawaited(
          model.initialization.then(
            (_) => ChessPieceSprite.preload(model.pieceTheme),
          ),
        );
        return model;
      },
      child: App(),
    ),
  );
}

class App extends StatelessWidget {
  final bool initializeServices;

  const App({super.key, this.initializeServices = true});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: CupertinoApp(
        title: 'Chess Room',
        debugShowCheckedModeBanner: false,
        localizationsDelegates: [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.delegate.supportedLocales,
        localeResolutionCallback: (locale, supportLocales) {
          if (kDebugMode) {
            debugPrint('$locale');
          }
          // 中文 简繁体处理
          if (locale?.languageCode == 'zh') {
            if (locale?.scriptCode == 'Hant') {
              return const Locale('zh', 'HK'); //繁体
            } else {
              return const Locale('zh', ''); //简体
            }
          }
          for (final supportedLocale in supportLocales) {
            if (supportedLocale.languageCode == locale?.languageCode) {
              return supportedLocale;
            }
          }
          return const Locale('en', '');
        },
        theme: const CupertinoThemeData(
          brightness: Brightness.dark,
          primaryColor: AppColors.accent,
          primaryContrastingColor: AppColors.onAccent,
          scaffoldBackgroundColor: AppColors.background,
          barBackgroundColor: AppColors.surface,
          textTheme: CupertinoTextThemeData(
            textStyle: TextStyle(
              fontFamily: AppTypography.fontFamily,
              color: AppColors.textPrimary,
              fontSize: 15,
              height: 1.38,
            ),
            pickerTextStyle: TextStyle(
              fontFamily: AppTypography.fontFamily,
              color: AppColors.textPrimary,
              fontSize: 19,
            ),
          ),
        ),
        home: MainMenuView(initializeServices: initializeServices),
      ),
    );
  }
}
