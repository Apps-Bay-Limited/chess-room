import 'package:chess_room/features/daily_puzzle/puzzle_session.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/cupertino.dart';

class PuzzleTurnPrompt extends StatelessWidget {
  final PuzzleSession session;
  final String objective;
  final String completed;

  const PuzzleTurnPrompt({
    super.key,
    required this.session,
    required this.objective,
    required this.completed,
  });

  @override
  Widget build(BuildContext context) {
    if (session.isComplete) {
      return Text(completed, style: AppTypography.bodyMuted);
    }
    final strings = S.of(context);
    Widget prompt(Player player, String? instruction) {
      final white = player == Player.player1;
      return Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (player != session.player)
                const Icon(
                  CupertinoIcons.hourglass,
                  size: 13,
                  color: AppColors.accent,
                )
              else
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: white
                        ? AppColors.textPrimary
                        : AppColors.surfaceDeep,
                    border: Border.all(color: AppColors.textSecondary),
                  ),
                ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  white ? strings.Whites_Turn : strings.Blacks_Turn,
                  style: AppTypography.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (instruction != null)
            Text(instruction, style: AppTypography.bodyMuted),
        ],
      );
    }

    // Reserve the tallest localized prompt so the board stays in place
    // throughout the automatic reply, including at large text sizes.
    return IndexedStack(
      alignment: AlignmentDirectional.centerStart,
      index: session.awaitingReply
          ? 1
          : session.movesPlayed > 0
          ? 2
          : 0,
      children: [
        prompt(session.player, objective),
        if (session.solutionLine.length > 1) ...[
          prompt(oppositePlayer(session.player), null),
          prompt(session.player, strings.Puzzle_Line_Progress),
        ],
      ],
    );
  }
}
