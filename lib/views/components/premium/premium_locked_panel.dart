import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/premium.dart';
import 'package:chess_room/views/components/premium/premium_paywall.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/menu_button.dart';
import 'package:flutter/cupertino.dart';

/// The in-place stand-in for content the free tier has run out of, with the
/// one button that opens the upgrade sheet.
class PremiumLockedPanel extends StatelessWidget {
  final String message;
  final PremiumFeature feature;

  const PremiumLockedPanel({
    super.key,
    required this.message,
    required this.feature,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return GameCard(
      key: const ValueKey('premium-locked-panel'),
      highlighted: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const IconMedallion(
            icon: CupertinoIcons.lock_fill,
            size: 46,
            iconSize: 22,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTypography.body,
          ),
          const SizedBox(height: 14),
          MenuButton(
            key: const ValueKey('premium-locked-unlock'),
            label: strings.Premium_Unlock,
            icon: CupertinoIcons.sparkles,
            width: double.infinity,
            onTap: () => showPremiumPaywall(context, feature: feature),
          ),
        ],
      ),
    );
  }
}

/// The "N left today" / "Unlimited with Premium" line shown above a gated
/// practice list.
class PremiumAllowanceLabel extends StatelessWidget {
  final int remaining;
  final bool isPremium;
  final String Function(S strings, int remaining) describeRemaining;

  const PremiumAllowanceLabel({
    super.key,
    required this.remaining,
    required this.isPremium,
    required this.describeRemaining,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return StatusPill(
      label: isPremium
          ? strings.Premium_Unlimited
          : describeRemaining(strings, remaining),
      icon: isPremium ? CupertinoIcons.sparkles : CupertinoIcons.bolt_fill,
      color: isPremium ? AppColors.success : AppColors.accent,
      dense: true,
    );
  }
}
