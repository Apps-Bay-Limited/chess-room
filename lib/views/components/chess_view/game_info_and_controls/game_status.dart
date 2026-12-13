import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../../../../generated/l10n.dart';

class GameStatus extends StatelessWidget {
  final bool showResult;

  const GameStatus({super.key, this.showResult = true});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppModel>(
      builder: (context, appModel, child) {
        final strings = S.of(context);
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        final resultVisible = appModel.gameOver && showResult;
        final isAIThinking =
            !appModel.gameOver &&
            appModel.playerCount == 1 &&
            appModel.isAIsTurn;
        final isWin =
            resultVisible &&
            !appModel.isDraw &&
            (appModel.playerCount == 2 || appModel.isAIsTurn);
        final isLoss =
            resultVisible &&
            !appModel.isDraw &&
            appModel.playerCount == 1 &&
            !appModel.isAIsTurn;
        final status = _getStatus(appModel, strings);
        final checkStatus = appModel.gameOver
            ? null
            : switch (appModel.game?.currentCheckedPlayer) {
                Player.player1 => strings.White_In_Check,
                Player.player2 => strings.Black_In_Check,
                _ => null,
              };
        final statusColor = isWin
            ? AppColors.success
            : isLoss
            ? AppColors.error
            : AppColors.textPrimary;
        final dotColor = isWin || isLoss
            ? statusColor
            : appModel.turn == Player.player1
            ? AppColors.textPrimary
            : AppColors.surfaceDeep;

        return Semantics(
          container: true,
          liveRegion: true,
          label: checkStatus == null ? status : '$status. $checkStatus',
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 14,
                child: Center(
                  child: isAIThinking
                      ? CupertinoActivityIndicator(
                          animating: !reduceMotion,
                          radius: 7,
                          color: AppColors.accent,
                        )
                      : _TurnMarker(
                          key: ValueKey((appModel.turn, resultVisible)),
                          color: dotColor,
                          pulseColor: isWin || isLoss
                              ? statusColor
                              : AppColors.accent,
                          reduceMotion: reduceMotion,
                        ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      status,
                      style: AppTypography.bodyMuted.copyWith(
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                    if (checkStatus != null) _CheckWarning(label: checkStatus),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _getStatus(AppModel appModel, S strings) {
    if (appModel.gameOver) {
      if (!showResult) return strings.Theme_Checkmate;
      if (appModel.isDraw) {
        return switch (appModel.drawReason) {
          DrawReason.insufficientMaterial => strings.Draw_Insufficient_Material,
          DrawReason.threefoldRepetition => strings.Draw_Threefold_Repetition,
          DrawReason.fiftyMoveRule => strings.Draw_Fifty_Move_Rule,
          DrawReason.agreement => strings.Draw_By_Agreement,
          DrawReason.stalemate || null => strings.Stalemate,
        };
      }
      if (appModel.resigned) {
        if (appModel.playingWithAI) return strings.You_Resigned;
        return appModel.turn == Player.player1
            ? strings.White_Resigned
            : strings.Black_Resigned;
      }
      if (appModel.playingWithAI) {
        return appModel.isAIsTurn ? '${strings.You_Win}!' : strings.You_Lose;
      }
      return appModel.turn == Player.player1
          ? strings.Black_Wins
          : strings.White_Wins;
    }
    if (appModel.playingWithAI) {
      return appModel.isAIsTurn ? strings.AI_is_thinking : strings.Your_Turn;
    }
    return appModel.turn == Player.player1
        ? strings.Whites_Turn
        : strings.Blacks_Turn;
  }
}

class _CheckWarning extends StatelessWidget {
  final String label;

  const _CheckWarning({required this.label});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surfaceDeep,
        border: Border.all(color: AppColors.error.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 2,
        ),
        child: Text(
          label,
          style: AppTypography.caption.copyWith(
            color: AppColors.error,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _TurnMarker extends StatelessWidget {
  final Color color;
  final Color pulseColor;
  final bool reduceMotion;

  const _TurnMarker({
    super.key,
    required this.color,
    required this.pulseColor,
    required this.reduceMotion,
  });

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.textSecondary, width: 0.8),
      ),
    );
    if (reduceMotion) return dot;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: AppDurations.slow,
      curve: Curves.easeOutCubic,
      child: dot,
      builder: (context, pulse, child) => Transform.scale(
        scale: 1 + 0.24 * pulse,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: pulseColor.withValues(alpha: 0.35 * pulse),
                blurRadius: 6 * pulse,
                spreadRadius: 1.5 * pulse,
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}
