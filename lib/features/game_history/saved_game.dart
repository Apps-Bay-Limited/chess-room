import 'dart:convert';

import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SavedGameResult { whiteWin, blackWin, draw, unfinished }

class SavedGame {
  final String id;
  final DateTime playedAt;
  final SavedGameResult result;
  final String pgn;
  final String initialFen;
  final List<String> moves;
  final List<MoveReviewRecord> reviews;

  const SavedGame({
    required this.id,
    required this.playedAt,
    required this.result,
    required this.pgn,
    required this.initialFen,
    required this.moves,
    required this.reviews,
  });

  factory SavedGame.fromPgn(String pgn, {DateTime? importedAt}) {
    final parsed = parsePgn(pgn);
    final playedAt = importedAt ?? DateTime.now();
    return SavedGame(
      id: 'import-${playedAt.microsecondsSinceEpoch}',
      playedAt: playedAt,
      result: savedGameResultFromPgn(parsed.result),
      pgn: parsed.pgn,
      initialFen: parsed.initialFen,
      moves: parsed.moves.map(moveToUci).toList(growable: false),
      reviews: const [],
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'playedAt': playedAt.toIso8601String(),
        'result': result.name,
        'pgn': pgn,
        'initialFen': initialFen,
        'moves': moves,
        'reviews': _encodeReviews(reviews, moves, initialFen),
      };

  factory SavedGame.fromJson(Map<String, Object?> json) {
    final initialFen = json['initialFen'] as String? ?? standardStartingFen;
    final moves = List<String>.from(json['moves']! as List);
    return SavedGame(
      id: json['id']! as String,
      playedAt: DateTime.parse(json['playedAt']! as String),
      result: SavedGameResult.values.byName(json['result']! as String),
      pgn: json['pgn']! as String,
      initialFen: initialFen,
      moves: moves,
      reviews: _decodeReviews(
        (json['reviews'] as List?) ?? const [],
        moves,
        initialFen,
      ),
    );
  }
}

/// A review repeats what the move list already says: who moved, what they
/// played, and the position it was played in. Those take up most of a saved
/// game, so a review that matches the moves is stored as `[bestMove, loss]`.
/// Any other review keeps its complete form.
List<Object> _encodeReviews(
  List<MoveReviewRecord> reviews,
  List<String> moves,
  String initialFen,
) {
  final replay = _ReviewReplay(moves, initialFen);
  return [
    for (final (ply, review) in reviews.indexed)
      if (replay.describes(review, ply))
        [moveToUci(review.bestMove), review.evaluationLoss]
      else
        review.toJson(),
  ];
}

List<MoveReviewRecord> _decodeReviews(
  List<Object?> encoded,
  List<String> moves,
  String initialFen,
) {
  final replay = _ReviewReplay(moves, initialFen);
  return [
    for (final (ply, value) in encoded.indexed)
      if (value is List)
        replay.review(ply, value[0]! as String, value[1]! as int)
      else
        MoveReviewRecord.fromJson(Map<String, Object?>.from(value! as Map)),
  ];
}

/// Steps through a saved game to recover the position before each move.
class _ReviewReplay {
  final List<String> _moves;
  final ChessBoard _board;
  Player _player;
  int _ply = 0;

  _ReviewReplay._(this._moves, this._board, this._player);

  factory _ReviewReplay(List<String> moves, String initialFen) {
    final start = initialFen == standardStartingFen
        ? ChessPosition(ChessBoard(), Player.player1)
        : chessPositionFromFen(initialFen);
    return _ReviewReplay._(moves, start.board, start.activePlayer);
  }

  MoveReviewRecord review(int ply, String bestMove, int evaluationLoss) {
    while (_ply < ply) {
      final move = moveFromUci(_moves[_ply]);
      push(move, _board, promotionType: move.promotionType);
      _player = oppositePlayer(_player);
      _ply++;
    }
    return MoveReviewRecord(
      moveIndex: ply,
      player: _player,
      playedMove: moveFromUci(_moves[ply]),
      bestMove: moveFromUci(bestMove),
      evaluationLoss: evaluationLoss,
      positionBeforeFen: chessPositionToFen(_board, _player),
    );
  }

  bool describes(MoveReviewRecord review, int ply) {
    if (ply >= _moves.length) return false;
    try {
      final derived = this.review(
        ply,
        moveToUci(review.bestMove),
        review.evaluationLoss,
      );
      return review.moveIndex == ply &&
          review.player == derived.player &&
          moveToUci(review.playedMove) == _moves[ply] &&
          review.positionBeforeFen == derived.positionBeforeFen;
    } catch (_) {
      // The moves cannot be replayed this far. Keep the complete review.
      return false;
    }
  }
}

SavedGameResult savedGameResultFromPgn(String result) => switch (result) {
      '1-0' => SavedGameResult.whiteWin,
      '0-1' => SavedGameResult.blackWin,
      '1/2-1/2' => SavedGameResult.draw,
      _ => SavedGameResult.unfinished,
    };

String savedGameResultToPgn(SavedGameResult result) => switch (result) {
      SavedGameResult.whiteWin => '1-0',
      SavedGameResult.blackWin => '0-1',
      SavedGameResult.draw => '1/2-1/2',
      SavedGameResult.unfinished => '*',
    };

abstract class GameHistoryStore {
  Future<List<SavedGame>> loadGames();

  Future<void> saveGame(SavedGame game);

  Future<void> deleteGame(String id);
}

/// Keeps every game under its own key, so one unreadable record can neither
/// hide the others nor be overwritten together with them.
class SharedPreferencesGameHistoryStore implements GameHistoryStore {
  static const _keyPrefix = 'saved_game_v2_';
  static const _maximumGames = 100;

  /// Releases up to 1.10.0 kept the whole history in one value.
  static const _legacyKey = 'saved_game_history_v1';
  static const _unreadableLegacyKey = 'saved_game_history_v1_unreadable';

  static Future<void> _pendingOperation = Future<void>.value();
  static int _lastSavedAt = 0;

  @override
  Future<List<SavedGame>> loadGames() => _serialized((prefs) async {
        final games = <(int, SavedGame)>[];
        for (final key in _gameKeys(prefs)) {
          try {
            final record = _decodeRecord(prefs, key);
            games.add((
              record['savedAt']! as int,
              SavedGame.fromJson(
                Map<String, Object?>.from(record['game']! as Map),
              ),
            ));
          } catch (error) {
            // Leave it stored: a later release may be able to read it.
            debugPrint('Skipped unreadable saved game $key: $error');
          }
        }
        games.sort((a, b) => b.$1.compareTo(a.$1));
        return [for (final (_, game) in games) game];
      });

  @override
  Future<void> saveGame(SavedGame game) => _serialized((prefs) async {
        await _write(prefs, game, _nextSavedAt());
        await _removeOldestGames(prefs);
      });

  @override
  Future<void> deleteGame(String id) => _serialized((prefs) async {
        await prefs.remove('$_keyPrefix$id');
      });

  static Iterable<String> _gameKeys(SharedPreferences prefs) =>
      prefs.getKeys().where((key) => key.startsWith(_keyPrefix));

  static Map<String, Object?> _decodeRecord(
    SharedPreferences prefs,
    String key,
  ) =>
      Map<String, Object?>.from(jsonDecode(prefs.getString(key)!) as Map);

  static int _nextSavedAt() {
    final now = DateTime.now().microsecondsSinceEpoch;
    return _lastSavedAt = now > _lastSavedAt ? now : _lastSavedAt + 1;
  }

  static Future<void> _write(
    SharedPreferences prefs,
    SavedGame game,
    int savedAt,
  ) =>
      _writeString(
        prefs,
        '$_keyPrefix${game.id}',
        jsonEncode({'savedAt': savedAt, 'game': game.toJson()}),
      );

  static Future<void> _writeString(
    SharedPreferences prefs,
    String key,
    String value,
  ) async {
    if (!await prefs.setString(key, value)) {
      throw StateError('Could not store $key.');
    }
  }

  static Future<void> _removeOldestGames(SharedPreferences prefs) async {
    final keys = _gameKeys(prefs).toList();
    if (keys.length <= _maximumGames) return;
    final saved = <(int, String)>[];
    for (final key in keys) {
      try {
        saved.add((_decodeRecord(prefs, key)['savedAt']! as int, key));
      } catch (_) {
        // Unreadable records do not take the place of readable ones.
      }
    }
    saved.sort((a, b) => b.$1.compareTo(a.$1));
    for (final (_, key) in saved.skip(_maximumGames)) {
      await prefs.remove(key);
    }
  }

  /// Moves an earlier release's history to separate records. The old value is
  /// removed only after everything readable has been written, and anything
  /// unreadable is set aside rather than discarded.
  static Future<void> _migrate(SharedPreferences prefs) async {
    final encoded = prefs.getString(_legacyKey);
    if (encoded == null) return;
    String? unreadable;
    try {
      final records = jsonDecode(encoded) as List;
      final failed = <Object?>[];
      // The old list ran from newest to oldest.
      final newest = _nextSavedAt();
      for (final (index, record) in records.indexed) {
        final SavedGame game;
        try {
          game = SavedGame.fromJson(Map<String, Object?>.from(record as Map));
        } catch (_) {
          failed.add(record);
          continue;
        }
        await _write(prefs, game, newest - index);
      }
      if (failed.isNotEmpty) unreadable = jsonEncode(failed);
    } on FormatException {
      unreadable = encoded;
    } on TypeError {
      unreadable = encoded;
    }
    if (unreadable != null) {
      await _writeString(prefs, _unreadableLegacyKey, unreadable);
    }
    await prefs.remove(_legacyKey);
  }

  Future<T> _serialized<T>(Future<T> Function(SharedPreferences) operation) {
    // Share the queue across instances: a completed match, an import and a
    // deletion must each observe the previous operation's committed history.
    final result = _pendingOperation.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await _migrate(prefs);
      return operation(prefs);
    });
    _pendingOperation = result.then((_) {}).catchError((Object _) {});
    return result;
  }
}
