import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

class GameTipButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool isLoading;

  const GameTipButton({
    super.key,
    required this.label,
    required this.onTap,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return TactilePress(
      enabled: enabled,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff342E23), AppColors.surface],
          ),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: enabled ? AppColors.accentBorder : AppColors.dividerSoft,
            width: 1,
          ),
          boxShadow: enabled
              ? const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 10,
                    offset: Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: CupertinoButton(
          onPressed: enabled
              ? () {
                  HapticFeedback.lightImpact();
                  onTap!();
                }
              : null,
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          color: CupertinoColors.transparent,
          disabledColor: CupertinoColors.transparent,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isLoading)
                const CupertinoActivityIndicator(
                  radius: 9,
                  color: AppColors.accent,
                )
              else
                const Icon(
                  CupertinoIcons.lightbulb_fill,
                  size: 17,
                  color: AppColors.accentBright,
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    color: enabled ? AppColors.textPrimary : AppColors.disabled,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
