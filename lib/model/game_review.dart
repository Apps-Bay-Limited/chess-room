import 'dart:math';

import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';

class MoveReviewRecord {
  final int moveIndex;
  final Player player;
  final Move playedMove;
  final Move bestMove;
  final int evaluationLoss;
  final String positionBeforeFen;

  const MoveReviewRecord({
    required this.moveIndex,
    required this.player,
    required this.playedMove,
    required this.bestMove,
    required this.evaluationLoss,
    required this.positionBeforeFen,
  });

  double get pawnsLost => evaluationLoss / 100;

  static MoveReviewRecord? biggestMistake(
    Iterable<MoveReviewRecord> records, {
    Player? player,
  }) {
    MoveReviewRecord? biggest;
    for (final record in records) {
      if (player != null && record.player != player) continue;
      if (record.evaluationLoss > (biggest?.evaluationLoss ?? 0)) {
        biggest = record;
      }
    }
    return biggest;
  }

  Map<String, Object?> toJson() => {
    'moveIndex': moveIndex,
    'player': player.name,
    'playedMove': _moveToJson(playedMove),
    'bestMove': _moveToJson(bestMove),
    'evaluationLoss': evaluationLoss,
    'positionBeforeFen': positionBeforeFen,
  };

  factory MoveReviewRecord.fromJson(Map<String, Object?> json) {
    return MoveReviewRecord(
      moveIndex: json['moveIndex']! as int,
      player: Player.values.byName(json['player']! as String),
      playedMove: _moveFromJson(
        Map<String, Object?>.from(json['playedMove']! as Map),
      ),
      bestMove: _moveFromJson(
        Map<String, Object?>.from(json['bestMove']! as Map),
      ),
      evaluationLoss: json['evaluationLoss']! as int,
      positionBeforeFen: json['positionBeforeFen']! as String,
    );
  }

  static MoveReviewRecord analyze({
    required ChessBoard board,
    required Move playedMove,
    required Player player,
    required int moveIndex,
  }) {
    final positionBefore = chessPositionToFen(board, player);
    final defender = oppositePlayer(player);
    var bestMove = playedMove;
    var loss = 0;
    if (!isImmediateMate(board, playedMove, player)) {
      final candidates = allMoves(player, board, 1);
      final matingMove = candidates
          .where((move) => _mateAfterLegalMove(board, move, defender))
          .firstOrNull;
      bestMove = matingMove ?? candidates.firstOrNull ?? playedMove;
      final bestEvaluation = _evaluationAfter(board, bestMove);
      final playedEvaluation = _evaluationAfter(board, playedMove);
      final materialLoss = player == Player.player1
          ? bestEvaluation - playedEvaluation
          : playedEvaluation - bestEvaluation;
      // A missed immediate mate remains a blunder after a material gain.
      loss = max(matingMove == null ? 0 : 300, materialLoss);
    }

    return MoveReviewRecord(
      moveIndex: moveIndex,
      player: player,
      playedMove: _copyMove(playedMove),
      bestMove: _copyMove(bestMove),
      evaluationLoss: loss,
      positionBeforeFen: positionBefore,
    );
  }

  /// Checks a recorded move against the position before testing for mate.
  static bool isImmediateMate(ChessBoard board, Move move, Player player) {
    if (move.from < 0 ||
        move.from >= board.tiles.length ||
        move.to < 0 ||
        move.to >= board.tiles.length) {
      return false;
    }
    final piece = board.tiles[move.from];
    if (piece == null || piece.player != player) return false;
    final promotes =
        piece.type == ChessPieceType.pawn &&
        (tileToRow(move.to) == 0 || tileToRow(move.to) == 7);
    final promotionIsLegal = switch (move.promotionType) {
      ChessPieceType.promotion => !promotes,
      ChessPieceType.queen ||
      ChessPieceType.rook ||
      ChessPieceType.bishop ||
      ChessPieceType.knight => promotes,
      _ => false,
    };
    return promotionIsLegal &&
        movesForPiece(piece, board).contains(move.to) &&
        _mateAfterLegalMove(board, move, oppositePlayer(player));
  }

  static bool _mateAfterLegalMove(
    ChessBoard board,
    Move move,
    Player defender,
  ) {
    push(move, board, promotionType: move.promotionType);
    try {
      return kingInCheck(defender, board) && hasNoLegalMoves(defender, board);
    } finally {
      pop(board);
    }
  }

  static int _evaluationAfter(ChessBoard board, Move move) {
    push(move, board, promotionType: move.promotionType);
    try {
      return boardValue(board);
    } finally {
      pop(board);
    }
  }

  static Move _copyMove(Move move) =>
      Move(move.from, move.to, promotionType: move.promotionType);
}

Map<String, Object?> _moveToJson(Move move) => {
  'from': move.from,
  'to': move.to,
  'promotionType': move.promotionType.name,
};

Move _moveFromJson(Map<String, Object?> json) => Move(
  json['from']! as int,
  json['to']! as int,
  promotionType: ChessPieceType.values.byName(
    json['promotionType'] as String? ?? ChessPieceType.promotion.name,
  ),
);

String tileName(int tile) {
  final file = String.fromCharCode(97 + tile % 8);
  final rank = 8 - tile ~/ 8;
  return '$file$rank';
}

String readableMove(Move move) =>
    '${tileName(move.from)} → ${tileName(move.to)}';
