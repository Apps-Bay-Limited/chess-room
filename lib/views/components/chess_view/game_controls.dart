import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';

import 'game_info_and_controls/moves_undo_redo_row/match_end_buttons.dart';
import 'game_info_and_controls/moves_undo_redo_row/restart_game_button.dart';
import 'game_info_and_controls/moves_undo_redo_row/rounded_icon_button.dart';
import 'game_tip_button.dart';

/// The match actions, on one or two rows.
///
/// Every button stays for the whole match and is only disabled, so the card
/// never changes its height above the board.
class GameControls extends StatelessWidget {
  static const _padding = EdgeInsets.symmetric(horizontal: AppSpacing.xs);
  static const _dividerHeight = 0.7;

  final AppModel appModel;

  /// Leaves the suggestion button its icon only, rather than giving its label
  /// a second row.
  final bool singleRow;

  const GameControls({
    super.key,
    required this.appModel,
    this.singleRow = false,
  });

  /// How many rows the card needs to show the suggestion label at [width].
  static int rowsFor(BuildContext context, AppModel appModel, double width) =>
      !appModel.showTipButton ||
          _tipLabelFits(context, appModel, width - _padding.horizontal)
      ? 1
      : 2;

  static double heightOf(int rows) =>
      rows * kMinTouchTarget + (rows - 1) * _dividerHeight;

  /// Whether every button keeps a full touch target on a single row.
  static bool iconsFit(AppModel appModel, double width) =>
      width - _padding.horizontal >=
      (_iconCount(appModel) + 1) * kMinTouchTarget + 2;

  static int _iconCount(AppModel appModel) =>
      (appModel.allowUndoRedo ? 2 : 0) +
      1 +
      (appModel.game == null
          ? 0
          : appModel.playingWithAI
          ? 1
          : 2);

  static bool _tipLabelFits(
    BuildContext context,
    AppModel appModel,
    double width,
  ) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final icons = _iconCount(appModel) * kMinTouchTarget + 16;
    return width - icons >= 168 * textScale;
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final game = appModel.game;
    final againstAI = appModel.playingWithAI;
    final canChangeMoves = game != null && !(againstAI && appModel.isAIsTurn);
    final movesPerTurn = againstAI ? 2 : 1;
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
      if (game != null) ...[
        if (!againstAI) OfferDrawButton(appModel: appModel),
        ResignGameButton(appModel: appModel),
      ],
    ];

    const separator = SizedBox(
      width: 1,
      height: 20,
      child: ColoredBox(color: AppColors.dividerSoft),
    );
    final groupedIcons = <Widget>[
      for (final button in historyButtons) Expanded(child: button),
      if (historyButtons.isNotEmpty) separator,
      for (final button in matchButtons) Expanded(child: button),
    ];

    return GameCard(
      padding: _padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (!appModel.showTipButton) return Row(children: groupedIcons);
          final labelFits = _tipLabelFits(
            context,
            appModel,
            constraints.maxWidth,
          );
          final iconOnly = singleRow && !labelFits;
          final tipButton = GameTipButton(
            key: const ValueKey('game-tip-button'),
            label: strings.Tip,
            iconOnly: iconOnly,
            isLoading: appModel.tipInProgress,
            onTap:
                appModel.gameOver ||
                    appModel.isAIsTurn ||
                    appModel.tipInProgress
                ? null
                : game?.showTip,
          );

          if (!labelFits && !iconOnly) {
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
              separator,
              Expanded(flex: iconOnly ? 1 : 3, child: tipButton),
            ],
          );
        },
      ),
    );
  }
}
