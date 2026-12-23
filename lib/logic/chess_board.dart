import 'package:chess_room/logic/move_calculation/move_classes/move_stack_object.dart';
import 'package:chess_room/logic/move_calculation/openings.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';

import 'chess_piece.dart';
import 'move_calculation/move_calculation.dart';
import 'move_calculation/move_classes/move.dart';
import 'move_calculation/move_classes/move_meta.dart';
import 'move_calculation/piece_square_tables.dart';

const KING_ROW_PIECES = [
  ChessPieceType.rook,
  ChessPieceType.knight,
  ChessPieceType.bishop,
  ChessPieceType.queen,
  ChessPieceType.king,
  ChessPieceType.bishop,
  ChessPieceType.knight,
  ChessPieceType.rook
];

class ChessBoard {
  List<ChessPiece?> tiles = List.filled(64, null);
  List<MoveStackObject> moveStack = [];
  List<MoveStackObject> redoStack = [];
  List<ChessPiece> player1Pieces = [];
  List<ChessPiece> player2Pieces = [];
  List<ChessPiece> player1Rooks = [];
  List<ChessPiece> player2Rooks = [];
  List<ChessPiece> player1Queens = [];
  List<ChessPiece> player2Queens = [];
  ChessPiece? player1King;
  ChessPiece? player2King;
  ChessPiece? enPassantPiece;
  bool player1KingInCheck = false;
  bool player2KingInCheck = false;
  List<List<Move>> possibleOpenings = List.from(openings);
  int moveCount = 0;
  int halfmoveClock = 0;
  int initialFullmoveNumber = 1;

  ChessBoard() {
    _addPiecesForPlayer(Player.player1);
    _addPiecesForPlayer(Player.player2);
  }

  ChessBoard.empty();

  void _addPiecesForPlayer(Player player) {
    var kingRowOffset = player == Player.player1 ? 56 : 0;
    var pawnRowOffset = player == Player.player1 ? -8 : 8;
    var index = 0;
    for (var pieceType in KING_ROW_PIECES) {
      var id = player == Player.player1 ? index * 2 : index * 2 + 16;
      var piece = ChessPiece(id, pieceType, player, kingRowOffset + index);
      var pawn = ChessPiece(id + 1, ChessPieceType.pawn, player,
          kingRowOffset + pawnRowOffset + index);
      _setTile(piece.tile, piece, this);
      _setTile(pawn.tile, pawn, this);
      piecesForPlayer(player, this).addAll([piece, pawn]);
      if (piece.type == ChessPieceType.king) {
        player == Player.player1 ? player1King = piece : player2King = piece;
      } else if (piece.type == ChessPieceType.queen) {
        _queensForPlayer(player, this).add(piece);
      } else if (piece.type == ChessPieceType.rook) {
        rooksForPlayer(player, this).add(piece);
      }
      index++;
    }
  }
}

enum DrawReason {
  stalemate,
  insufficientMaterial,
  threefoldRepetition,
  fiftyMoveRule,
  agreement,
}

class ChessPosition {
  final ChessBoard board;
  final Player activePlayer;

  const ChessPosition(this.board, this.activePlayer);
}

const _castlingSquares = [
  ('K', Player.player1, 60, 63),
  ('Q', Player.player1, 60, 56),
  ('k', Player.player2, 4, 7),
  ('q', Player.player2, 4, 0),
];

ChessPosition chessPositionFromFen(String fen) {
  final fields = fen.trim().split(RegExp(r'\s+'));
  if (fields.length < 2) {
    throw const FormatException('FEN must include a board and active color.');
  }

  final ranks = fields.first.split('/');
  if (ranks.length != 8) {
    throw const FormatException('FEN board must contain eight ranks.');
  }

  final board = ChessBoard.empty();
  var id = 0;
  for (var row = 0; row < ranks.length; row++) {
    var col = 0;
    for (final symbol in ranks[row].split('')) {
      final emptySquares = int.tryParse(symbol);
      if (emptySquares != null) {
        col += emptySquares;
        continue;
      }
      if (col > 7) {
        throw const FormatException('FEN rank contains too many squares.');
      }

      final player =
          symbol == symbol.toUpperCase() ? Player.player1 : Player.player2;
      final type = _pieceTypeFromFen(symbol.toLowerCase());
      final tile = row * 8 + col;
      final piece = ChessPiece(id++, type, player, tile);
      if (type == ChessPieceType.king || type == ChessPieceType.rook) {
        piece.moveCount = 1;
      } else if (type == ChessPieceType.pawn && row != 1 && row != 6) {
        piece.moveCount = 1;
      }
      board.tiles[tile] = piece;
      piecesForPlayer(player, board).add(piece);
      if (type == ChessPieceType.king) {
        if (player == Player.player1) {
          board.player1King = piece;
        } else {
          board.player2King = piece;
        }
      } else if (type == ChessPieceType.queen) {
        _queensForPlayer(player, board).add(piece);
      } else if (type == ChessPieceType.rook) {
        rooksForPlayer(player, board).add(piece);
      }
      col++;
    }
    if (col != 8) {
      throw const FormatException('Every FEN rank must contain eight squares.');
    }
  }

  board.possibleOpenings = [];
  final activePlayer = fields[1] == 'b' ? Player.player2 : Player.player1;
  if (fields.length > 2) _restoreCastlingRights(board, fields[2]);
  if (fields.length > 3) _restoreEnPassant(board, activePlayer, fields[3]);
  if (fields.length > 4) {
    final halfmove = int.tryParse(fields[4]);
    if (halfmove != null && halfmove >= 0) board.halfmoveClock = halfmove;
  }
  if (fields.length > 5) {
    final fullmove = int.tryParse(fields[5]);
    if (fullmove != null && fullmove >= 1) {
      board.initialFullmoveNumber = fullmove;
    }
  }
  return ChessPosition(board, activePlayer);
}

void _restoreCastlingRights(ChessBoard board, String rights) {
  for (final (right, player, kingTile, rookTile) in _castlingSquares) {
    if (!rights.contains(right)) continue;
    final king = board.tiles[kingTile];
    final rook = board.tiles[rookTile];
    if (king?.type != ChessPieceType.king ||
        king?.player != player ||
        rook?.type != ChessPieceType.rook ||
        rook?.player != player) {
      continue;
    }
    king!.moveCount = 0;
    rook!.moveCount = 0;
  }
}

void _restoreEnPassant(ChessBoard board, Player player, String square) {
  final rank = player == Player.player1 ? 6 : 3;
  if (square.length != 2 || square[1] != '$rank') return;
  final col = square.codeUnitAt(0) - 97;
  if (col < 0 || col > 7) return;
  final target = (8 - rank) * 8 + col;
  final pawnTile = target + (player == Player.player1 ? 8 : -8);
  final pawn = board.tiles[pawnTile];
  if (board.tiles[target] == null &&
      pawn?.type == ChessPieceType.pawn &&
      pawn?.player == oppositePlayer(player)) {
    board.enPassantPiece = pawn;
  }
}

String chessPositionToFen(ChessBoard board, Player activePlayer) {
  return '${positionRepetitionKey(board, activePlayer)} '
      '${board.halfmoveClock} 1';
}

/// Returns the first four FEN fields (placement, active side, castling rights,
/// en passant target), which uniquely identify a position for repetition rules.
String positionRepetitionKey(ChessBoard board, Player activePlayer) {
  final ranks = <String>[];
  for (var row = 0; row < 8; row++) {
    final rank = StringBuffer();
    var emptySquares = 0;
    for (var col = 0; col < 8; col++) {
      final piece = board.tiles[row * 8 + col];
      if (piece == null) {
        emptySquares++;
        continue;
      }
      if (emptySquares > 0) {
        rank.write(emptySquares);
        emptySquares = 0;
      }
      var symbol = _pieceTypeToFen(piece.type);
      if (piece.player == Player.player1) {
        symbol = symbol.toUpperCase();
      }
      rank.write(symbol);
    }
    if (emptySquares > 0) {
      rank.write(emptySquares);
    }
    ranks.add(rank.toString());
  }
  final activeColor = activePlayer == Player.player1 ? 'w' : 'b';
  final castling = StringBuffer();
  for (final (right, player, kingTile, rookTile) in _castlingSquares) {
    final king = board.tiles[kingTile];
    final rook = board.tiles[rookTile];
    if (king?.type == ChessPieceType.king &&
        king?.player == player &&
        king?.moveCount == 0 &&
        rook?.type == ChessPieceType.rook &&
        rook?.player == player &&
        rook?.moveCount == 0) {
      castling.write(right);
    }
  }
  final rights = castling.isEmpty ? '-' : castling.toString();
  final pawn = board.enPassantPiece;
  final enPassant = pawn != null && pawn.player == oppositePlayer(activePlayer)
      ? '${String.fromCharCode(97 + tileToCol(pawn.tile))}'
          '${pawn.player == Player.player1 ? 3 : 6}'
      : '-';
  return '${ranks.join('/')} $activeColor $rights $enPassant';
}

/// True when neither side has sufficient material to deliver checkmate:
/// K vs K, K+B vs K, K+N vs K, or K+B vs K+B with same-colored bishops.
bool hasInsufficientMaterial(ChessBoard board) {
  final whiteNonKings = board.player1Pieces
      .where((piece) => piece.type != ChessPieceType.king)
      .toList(growable: false);
  final blackNonKings = board.player2Pieces
      .where((piece) => piece.type != ChessPieceType.king)
      .toList(growable: false);

  final totalOther = whiteNonKings.length + blackNonKings.length;
  if (totalOther == 0) return true;
  if (totalOther == 1) {
    final only = whiteNonKings.isNotEmpty
        ? whiteNonKings.single
        : blackNonKings.single;
    return only.type == ChessPieceType.bishop ||
        only.type == ChessPieceType.knight;
  }
  if (whiteNonKings.length == 1 &&
      blackNonKings.length == 1 &&
      whiteNonKings.single.type == ChessPieceType.bishop &&
      blackNonKings.single.type == ChessPieceType.bishop) {
    final whiteColor =
        (tileToRow(whiteNonKings.single.tile) +
            tileToCol(whiteNonKings.single.tile)) %
        2;
    final blackColor =
        (tileToRow(blackNonKings.single.tile) +
            tileToCol(blackNonKings.single.tile)) %
        2;
    return whiteColor == blackColor;
  }
  return false;
}

/// Checks automatic FIDE draw conditions other than stalemate.
DrawReason? detectAutomaticDraw(
  ChessBoard board,
  Player activePlayer, {
  Iterable<String>? positionHistory,
}) {
  if (hasInsufficientMaterial(board)) {
    return DrawReason.insufficientMaterial;
  }
  if (board.halfmoveClock >= 100) {
    return DrawReason.fiftyMoveRule;
  }
  if (positionHistory != null) {
    final currentKey = positionRepetitionKey(board, activePlayer);
    var count = 0;
    for (final key in positionHistory) {
      if (key == currentKey) {
        count++;
        if (count >= 3) return DrawReason.threefoldRepetition;
      }
    }
  }
  return null;
}

ChessPieceType _pieceTypeFromFen(String symbol) {
  switch (symbol) {
    case 'p':
      return ChessPieceType.pawn;
    case 'r':
      return ChessPieceType.rook;
    case 'n':
      return ChessPieceType.knight;
    case 'b':
      return ChessPieceType.bishop;
    case 'q':
      return ChessPieceType.queen;
    case 'k':
      return ChessPieceType.king;
  }
  throw FormatException('Unsupported FEN piece: $symbol');
}

String _pieceTypeToFen(ChessPieceType type) {
  switch (type) {
    case ChessPieceType.pawn:
      return 'p';
    case ChessPieceType.rook:
      return 'r';
    case ChessPieceType.knight:
      return 'n';
    case ChessPieceType.bishop:
      return 'b';
    case ChessPieceType.queen:
      return 'q';
    case ChessPieceType.king:
      return 'k';
    case ChessPieceType.promotion:
      return 'p';
  }
}

int boardValue(ChessBoard board) {
  int value = 0;
  final endGame = _inEndGame(board);
  for (final piece in board.player1Pieces) {
    value += piece.value + squareValue(piece, endGame);
  }
  for (final piece in board.player2Pieces) {
    value += piece.value + squareValue(piece, endGame);
  }
  return value;
}

MoveMeta push(Move move, ChessBoard board,
    {bool getMeta = false,
    ChessPieceType promotionType = ChessPieceType.promotion}) {
  var movedPiece =
      board.tiles[move.from]!; // We know this exists when making a move
  var takenPiece = board.tiles[move.to]; // This can be null
  var mso = MoveStackObject(
    move,
    movedPiece,
    takenPiece,
    board.enPassantPiece,
    // Filtering replaces this list, so the undo entry can share it.
    board.possibleOpenings,
    previousHalfmoveClock: board.halfmoveClock,
  );
  final wasPawnMove = movedPiece.type == ChessPieceType.pawn;
  var meta = MoveMeta(move, mso.movedPiece.player, mso.movedPiece.type);
  if (board.possibleOpenings.isNotEmpty) {
    _filterPossibleOpenings(board, move);
  }
  if (getMeta) {
    _checkMoveAmbiguity(move, meta, board);
  }
  if (mso.takenPiece != null && _castled(mso.movedPiece, mso.takenPiece!)) {
    _castle(board, mso, meta);
  } else {
    _standardMove(board, mso, meta);
    if (mso.movedPiece.type == ChessPieceType.pawn) {
      if (_promotion(mso.movedPiece)) {
        mso.promotionType = promotionType;
        meta.promotionType = promotionType;
        _promote(board, mso, meta);
      }
      _checkEnPassant(board, mso, meta);
    }
  }
  if (_canTakeEnPassant(mso.movedPiece)) {
    board.enPassantPiece = mso.movedPiece;
  } else {
    board.enPassantPiece = null;
  }
  if (meta.type == ChessPieceType.pawn && meta.took) {
    meta.rowIsAmbiguous = true;
  }
  if (wasPawnMove || meta.took || (!mso.castled && mso.takenPiece != null)) {
    board.halfmoveClock = 0;
  } else {
    board.halfmoveClock++;
  }
  board.moveStack.add(mso);
  board.moveCount++;
  return meta;
}

MoveMeta pushMSO(MoveStackObject mso, ChessBoard board) {
  return push(mso.move, board,
      promotionType:
          mso.promotion ? mso.promotionType : ChessPieceType.promotion);
}

MoveStackObject pop(ChessBoard board) {
  var mso = board.moveStack.removeLast();
  board.enPassantPiece = mso.enPassantPiece;
  board.possibleOpenings = mso.possibleOpenings;
  if (mso.castled) {
    _undoCastle(board, mso);
  } else {
    _undoStandardMove(board, mso);
    if (mso.promotion) {
      _undoPromote(board, mso);
    }
    if (mso.enPassant && mso.enPassantPiece != null) {
      _addPiece(mso.enPassantPiece!, board);
      _setTile(mso.enPassantPiece!.tile, mso.enPassantPiece!, board);
    }
  }
  board.halfmoveClock = mso.previousHalfmoveClock;
  board.moveCount--;
  return mso;
}

void _standardMove(ChessBoard board, MoveStackObject mso, MoveMeta meta) {
  _setTile(mso.move.to, mso.movedPiece, board);
  _setTile(mso.move.from, null, board);
  mso.movedPiece.moveCount++;
  if (mso.takenPiece != null) {
    _removePiece(mso.takenPiece!, board);
    meta.took = true;
  }
}

void _undoStandardMove(ChessBoard board, MoveStackObject mso) {
  _setTile(mso.move.from, mso.movedPiece, board);
  _setTile(mso.move.to, null, board);
  if (mso.takenPiece != null) {
    _addPiece(mso.takenPiece!, board);
    _setTile(mso.move.to, mso.takenPiece!, board);
  }
  mso.movedPiece.moveCount--;
}

void _castle(ChessBoard board, MoveStackObject mso, MoveMeta meta) {
  var king = mso.movedPiece.type == ChessPieceType.king
      ? mso.movedPiece
      : mso.takenPiece!;
  var rook = mso.movedPiece.type == ChessPieceType.rook
      ? mso.movedPiece
      : mso.takenPiece!;
  _setTile(king.tile, null, board);
  _setTile(rook.tile, null, board);
  var kingCol = tileToCol(rook.tile) == 0 ? 2 : 6;
  var rookCol = tileToCol(rook.tile) == 0 ? 3 : 5;
  _setTile(tileToRow(king.tile) * 8 + kingCol, king, board);
  _setTile(tileToRow(rook.tile) * 8 + rookCol, rook, board);
  tileToCol(rook.tile) == 3 ? meta.queenCastle = true : meta.kingCastle = true;
  king.moveCount++;
  rook.moveCount++;
  mso.castled = true;
}

void _undoCastle(ChessBoard board, MoveStackObject mso) {
  var king = mso.movedPiece.type == ChessPieceType.king
      ? mso.movedPiece
      : mso.takenPiece!;
  var rook = mso.movedPiece.type == ChessPieceType.rook
      ? mso.movedPiece
      : mso.takenPiece!;
  _setTile(king.tile, null, board);
  _setTile(rook.tile, null, board);
  var rookCol = tileToCol(rook.tile) == 3 ? 0 : 7;
  _setTile(tileToRow(king.tile) * 8 + 4, king, board);
  _setTile(tileToRow(rook.tile) * 8 + rookCol, rook, board);
  king.moveCount--;
  rook.moveCount--;
}

void _promote(ChessBoard board, MoveStackObject mso, MoveMeta meta) {
  mso.movedPiece.type = mso.promotionType;
  if (mso.promotionType != ChessPieceType.promotion) {
    addPromotedPiece(board, mso);
  }
  meta.promotion = true;
  mso.promotion = true;
}

void addPromotedPiece(ChessBoard board, MoveStackObject mso) {
  switch (mso.promotionType) {
    case ChessPieceType.queen:
      {
        _queensForPlayer(mso.movedPiece.player, board).add(mso.movedPiece);
      }
      break;
    case ChessPieceType.rook:
      {
        rooksForPlayer(mso.movedPiece.player, board).add(mso.movedPiece);
      }
      break;
    default:
      {}
  }
}

void _undoPromote(ChessBoard board, MoveStackObject mso) {
  mso.movedPiece.type = ChessPieceType.pawn;
  switch (mso.promotionType) {
    case ChessPieceType.queen:
      {
        _queensForPlayer(mso.movedPiece.player, board).remove(mso.movedPiece);
      }
      break;
    case ChessPieceType.rook:
      {
        rooksForPlayer(mso.movedPiece.player, board).remove(mso.movedPiece);
      }
      break;
    default:
      {}
  }
}

void _checkEnPassant(ChessBoard board, MoveStackObject mso, MoveMeta meta) {
  var offset = mso.movedPiece.player == Player.player1 ? 8 : -8;
  var tile = mso.movedPiece.tile + offset;
  var takenPiece = board.tiles[tile];
  if (takenPiece == board.enPassantPiece && takenPiece != null) {
    _removePiece(takenPiece, board);
    _setTile(takenPiece.tile, null, board);
    mso.enPassant = true;
    meta.took = true;
  }
}

void _checkMoveAmbiguity(Move move, MoveMeta moveMeta, ChessBoard board) {
  var piece = board.tiles[move.from];
  if (piece != null) {
    for (var otherPiece
        in _piecesOfTypeForPlayer(piece.type, piece.player, board)) {
      if (piece != otherPiece) {
        if (movesForPiece(otherPiece, board).contains(move.to)) {
          if (tileToCol(otherPiece.tile) == tileToCol(piece.tile)) {
            moveMeta.colIsAmbiguous = true;
          } else {
            moveMeta.rowIsAmbiguous = true;
          }
        }
      }
    }
  }
}

void _filterPossibleOpenings(ChessBoard board, Move move) {
  board.possibleOpenings = board.possibleOpenings
      .where((opening) =>
          opening[board.moveCount] == move &&
          opening.length > board.moveCount + 1)
      .toList();
}

void _setTile(int tile, ChessPiece? piece, ChessBoard board) {
  board.tiles[tile] = piece;
  if (piece != null) {
    piece.tile = tile;
  }
}

void _addPiece(ChessPiece piece, ChessBoard board) {
  piecesForPlayer(piece.player, board).add(piece);
  if (piece.type == ChessPieceType.rook) {
    rooksForPlayer(piece.player, board).add(piece);
  }
  if (piece.type == ChessPieceType.queen) {
    _queensForPlayer(piece.player, board).add(piece);
  }
}

void _removePiece(ChessPiece piece, ChessBoard board) {
  piecesForPlayer(piece.player, board).remove(piece);
  if (piece.type == ChessPieceType.rook) {
    rooksForPlayer(piece.player, board).remove(piece);
  }
  if (piece.type == ChessPieceType.queen) {
    _queensForPlayer(piece.player, board).remove(piece);
  }
}

List<ChessPiece> piecesForPlayer(Player player, ChessBoard board) {
  return player == Player.player1 ? board.player1Pieces : board.player2Pieces;
}

ChessPiece? kingForPlayer(Player player, ChessBoard board) {
  return player == Player.player1 ? board.player1King : board.player2King;
}

List<ChessPiece> rooksForPlayer(Player player, ChessBoard board) {
  return player == Player.player1 ? board.player1Rooks : board.player2Rooks;
}

List<ChessPiece> _queensForPlayer(Player player, ChessBoard board) {
  return player == Player.player1 ? board.player1Queens : board.player2Queens;
}

List<ChessPiece> _piecesOfTypeForPlayer(
    ChessPieceType type, Player player, ChessBoard board) {
  List<ChessPiece> pieces = [];
  for (var piece in piecesForPlayer(player, board)) {
    if (piece.type == type) {
      pieces.add(piece);
    }
  }
  return pieces;
}

bool _castled(ChessPiece movedPiece, ChessPiece takenPiece) {
  return takenPiece.player == movedPiece.player;
}

bool _promotion(ChessPiece movedPiece) {
  return movedPiece.type == ChessPieceType.pawn &&
      (tileToRow(movedPiece.tile) == 7 || tileToRow(movedPiece.tile) == 0);
}

bool _canTakeEnPassant(ChessPiece movedPiece) {
  return movedPiece.moveCount == 1 &&
      movedPiece.type == ChessPieceType.pawn &&
      (tileToRow(movedPiece.tile) == 3 || tileToRow(movedPiece.tile) == 4);
}

bool _inEndGame(ChessBoard board) {
  return (_queensForPlayer(Player.player1, board).isEmpty &&
          _queensForPlayer(Player.player2, board).isEmpty) ||
      piecesForPlayer(Player.player1, board).length <= 3 ||
      piecesForPlayer(Player.player2, board).length <= 3;
}
