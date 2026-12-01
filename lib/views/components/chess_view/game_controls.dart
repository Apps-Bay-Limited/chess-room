import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';

import 'game_info_and_controls/moves_undo_redo_row/restart_game_button.dart';
import 'game_info_and_controls/moves_undo_redo_row/rounded_icon_button.dart';
import 'game_tip_button.dart';

class GameControls extends StatelessWidget {
  final AppModel appModel;

  const GameControls({super.key, required this.appModel});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final game = appModel.game;
    final againstAI = appModel.playingWithAI;
    final canChangeMoves = game != null && !(againstAI && appModel.isAIsTurn);
    final movesPerTurn = againstAI ? 2 : 1;
    final showTip = !appModel.gameOver && appModel.showTipButton;
    final undo = canChangeMoves && game.board.moveStack.length >= movesPerTurn
        ? (againstAI ? game.undoTwoMoves : game.undoMove)
        : null;
    final redo = canChangeMoves && game.board.redoStack.length >= movesPerTurn
        ? (againstAI ? game.redoTwoMoves : game.redoMove)
        : null;

    return GameCard(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          if (appModel.allowUndoRedo) ...[
            RoundedIconButton(
              icon: CupertinoIcons.arrow_counterclockwise,
              label: strings.Undo_Move,
              onPressed: undo,
            ),
            RoundedIconButton(
              icon: CupertinoIcons.arrow_clockwise,
              label: strings.Redo_Move,
              onPressed: redo,
            ),
          ],
          RestartGameButton(appModel: appModel),
          if (showTip) ...[
            const SizedBox(
              width: 1,
              height: 24,
              child: ColoredBox(color: AppColors.dividerSoft),
            ),
            Expanded(
              child: GameTipButton(
                key: const ValueKey('game-tip-button'),
                label: strings.Tip,
                isLoading: appModel.tipInProgress,
                onTap: appModel.isAIsTurn || appModel.tipInProgress
                    ? null
                    : game?.showTip,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
