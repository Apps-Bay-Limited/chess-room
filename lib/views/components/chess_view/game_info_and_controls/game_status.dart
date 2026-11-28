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
            !appModel.gameOver && appModel.playerCount == 1 && appModel.isAIsTurn;
        final isWin = appModel.gameOver &&
            !appModel.stalemate &&
            (appModel.playerCount == 2 || appModel.isAIsTurn);
        final isLoss = appModel.gameOver &&
            !appModel.stalemate &&
            appModel.playerCount == 1 &&
            !appModel.isAIsTurn;
        final dotColor = isWin
            ? AppColors.success
            : isLoss
                ? AppColors.error
                : appModel.turn == Player.player1
                    ? AppColors.textPrimary
                    : AppColors.accent;
        final pillColor = isWin
            ? AppColors.successSoft
            : isLoss
                ? AppColors.errorSoft
                : AppColors.surfaceElevated;
        final borderColor = isWin
            ? AppColors.success.withValues(alpha: 0.55)
            : isLoss
                ? AppColors.error.withValues(alpha: 0.55)
                : AppColors.dividerSoft;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: pillColor,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: borderColor, width: 0.9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isAIThinking)
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: 8),
                  child: CupertinoActivityIndicator(
                    radius: 8,
                    color: AppColors.accent,
                  ),
                )
              else
                Container(
                  width: 9,
                  height: 9,
                  margin: const EdgeInsetsDirectional.only(end: 8),
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.divider,
                      width: 0.8,
                    ),
                  ),
                ),
              Flexible(
                child: Text(
                  _getStatus(appModel, context),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isWin
                        ? AppColors.success
                        : isLoss
                            ? AppColors.error
                            : AppColors.textPrimary,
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
