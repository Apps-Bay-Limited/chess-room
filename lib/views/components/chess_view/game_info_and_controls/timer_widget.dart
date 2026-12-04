import 'package:chess_room/util/app_design.dart';
import 'package:flutter/cupertino.dart';

class TimerWidget extends StatelessWidget {
  final Duration timeLeft;
  final Color color;
  final String? label;
  final bool isActive;
  final String? activeLabel;

  const TimerWidget({
    super.key,
    required this.timeLeft,
    required this.color,
    this.label,
    this.isActive = false,
    this.activeLabel,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isLowTime = isActive && timeLeft <= const Duration(seconds: 30);
    final activeBorderColor = isLowTime ? AppColors.error : AppColors.accent;
    final formattedTime = _durationToString(timeLeft);

    return Expanded(
      child: Semantics(
        label: [
          ?label,
          if (isActive && activeLabel != null) activeLabel!,
          formattedTime,
        ].join(', '),
        excludeSemantics: true,
        child: AnimatedContainer(
          duration: reduceMotion ? Duration.zero : AppDurations.fast,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (label != null) ...[
                Row(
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
                          fontWeight: isActive
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: isActive
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formattedTime,
                    textAlign: TextAlign.center,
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
        ),
      ),
    );
  }

  String _durationToString(Duration duration) {
    // Keep one second on the clock until the final fraction has elapsed.
    final totalSeconds =
        duration.inSeconds +
        (duration.inMicroseconds.remainder(Duration.microsecondsPerSecond) > 0
            ? 1
            : 0);
    final seconds = totalSeconds.remainder(60).toString().padLeft(2, '0');
    final minutes = totalSeconds ~/ 60;
    final hours = minutes ~/ 60;
    if (hours > 0) {
      final minutePart = minutes.remainder(60).toString().padLeft(2, '0');
      return '$hours:$minutePart:$seconds';
    }
    return '$minutes:$seconds';
  }
}
