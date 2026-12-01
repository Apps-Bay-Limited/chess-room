import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/ads_manager.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/premium.dart';
import 'package:chess_room/util/premium_purchase_service.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/menu_button.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

/// Opens the upgrade sheet for the feature the player just reached for.
/// Returns once the sheet closes; the entitlement itself is observed through
/// [AppModel], so callers re-read `premiumAccess` rather than this result.
Future<void> showPremiumPaywall(
  BuildContext context, {
  required PremiumFeature feature,
}) {
  final appModel = Provider.of<AppModel>(context, listen: false);
  if (!appModel.canPurchasePremium) {
    // Without a reachable store there is nothing to offer, so a locked tap
    // must not open a sheet whose only button cannot work.
    return Future<void>.value();
  }

  return showCupertinoModalPopup<void>(
    context: context,
    builder: (_) => ChangeNotifierProvider<AppModel>.value(
      value: appModel,
      child: PremiumPaywall(feature: feature),
    ),
  );
}

/// The upgrade sheet. Also usable directly by previews and widget tests.
class PremiumPaywall extends StatelessWidget {
  final PremiumFeature feature;

  const PremiumPaywall({super.key, required this.feature});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return Consumer<AppModel>(
      builder: (context, appModel, child) {
        final service = appModel.purchaseService;
        final price = service.localizedPrice;
        final canBuy = !appModel.isPremium &&
            price != null &&
            !service.isStoreFlowActive;

        return Container(
          key: const ValueKey('premium-paywall'),
          padding: const EdgeInsets.only(
            left: 18,
            right: 18,
            top: 12,
            bottom: 20,
          ),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xff2E281F), AppColors.surface],
            ),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppRadius.lg),
            ),
            border: Border(
              top: BorderSide(color: AppColors.accentBorder, width: 1.1),
            ),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.divider,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const IconMedallion(
                        icon: CupertinoIcons.sparkles,
                        size: 40,
                        iconSize: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          strings.Premium,
                          style: AppTypography.title.copyWith(
                            color: AppColors.accentBright,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(_lockedReason(strings, feature), style: AppTypography.body),
                  const SizedBox(height: 6),
                  Text(
                    strings.Premium_Description,
                    style: AppTypography.bodyMuted,
                  ),
                  const SizedBox(height: 14),
                  for (final benefit in premiumBenefits(strings))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _Benefit(benefit),
                    ),
                  const SizedBox(height: 14),
                  if (!appModel.isPremium)
                    MenuButton(
                      key: const ValueKey('premium-paywall-buy'),
                      label: price == null
                          ? strings.Premium_Unlock
                          : strings.Premium_Unlock_With_Price(price),
                      icon: CupertinoIcons.sparkles,
                      width: double.infinity,
                      onTap: canBuy ? service.buyPremium : null,
                    ),
                  CupertinoButton(
                    key: const ValueKey('premium-paywall-restore'),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    onPressed: withUiSound(
                      context,
                      service.isStoreFlowActive
                          ? null
                          : service.restorePurchases,
                    ),
                    child: Text(
                      strings.Restore_Purchases,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        color: AppColors.accent,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (premiumStatusText(strings, appModel) case final status?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        status,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          color: appModel.isPremium
                              ? AppColors.success
                              : AppColors.textSecondary,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                  CupertinoButton(
                    key: const ValueKey('premium-paywall-dismiss'),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    onPressed: withUiSound(
                      context,
                      () => Navigator.pop(context),
                    ),
                    child: Text(
                      appModel.isPremium ? strings.Done : strings.Not_Now,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        color: AppColors.textSecondary,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Benefit extends StatelessWidget {
  final String label;

  const _Benefit(this.label);

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              CupertinoIcons.check_mark_circled_solid,
              color: AppColors.success,
              size: 17,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, style: AppTypography.body),
          ),
        ],
      );
}

/// The benefit list shared by the paywall and the Settings section. The ad-free
/// line is left out where no ads are served, so the Mac build does not promise
/// to remove something it never shows. The last line names the reach the
/// player's own store gives: the App Store sells one purchase across iPhone,
/// iPad and Mac, while a Play purchase follows the Google Play account.
List<String> premiumBenefits(S strings) => [
      strings.Premium_Benefit_Themes,
      strings.Premium_Benefit_Training,
      strings.Premium_Benefit_Review,
      strings.Premium_Benefit_History,
      if (AdsManager.isSupportedPlatform) strings.Premium_Benefit_No_Ads,
      if (isPlayBillingPlatform)
        strings.Premium_Benefit_Play
      else
        strings.Premium_Benefit_Shared,
    ];

/// The one-line store status shared by the paywall and the Settings section.
String? premiumStatusText(S strings, AppModel appModel) {
  if (appModel.isPremium) return strings.Premium_Active;

  return switch (appModel.purchaseService.state) {
    PremiumStoreState.idle => null,
    PremiumStoreState.available => null,
    PremiumStoreState.loading => strings.Premium_Loading,
    PremiumStoreState.unavailable => strings.Premium_Unavailable,
    PremiumStoreState.purchasing => strings.Purchase_In_Progress,
    PremiumStoreState.pending => strings.Purchase_Pending,
    PremiumStoreState.purchased => strings.Purchase_Success,
    PremiumStoreState.restored => strings.Purchase_Restored,
    PremiumStoreState.cancelled => strings.Purchase_Cancelled,
    PremiumStoreState.failed => strings.Purchase_Failed,
    PremiumStoreState.restoreEmpty => strings.Restore_Not_Found,
  };
}

String _lockedReason(S strings, PremiumFeature feature) => switch (feature) {
      PremiumFeature.libraryPuzzles => strings.Premium_Puzzles_Spent,
      PremiumFeature.gameReview => strings.Premium_Reviews_Spent,
      PremiumFeature.openingCourses => strings.Premium_Locked_Opening,
      PremiumFeature.pieceTheme => strings.Premium_Locked_Piece_Theme,
      PremiumFeature.boardTheme => strings.Premium_Locked_Board_Theme,
      PremiumFeature.gameHistory => strings.Premium_Benefit_History,
    };
