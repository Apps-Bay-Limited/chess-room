import 'dart:math' as math;

import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/chess_clock.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls/match_material.dart';
import 'package:flutter/cupertino.dart';
import 'package:intl/intl.dart' show NumberFormat;

/// One player's clock and captures.
///
/// The card keeps the same height for the whole match, because the board sits
/// right below it.
class TimerWidget extends StatelessWidget {
  final Duration timeLeft;
  final Color color;
  final String? label;
  final bool isActive;
  final String? activeLabel;
  final bool showTime;
  final Widget? material;

  /// Whether either player has captured something. Room for it is always kept;
  /// until then the clock is centred in the card.
  final bool showMaterialLine;

  const TimerWidget({
    super.key,
    required this.timeLeft,
    required this.color,
    this.label,
    this.isActive = false,
    this.activeLabel,
    this.showTime = true,
    this.material,
    this.showMaterialLine = false,
  });

  static double heightOf(BuildContext context, {required bool showTime}) {
    final lines = _Lines(MediaQuery.textScalerOf(context));
    return 2 * _verticalPadding(showTime) +
        lines.player(showTime) +
        AppSpacing.xs +
        lines.material;
  }

  static double _verticalPadding(bool showTime) => showTime ? AppSpacing.sm : 6;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final motion = reduceMotion ? Duration.zero : AppDurations.fast;
    final lines = _Lines(MediaQuery.textScalerOf(context));
    final isLowTime =
        showTime && isActive && timeLeft <= const Duration(seconds: 30);
    final activeBorderColor = isLowTime ? AppColors.error : AppColors.accent;
    final formattedTime = showTime ? _formatTime(context) : null;
    final clockAndPlayer = Semantics(
      label: [
        ?label,
        if (isActive && activeLabel != null) activeLabel!,
        ?formattedTime,
      ].join(', '),
      excludeSemantics: true,
      child: SizedBox(
        height: lines.player(showTime),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (label != null)
              _Line(height: lines.label, child: _buildPlayerLabel(isLowTime)),
            if (label != null && formattedTime != null)
              const SizedBox(height: AppSpacing.xs),
            if (formattedTime != null)
              _Line(
                height: lines.time,
                child: Text(
                  formattedTime,
                  textDirection: TextDirection.ltr,
                  style: AppTypography.title.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: isActive
                        ? (isLowTime ? AppColors.error : AppColors.accentBright)
                        : AppColors.textPrimary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final material = this.material;
    final borderRadius = BorderRadius.circular(AppRadius.md);
    return Expanded(
      child: AnimatedContainer(
        duration: motion,
        curve: Curves.easeOutCubic,
        height: heightOf(context, showTime: showTime),
        padding: EdgeInsets.symmetric(
          horizontal: showTime ? AppSpacing.md : AppSpacing.sm,
          vertical: _verticalPadding(showTime),
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isActive
                ? [
                    isLowTime
                        ? const Color(0xff38221F)
                        : const Color(0xff342D22),
                    AppColors.surfaceRaised,
                  ]
                : const [AppColors.surfaceElevated, AppColors.surface],
          ),
          borderRadius: borderRadius,
        ),
        // Drawn on top, so its width does not nudge the clock on every turn.
        foregroundDecoration: BoxDecoration(
          border: Border.all(
            color: isActive ? activeBorderColor : AppColors.dividerSoft,
            width: isActive ? 1.3 : 0.8,
          ),
          borderRadius: borderRadius,
        ),
        child: Stack(
          children: [
            AnimatedAlign(
              duration: motion,
              curve: Curves.easeOutCubic,
              alignment: showMaterialLine || material != null
                  ? Alignment.topCenter
                  : Alignment.center,
              child: clockAndPlayer,
            ),
            Align(
              alignment: Alignment.bottomCenter,
              // The first capture comes in once the clock has made room for it.
              child: AnimatedOpacity(
                duration: motion,
                curve: const Interval(0.4, 1),
                opacity: material == null ? 0 : 1,
                child: _Line(
                  height: lines.material,
                  child: material ?? const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerLabel(bool isLowTime) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 12,
          child: Center(
            child: isLowTime
                ? const Icon(
                    CupertinoIcons.hourglass,
                    size: 12,
                    color: AppColors.error,
                  )
                : Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.textSecondary,
                        width: 0.7,
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label!,
          style: AppTypography.caption.copyWith(
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
            color: isActive ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  String _formatTime(BuildContext context) {
    if (timeLeft >= chessClockTenthsThreshold) {
      return formatChessClock(timeLeft);
    }
    final locale = Localizations.localeOf(context).toString();
    return formatChessClock(
      timeLeft,
      decimalSeparator: NumberFormat.decimalPattern(locale).symbols.DECIMAL_SEP,
    );
  }
}

/// The height of each line in the card at the player's text size.
class _Lines {
  final double label;
  final double time;
  final double material;

  _Lines(TextScaler scaler)
    : label = _height(scaler, AppTypography.caption),
      time = _height(scaler, AppTypography.title),
      material = math.max(
        CapturedMaterial.lineHeight,
        _height(scaler, AppTypography.caption),
      );

  double player(bool showTime) =>
      showTime ? label + AppSpacing.xs + time : label;

  static double _height(TextScaler scaler, TextStyle style) =>
      scaler.scale(style.fontSize!) * style.height!;
}

/// Fits its child into one line instead of growing or wrapping.
class _Line extends StatelessWidget {
  final double height;
  final Widget child;

  const _Line({required this.height, required this.child});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: FittedBox(fit: BoxFit.scaleDown, child: child),
    );
  }
}
