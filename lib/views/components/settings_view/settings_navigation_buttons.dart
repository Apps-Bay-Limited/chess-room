import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

class SettingsNavigationButtons extends StatelessWidget {
  final VoidCallback onHowToPlay;
  final VoidCallback onGameHistory;
  final VoidCallback onPrivacyChoices;
  final VoidCallback onMoreApps;
  final VoidCallback onBack;
  final bool showPrivacyChoices;
  final bool showBackButton;

  const SettingsNavigationButtons({
    super.key,
    required this.onHowToPlay,
    required this.onGameHistory,
    required this.onPrivacyChoices,
    required this.onMoreApps,
    required this.onBack,
    required this.showPrivacyChoices,
    this.showBackButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final links = <Widget>[
      _SettingsLink(
        key: const ValueKey('settings-how-to-play-button'),
        label: strings.How_To_Play_Chess,
        icon: CupertinoIcons.question_circle_fill,
        onTap: onHowToPlay,
      ),
      _SettingsLink(
        key: const ValueKey('settings-game-history-button'),
        label: strings.Game_History,
        icon: CupertinoIcons.clock_fill,
        onTap: onGameHistory,
      ),
      if (showPrivacyChoices)
        _SettingsLink(
          key: const ValueKey('settings-privacy-choices-button'),
          label: strings.Privacy_Choices,
          icon: CupertinoIcons.lock_shield_fill,
          onTap: onPrivacyChoices,
        ),
      _SettingsLink(
        key: const ValueKey('settings-more-apps-button'),
        label: strings.More_Apps,
        icon: CupertinoIcons.square_grid_2x2_fill,
        onTap: onMoreApps,
      ),
      if (showBackButton)
        _SettingsLink(
          key: const ValueKey('settings-back-button'),
          label: strings.Back,
          icon: CupertinoIcons.back,
          onTap: onBack,
        ),
    ];

    return Column(
      children: [
        for (var i = 0; i < links.length; i++) ...[
          links[i],
          if (i < links.length - 1) const GameDivider(indent: 14),
        ],
      ],
    );
  }
}

class _SettingsLink extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _SettingsLink({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
      onPressed: () {
        HapticFeedback.selectionClick();
        playUiSound(context);
        onTap();
      },
      child: Row(
        children: [
          IconMedallion(icon: icon, size: 32, iconSize: 16),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label, style: AppTypography.cardTitle),
          ),
          const SizedBox(width: AppSpacing.sm),
          const Icon(
            CupertinoIcons.chevron_forward,
            size: 15,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}
