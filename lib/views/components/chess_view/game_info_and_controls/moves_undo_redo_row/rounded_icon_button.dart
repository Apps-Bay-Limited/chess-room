import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/services.dart';

class RoundedIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String label;

  const RoundedIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      label: label,
      button: true,
      enabled: enabled,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: TactilePress(
          enabled: enabled,
          pressedScale: 0.94,
          child: CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
            borderRadius: BorderRadius.circular(AppRadius.md),
            onPressed: enabled
                ? () {
                    HapticFeedback.lightImpact();
                    playUiSound(context);
                    onPressed!();
                  }
                : null,
            child: Icon(
              icon,
              color: enabled ? AppColors.textSecondary : AppColors.disabled,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}
