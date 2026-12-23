import 'dart:math';

import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';

import 'move_classes/move.dart';

/// Identifies a position by its pieces, the side to move, castling rights and
/// any en passant capture that is really available.
int positionHash(ChessBoard board, Player sideToMove) {
  var hash = sideToMove == Player.player1 ? 0 : _keys.blackToMove;
  for (final pieces in [board.player1Pieces, board.player2Pieces]) {
    for (final piece in pieces) {
      hash ^= _keys.pieces[_pieceIndex(piece) * 64 + piece.tile];
    }
  }
  if (board.player1King?.moveCount == 0) {
    hash ^= _castlingHash(board.player1Rooks);
  }
  if (board.player2King?.moveCount == 0) {
    hash ^= _castlingHash(board.player2Rooks);
  }
  final pawn = board.enPassantPiece;
  if (pawn != null && pawn.player != sideToMove) {
    final col = pawn.tile % 8;
    if ((col > 0 && _isPawn(board.tiles[pawn.tile - 1], sideToMove)) ||
        (col < 7 && _isPawn(board.tiles[pawn.tile + 1], sideToMove))) {
      hash ^= _keys.enPassant[col];
    }
  }
  return hash;
}

int _pieceIndex(ChessPiece piece) =>
    piece.type.index * 2 + (piece.player == Player.player1 ? 0 : 1);

int _castlingHash(List<ChessPiece> rooks) {
  var hash = 0;
  for (final rook in rooks) {
    if (rook.moveCount == 0) hash ^= _keys.castling[rook.tile];
  }
  return hash;
}

bool _isPawn(ChessPiece? piece, Player player) =>
    piece != null &&
    piece.type == ChessPieceType.pawn &&
    piece.player == player;

final _keys = _HashKeys(Random(64));

class _HashKeys {
  final List<int> pieces;
  final List<int> castling;
  final List<int> enPassant;
  final int blackToMove;

  _HashKeys(Random random)
    : pieces = _fill(random, ChessPieceType.values.length * 2 * 64),
      castling = _fill(random, 64),
      enPassant = _fill(random, 8),
      blackToMove = _next(random);

  static List<int> _fill(Random random, int count) =>
      List.generate(count, (_) => _next(random), growable: false);

  static int _next(Random random) =>
      random.nextInt(1 << 30) * (1 << 22) + random.nextInt(1 << 22);
}

/// The positions leading to the one being searched, so that the search can
/// score a repeated position as the draw it is heading for.
class PositionPath {
  final List<int> _hashes;

  /// [history] holds the repetition keys of the game so far, oldest first.
  PositionPath(List<String> history, ChessBoard board, Player sideToMove)
    : _hashes = [
        // Nothing before the last capture or pawn move can come back.
        for (final key in history.skip(
          max(0, history.length - board.halfmoveClock - 1),
        ))
          _hashOfKey(key),
      ] {
    final current = positionHash(board, sideToMove);
    if (_hashes.isEmpty || _hashes.last != current) _hashes.add(current);
  }

  static int _hashOfKey(String key) {
    final position = chessPositionFromFen(key);
    return positionHash(position.board, position.activePlayer);
  }

  void push(int hash) => _hashes.add(hash);

  void pop() => _hashes.removeLast();

  /// Whether the position about to be pushed has already been on the board.
  /// One earlier occurrence is enough: whoever is ahead should make progress
  /// rather than wait for the third.
  bool repeats(int hash, int halfmoveClock) {
    final oldest = max(0, _hashes.length - halfmoveClock);
    for (var i = _hashes.length - 4; i >= oldest; i -= 2) {
      if (_hashes[i] == hash) return true;
    }
    return false;
  }
}

enum ScoreBound { exact, atLeast, atMost }

class SearchedPosition {
  final int hash;
  final int depthLeft;
  final int score;
  final ScoreBound bound;
  final Move? bestMove;

  const SearchedPosition(
    this.hash,
    this.depthLeft,
    this.score,
    this.bound,
    this.bestMove,
  );
}

/// Results already found for positions reachable through several move orders.
class SearchMemory {
  static const _size = 1 << 16;

  final _positions = List<SearchedPosition?>.filled(_size, null);
  final _killers = <int, List<Move?>>{};

  SearchedPosition? lookup(int hash) {
    final found = _positions[hash & (_size - 1)];
    return found?.hash == hash ? found : null;
  }

  void store(SearchedPosition position) {
    final slot = position.hash & (_size - 1);
    final current = _positions[slot];
    if (current == null ||
        current.hash != position.hash ||
        position.depthLeft >= current.depthLeft) {
      _positions[slot] = position;
    }
  }

  /// Quiet moves that recently refuted a sibling position at this [ply].
  List<Move?> killersAt(int ply) => _killers[ply] ??= [null, null];

  void addKiller(int ply, Move move) {
    final killers = killersAt(ply);
    final latest = killers[0];
    if (latest != null && latest.from == move.from && latest.to == move.to) {
      return;
    }
    killers[1] = latest;
    killers[0] = move;
  }
}
