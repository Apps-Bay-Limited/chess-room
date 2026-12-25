import 'dart:async';

import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/match_result.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls/moves_undo_redo_row/rounded_icon_button.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

/// Announces the result and what to do next, in the place of the controls.
class MatchResultPanel extends StatelessWidget {
  // The buttons add as much again around their visible shape.
  static const _padding = AppSpacing.xs;

  final MatchResult result;
  final String pieceTheme;
  final VoidCallback onRematch;

  /// Null when the match left nothing to review.
  final VoidCallback? onReview;

  /// Receives the bounds of the button, where a tablet anchors its share sheet.
  final Future<void> Function(Rect origin) onShare;

  /// Null when the last move cannot be taken back.
  final VoidCallback? onUndo;

  const MatchResultPanel({
    super.key,
    required this.result,
    required this.pieceTheme,
    required this.onRematch,
    required this.onReview,
    required this.onShare,
    required this.onUndo,
  });

  static double heightOf(BuildContext context) =>
      2 * _padding + _textHeight(context) + kMinTouchTarget;

  /// Whether the panel may take a slot of this [height]. The texts are allowed
  /// to shrink a little before the panel asks for a larger one.
  static bool fits(BuildContext context, double height) =>
      height >= heightOf(context) - 0.15 * _textHeight(context);

  static double _textHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle style) =>
        scaler.scale(style.fontSize!) * style.height!;
    return line(AppTypography.heading) + line(AppTypography.caption);
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final won = result.outcome == MatchOutcome.win;
    return GameCard(
      highlighted: won,
      child: Column(
        children: [
          const SizedBox(height: _padding),
          Expanded(
            child: Row(
              children: [
                const SizedBox(width: AppSpacing.md),
                _ResultMedallion(
                  winner: result.winner,
                  pieceTheme: pieceTheme,
                  highlighted: won,
                ),
                const SizedBox(width: AppSpacing.sm + 2),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          result.title,
                          style: AppTypography.heading.copyWith(
                            color: won ? AppColors.accentBright : null,
                          ),
                        ),
                        Text(result.reason, style: AppTypography.caption),
                      ],
                    ),
                  ),
                ),
                if (onUndo != null)
                  RoundedIconButton(
                    icon: CupertinoIcons.arrow_counterclockwise,
                    label: strings.Undo_Move,
                    onPressed: onUndo,
                  )
                else
                  const SizedBox(width: AppSpacing.md),
              ],
            ),
          ),
          SizedBox(
            height: kMinTouchTarget,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // On a narrow panel the words are worth more than the icons.
                  final showIcons = constraints.maxWidth >= 300;
                  return Row(
                    spacing: AppSpacing.sm,
                    children: [
                      Expanded(
                        flex: showIcons ? 4 : 1,
                        child: _PanelButton(
                          key: const ValueKey('rematch-button'),
                          label: strings.Rematch,
                          icon: showIcons
                              ? CupertinoIcons.arrow_2_circlepath
                              : null,
                          primary: true,
                          onPressed: onRematch,
                        ),
                      ),
                      if (onReview != null)
                        Expanded(
                          flex: showIcons ? 3 : 1,
                          child: _PanelButton(
                            key: const ValueKey('review-game-button'),
                            label: strings.Review,
                            semanticLabel: strings.Review_Game,
                            icon: showIcons
                                ? CupertinoIcons.chart_bar_alt_fill
                                : null,
                            onPressed: onReview!,
                          ),
                        ),
                      Expanded(
                        flex: showIcons ? 3 : 1,
                        child: _ShareButton(
                          key: const ValueKey('share-from-panel-button'),
                          showIcon: showIcons,
                          onShare: onShare,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: _padding),
        ],
      ),
    );
  }
}

/// The winner's king, or an equals sign for a draw.
class _ResultMedallion extends StatelessWidget {
  static const _size = 34.0;

  final Player? winner;
  final String pieceTheme;
  final bool highlighted;

  const _ResultMedallion({
    required this.winner,
    required this.pieceTheme,
    required this.highlighted,
  });

  @override
  Widget build(BuildContext context) {
    final winner = this.winner;
    if (winner == null) {
      return const IconMedallion(
        icon: CupertinoIcons.equal,
        size: _size,
        color: AppColors.textPrimary,
      );
    }
    final color = winner == Player.player1 ? 'white' : 'black';
    final medallion = Container(
      width: _size,
      height: _size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        // Either king stands out against this, as it does on a board square.
        color: const Color(0xff857B6D),
        borderRadius: BorderRadius.circular(_size * 0.28),
        border: Border.all(
          color: highlighted ? AppColors.accentBright : AppColors.dividerSoft,
          width: highlighted ? 1.2 : 0.8,
        ),
      ),
      child: Image.asset(
        'assets/images/pieces/${formatPieceTheme(pieceTheme)}/king_$color.png',
        cacheWidth: (_size * MediaQuery.devicePixelRatioOf(context)).ceil(),
      ),
    );
    if (!highlighted || MediaQuery.disableAnimationsOf(context)) {
      return medallion;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.7, end: 1),
      duration: AppDurations.slow,
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: medallion,
    );
  }
}

class _ShareButton extends StatefulWidget {
  final bool showIcon;
  final Future<void> Function(Rect origin) onShare;

  const _ShareButton({
    super.key,
    required this.showIcon,
    required this.onShare,
  });

  @override
  State<_ShareButton> createState() => _ShareButtonState();
}

class _ShareButtonState extends State<_ShareButton> {
  bool _sharing = false;

  Future<void> _share() async {
    final box = context.findRenderObject()! as RenderBox;
    setState(() => _sharing = true);
    try {
      await widget.onShare(box.localToGlobal(Offset.zero) & box.size);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return _PanelButton(
      label: strings.Share,
      semanticLabel: strings.Share_Result,
      icon: widget.showIcon ? CupertinoIcons.share : null,
      busy: _sharing,
      onPressed: () => unawaited(_share()),
    );
  }
}

/// A button that looks 40 points high and takes taps over a full target.
class _PanelButton extends StatelessWidget {
  final String label;
  final String? semanticLabel;
  final IconData? icon;
  final bool primary;
  final bool busy;
  final VoidCallback onPressed;

  const _PanelButton({
    super.key,
    required this.label,
    this.semanticLabel,
    required this.icon,
    this.primary = false,
    this.busy = false,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = primary ? AppColors.onAccent : AppColors.accentBright;
    return Semantics(
      button: true,
      enabled: !busy,
      label: semanticLabel ?? label,
      child: TactilePress(
        enabled: !busy,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, kMinTouchTarget),
          onPressed: busy
              ? null
              : withUiSound(context, () {
                  HapticFeedback.lightImpact();
                  onPressed();
                }),
          child: ExcludeSemantics(
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                color: primary ? null : AppColors.accentSoft,
                gradient: primary
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.accentBright,
                          AppColors.accent,
                          AppColors.accentDeep,
                        ],
                      )
                    : null,
                border: primary
                    ? null
                    : Border.all(color: AppColors.accentBorder, width: 0.8),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (busy)
                      const CupertinoActivityIndicator(
                        radius: 8,
                        color: AppColors.accent,
                      )
                    else if (icon != null)
                      Icon(icon, size: 16, color: foreground),
                    if (busy || icon != null) const SizedBox(width: 6),
                    Text(
                      label,
                      style: AppTypography.bodyMuted.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
