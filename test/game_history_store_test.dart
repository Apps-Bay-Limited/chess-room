import 'dart:convert';

import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _legacyKey = 'saved_game_history_v1';
const _unreadableLegacyKey = 'saved_game_history_v1_unreadable';
const _recordPrefix = 'saved_game_v2_';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferencesGameHistoryStore store;

  Future<SharedPreferences> startWith(Map<String, Object> values) {
    SharedPreferences.setMockInitialValues(values);
    store = SharedPreferencesGameHistoryStore();
    return SharedPreferences.getInstance();
  }

  Future<List<String>> loadIds() async =>
      [for (final game in await store.loadGames()) game.id];

  test('history from an earlier release moves over in the same order',
      () async {
    final games = [_reviewedGame('new'), _game('middle'), _game('old')];
    final prefs = await startWith({
      _legacyKey: jsonEncode([for (final game in games) _legacyJson(game)]),
    });

    final loaded = await store.loadGames();

    expect(loaded.map((game) => game.id), ['new', 'middle', 'old']);
    _expectSameReviews(loaded.first, games.first);
    expect(prefs.containsKey(_legacyKey), isFalse);
    expect(prefs.containsKey(_unreadableLegacyKey), isFalse);

    await store.saveGame(_game('newest'));
    expect(await loadIds(), ['newest', 'new', 'middle', 'old']);
  });

  test('one unreadable old record is set aside without losing the others',
      () async {
    final damaged = {..._legacyJson(_game('damaged')), 'result': 'abandoned'};
    final prefs = await startWith({
      _legacyKey: jsonEncode([
        _legacyJson(_game('new')),
        damaged,
        _legacyJson(_game('old')),
      ]),
    });

    expect(await loadIds(), ['new', 'old']);
    expect(jsonDecode(prefs.getString(_unreadableLegacyKey)!), [damaged]);
  });

  for (final (name, damaged) in const [
    ('truncated', '[{"id":"lost","moves":["e2e4"'),
    ('wrongly shaped', '{}'),
  ]) {
    test('$name old history is kept while new games are saved', () async {
      final prefs = await startWith({_legacyKey: damaged});

      expect(await loadIds(), isEmpty);
      await store.saveGame(_game('new'));

      expect(await loadIds(), ['new']);
      expect(prefs.getString(_unreadableLegacyKey), damaged);
    });
  }

  test('an unreadable record hides only itself and stays stored', () async {
    final prefs = await startWith({
      '${_recordPrefix}cut': '{"savedAt":1,"game":{"id":"c',
      '${_recordPrefix}future': jsonEncode({
        'savedAt': 2,
        'game': {..._game('future').toJson(), 'result': 'abandoned'},
      }),
    });
    await store.saveGame(_game('good'));

    expect(await loadIds(), ['good']);
    expect(prefs.getString('${_recordPrefix}cut'), isNotNull);
    expect(prefs.getString('${_recordPrefix}future'), isNotNull);
  });

  test('saving past the limit removes only the oldest game', () async {
    final prefs = await startWith({'${_recordPrefix}cut': '{'});
    for (var i = 0; i <= 100; i++) {
      await store.saveGame(_game('game-$i'));
    }

    final ids = await loadIds();
    expect(ids, hasLength(100));
    expect(ids.first, 'game-100');
    expect(ids.last, 'game-1');
    expect(prefs.containsKey('${_recordPrefix}cut'), isTrue);
  });

  test('saving a game again replaces its record', () async {
    await startWith({});
    await store.saveGame(_game('same'));
    await store.saveGame(_reviewedGame('same'));
    final loaded = await store.loadGames();
    expect(loaded.single.reviews, isNotEmpty);
  });

  test('reviews are rebuilt from the moves and take little space', () {
    final game = _reviewedGame('reviewed');
    final encoded = jsonEncode(game.toJson());

    _expectSameReviews(
      SavedGame.fromJson(jsonDecode(encoded) as Map<String, Object?>),
      game,
    );
    expect(encoded, isNot(contains('positionBeforeFen')));
    expect(encoded.length, lessThan(jsonEncode(_legacyJson(game)).length / 3));
  });

  test('reviews that do not match the moves keep their complete form', () {
    final original = _reviewedGame('moved');
    final shifted = SavedGame(
      id: original.id,
      playedAt: original.playedAt,
      result: original.result,
      pgn: original.pgn,
      initialFen: original.initialFen,
      moves: original.moves,
      // The first move was not reviewed, so the list no longer lines up.
      reviews: original.reviews.sublist(1),
    );

    final decoded = SavedGame.fromJson(
      jsonDecode(jsonEncode(shifted.toJson())) as Map<String, Object?>,
    );
    _expectSameReviews(decoded, shifted);
  });
}

SavedGame _game(String id) => SavedGame(
      id: id,
      playedAt: DateTime(2026, 12, 1),
      result: SavedGameResult.whiteWin,
      pgn: '1. e4 e5 1-0',
      initialFen: standardStartingFen,
      moves: const ['e2e4', 'e7e5'],
      reviews: const [],
    );

/// Starts from a custom position and includes castling, en passant and a
/// promotion, because each needs more than moving one piece to replay.
SavedGame _reviewedGame(String id) {
  const fen = '4k3/P2p4/8/4P3/8/8/8/4K2R w K - 0 1';
  const moves = ['e1h1', 'd7d5', 'e5d6', 'e8d7', 'a7a8n', 'd7d6'];
  final position = chessPositionFromFen(fen);
  var player = position.activePlayer;
  final reviews = <MoveReviewRecord>[];
  for (final (index, uci) in moves.indexed) {
    final move = moveFromUci(uci);
    reviews.add(MoveReviewRecord.analyze(
      board: position.board,
      playedMove: move,
      player: player,
      moveIndex: index,
    ));
    push(move, position.board, promotionType: move.promotionType);
    player = oppositePlayer(player);
  }
  return SavedGame(
    id: id,
    playedAt: DateTime(2026, 12, 2),
    result: SavedGameResult.draw,
    pgn: '*',
    initialFen: fen,
    moves: moves,
    reviews: reviews,
  );
}

/// What releases up to 1.10.0 stored for a game.
Map<String, Object?> _legacyJson(SavedGame game) => {
      ...game.toJson(),
      'reviews': [for (final review in game.reviews) review.toJson()],
    };

void _expectSameReviews(SavedGame actual, SavedGame expected) {
  expect(
    [for (final review in actual.reviews) review.toJson()],
    [for (final review in expected.reviews) review.toJson()],
  );
}
