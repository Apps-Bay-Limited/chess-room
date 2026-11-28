import 'dart:ui' show FontFeature;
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
    final isLowTime = isActive && timeLeft.inSeconds > 0 && timeLeft.inSeconds <= 30;
    final activeBorderColor = isLowTime ? AppColors.error : AppColors.accent;

    return Expanded(
      child: Semantics(
        label: [
          if (label != null) label!,
          if (isActive && activeLabel != null) activeLabel!,
          _durationToString(timeLeft)
        ].join(', '),
        excludeSemantics: true,
        child: AnimatedContainer(
          duration: reduceMotion ? Duration.zero : AppDurations.fast,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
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
                  : const [
                      AppColors.surfaceElevated,
                      AppColors.surface,
                    ],
            ),
            border: Border.all(
              color: isActive ? activeBorderColor : AppColors.dividerSoft,
              width: isActive ? 1.3 : 0.8,
            ),
            borderRadius: BorderRadius.circular(AppRadius.md),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: activeBorderColor.withValues(alpha: 0.22),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (label != null) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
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
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label!,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 11.5,
                          fontWeight:
                              isActive ? FontWeight.w600 : FontWeight.w500,
                          color: isActive
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
              ],
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _durationToString(timeLeft),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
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
              if (isActive && activeLabel != null)
                Text(
                  activeLabel!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: activeBorderColor,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _durationToString(Duration duration) {
    if (duration.inHours > 0) {
      String hours = duration.inHours.toString();
      String minutes =
          duration.inMinutes.remainder(60).toString().padLeft(2, '0');
      String seconds =
          duration.inSeconds.remainder(60).toString().padLeft(2, '0');
      return '$hours:$minutes:$seconds';
    } else if (duration.inMinutes > 0) {
      String minutes = duration.inMinutes.toString();
      String seconds =
          duration.inSeconds.remainder(60).toString().padLeft(2, '0');
      return '$minutes:$seconds';
    } else {
      String seconds = duration.inSeconds.toString();
      return seconds;
    }
  }
}
