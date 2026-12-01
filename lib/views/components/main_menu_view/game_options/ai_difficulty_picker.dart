import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../../generated/l10n.dart';
import '../../../../util/app_design.dart';

class AIDifficultyPicker extends StatelessWidget {
  final int aiDifficulty;
  final ValueChanged<int?> setFunc;

  const AIDifficultyPicker(this.aiDifficulty, this.setFunc, {super.key});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final options = {
      1: strings.Easy,
      3: strings.Medium,
      5: strings.Hard,
      6: strings.Extreme,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GameSectionLabel(strings.AI_Difficulty),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final columns = scale > 1.4 || constraints.maxWidth < 280 ? 1 : 2;
            final width = (constraints.maxWidth - 10 * (columns - 1)) / columns;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final option in options.entries)
                  SizedBox(
                    width: width,
                    child: Semantics(
                      selected: aiDifficulty == option.key,
                      child: TactilePress(
                        child: CupertinoButton(
                          key: ValueKey('ai-difficulty-${option.key}'),
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(
                            kMinTouchTarget,
                            kMinTouchTarget,
                          ),
                          focusColor: AppColors.accentBright,
                          onPressed: () {
                            if (aiDifficulty != option.key) {
                              HapticFeedback.selectionClick();
                              playUiSound(context, sound: UiSound.selection);
                            }
                            setFunc(option.key);
                          },
                          child: AnimatedContainer(
                            duration: reduceMotion
                                ? Duration.zero
                                : AppDurations.fast,
                            curve: Curves.easeOutCubic,
                            width: double.infinity,
                            constraints: const BoxConstraints(minHeight: 52),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: aiDifficulty == option.key
                                    ? const [
                                        Color(0xff383124),
                                        AppColors.surfaceRaised,
                                      ]
                                    : const [
                                        AppColors.surfaceElevated,
                                        AppColors.surface,
                                      ],
                              ),
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(
                                color: aiDifficulty == option.key
                                    ? AppColors.accent
                                    : AppColors.dividerSoft,
                                width: aiDifficulty == option.key ? 1.4 : 0.85,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    option.value,
                                    style: AppTypography.cardTitle.copyWith(
                                      color: aiDifficulty == option.key
                                          ? AppColors.accentBright
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                if (aiDifficulty == option.key)
                                  const Icon(
                                    CupertinoIcons.check_mark_circled_solid,
                                    color: AppColors.accent,
                                    size: 18,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
