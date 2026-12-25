import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/match_result.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../../../../generated/l10n.dart';

/// One line above the board: whose turn it is, a check, or the match length
/// once the result panel has taken over.
class GameStatus extends StatelessWidget {
  final bool showResult;

  const GameStatus({super.key, this.showResult = true});

  static const MatchCue _noCue = (
    checkedPlayer: null,
    finalMoveLanded: false,
    quietReply: false,
  );

  @override
  Widget build(BuildContext context) {
    return Consumer<AppModel>(
      builder: (context, appModel, _) {
        final game = appModel.game;
        if (game == null) return _buildLine(context, appModel, _noCue);
        return ValueListenableBuilder<MatchCue>(
          valueListenable: game.cue,
          builder: (context, cue, _) => _buildLine(context, appModel, cue),
        );
      },
    );
  }

  Widget _buildLine(BuildContext context, AppModel appModel, MatchCue cue) {
    final strings = S.of(context);
    final result = appModel.gameOver ? MatchResult.of(appModel, strings) : null;
    if (result != null && showResult) {
      return _StatusLine(
        semanticLabel: '${result.title}\n${result.reason}',
        marker: const Icon(
          CupertinoIcons.flag_fill,
          size: 12,
          color: AppColors.textSecondary,
        ),
        child: Text(
          strings.Move_Count((appModel.moveMetaList.length / 2).ceil()),
          style: AppTypography.bodyMuted,
        ),
      );
    }

    // The rules pass the turn on at once. On screen a deciding move is still
    // its mover's until it lands, and so is a move the AI answers right away.
    final landed = result != null && cue.finalMoveLanded;
    var side = result == null ? appModel.turn : oppositePlayer(appModel.turn);
    final againstAI = appModel.playingWithAI;
    if (againstAI && side != appModel.playerSide && cue.quietReply) {
      side = appModel.playerSide;
    }
    final aiThinking = againstAI && side != appModel.playerSide && !landed;
    final turnText = againstAI
        ? (aiThinking ? strings.AI_is_thinking : strings.Your_Turn)
        : side == Player.player1
        ? strings.Whites_Turn
        : strings.Blacks_Turn;
    final announcedCheck = result == null
        ? _checkText(appModel.game?.currentCheckedPlayer, strings)
        : null;
    final visibleCheck = landed ? null : _checkText(cue.checkedPlayer, strings);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return _StatusLine(
      semanticLabel: result != null
          ? result.reason
          : announcedCheck == null
          ? turnText
          : '$turnText. $announcedCheck',
      marker: aiThinking
          ? CupertinoActivityIndicator(
              animating: !reduceMotion,
              radius: 7,
              color: AppColors.accent,
            )
          : _TurnMarker(
              key: ValueKey(side),
              color: side == Player.player1
                  ? AppColors.textPrimary
                  : AppColors.surfaceDeep,
              reduceMotion: reduceMotion,
            ),
      child: visibleCheck != null
          ? _CheckWarning(label: visibleCheck)
          : Text(
              landed ? result.reason : turnText,
              style: AppTypography.bodyMuted.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
    );
  }

  static String? _checkText(Player? checked, S strings) => switch (checked) {
    Player.player1 => strings.White_In_Check,
    Player.player2 => strings.Black_In_Check,
    _ => null,
  };
}

/// Shrinks a long text instead of wrapping it, which would push the board down.
class _StatusLine extends StatelessWidget {
  final String semanticLabel;
  final Widget marker;
  final Widget child;

  const _StatusLine({
    required this.semanticLabel,
    required this.marker,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Row(
        children: [
          SizedBox.square(dimension: 14, child: Center(child: marker)),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckWarning extends StatelessWidget {
  final String label;

  const _CheckWarning({required this.label});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.errorSoft,
        border: Border.all(color: AppColors.error.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 3,
        ),
        child: Text(
          label,
          style: AppTypography.bodyMuted.copyWith(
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
  final bool reduceMotion;

  const _TurnMarker({
    super.key,
    required this.color,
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
                color: AppColors.accent.withValues(alpha: 0.35 * pulse),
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
