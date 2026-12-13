import 'dart:math';

import 'package:chess_room/logic/move_calculation/move_classes/move_and_value.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';

import '../chess_board.dart';
import '../shared_functions.dart';
import 'move_calculation.dart';
import 'move_classes/move.dart';

const INITIAL_ALPHA = -40000;
const STALEMATE_ALPHA = -20000;
const INITIAL_BETA = 40000;
const STALEMATE_BETA = 20000;
const _mateScore = 30000;
const _maxQuiescenceDepth = 4;

class _SearchBudget {
  final Stopwatch? _clock;
  final int? _limitMs;
  int _nodes = 0;
  bool aborted = false;

  _SearchBudget(Duration? limit)
    : _clock = limit == null ? null : (Stopwatch()..start()),
      _limitMs = limit?.inMilliseconds;

  bool checkAborted() {
    if (aborted) return true;
    final limit = _limitMs;
    if (limit == null) return false;
    if ((++_nodes & 0xFF) == 0 && _clock!.elapsedMilliseconds >= limit) {
      aborted = true;
    }
    return aborted;
  }
}

Move? calculateAIMove(Map args) {
  final ChessBoard board = args['board'];
  if (board.possibleOpenings.isNotEmpty) {
    return _openingMove(board);
  }
  final Player player = args['aiPlayer'];
  final int difficulty = args['aiDifficulty'];
  final timeBudget = switch (difficulty) {
    <= 1 => null,
    <= 3 => const Duration(milliseconds: 900),
    <= 5 => const Duration(milliseconds: 1500),
    _ => const Duration(milliseconds: 2400),
  };
  return calculateBestMove(
    board,
    player,
    difficulty,
    timeBudget: timeBudget,
    useQuiescence: difficulty >= 2,
  );
}

Move? calculateBestMove(
  ChessBoard board,
  Player player,
  int searchDepth, {
  Duration? timeBudget,
  bool? useQuiescence,
}) {
  return evaluatePosition(
    board,
    player,
    searchDepth: searchDepth,
    timeBudget: timeBudget,
    useQuiescence: useQuiescence ?? (searchDepth >= 2),
  ).move;
}

/// Evaluates [board] for [player] using alpha-beta with MVV-LVA move ordering,
/// optional quiescence search on captures, and iterative deepening when a
/// [timeBudget] is supplied.
MoveAndValue evaluatePosition(
  ChessBoard board,
  Player player, {
  int searchDepth = 2,
  Duration? timeBudget,
  bool useQuiescence = true,
}) {
  final targetDepth = max(1, searchDepth);
  final rootMoves = allMoves(player, board, targetDepth);
  if (rootMoves.isEmpty) {
    if (kingInCheck(player, board)) {
      return MoveAndValue(
        null,
        player == Player.player1 ? -_mateScore : _mateScore,
      );
    }
    return MoveAndValue(null, 0);
  }
  if (rootMoves.length == 1 && timeBudget != null) {
    // Only one legal move exists; return immediately during timed play.
    return MoveAndValue(rootMoves.single, boardValue(board));
  }

  final budget = _SearchBudget(timeBudget);
  final startDepth = timeBudget == null ? targetDepth : 1;
  MoveAndValue? completedBest;

  for (var depth = startDepth; depth <= targetDepth; depth++) {
    final orderedRoot = _promoteMoveFirst(rootMoves, completedBest?.move);
    final result = _searchRoot(
      board,
      player,
      orderedRoot,
      depth,
      useQuiescence,
      budget,
    );
    if (budget.aborted && completedBest != null) {
      break;
    }
    if (result.move != null) {
      completedBest = result;
      // Stop early if a forced mate is found.
      if (result.value.abs() >= _mateScore - 64) {
        break;
      }
    }
  }
  return completedBest ?? MoveAndValue(rootMoves.first, boardValue(board));
}

List<Move> _promoteMoveFirst(List<Move> moves, Move? preferred) {
  if (preferred == null) return moves;
  final index = moves.indexOf(preferred);
  if (index <= 0) return moves;
  return [preferred, ...moves.sublist(0, index), ...moves.sublist(index + 1)];
}

MoveAndValue _searchRoot(
  ChessBoard board,
  Player player,
  List<Move> rootMoves,
  int maxDepth,
  bool useQuiescence,
  _SearchBudget budget,
) {
  var alpha = INITIAL_ALPHA;
  var beta = INITIAL_BETA;
  var bestMove = MoveAndValue(
    null,
    player == Player.player1 ? INITIAL_ALPHA : INITIAL_BETA,
  );

  for (final move in rootMoves) {
    if (budget.checkAborted() && bestMove.move != null) break;
    push(move, board, promotionType: move.promotionType);
    final score = _alphaBeta(
      board,
      oppositePlayer(player),
      1,
      maxDepth,
      alpha,
      beta,
      useQuiescence,
      budget,
    );
    pop(board);
    if (budget.aborted && bestMove.move != null) break;

    if (player == Player.player1) {
      if (bestMove.move == null || score > bestMove.value) {
        bestMove = MoveAndValue(move, score);
      }
      alpha = max(alpha, bestMove.value);
    } else {
      if (bestMove.move == null || score < bestMove.value) {
        bestMove = MoveAndValue(move, score);
      }
      beta = min(beta, bestMove.value);
    }
  }
  return bestMove;
}

int _alphaBeta(
  ChessBoard board,
  Player player,
  int depth,
  int maxDepth,
  int alpha,
  int beta,
  bool useQuiescence,
  _SearchBudget budget,
) {
  if (budget.checkAborted()) {
    return boardValue(board);
  }
  if (hasInsufficientMaterial(board) || board.halfmoveClock >= 100) {
    return 0;
  }
  if (depth >= maxDepth) {
    return useQuiescence
        ? _quiescence(board, player, alpha, beta, 0, budget)
        : boardValue(board);
  }

  final moves = allMoves(player, board, maxDepth);
  if (moves.isEmpty) {
    if (kingInCheck(player, board)) {
      return player == Player.player1
          ? -_mateScore + depth
          : _mateScore - depth;
    }
    return 0;
  }

  if (player == Player.player1) {
    var best = INITIAL_ALPHA;
    for (final move in moves) {
      push(move, board, promotionType: move.promotionType);
      final score = _alphaBeta(
        board,
        Player.player2,
        depth + 1,
        maxDepth,
        alpha,
        beta,
        useQuiescence,
        budget,
      );
      pop(board);
      if (score > best) best = score;
      if (best > alpha) alpha = best;
      if (alpha >= beta || budget.aborted) break;
    }
    return best;
  } else {
    var best = INITIAL_BETA;
    for (final move in moves) {
      push(move, board, promotionType: move.promotionType);
      final score = _alphaBeta(
        board,
        Player.player1,
        depth + 1,
        maxDepth,
        alpha,
        beta,
        useQuiescence,
        budget,
      );
      pop(board);
      if (score < best) best = score;
      if (best < beta) beta = best;
      if (beta <= alpha || budget.aborted) break;
    }
    return best;
  }
}

int _quiescence(
  ChessBoard board,
  Player player,
  int alpha,
  int beta,
  int qDepth,
  _SearchBudget budget,
) {
  final standPat = boardValue(board);
  if (qDepth >= _maxQuiescenceDepth || budget.checkAborted()) {
    return standPat;
  }

  if (player == Player.player1) {
    if (standPat >= beta) return beta;
    if (standPat > alpha) alpha = standPat;
    for (final move in tacticalMoves(player, board)) {
      push(move, board, promotionType: move.promotionType);
      final score = _quiescence(
        board,
        Player.player2,
        alpha,
        beta,
        qDepth + 1,
        budget,
      );
      pop(board);
      if (score >= beta) return beta;
      if (score > alpha) alpha = score;
      if (budget.aborted) break;
    }
    return alpha;
  } else {
    if (standPat <= alpha) return alpha;
    if (standPat < beta) beta = standPat;
    for (final move in tacticalMoves(player, board)) {
      push(move, board, promotionType: move.promotionType);
      final score = _quiescence(
        board,
        Player.player1,
        alpha,
        beta,
        qDepth + 1,
        budget,
      );
      pop(board);
      if (score <= alpha) return alpha;
      if (score < beta) beta = score;
      if (budget.aborted) break;
    }
    return beta;
  }
}

Move _openingMove(ChessBoard board) {
  List<Move> possibleMoves = board.possibleOpenings
      .map((opening) => opening[board.moveCount])
      .toList();
  return possibleMoves[Random.secure().nextInt(possibleMoves.length)];
}
