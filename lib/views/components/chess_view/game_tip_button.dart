import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/services.dart';

class GameTipButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool isLoading;
  final bool iconOnly;

  const GameTipButton({
    super.key,
    required this.label,
    required this.onTap,
    this.isLoading = false,
    this.iconOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final color = enabled ? AppColors.accentBright : AppColors.disabled;
    final button = TactilePress(
      enabled: enabled,
      child: CupertinoButton(
        onPressed: enabled
            ? () {
                HapticFeedback.lightImpact();
                playUiSound(context);
                onTap!();
              }
            : null,
        minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        padding: iconOnly
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              const CupertinoActivityIndicator(
                radius: 8,
                color: AppColors.accent,
              )
            else
              Icon(
                CupertinoIcons.lightbulb_fill,
                size: iconOnly ? 20 : 16,
                color: color,
              ),
            if (!iconOnly) ...[
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return iconOnly ? Tooltip(message: label, child: button) : button;
  }
}
