import 'dart:math';

import 'package:chess_room/logic/move_calculation/move_classes/move_and_value.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';

import '../chess_board.dart';
import '../chess_piece.dart';
import '../shared_functions.dart';
import 'move_calculation.dart';
import 'move_classes/move.dart';
import 'search_memory.dart';

const INITIAL_ALPHA = -40000;
const INITIAL_BETA = 40000;
const _mateScore = 30000;
const _forcedMate = _mateScore - 64;
const _maxQuiescenceDepth = 4;
const _maxCheckExtensionPly = 24;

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

  /// Each extra ply costs several times the ones before it, so a deeper pass
  /// started this late would only keep the player waiting.
  bool get allowsDeeperPass {
    final limit = _limitMs;
    return limit == null || _clock!.elapsedMilliseconds * 2 < limit;
  }
}

/// What one search shares between its positions.
class _Search {
  final ChessBoard board;
  final PositionPath path;
  final SearchMemory memory = SearchMemory();
  final _SearchBudget budget;
  final bool useQuiescence;

  /// Looks deeper into forcing lines and less deeply into unpromising ones.
  final bool selective;

  _Search(
    this.board,
    this.path,
    this.budget, {
    required this.useQuiescence,
    required this.selective,
  });
}

/// How far the AI looks ahead at a difficulty, and for how long.
///
/// Easy, Medium and Hard stop at a fixed depth. Extreme searches selectively
/// and keeps going deeper until its time is up, which keeps it ahead of Hard on
/// slower devices too.
({int depth, Duration? time, bool selective}) aiSearchLimits(int difficulty) =>
    switch (difficulty) {
      <= 1 => (depth: 1, time: null, selective: false),
      <= 3 => (
        depth: 3,
        time: const Duration(milliseconds: 900),
        selective: false,
      ),
      <= 5 => (
        depth: 5,
        time: const Duration(milliseconds: 1500),
        selective: false,
      ),
      _ => (
        depth: 20,
        time: const Duration(milliseconds: 2400),
        selective: true,
      ),
    };

/// Runs in a background isolate. `history` lists the repetition keys of the
/// game so far, which lets the AI avoid repeating itself into a draw.
Move? calculateAIMove(Map args) {
  final ChessBoard board = args['board'];
  if (board.possibleOpenings.isNotEmpty) {
    return _openingMove(board);
  }
  final Player player = args['aiPlayer'];
  final int difficulty = args['aiDifficulty'];
  final limits = aiSearchLimits(difficulty);
  final pieces = board.player1Pieces.length + board.player2Pieces.length;
  // Few pieces mean few moves, and mating a bare king needs a longer view.
  final extraDepth = difficulty > 1 && pieces <= 5 ? 2 : 0;
  return evaluatePosition(
    board,
    player,
    searchDepth: limits.depth + extraDepth,
    timeBudget: limits.time,
    useQuiescence: difficulty >= 2,
    selective: limits.selective,
    history: args['history'] ?? const [],
  ).move;
}

Move? calculateBestMove(
  ChessBoard board,
  Player player,
  int searchDepth, {
  Duration? timeBudget,
  bool? useQuiescence,
  List<String> history = const [],
}) {
  return evaluatePosition(
    board,
    player,
    searchDepth: searchDepth,
    timeBudget: timeBudget,
    useQuiescence: useQuiescence ?? (searchDepth >= 2),
    history: history,
  ).move;
}

/// Evaluates [board] for [player] using alpha-beta with MVV-LVA move ordering,
/// optional quiescence search on captures, and iterative deepening when a
/// [timeBudget] is supplied. A [selective] search sees further in the same time
/// but may overlook a quiet reply near its horizon.
MoveAndValue evaluatePosition(
  ChessBoard board,
  Player player, {
  int searchDepth = 2,
  Duration? timeBudget,
  bool useQuiescence = true,
  bool selective = false,
  List<String> history = const [],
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
    return MoveAndValue(rootMoves.single, _evaluate(board));
  }

  final search = _Search(
    board,
    PositionPath(history, board, player),
    _SearchBudget(timeBudget),
    useQuiescence: useQuiescence,
    selective: selective,
  );
  MoveAndValue? best;
  for (
    var depth = timeBudget == null ? targetDepth : 1;
    depth <= targetDepth;
    depth++
  ) {
    final result = _searchRoot(
      search,
      player,
      _promoteMoveFirst(rootMoves, best?.move),
      depth,
    );
    // A pass that ran out of time still counts: it began with the previous
    // best move, so anything it returns has been compared with that move.
    if (result.move != null) best = result;
    if (search.budget.aborted ||
        !search.budget.allowsDeeperPass ||
        (best != null && best.value.abs() >= _forcedMate)) {
      break;
    }
  }
  return best ?? MoveAndValue(rootMoves.first, _evaluate(board));
}

List<Move> _promoteMoveFirst(List<Move> moves, Move? preferred) {
  if (preferred == null) return moves;
  final index = moves.indexWhere((move) => identical(move, preferred));
  if (index <= 0) return moves;
  return [preferred, ...moves.sublist(0, index), ...moves.sublist(index + 1)];
}

/// The best of the moves searched in time, or no move if there were none.
MoveAndValue _searchRoot(
  _Search search,
  Player player,
  List<Move> rootMoves,
  int depth,
) {
  final board = search.board;
  final maximizing = player == Player.player1;
  var alpha = INITIAL_ALPHA;
  var beta = INITIAL_BETA;
  final best = MoveAndValue(null, maximizing ? INITIAL_ALPHA : INITIAL_BETA);

  for (final move in rootMoves) {
    push(move, board, promotionType: move.promotionType);
    final score = _alphaBeta(
      search,
      oppositePlayer(player),
      1,
      depth - 1,
      alpha,
      beta,
    );
    pop(board);
    if (search.budget.aborted) break;

    if (best.move == null ||
        (maximizing ? score > best.value : score < best.value)) {
      best
        ..move = move
        ..value = score;
    }
    if (maximizing) {
      alpha = max(alpha, best.value);
    } else {
      beta = min(beta, best.value);
    }
  }
  return best;
}

int _alphaBeta(
  _Search search,
  Player player,
  int ply,
  int depthLeft,
  int alpha,
  int beta, {
  bool mayPass = true,
}) {
  final board = search.board;
  if (search.budget.checkAborted()) return _evaluate(board);
  if (hasInsufficientMaterial(board)) return 0;
  if (board.halfmoveClock >= 100) {
    // Checkmate on the last move of the count still wins.
    return kingInCheck(player, board) && hasNoLegalMoves(player, board)
        ? _matedScore(player, ply)
        : 0;
  }

  final inCheck = search.selective && kingInCheck(player, board);
  // Follow a check to its end instead of judging the position in the middle.
  if (inCheck && ply < _maxCheckExtensionPly) depthLeft++;
  // A position cannot return in fewer than four reversible moves.
  final canRepeat = board.halfmoveClock >= 4;
  var hash = 0;
  if (canRepeat || depthLeft > 0) {
    hash = positionHash(board, player);
    if (canRepeat && search.path.repeats(hash, board.halfmoveClock)) return 0;
  }
  if (depthLeft <= 0) {
    return search.useQuiescence
        ? _quiescence(search, player, alpha, beta, 0)
        : _evaluate(board);
  }

  final known = search.memory.lookup(hash);
  if (known != null && known.depthLeft >= depthLeft) {
    final score = _scoreFromMemory(known.score, ply);
    if (known.bound == ScoreBound.exact ||
        (known.bound == ScoreBound.atLeast && score >= beta) ||
        (known.bound == ScoreBound.atMost && score <= alpha)) {
      return score;
    }
  }

  final maximizing = player == Player.player1;
  final startAlpha = alpha;
  final startBeta = beta;
  if (search.selective && mayPass && depthLeft >= 3 && !inCheck) {
    final cutoff = _cutoffAfterPassing(
      search,
      player,
      ply,
      depthLeft,
      hash,
      alpha,
      beta,
    );
    if (cutoff != null) return cutoff;
  }
  var tried = 0;
  var best = maximizing ? INITIAL_ALPHA : INITIAL_BETA;
  Move? bestMove;
  search.path.push(hash);
  for (final move in pseudoLegalMoves(
    player,
    board,
    first: known?.bestMove,
    killers: search.memory.killersAt(ply),
  )) {
    final quiet =
        board.tiles[move.to] == null &&
        move.promotionType == ChessPieceType.promotion;
    push(move, board, promotionType: move.promotionType);
    if (kingInCheck(player, board)) {
      pop(board);
      continue;
    }
    int scoreAt(int depth) =>
        _alphaBeta(search, oppositePlayer(player), ply + 1, depth, alpha, beta);
    // Moves are tried best first. Glance at a late quiet move, and look
    // properly only if it turns out better than expected.
    final glance =
        search.selective &&
        quiet &&
        ++tried > 4 &&
        depthLeft >= 3 &&
        !inCheck &&
        !kingInCheck(oppositePlayer(player), board);
    var score = scoreAt(depthLeft - (glance ? 2 : 1));
    if (glance && (maximizing ? score > alpha : score < beta)) {
      score = scoreAt(depthLeft - 1);
    }
    pop(board);
    if (bestMove == null || (maximizing ? score > best : score < best)) {
      best = score;
      bestMove = move;
    }
    if (maximizing) {
      alpha = max(alpha, best);
    } else {
      beta = min(beta, best);
    }
    if (search.budget.aborted) break;
    if (alpha >= beta) {
      if (quiet) search.memory.addKiller(ply, move);
      break;
    }
  }
  search.path.pop();

  if (bestMove == null) {
    return kingInCheck(player, board) ? _matedScore(player, ply) : 0;
  }
  if (!search.budget.aborted) {
    search.memory.store(
      SearchedPosition(
        hash,
        depthLeft,
        _scoreForMemory(best, ply),
        best <= startAlpha
            ? ScoreBound.atMost
            : best >= startBeta
            ? ScoreBound.atLeast
            : ScoreBound.exact,
        bestMove,
      ),
    );
  }
  return best;
}

/// Lets the opponent move twice. If that still does not bring the score back
/// inside the window, no real move needs to be searched here.
int? _cutoffAfterPassing(
  _Search search,
  Player player,
  int ply,
  int depthLeft,
  int hash,
  int alpha,
  int beta,
) {
  final board = search.board;
  final maximizing = player == Player.player1;
  final bound = maximizing ? beta : alpha;
  // Having to move can be a disadvantage when only pawns are left.
  final hasPieces = piecesForPlayer(player, board).any(
    (piece) =>
        piece.type != ChessPieceType.king && piece.type != ChessPieceType.pawn,
  );
  if (!hasPieces || bound.abs() >= _forcedMate) return null;
  final standing = _evaluate(board);
  if (maximizing ? standing < beta : standing > alpha) return null;

  final enPassantPiece = board.enPassantPiece;
  final halfmoveClock = board.halfmoveClock;
  board
    ..enPassantPiece = null
    ..halfmoveClock = 0; // A passed turn cannot take part in a repetition.
  search.path.push(hash);
  final score = _alphaBeta(
    search,
    oppositePlayer(player),
    ply + 1,
    depthLeft - 3,
    maximizing ? beta - 1 : alpha,
    maximizing ? beta : alpha + 1,
    mayPass: false,
  );
  search.path.pop();
  board
    ..enPassantPiece = enPassantPiece
    ..halfmoveClock = halfmoveClock;
  if (search.budget.aborted) return null;
  return (maximizing ? score >= beta : score <= alpha) ? bound : null;
}

int _matedScore(Player loser, int ply) =>
    loser == Player.player1 ? -_mateScore + ply : _mateScore - ply;

// Mates are scored by their distance from the root. Memory keeps the distance
// from the stored position, which can be reached at different depths.
int _scoreForMemory(int score, int ply) => score >= _forcedMate
    ? score + ply
    : score <= -_forcedMate
    ? score - ply
    : score;

int _scoreFromMemory(int score, int ply) => score >= _forcedMate
    ? score - ply
    : score <= -_forcedMate
    ? score + ply
    : score;

int _quiescence(
  _Search search,
  Player player,
  int alpha,
  int beta,
  int qDepth,
) {
  final board = search.board;
  final standPat = _evaluate(board);
  if (qDepth >= _maxQuiescenceDepth || search.budget.checkAborted()) {
    return standPat;
  }

  final maximizing = player == Player.player1;
  if (maximizing) {
    if (standPat >= beta) return beta;
    alpha = max(alpha, standPat);
  } else {
    if (standPat <= alpha) return alpha;
    beta = min(beta, standPat);
  }
  for (final move in pseudoLegalMoves(player, board, tacticalOnly: true)) {
    push(move, board, promotionType: move.promotionType);
    if (kingInCheck(player, board)) {
      pop(board);
      continue;
    }
    final score = _quiescence(
      search,
      oppositePlayer(player),
      alpha,
      beta,
      qDepth + 1,
    );
    pop(board);
    if (maximizing) {
      if (score >= beta) return beta;
      alpha = max(alpha, score);
    } else {
      if (score <= alpha) return alpha;
      beta = min(beta, score);
    }
    if (search.budget.aborted) break;
  }
  return maximizing ? alpha : beta;
}

int _evaluate(ChessBoard board) => boardValue(board) + _bareKingChase(board);

/// Material alone gives the search nothing to aim for against a bare king.
/// Reward driving it to the edge and walking the other king closer.
int _bareKingChase(ChessBoard board) {
  final whiteBare = board.player1Pieces.length == 1;
  if (whiteBare == (board.player2Pieces.length == 1)) return 0;
  final bareKing = whiteBare ? board.player1King : board.player2King;
  final otherKing = whiteBare ? board.player2King : board.player1King;
  if (bareKing == null || otherKing == null) return 0;
  final row = tileToRow(bareKing.tile);
  final col = tileToCol(bareKing.tile);
  final int fromCenter = max(3 - row, row - 4) + max(3 - col, col - 4);
  final int apart =
      (row - tileToRow(otherKing.tile)).abs() +
      (col - tileToCol(otherKing.tile)).abs();
  final bonus = 20 * fromCenter + 8 * (14 - apart);
  return whiteBare ? -bonus : bonus;
}

Move _openingMove(ChessBoard board) {
  List<Move> possibleMoves = board.possibleOpenings
      .map((opening) => opening[board.moveCount])
      .toList();
  return possibleMoves[Random.secure().nextInt(possibleMoves.length)];
}
