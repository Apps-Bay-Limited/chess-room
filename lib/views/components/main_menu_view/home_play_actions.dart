import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

class HomePlayActions extends StatelessWidget {
  final bool hasSavedGame;
  final bool isLoading;
  final bool solvedToday;
  final int streak;
  final VoidCallback? onContinue;
  final VoidCallback? onQuickPlay;
  final VoidCallback? onDailyPuzzle;
  final VoidCallback? onAISetup;
  final VoidCallback? onLocalSetup;
  final VoidCallback? onTraining;

  const HomePlayActions({
    super.key,
    required this.hasSavedGame,
    required this.solvedToday,
    required this.streak,
    required this.onContinue,
    required this.onQuickPlay,
    required this.onDailyPuzzle,
    this.onAISetup,
    this.onLocalSetup,
    this.onTraining,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final matchAction = _HomeAction(
      key: ValueKey(
        hasSavedGame ? 'continue-game-button' : 'quick-play-button',
      ),
      label: hasSavedGame ? strings.Continue_Game : strings.Quick_Play,
      detail: hasSavedGame
          ? strings.Continue_Game_Description
          : strings.Quick_Play_Description,
      icon: hasSavedGame ? CupertinoIcons.play_fill : CupertinoIcons.bolt_fill,
      primary: true,
      onPressed: isLoading ? null : (hasSavedGame ? onContinue : onQuickPlay),
    );
    final moreWays = [
      if (hasSavedGame)
        _HomeAction(
          key: const ValueKey('quick-play-button'),
          label: strings.Quick_Play,
          detail: strings.Quick_Play_Description,
          icon: CupertinoIcons.bolt_fill,
          onPressed: isLoading ? null : onQuickPlay,
        ),
      if (onAISetup != null)
        _HomeAction(
          key: const ValueKey('vs-ai-button'),
          label: strings.Vs_AI_Player,
          detail: strings.Home_AI_Description,
          icon: CupertinoIcons.slider_horizontal_3,
          onPressed: onAISetup,
        ),
      if (onLocalSetup != null)
        _HomeAction(
          key: const ValueKey('two-players-button'),
          label: strings.Two_Players,
          detail: strings.Home_Local_Description,
          icon: CupertinoIcons.person_2,
          onPressed: onLocalSetup,
        ),
    ];

    final practice = _HomeSection(
      title: strings.Home_Practice_Section,
      actions: [
        _HomeAction(
          key: const ValueKey('daily-puzzle-button'),
          label: strings.Daily_Puzzle,
          detail: solvedToday
              ? strings.Daily_Practice_Complete
              : strings.Daily_Practice_Ready,
          icon: solvedToday
              ? CupertinoIcons.check_mark_circled_solid
              : CupertinoIcons.flame,
          iconColor: solvedToday ? AppColors.success : AppColors.accent,
          onPressed: isLoading ? null : onDailyPuzzle,
          streak: streak > 0 ? strings.Puzzle_Streak(streak) : null,
        ),
        if (onTraining != null)
          _HomeAction(
            key: const ValueKey('training-button'),
            label: strings.Training,
            detail: strings.Home_Training_Description,
            icon: CupertinoIcons.book,
            onPressed: onTraining,
          ),
      ],
    );
    final play = _HomeSection(
      title: strings.Home_Play_Options,
      actions: moreWays,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        matchAction,
        if (isLoading) ...[
          const SizedBox(height: AppSpacing.sm),
          const Center(child: CupertinoActivityIndicator()),
        ],
        const SizedBox(height: AppSpacing.xl),
        if (moreWays.isEmpty)
          practice
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final window = MediaQuery.sizeOf(context);
              if (constraints.maxWidth >= 540 && window.width > window.height) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: play),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(child: practice),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  play,
                  const SizedBox(height: AppSpacing.xl),
                  practice,
                ],
              );
            },
          ),
      ],
    );
  }
}

class _HomeSection extends StatelessWidget {
  final String title;
  final List<_HomeAction> actions;

  const _HomeSection({required this.title, required this.actions});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: GameSectionLabel(title)),
        const SizedBox(height: AppSpacing.sm),
        GameCard(
          child: Column(
            children: [
              for (final (index, action) in actions.indexed) ...[
                if (index > 0) const GameDivider(),
                action,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _HomeAction extends StatelessWidget {
  final String label;
  final String detail;
  final String? streak;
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
    this.streak,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = primary ? AppColors.onAccent : AppColors.textPrimary;
    final detailColor = primary
        ? AppColors.onAccentDetail
        : AppColors.textSecondary;
    final resolvedIconColor = primary
        ? AppColors.onAccent
        : (iconColor ?? AppColors.accent);
    final enabled = onPressed != null;

    return TactilePress(
      enabled: enabled,
      child: CupertinoButton(
        onPressed: enabled
            ? () {
                HapticFeedback.selectionClick();
                playUiSound(context);
                onPressed!();
              }
            : null,
        color: primary ? AppColors.accent : null,
        disabledColor: primary
            ? AppColors.accent.withValues(alpha: 0.63)
            : CupertinoColors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        focusColor: AppColors.accentBright,
        minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: primary ? AppSpacing.lg : AppSpacing.md,
        ),
        child: Row(
          children: [
            IconMedallion(
              icon: icon,
              size: primary ? 42 : 34,
              iconSize: primary ? 22 : 17,
              color: resolvedIconColor,
              background: resolvedIconColor.withValues(alpha: 0.13),
              borderColor: resolvedIconColor.withValues(alpha: 0.22),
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
                        style: AppTypography.cardTitle.copyWith(
                          color: foreground,
                          fontSize: primary ? 19 : null,
                          fontWeight: primary ? FontWeight.w700 : null,
                        ),
                      ),
                      if (streak != null)
                        StatusPill(
                          label: streak!,
                          color: AppColors.accent,
                          dense: true,
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: AppTypography.bodyMuted.copyWith(
                      color: detailColor,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(
              CupertinoIcons.forward,
              color: primary ? foreground : AppColors.textSecondary,
              size: 15,
            ),
          ],
        ),
      ),
    );
  }
}
