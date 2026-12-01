import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/premium/premium_paywall.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/menu_button.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';

import '../../../generated/l10n.dart';

/// The Settings entry point for the premium purchase. One App Store product
/// backs the iOS and macOS builds and a matching Play product backs Android,
/// so this section offers both Buy and Restore wherever a store is reachable.
class PremiumSection extends StatelessWidget {
  final AppModel appModel;

  const PremiumSection({super.key, required this.appModel});

  @override
  Widget build(BuildContext context) {
    if (!appModel.canPurchasePremium) {
      return const SizedBox.shrink();
    }

    final strings = S.of(context);
    final service = appModel.purchaseService;
    final status = premiumStatusText(strings, appModel);
    final price = service.localizedPrice;
    final canBuy =
        !appModel.isPremium && price != null && !service.isStoreFlowActive;

    return GameCard(
      key: const ValueKey('premium-section'),
      highlighted: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconMedallion(
                icon: CupertinoIcons.sparkles,
                size: 36,
                iconSize: 18,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  strings.Premium,
                  style: AppTypography.heading.copyWith(
                    color: AppColors.accentBright,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(strings.Premium_Description, style: AppTypography.bodyMuted),
          if (!appModel.isPremium) ...[
            const SizedBox(height: 12),
            for (final benefit in premiumBenefits(strings))
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        CupertinoIcons.check_mark_circled_solid,
                        color: AppColors.success,
                        size: 15,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        benefit,
                        style: AppTypography.bodyMuted.copyWith(
                          color: AppColors.textPrimary.withValues(alpha: 0.9),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 12),
          if (!appModel.isPremium)
            MenuButton(
              key: const ValueKey('premium-buy-button'),
              label: price == null
                  ? strings.Premium_Unlock
                  : strings.Premium_Unlock_With_Price(price),
              icon: CupertinoIcons.sparkles,
              width: double.infinity,
              onTap: canBuy ? service.buyPremium : null,
            ),
          const SizedBox(height: 4),
          CupertinoButton(
            key: const ValueKey('premium-restore-button'),
            padding: const EdgeInsets.symmetric(vertical: 10),
            onPressed: withUiSound(
              context,
              service.isStoreFlowActive ? null : service.restorePurchases,
            ),
            child: Text(
              strings.Restore_Purchases,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                color: AppColors.accent,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (status != null) ...[
            const SizedBox(height: 4),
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
          ],
        ],
      ),
    );
  }
}
