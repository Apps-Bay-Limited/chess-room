import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../util/app_design.dart';
import 'game_surface.dart';
import 'ui_sound.dart';

/// The single primary-action button style used across menu/setup screens
/// (main menu, single player setup, settings). Keeping one definition
/// ensures every "Start"/"Settings"/"Back"-style button stays identical.
class MenuButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final double width;
  final IconData? icon;

  const MenuButton({
    super.key,
    required this.label,
    required this.onTap,
    this.width = 260,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: TactilePress(
        enabled: enabled,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: enabled
                  ? const [
                      AppColors.accentBright,
                      AppColors.accent,
                      AppColors.accentDeep,
                    ]
                  : [
                      AppColors.accent.withValues(alpha: 0.4),
                      AppColors.accent.withValues(alpha: 0.35),
                    ],
            ),
            boxShadow: enabled
                ? const [
                    BoxShadow(
                      color: Color(0x40D0AD7A),
                      blurRadius: 14,
                      offset: Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: SizedBox(
            width: double.infinity,
            child: CupertinoButton(
              onPressed: enabled
                  ? withUiSound(context, () {
                      HapticFeedback.lightImpact();
                      onTap!();
                    })
                  : null,
              minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
              borderRadius: BorderRadius.circular(AppRadius.md),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: 14,
              ),
              color: CupertinoColors.transparent,
              disabledColor: CupertinoColors.transparent,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: AppColors.onAccent, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        color: AppColors.onAccent,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
