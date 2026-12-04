import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/chess_clock.dart';
import 'package:flutter/cupertino.dart';
import 'package:intl/intl.dart' show NumberFormat;

class TimerWidget extends StatelessWidget {
  final Duration timeLeft;
  final Color color;
  final String? label;
  final bool isActive;
  final String? activeLabel;
  final bool showTime;
  final Widget? material;
  final double materialLineHeight;

  const TimerWidget({
    super.key,
    required this.timeLeft,
    required this.color,
    this.label,
    this.isActive = false,
    this.activeLabel,
    this.showTime = true,
    this.material,
    this.materialLineHeight = 0,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isLowTime =
        showTime && isActive && timeLeft <= const Duration(seconds: 30);
    final activeBorderColor = isLowTime ? AppColors.error : AppColors.accent;
    final formattedTime = showTime ? _formatTime(context) : null;
    final playerLabel = label == null
        ? const SizedBox.shrink()
        : _buildPlayerLabel(isLowTime);
    final clockAndPlayer = Semantics(
      label: [
        ?label,
        if (isActive && activeLabel != null) activeLabel!,
        ?formattedTime,
      ].join(', '),
      excludeSemantics: true,
      child: formattedTime == null
          ? playerLabel
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (label != null) ...[
                  playerLabel,
                  const SizedBox(height: AppSpacing.xs),
                ],
                SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      formattedTime,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      style: AppTypography.title.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: isActive
                            ? (isLowTime
                                  ? AppColors.error
                                  : AppColors.accentBright)
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );

    return Expanded(
      child: AnimatedContainer(
        duration: reduceMotion ? Duration.zero : AppDurations.fast,
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: showTime ? AppSpacing.md : AppSpacing.sm,
          vertical: showTime ? AppSpacing.sm : 6,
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
          border: Border.all(
            color: isActive ? activeBorderColor : AppColors.dividerSoft,
            width: isActive ? 1.3 : 0.8,
          ),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: showTime
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  clockAndPlayer,
                  if (material != null || materialLineHeight > 0) ...[
                    const SizedBox(height: AppSpacing.xs),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: materialLineHeight,
                      ),
                      child: material ?? const SizedBox.shrink(),
                    ),
                  ],
                ],
              )
            : Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: materialLineHeight),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    runAlignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [clockAndPlayer, ?material],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildPlayerLabel(bool isLowTime) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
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
        Flexible(
          child: Text(
            label!,
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
              color: isActive ? AppColors.textPrimary : AppColors.textSecondary,
            ),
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
