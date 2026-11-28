import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../../../util/app_design.dart';

class RoundedIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? label;

  const RoundedIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      label: label,
      button: true,
      enabled: enabled,
      child: TactilePress(
        enabled: enabled,
        pressedScale: 0.94,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
          onPressed: enabled
              ? () {
                  HapticFeedback.lightImpact();
                  onPressed!();
                }
              : null,
          child: Container(
            height: kMinTouchTarget,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: enabled
                    ? const [AppColors.surfaceRaised, AppColors.surface]
                    : const [AppColors.surface, AppColors.surface],
              ),
              border: Border.all(
                color: enabled ? AppColors.dividerSoft : AppColors.dividerSoft.withValues(alpha: 0.4),
                width: 0.85,
              ),
              borderRadius: BorderRadius.circular(AppRadius.md),
              boxShadow: enabled
                  ? const [
                      BoxShadow(
                        color: Color(0x30000000),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              icon,
              color: enabled ? AppColors.textPrimary : AppColors.disabled,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}
