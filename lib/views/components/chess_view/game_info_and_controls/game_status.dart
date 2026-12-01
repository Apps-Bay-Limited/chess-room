import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../../../../generated/l10n.dart';

class GameStatus extends StatelessWidget {
  const GameStatus({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppModel>(
      builder: (context, appModel, child) {
        final isAIThinking =
            !appModel.gameOver &&
            appModel.playerCount == 1 &&
            appModel.isAIsTurn;
        final isWin =
            appModel.gameOver &&
            !appModel.stalemate &&
            (appModel.playerCount == 2 || appModel.isAIsTurn);
        final isLoss =
            appModel.gameOver &&
            !appModel.stalemate &&
            appModel.playerCount == 1 &&
            !appModel.isAIsTurn;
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
          liveRegion: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isAIThinking)
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  child: CupertinoActivityIndicator(
                    radius: 7,
                    color: AppColors.accent,
                  ),
                )
              else
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.textSecondary,
                      width: 0.8,
                    ),
                  ),
                ),
              Flexible(
                child: Text(
                  _getStatus(appModel, context),
                  style: AppTypography.bodyMuted.copyWith(
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _getStatus(AppModel appModel, BuildContext context) {
    if (!appModel.gameOver) {
      if (appModel.playerCount == 1) {
        if (appModel.isAIsTurn) {
          return S.of(context).AI_is_thinking;
        } else {
          return S.of(context).Your_Turn;
        }
      } else {
        if (appModel.turn == Player.player1) {
          return S.of(context).Whites_Turn;
        } else {
          return S.of(context).Blacks_Turn;
        }
      }
    } else {
      if (appModel.stalemate) {
        return S.of(context).Stalemate;
      } else {
        if (appModel.playerCount == 1) {
          if (appModel.isAIsTurn) {
            return '${S.of(context).You_Win}!';
          } else {
            return S.of(context).You_Lose;
          }
        } else {
          if (appModel.turn == Player.player1) {
            return S.of(context).Black_Wins;
          } else {
            return S.of(context).White_Wins;
          }
        }
      }
    }
  }
}
