import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';

import 'game_info_and_controls/moves_undo_redo_row/match_end_buttons.dart';
import 'game_info_and_controls/moves_undo_redo_row/restart_game_button.dart';
import 'game_info_and_controls/moves_undo_redo_row/rounded_icon_button.dart';
import 'game_tip_button.dart';

class GameControls extends StatelessWidget {
  final AppModel appModel;

  final bool compact;

  const GameControls({super.key, required this.appModel, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final game = appModel.game;
    final againstAI = appModel.playingWithAI;
    final canChangeMoves = game != null && !(againstAI && appModel.isAIsTurn);
    final movesPerTurn = againstAI ? 2 : 1;
    final showTip = !appModel.gameOver && appModel.showTipButton;
    final showMatchEndActions = !appModel.gameOver && game != null;
    final undo = canChangeMoves && game.board.moveStack.length >= movesPerTurn
        ? (againstAI ? game.undoTwoMoves : game.undoMove)
        : null;
    final redo = canChangeMoves && game.board.redoStack.length >= movesPerTurn
        ? (againstAI ? game.redoTwoMoves : game.redoMove)
        : null;

    final historyButtons = <Widget>[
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
    ];

    final matchButtons = <Widget>[
      RestartGameButton(appModel: appModel),
      if (showMatchEndActions) ...[
        if (!againstAI) OfferDrawButton(appModel: appModel),
        ResignGameButton(appModel: appModel),
      ],
    ];

    final iconCount = historyButtons.length + matchButtons.length;
    final groupedIcons = <Widget>[
      for (final button in historyButtons) Expanded(child: button),
      if (historyButtons.isNotEmpty && matchButtons.isNotEmpty)
        const SizedBox(
          width: 1,
          height: 20,
          child: ColoredBox(color: AppColors.dividerSoft),
        ),
      for (final button in matchButtons) Expanded(child: button),
    ];

    return GameCard(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final iconOnly =
              compact &&
              constraints.maxWidth >= (iconCount + 1) * kMinTouchTarget + 2;
          final tipButton = showTip
              ? GameTipButton(
                  key: const ValueKey('game-tip-button'),
                  label: strings.Tip,
                  iconOnly: iconOnly,
                  isLoading: appModel.tipInProgress,
                  onTap: appModel.isAIsTurn || appModel.tipInProgress
                      ? null
                      : game?.showTip,
                )
              : null;

          final tipTextScale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final iconWidthEstimate = iconCount * kMinTouchTarget + 16;
          // Keep the suggestion label on a single clean line by giving it its
          // own compact row whenever the icon groups leave tight width.
          final stackTip =
              tipButton != null &&
              !iconOnly &&
              (constraints.maxWidth - iconWidthEstimate < 168 * tipTextScale);

          if (stackTip) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: groupedIcons),
                const GameDivider(indent: AppSpacing.sm),
                SizedBox(width: double.infinity, child: tipButton),
              ],
            );
          }

          return Row(
            children: [
              ...groupedIcons,
              if (tipButton != null) ...[
                const SizedBox(
                  width: 1,
                  height: 20,
                  child: ColoredBox(color: AppColors.dividerSoft),
                ),
                Expanded(flex: iconOnly ? 1 : 3, child: tipButton),
              ],
            ],
          );
        },
      ),
    );
  }
}
