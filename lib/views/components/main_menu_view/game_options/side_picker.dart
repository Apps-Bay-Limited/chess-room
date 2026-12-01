import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../../generated/l10n.dart';

enum Player { player1, player2, random }

class SidePicker extends StatelessWidget {
  final Player selectedSide;
  final ValueChanged<Player?> setFunc;

  const SidePicker(this.selectedSide, this.setFunc, {super.key});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final options = <(Player, String, Color, Color)>[
      (
        Player.player1,
        strings.White,
        const Color(0xffF4F0E8),
        const Color(0xffB8AEA0),
      ),
      (
        Player.player2,
        strings.Black,
        const Color(0xff23201C),
        const Color(0xff776F62),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GameSectionLabel(strings.Pick_Your_Side),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final columns = scale > 1.4 || constraints.maxWidth < 260 ? 1 : 2;
            final width =
                (constraints.maxWidth - 10 * (columns - 1)) / columns;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (player, label, discFill, discBorder) in options)
                  SizedBox(
                    width: width,
                    child: Semantics(
                      selected: selectedSide == player,
                      child: TactilePress(
                        child: CupertinoButton(
                          padding: EdgeInsets.zero,
                          minimumSize:
                              const Size(kMinTouchTarget, kMinTouchTarget),
                          onPressed: () {
                            if (selectedSide != player) {
                              HapticFeedback.selectionClick();
                              playUiSound(context, sound: UiSound.selection);
                            }
                            setFunc(player);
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
                                colors: selectedSide == player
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
                                color: selectedSide == player
                                    ? AppColors.accent
                                    : AppColors.dividerSoft,
                                width: selectedSide == player ? 1.4 : 0.85,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: discFill,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: discBorder,
                                      width: 1.5,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x44000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      fontFamily: AppTypography.fontFamily,
                                      color: selectedSide == player
                                          ? AppColors.accentBright
                                          : AppColors.textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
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
