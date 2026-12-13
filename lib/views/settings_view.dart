import 'package:chess_room/features/game_history/game_history_page.dart';
import 'package:chess_room/features/how_to_play/how_to_play_page.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/ads_manager.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../generated/l10n.dart';
import 'components/settings_view/appearance_section.dart';
import 'components/settings_view/premium_section.dart';
import 'components/settings_view/settings_navigation_buttons.dart';
import 'components/settings_view/toggles.dart';
import 'components/shared/app_page.dart';
import 'components/shared/banner_ad_slot.dart';
import 'components/shared/game_surface.dart';
import 'more_apps_page.dart';

class SettingsView extends StatelessWidget {
  final AppModel appModel;

  const SettingsView({
    super.key,
    required this.appModel,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return Consumer<AppModel>(
      builder: (context, appModel, child) => AppPage(
        title: strings.Settings,
        leading: CupertinoNavigationBarBackButton(
          key: const ValueKey('settings-back-button'),
          onPressed: withUiSound(context, () => Navigator.pop(context)),
        ),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                physics: const ClampingScrollPhysics(),
                child: AppContent(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GameSectionLabel(strings.Assists_And_Feedback),
                      const SizedBox(height: 8),
                      GameCard(child: AssistsAndFeedbackToggles(appModel)),
                      const SizedBox(height: 18),
                      GameSectionLabel(strings.Board_Display),
                      const SizedBox(height: 8),
                      GameCard(child: BoardDisplayToggles(appModel)),
                      const SizedBox(height: 18),
                      GameSectionLabel(strings.Appearance),
                      const SizedBox(height: 8),
                      GameCard(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: AppearanceSection(appModel: appModel),
                      ),
                      if (appModel.canPurchasePremium) ...[
                        const SizedBox(height: 18),
                        PremiumSection(appModel: appModel),
                      ],
                      const SizedBox(height: 18),
                      GameSectionLabel(strings.Help_And_Privacy),
                      const SizedBox(height: 8),
                      GameCard(
                        child: ValueListenableBuilder<bool>(
                          valueListenable: AdsManager.privacyOptionsRequired,
                          builder: (context, privacyOptionsRequired, child) {
                            return SettingsNavigationButtons(
                              showBackButton: false,
                              showPrivacyChoices: privacyOptionsRequired,
                              onHowToPlay: () {
                                Navigator.push(
                                  context,
                                  CupertinoPageRoute(
                                    builder: (context) => const HowToPlayPage(),
                                  ),
                                );
                              },
                              onGameHistory: () {
                                Navigator.push(
                                  context,
                                  CupertinoPageRoute(
                                    builder: (context) => GameHistoryPage(
                                      store: appModel.gameHistoryStore,
                                      pieceTheme: appModel.pieceTheme,
                                    ),
                                  ),
                                );
                              },
                              onPrivacyChoices:
                                  AdsManager.showPrivacyOptionsForm,
                              onMoreApps: () {
                                Navigator.push(
                                  context,
                                  CupertinoPageRoute(
                                    builder: (context) => const MoreAppsPage(),
                                  ),
                                );
                              },
                              onBack: () => Navigator.pop(context),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                  ),
                ),
              ),
            ),
            const BannerAdSlot(),
          ],
        ),
      ),
    );
  }
}
