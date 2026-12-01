import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

const timeLimitOptions = <int>[0, 1, 2, 3, 5, 10, 15, 20, 30, 45, 60, 90];

class TimeLimitPicker extends StatelessWidget {
  final int selectedTime;
  final ValueChanged<int?> setFunc;

  const TimeLimitPicker({
    super.key,
    required this.selectedTime,
    required this.setFunc,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth < 420 &&
            MediaQuery.textScalerOf(context).scale(16) > 20;
        final value = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                timeLimitLabel(strings, selectedTime),
                style: AppTypography.cardTitle.copyWith(
                  color: AppColors.accentBright,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            const Icon(
              CupertinoIcons.chevron_up_chevron_down,
              color: AppColors.accent,
              size: 14,
            ),
          ],
        );
        final label = Text(strings.Time_Limit, style: AppTypography.cardTitle);

        return TactilePress(
          child: CupertinoButton(
            key: const ValueKey('time-limit-picker-button'),
            padding: EdgeInsets.zero,
            focusColor: AppColors.accentBright,
            minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
            onPressed: withUiSound(context, () => _showPicker(context)),
            child: GameCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  const IconMedallion(
                    icon: CupertinoIcons.timer,
                    size: 34,
                    iconSize: 17,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  if (stacked)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label,
                          const SizedBox(height: AppSpacing.xs),
                          value,
                        ],
                      ),
                    )
                  else ...[
                    Expanded(child: label),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: value,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showPicker(BuildContext context) async {
    final strings = S.of(context);
    final initialIndex = timeLimitOptions.indexOf(selectedTime);
    var pendingTime = initialIndex < 0 ? 0 : selectedTime;
    HapticFeedback.selectionClick();

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (popupContext) {
        return Container(
          height: 340,
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppRadius.lg),
            ),
            border: Border(
              top: BorderSide(color: AppColors.divider, width: 0.8),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      Text(
                        strings.Time_Limit,
                        textAlign: TextAlign.center,
                        style: AppTypography.cardTitle,
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: CupertinoButton(
                              onPressed: withUiSound(
                                popupContext,
                                () => Navigator.pop(popupContext),
                              ),
                              child: Text(
                                strings.Cancel,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                          Flexible(
                            child: CupertinoButton(
                              key: const ValueKey('time-limit-done-button'),
                              onPressed: withUiSound(popupContext, () {
                                setFunc(pendingTime);
                                Navigator.pop(popupContext);
                              }),
                              child: Text(
                                strings.Done,
                                style: const TextStyle(
                                  color: AppColors.accent,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const GameDivider(indent: 0),
                Expanded(
                  child: CupertinoPicker(
                    key: const ValueKey('time-limit-wheel'),
                    scrollController: FixedExtentScrollController(
                      initialItem: initialIndex < 0 ? 0 : initialIndex,
                    ),
                    itemExtent:
                        (MediaQuery.textScalerOf(popupContext).scale(19) *
                                    1.35 +
                                12)
                            .clamp(44, 100),
                    useMagnifier: true,
                    magnification: 1.08,
                    onSelectedItemChanged: (index) {
                      final minutes = timeLimitOptions[index];
                      if (minutes != pendingTime) {
                        pendingTime = minutes;
                        playUiSound(popupContext, sound: UiSound.selection);
                      }
                      HapticFeedback.selectionClick();
                    },
                    children: [
                      for (final minutes in timeLimitOptions)
                        Center(
                          child: Text(
                            timeLimitLabel(strings, minutes),
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              color: AppColors.textPrimary,
                              fontSize: 18,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

String timeLimitLabel(S strings, int minutes) {
  return minutes == 0 ? strings.No_Limit : strings.Minute_Count(minutes);
}
