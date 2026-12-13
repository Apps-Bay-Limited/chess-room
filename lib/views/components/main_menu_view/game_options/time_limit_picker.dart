import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

const timeLimitOptions = <int>[0, 1, 2, 3, 5, 10, 15, 20, 30, 45, 60, 90];
const timeIncrementOptions = <int>[0, 2, 3, 5, 10, 15];

class TimeLimitPicker extends StatelessWidget {
  final int selectedTime;
  final ValueChanged<int?> setFunc;
  final int selectedIncrement;
  final ValueChanged<int>? onIncrementChanged;

  const TimeLimitPicker({
    super.key,
    required this.selectedTime,
    required this.setFunc,
    this.selectedIncrement = 0,
    this.onIncrementChanged,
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
                timeLimitLabel(
                  strings,
                  selectedTime,
                  incrementSeconds: selectedIncrement,
                ),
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
    var pendingIncrement = pendingTime == 0 ? 0 : selectedIncrement;
    final supportsIncrement = onIncrementChanged != null;
    HapticFeedback.selectionClick();

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (popupContext) {
        return StatefulBuilder(
          builder: (popupContext, setModalState) => Container(
            height: supportsIncrement ? 390 : 316,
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
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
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
                        Expanded(
                          child: Text(
                            strings.Time_Limit,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.cardTitle,
                          ),
                        ),
                        CupertinoButton(
                          key: const ValueKey('time-limit-done-button'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          onPressed: withUiSound(popupContext, () {
                            setFunc(pendingTime);
                            onIncrementChanged?.call(
                              pendingTime == 0 ? 0 : pendingIncrement,
                            );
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
                          setModalState(() {
                            pendingTime = minutes;
                            if (minutes == 0) pendingIncrement = 0;
                          });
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
                  if (supportsIncrement) ...[
                    const GameDivider(indent: 0),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.md,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.Time_Increment,
                            style: AppTypography.caption.copyWith(
                              color: pendingTime == 0
                                  ? AppColors.disabled
                                  : AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final seconds in timeIncrementOptions) ...[
                                  _IncrementChip(
                                    key: ValueKey('time-increment-$seconds'),
                                    label: seconds == 0
                                        ? strings.No_Increment
                                        : strings.Increment_Seconds(seconds),
                                    selected:
                                        pendingTime > 0 &&
                                        pendingIncrement == seconds,
                                    enabled: pendingTime > 0,
                                    onTap: () {
                                      setModalState(
                                        () => pendingIncrement = seconds,
                                      );
                                      playUiSound(
                                        popupContext,
                                        sound: UiSound.selection,
                                      );
                                      HapticFeedback.selectionClick();
                                    },
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                ],
                              ],
                            ),
                          ),
                        ],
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
}

class _IncrementChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _IncrementChip({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      enabled: enabled,
      button: true,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(kMinTouchTarget, 36),
        onPressed: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.accent
                : enabled
                ? AppColors.surfaceElevated
                : AppColors.surfaceDeep,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: selected
                  ? AppColors.accentBright
                  : enabled
                  ? AppColors.divider
                  : AppColors.dividerSoft,
            ),
          ),
          child: Text(
            label,
            style: AppTypography.caption.copyWith(
              color: selected
                  ? AppColors.onAccent
                  : enabled
                  ? AppColors.textPrimary
                  : AppColors.disabled,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

String timeLimitLabel(S strings, int minutes, {int incrementSeconds = 0}) {
  if (minutes == 0) return strings.No_Limit;
  final base = strings.Minute_Count(minutes);
  if (incrementSeconds <= 0) return base;
  return '$base · ${strings.Increment_Seconds(incrementSeconds)}';
}
