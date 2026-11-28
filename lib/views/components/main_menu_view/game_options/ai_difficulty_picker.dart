import 'package:chess_room/views/components/shared/game_surface.dart';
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
        LayoutBuilder(builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final columns = scale > 1.4 || constraints.maxWidth < 280 ? 1 : 2;
          final width =
              (constraints.maxWidth - 10 * (columns - 1)) / columns;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (index, option) in options.entries.indexed)
                SizedBox(
                  width: width,
                  child: Semantics(
                    selected: aiDifficulty == option.key,
                    child: TactilePress(
                      child: CupertinoButton(
                        key: ValueKey('ai-difficulty-${option.key}'),
                        padding: EdgeInsets.zero,
                        minimumSize:
                            const Size(kMinTouchTarget, kMinTouchTarget),
                        onPressed: () {
                          if (aiDifficulty != option.key) {
                            HapticFeedback.selectionClick();
                          }
                          setFunc(option.key);
                        },
                        child: AnimatedContainer(
                          duration: reduceMotion
                              ? Duration.zero
                              : AppDurations.fast,
                          curve: Curves.easeOutCubic,
                          width: double.infinity,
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
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      option.value,
                                      style: TextStyle(
                                        fontFamily: AppTypography.fontFamily,
                                        color: aiDifficulty == option.key
                                            ? AppColors.accentBright
                                            : AppColors.textPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    ExcludeSemantics(
                                      child: Row(
                                        children: [
                                          for (var star = 0; star < 4; star++)
                                            Padding(
                                              padding:
                                                  const EdgeInsetsDirectional
                                                      .only(end: 3),
                                              child: Icon(
                                                CupertinoIcons.star_fill,
                                                color: star <= index
                                                    ? AppColors.accent
                                                    : AppColors.divider
                                                        .withValues(
                                                            alpha: 0.55),
                                                size: 11.5,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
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
        }),
      ],
    );
  }
}
