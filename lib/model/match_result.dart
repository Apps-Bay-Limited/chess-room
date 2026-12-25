import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';

enum MatchOutcome { win, loss, draw }

/// How a finished match is announced: who won, and why it ended.
class MatchResult {
  /// Seen from the player's side against the AI. Between two players nobody is
  /// addressed, so every decided match counts as a win.
  final MatchOutcome outcome;

  /// The winning side, or null for a draw.
  final Player? winner;
  final String title;
  final String reason;

  const MatchResult._({
    required this.outcome,
    required this.winner,
    required this.title,
    required this.reason,
  });

  factory MatchResult.of(AppModel model, S strings) {
    if (model.isDraw) {
      final (title, reason) = _split(drawText(model.drawReason, strings));
      return MatchResult._(
        outcome: MatchOutcome.draw,
        winner: null,
        title: title,
        reason: reason,
      );
    }

    // The side to move is the one that lost.
    final loser = model.turn;
    final winner = oppositePlayer(loser);
    if (model.playingWithAI) {
      final won = winner == model.playerSide;
      return MatchResult._(
        outcome: won ? MatchOutcome.win : MatchOutcome.loss,
        winner: winner,
        title: won ? '${strings.You_Win}!' : strings.You_Lose,
        reason: model.resigned
            ? strings.You_Resigned
            : _decisiveReason(model, strings),
      );
    }
    if (model.resigned) {
      final (title, reason) = _split(
        loser == Player.player1
            ? strings.White_Resigned
            : strings.Black_Resigned,
      );
      return MatchResult._(
        outcome: MatchOutcome.win,
        winner: winner,
        title: title,
        reason: reason,
      );
    }
    return MatchResult._(
      outcome: MatchOutcome.win,
      winner: winner,
      title: winner == Player.player1 ? strings.White_Wins : strings.Black_Wins,
      reason: _decisiveReason(model, strings),
    );
  }

  static String _decisiveReason(AppModel model, S strings) =>
      model.lostOnTime ? strings.Time_Ran_Out : strings.Theme_Checkmate;

  static String drawText(DrawReason? reason, S strings) => switch (reason) {
    DrawReason.insufficientMaterial => strings.Draw_Insufficient_Material,
    DrawReason.threefoldRepetition => strings.Draw_Threefold_Repetition,
    DrawReason.fiftyMoveRule => strings.Draw_Fifty_Move_Rule,
    DrawReason.agreement => strings.Draw_By_Agreement,
    DrawReason.stalemate || null => strings.Draw_Stalemate,
  };

  /// Draws and resignations are translated as one "result · reason" text.
  static (String, String) _split(String text) {
    final parts = text.split(' · ');
    return parts.length == 2 ? (parts[0], parts[1]) : (text, '');
  }
}
