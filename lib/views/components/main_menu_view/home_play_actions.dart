import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

/// The fastest routes back into a match or today's practice.
class HomePlayActions extends StatelessWidget {
  final bool hasSavedGame;
  final bool isLoading;
  final bool solvedToday;
  final int streak;
  final VoidCallback? onContinue;
  final VoidCallback? onQuickPlay;
  final VoidCallback? onDailyPuzzle;

  const HomePlayActions({
    super.key,
    required this.hasSavedGame,
    required this.solvedToday,
    required this.streak,
    required this.onContinue,
    required this.onQuickPlay,
    required this.onDailyPuzzle,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasSavedGame) ...[
            _HomeAction(
              key: const ValueKey('continue-game-button'),
              label: strings.Continue_Game,
              detail: strings.Continue_Game_Description,
              icon: CupertinoIcons.play_fill,
              primary: true,
              onPressed: isLoading ? null : onContinue,
            ),
            const SizedBox(height: 10),
          ],
          _HomeAction(
            key: const ValueKey('quick-play-button'),
            label: strings.Quick_Play,
            detail: strings.Quick_Play_Description,
            icon: CupertinoIcons.bolt_fill,
            primary: !hasSavedGame,
            onPressed: isLoading ? null : onQuickPlay,
          ),
          const SizedBox(height: 10),
          _HomeAction(
            key: const ValueKey('daily-puzzle-button'),
            label: strings.Daily_Puzzle,
            detail: solvedToday
                ? strings.Daily_Practice_Complete
                : strings.Daily_Practice_Ready,
            icon: solvedToday
                ? CupertinoIcons.check_mark_circled_solid
                : CupertinoIcons.flame_fill,
            iconColor: solvedToday ? AppColors.success : AppColors.accent,
            onPressed: isLoading ? null : onDailyPuzzle,
            trailingDetail: streak > 0 ? strings.Puzzle_Streak(streak) : null,
          ),
          if (isLoading) ...[
            const SizedBox(height: AppSpacing.sm),
            const Center(child: CupertinoActivityIndicator()),
          ],
        ],
      ),
    );
  }
}

class _HomeAction extends StatelessWidget {
  final String label;
  final String detail;
  final String? trailingDetail;
  final VoidCallback? onPressed;
  final IconData icon;
  final Color? iconColor;
  final bool primary;

  const _HomeAction({
    super.key,
    required this.label,
    required this.detail,
    required this.onPressed,
    required this.icon,
    this.iconColor,
    this.primary = false,
    this.trailingDetail,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = primary ? AppColors.onAccent : AppColors.textPrimary;
    final detailColor =
        primary ? AppColors.onAccentDetail : AppColors.textSecondary;
    final resolvedIconColor =
        primary ? AppColors.onAccent : (iconColor ?? AppColors.accent);
    final enabled = onPressed != null;

    return TactilePress(
      enabled: enabled,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: primary
                ? AppColors.accentBright.withValues(alpha: 0.75)
                : AppColors.dividerSoft,
            width: primary ? 1.1 : 0.85,
          ),
          boxShadow: [
            BoxShadow(
              color: primary
                  ? const Color(0x40D0AD7A)
                  : const Color(0x36000000),
              blurRadius: primary ? 16 : 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: CupertinoButton(
          onPressed: enabled
              ? () {
                  HapticFeedback.lightImpact();
                  onPressed!();
                }
              : null,
          color: primary ? AppColors.accent : AppColors.surface,
          disabledColor: primary
              ? AppColors.accent.withValues(alpha: 0.45)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: primary ? 15 : 13,
          ),
          child: Row(
            children: [
              IconMedallion(
                icon: icon,
                size: primary ? 42 : 38,
                iconSize: primary ? 21 : 19,
                color: resolvedIconColor,
                background: primary
                    ? AppColors.onAccent.withValues(alpha: 0.14)
                    : resolvedIconColor.withValues(alpha: 0.14),
                borderColor: primary
                    ? AppColors.onAccent.withValues(alpha: 0.2)
                    : resolvedIconColor.withValues(alpha: 0.35),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            color: foreground,
                            fontSize: primary ? 18 : 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            height: 1.2,
                          ),
                        ),
                        if (trailingDetail != null)
                          StatusPill(
                            label: trailingDetail!,
                            icon: CupertinoIcons.flame_fill,
                            color: primary
                                ? AppColors.onAccent
                                : AppColors.warning,
                            background: primary
                                ? AppColors.onAccent.withValues(alpha: 0.12)
                                : AppColors.warningSoft,
                            dense: true,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        color: detailColor,
                        fontSize: 13,
                        height: 1.32,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(
                CupertinoIcons.chevron_forward,
                color: primary ? foreground : AppColors.textSecondary,
                size: 15,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
