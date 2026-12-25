import 'dart:async';
import 'dart:math' as math;

import 'package:chess_room/features/daily_puzzle/daily_puzzle.dart';
import 'package:chess_room/features/daily_puzzle/daily_puzzle_page.dart';
import 'package:chess_room/features/daily_puzzle/daily_puzzle_progress.dart';
import 'package:chess_room/features/game_history/game_replay_page.dart';
import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/features/game_review/game_review_page.dart';
import 'package:chess_room/features/game_review/turning_point_page.dart';
import 'package:chess_room/features/opening_trainer/opening_course.dart';
import 'package:chess_room/features/opening_trainer/opening_trainer_page.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/chess_piece_sprite.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/util/ui_sound_player.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:flame/flame.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _frame = Duration(milliseconds: 16);

void main() {
  testWidgets('a move glides to its square and is heard as it lands', (
    tester,
  ) async {
    final lesson = await _mount(tester);
    final hits = _recordHaptics(tester);
    lesson.play('e2e4');
    await tester.pump();

    expect(_resting(tester).keys, isNot(contains('e2')));
    expect(_resting(tester).keys, isNot(contains('e4')));
    expect(_aloft(tester).single.$1, 'pawn_white');
    expect(_aloft(tester).single.$2.center, _square('e2').center);
    expect(lesson.sounds, isEmpty);

    await tester.pump(_frame * 4);
    final halfway = _aloft(tester).single.$2.center;
    expect(halfway.dx, closeTo(_square('e4').center.dx, 0.01));
    expect(
      halfway.dy,
      inExclusiveRange(_square('e4').center.dy, _square('e2').center.dy),
    );
    expect(lesson.sounds, isEmpty);
    expect(hits, isEmpty);

    final landing = 4 * 16 + await _until(tester, () => lesson.isHeard);
    expect(landing, inInclusiveRange(130, 176));
    expect(lesson.sounds, [UiSound.pieceMove]);
    expect(hits, ['lightImpact']);
    expect(_resting(tester).keys, isNot(contains('e4')));

    await _settle(tester);
    expect(_resting(tester)['e4'], 'pawn_white');
    expect(_aloft(tester), isEmpty);
    expect(lesson.sounds, hasLength(1));
    expect(hits, hasLength(1));
  });

  testWidgets('the picture handed back to a square is exactly as large', (
    tester,
  ) async {
    final lesson = await _mount(tester);
    lesson.play('b1c3');
    await tester.pump();
    late Rect last;
    while (_aloft(tester).isNotEmpty) {
      last = _aloft(tester).single.$2;
      await tester.pump(_frame);
    }
    final board = _areaOf(tester);
    final scale = board.width / 352;
    final picture = tester
        .getRect(find.descendant(of: _tile('c3'), matching: find.byType(Image)))
        .shift(-board.topLeft);
    expect(last.center.dx * scale, closeTo(picture.center.dx, 0.1));
    expect(last.center.dy * scale, closeTo(picture.center.dy, 0.3));
    expect(picture.width, closeTo(board.width / 8 - 6, 0.01));
    // The recording is one of a board of 44 points a square.
    expect(last.width, closeTo(38, 0.3));
  });

  testWidgets('a captured piece stands until it is hit', (tester) async {
    final lesson = await _mount(tester, moves: ['e2e4', 'd7d5']);
    lesson.play('e4d5');
    await tester.pump();
    expect(_aloft(tester).map((piece) => piece.$1), [
      'pawn_black',
      'pawn_white',
    ]);
    final standing = _aloft(tester).first.$2;
    expect(standing.center, _square('d5').center);

    while (lesson.sounds.isEmpty) {
      expect(_aloft(tester).first.$2, standing);
      await tester.pump(_frame);
    }
    expect(lesson.sounds, [UiSound.pieceCapture]);
    await tester.pump(_frame * 3);
    final struck = _aloft(tester).first;
    expect(struck.$1, 'pawn_black');
    expect(struck.$2.center.dx, lessThan(standing.center.dx));
    expect(struck.$2.width, lessThan(standing.width));

    await _settle(tester);
    expect(_resting(tester)['d5'], 'pawn_white');
  });

  testWidgets('taking a move back is silent and returns the captured piece', (
    tester,
  ) async {
    final lesson = await _mount(tester, moves: ['e2e4', 'd7d5', 'e4d5']);
    final hits = _recordHaptics(tester);
    lesson.takeBack();
    await tester.pump();
    final pieces = {for (final (name, rect) in _aloft(tester)) name: rect};
    expect(pieces['pawn_white']!.center, _square('d5').center);
    expect(pieces['pawn_black']!.center, _square('d5').center);
    await _settle(tester);

    final resting = _resting(tester);
    expect(resting['e4'], 'pawn_white');
    expect(resting['d5'], 'pawn_black');
    expect(resting, hasLength(32));
    expect(lesson.sounds, isEmpty);
    expect(hits, isEmpty);
  });

  testWidgets('another move in place of the last one goes back first', (
    tester,
  ) async {
    final lesson = await _mount(tester, moves: ['e2e4']);
    lesson.change(() {
      pop(lesson.board);
      push(moveFromUci('g1f3'), lesson.board);
    });
    await tester.pump();
    expect(_aloft(tester).single.$1, 'pawn_white');
    expect(_resting(tester)['g1'], 'knight_white');

    await _until(
      tester,
      () => _aloft(tester).any((piece) => piece.$1 == 'knight_white'),
    );
    expect(lesson.sounds, isEmpty);
    expect(
      _aloft(tester).firstWhere((piece) => piece.$1 == 'pawn_white').$2.center,
      offsetMoreOrLessEquals(_square('e2').center, epsilon: 1),
    );
    await _settle(tester);
    expect(_resting(tester)['f3'], 'knight_white');
    expect(_resting(tester)['e2'], 'pawn_white');
    expect(_resting(tester), hasLength(32));
    expect(lesson.sounds, [UiSound.pieceMove]);
  });

  testWidgets('a move made during a swap starts from the first line', (
    tester,
  ) async {
    final lesson = await _mount(tester, moves: ['e2e4']);
    lesson.change(() {
      pop(lesson.board);
      push(moveFromUci('g1f3'), lesson.board);
    });
    await tester.pump();
    await tester.pump(_frame * 3);
    lesson.takeBack();
    await _settle(tester);
    expect(_resting(tester)['e2'], 'pawn_white');
    expect(_resting(tester)['g1'], 'knight_white');
    expect(_resting(tester), hasLength(32));
    expect(lesson.sounds, isEmpty);
  });

  testWidgets('a jump, a flip and a new position appear at once', (
    tester,
  ) async {
    final lesson = await _mount(tester);
    lesson.change(() {
      for (final move in ['e2e4', 'e7e5', 'g1f3']) {
        push(moveFromUci(move), lesson.board);
      }
    });
    await tester.pump();
    expect(_aloft(tester), isEmpty);
    expect(_resting(tester)['f3'], 'knight_white');

    lesson.play('b8c6');
    await tester.pump();
    expect(_aloft(tester), isNotEmpty);
    lesson.change(() => lesson.flipped = true);
    await tester.pump();
    expect(_aloft(tester), isEmpty);
    expect(_resting(tester)['c6'], 'knight_black');

    lesson.change(() => lesson.board = ChessBoard());
    await tester.pump();
    expect(_aloft(tester), isEmpty);
    expect(_resting(tester)['g1'], 'knight_white');
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(lesson.sounds, isEmpty);
  });

  testWidgets('a move that turns the board is seen from its new side', (
    tester,
  ) async {
    // On a turned board, d7 is where e2 was, and d5 is where e4 was.
    final lesson = await _mount(tester);
    lesson.change(() {
      lesson.flipped = true;
      push(moveFromUci('e2e4'), lesson.board);
    });
    await tester.pump();
    expect(_aloft(tester).single.$1, 'pawn_white');
    expect(_aloft(tester).single.$2.center, _square('d7').center);
    await tester.pump(_frame * 4);
    expect(
      _aloft(tester).single.$2.center.dx,
      closeTo(_square('d5').center.dx, 0.01),
    );
    expect(lesson.sounds, isEmpty);
    await _settle(tester);
    expect(lesson.sounds, [UiSound.pieceMove]);
    expect(_resting(tester), _placed(lesson.board));

    lesson.change(() {
      lesson.flipped = false;
      pop(lesson.board);
    });
    await tester.pump();
    expect(_aloft(tester).single.$2.center, _square('e4').center);
    await _settle(tester);
    expect(lesson.sounds, [UiSound.pieceMove]);
    expect(_resting(tester), _placed(ChessBoard()));
  });

  testWidgets('a restored position is neither played nor heard', (
    tester,
  ) async {
    final lesson = await _mount(tester, animate: false);
    lesson.change(() {
      lesson.animate = true;
      push(moveFromUci('e2e4'), lesson.board);
    });
    await tester.pump();
    expect(_aloft(tester), isEmpty);
    expect(_resting(tester)['e4'], 'pawn_white');
    await tester.pump(const Duration(seconds: 1));
    expect(lesson.sounds, isEmpty);

    // From then on, moves are played.
    lesson.play('e7e5');
    await tester.pump();
    expect(_aloft(tester).single.$1, 'pawn_black');
    await _settle(tester);
    expect(lesson.sounds, [UiSound.pieceMove]);
  });

  testWidgets('moves that follow each other quickly are heard once', (
    tester,
  ) async {
    final lesson = await _mount(tester);
    for (final move in ['e2e4', 'd7d5', 'e4d5', 'd8d5']) {
      lesson.play(move);
      await tester.pump(_frame * 3);
    }
    expect(lesson.sounds, isEmpty);
    await _settle(tester);
    expect(lesson.sounds, [UiSound.pieceCapture]);
    final resting = _resting(tester);
    expect(resting['d5'], 'queen_black');
    expect(resting, hasLength(30));
  });

  testWidgets('a step back turns a piece round where it is', (tester) async {
    final lesson = await _mount(tester);
    lesson.play('a2a4');
    await tester.pump();
    await tester.pump(_frame * 5);
    final turning = _aloft(tester).single.$2.center;
    lesson.takeBack();
    await tester.pump();
    expect(_aloft(tester).single.$2.center.dy, closeTo(turning.dy, 5));
    await _settle(tester);
    expect(_resting(tester)['a2'], 'pawn_white');
    expect(lesson.sounds, isEmpty);
  });

  testWidgets('a capture taken back in mid-air leaves the victim standing', (
    tester,
  ) async {
    final lesson = await _mount(tester, moves: ['e2e4', 'd7d5']);
    lesson.play('e4d5');
    await tester.pump();
    await tester.pump(_frame * 3);
    lesson.takeBack();
    await tester.pump();
    final victim = _calls(
      tester,
    ).firstWhere((call) => call.$1 == 'pawn_black').$3;
    expect(victim?.color.a ?? 1, 1);
    await _settle(tester);
    expect(_resting(tester)['e4'], 'pawn_white');
    expect(_resting(tester)['d5'], 'pawn_black');
    expect(lesson.sounds, isEmpty);
  });

  for (final (name, fen, moves, uci, sound, shown) in const [
    (
      'castling',
      'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1',
      <String>[],
      'e1h1',
      UiSound.pieceCastle,
      {'g1': 'king_white', 'f1': 'rook_white', 'a1': 'rook_white'},
    ),
    (
      'promotion',
      '8/P7/8/8/8/8/k7/7K w - - 0 1',
      <String>[],
      'a7a8n',
      UiSound.piecePromote,
      {'a8': 'knight_white', 'a2': 'king_black'},
    ),
    (
      'en passant',
      '4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1',
      ['d7d5'],
      'e5d6',
      UiSound.pieceEnPassant,
      {'d6': 'pawn_white'},
    ),
  ]) {
    testWidgets('$name is played with its own second beat', (tester) async {
      final lesson = await _mount(tester, fen: fen, moves: moves);
      final hits = _recordHaptics(tester);
      lesson.play(uci);
      await tester.pump();
      if (name == 'castling') {
        expect(_aloft(tester).map((piece) => piece.$1).toSet(), {
          'king_white',
          'rook_white',
        });
      }
      if (name == 'promotion') {
        // It stays a pawn until it has reached the back rank.
        while (!lesson.isHeard) {
          expect(_aloft(tester).single.$1, 'pawn_white');
          await tester.pump(_frame);
        }
      }
      await _until(tester, () => lesson.isHeard);
      expect(lesson.sounds, [sound]);
      if (name == 'en passant') {
        // The pawn beside the landing square goes on the second note.
        expect(
          _aloft(tester).firstWhere((piece) => piece.$1 == 'pawn_black').$2,
          Rect.fromCenter(center: _square('d5').center, width: 38, height: 38),
        );
      }
      await _settle(tester);
      final resting = _resting(tester);
      for (final MapEntry(key: square, value: piece) in shown.entries) {
        expect(resting[square], piece, reason: square);
      }
      expect(
        resting,
        hasLength(lesson.board.tiles.whereType<ChessPiece>().length),
      );
      expect(hits, hasLength(2));
      expect(lesson.sounds, hasLength(1));
    });

    testWidgets('$name is taken back whole', (tester) async {
      final lesson = await _mount(tester, fen: fen, moves: [...moves, uci]);
      lesson.takeBack();
      await _settle(tester);
      expect(_resting(tester), _placed(lesson.board));
      expect(lesson.sounds, isEmpty);
    });
  }

  testWidgets('a check strikes the king, and warns once it has landed', (
    tester,
  ) async {
    final lesson = await _mount(
      tester,
      fen: '4k3/8/8/8/8/8/8/3QK3 w - - 0 1',
      highContrast: true,
    );
    final warned = find.bySemanticsLabel(
      RegExp(RegExp.escape(S.current.Board_Cue_Check)),
    );
    final cues = find.descendant(
      of: _tile('e8'),
      matching: find.byType(CustomPaint),
    );
    lesson.play('d1h5');
    await tester.pump();
    // A screen reader is told the final position at once.
    expect(warned, findsOneWidget);
    expect(cues, findsNothing);
    await _until(tester, () => lesson.isHeard);
    expect(lesson.sounds, [UiSound.pieceCheck]);
    await tester.pump(_frame);
    expect(cues, findsOneWidget);
    // The king leaves its square for a moment, to rock under the blow.
    expect(_aloft(tester).map((piece) => piece.$1), contains('king_black'));
    await _settle(tester);
    expect(_resting(tester)['e8'], 'king_black');
    expect(_resting(tester)['h5'], 'queen_white');
  });

  testWidgets('mate and stalemate have the sounds of a match', (tester) async {
    final lesson = await _mount(tester, fen: '7k/8/6K1/8/8/8/8/Q7 w - - 0 1');
    lesson.play('a1a8');
    await _settle(tester);
    expect(lesson.sounds, [UiSound.checkmate]);

    lesson.sounds.clear();
    lesson.change(
      () => lesson.board = chessPositionFromFen(
        '7k/8/6K1/8/8/8/8/5Q2 w - - 0 1',
      ).board,
    );
    await tester.pump();
    lesson.play('f1f7');
    await _settle(tester);
    expect(lesson.sounds, [UiSound.gameOver]);
  });

  testWidgets('a replay has sound but no touch', (tester) async {
    final lesson = await _mount(tester, side: null);
    final hits = _recordHaptics(tester);
    lesson.play('e2e4');
    await _settle(tester);
    expect(lesson.sounds, [UiSound.pieceMove]);
    expect(hits, isEmpty);
  });

  testWidgets('switching off touch for moves applies here too', (tester) async {
    final lesson = await _mount(tester, preferences: {'moveHaptics': false});
    final hits = _recordHaptics(tester);
    lesson.play('e2e4');
    await _settle(tester);
    expect(lesson.sounds, [UiSound.pieceMove]);
    expect(hits, isEmpty);
  });

  testWidgets('reduced motion shows and sounds a move at once', (tester) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    final lesson = await _mount(tester);
    lesson.play('e2e4');
    await tester.pump();
    expect(_resting(tester)['e4'], 'pawn_white');
    expect(_aloft(tester), isEmpty);
    expect(lesson.sounds, [UiSound.pieceMove]);
    expect(tester.binding.transientCallbackCount, 0);

    lesson.takeBack();
    await tester.pump();
    expect(_resting(tester)['e2'], 'pawn_white');
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('without its pictures the board still shows and sounds a move', (
    tester,
  ) async {
    // Pictures never finish loading while the test controls the clock.
    final lesson = await _mount(tester, theme: 'Angular');
    lesson.play('e2e4');
    await tester.pump();
    expect(_aloft(tester), isEmpty);
    expect(_resting(tester).keys, contains('e4'));
    expect(lesson.sounds, [UiSound.pieceMove]);
  });

  for (final seed in [1, 2, 3, 4]) {
    testWidgets('any run of changes ends where the page is ($seed)', (
      tester,
    ) async {
      final random = math.Random(seed);
      final lesson = await _mount(tester);
      Move? anyMove() {
        final board = lesson.board;
        final player = board.moveStack.length.isEven
            ? Player.player1
            : Player.player2;
        return (allMoves(player, board, 1)..shuffle(random)).firstOrNull;
      }

      for (var change = 1; change <= 150; change++) {
        lesson.change(() {
          final kind = random.nextInt(20);
          final board = lesson.board;
          if (kind == 0) {
            lesson.board = ChessBoard();
          } else if (kind == 1) {
            lesson.flipped = !lesson.flipped;
          } else if (kind < 9 && board.moveStack.isNotEmpty) {
            pop(board);
          }
          final move = kind > 6 ? anyMove() : null;
          if (move != null) {
            push(move, board, promotionType: move.promotionType);
          }
        });
        for (var frame = random.nextInt(9); frame >= 0; frame--) {
          await tester.pump(_frame);
        }
        if (change % 15 == 0) {
          await _settle(tester);
          expect(_resting(tester), _placed(lesson.board));
        }
      }
    });
  }

  testWidgets('selecting lifts a piece with a sound, letting go does not', (
    tester,
  ) async {
    final lesson = await _mount(tester);
    await tester.tap(_tile('e2'));
    await tester.pump();
    expect(lesson.sounds, [UiSound.pieceLift]);
    await tester.tap(_tile('d2'));
    await tester.pump();
    expect(lesson.sounds, [UiSound.pieceLift, UiSound.pieceLift]);
    await tester.tap(_tile('d2'));
    await tester.pump();
    expect(lesson.selected, isNull);
    expect(lesson.sounds, hasLength(2));
  });

  group('dragging', () {
    testWidgets('drops a piece on a legal square from where it is let go', (
      tester,
    ) async {
      final lesson = await _mount(tester);
      final hits = _recordHaptics(tester);
      final gesture = await _pickUp(tester, 'g1');
      expect(lesson.taps, ['g1']);
      expect(lesson.sounds, [UiSound.pieceLift]);
      expect(_resting(tester).keys, isNot(contains('g1')));

      await gesture.moveTo(tester.getCenter(_tile('f3')));
      await tester.pump(_frame);
      // A ghost stays behind on the old square.
      expect(_aloft(tester).map((piece) => piece.$1), [
        'knight_white',
        'knight_white',
      ]);
      expect(_aloft(tester).first.$2.center, _square('g1').center);
      final held = _aloft(tester).last.$2;
      expect(held.width, greaterThan(40));
      expect(held.center.dy, lessThan(_square('f3').center.dy));

      await gesture.up();
      await tester.pump();
      expect(lesson.taps, ['g1', 'f3']);
      final dropped = _aloft(tester).single.$2;
      expect(dropped.center.dx, closeTo(held.center.dx, 1));
      expect(dropped.center.dy, closeTo(held.center.dy, 2));
      final landing = await _until(
        tester,
        () => lesson.sounds.contains(UiSound.pieceMove),
      );
      expect(landing, lessThanOrEqualTo(112));
      await _settle(tester);
      expect(_resting(tester)['f3'], 'knight_white');
      expect(hits, ['lightImpact']);
    });

    testWidgets('returns a piece dropped where it cannot go', (tester) async {
      final lesson = await _mount(tester);
      final gesture = await _pickUp(tester, 'g1');
      await gesture.moveTo(tester.getCenter(_tile('d5')));
      await tester.pump(_frame);
      await gesture.up();
      await tester.pump();
      expect(lesson.taps, ['g1']);
      expect(_aloft(tester).single.$2.center.dy, lessThan(200));
      await _settle(tester);
      expect(_resting(tester)['g1'], 'knight_white');
      // Still selected, so that a tap can finish the move.
      expect(lesson.selected, squareFromName('g1'));
      expect(lesson.sounds, [UiSound.pieceLift]);
      expect(lesson.board.moveStack, isEmpty);
    });

    testWidgets('returns a piece whose move is the wrong answer', (
      tester,
    ) async {
      final lesson = await _mount(tester);
      lesson.accept = (_) => false;
      final gesture = await _pickUp(tester, 'e2');
      await gesture.moveTo(tester.getCenter(_tile('e4')));
      await gesture.up();
      await tester.pump();
      expect(lesson.taps, ['e2', 'e4']);
      // One frame later it is on its way.
      await tester.pump(_frame);
      await tester.pump(_frame * 3);
      expect(
        _aloft(tester).single.$2.center.dy,
        greaterThan(_square('e4').center.dy),
      );
      await _settle(tester);
      expect(_resting(tester)['e2'], 'pawn_white');
      expect(lesson.sounds, [UiSound.pieceLift]);
    });

    testWidgets('leaves a piece in the air while the page decides', (
      tester,
    ) async {
      final lesson = await _mount(tester, fen: '8/P7/8/8/8/8/4k3/7K w - - 0 1');
      for (final accepted in [false, true]) {
        final choice = Completer<bool>();
        lesson.accept = (_) => choice.future;
        final gesture = await _pickUp(tester, 'a7');
        await gesture.moveTo(tester.getCenter(_tile('a8')));
        await gesture.up();
        await tester.pump(const Duration(seconds: 2));
        final waiting = _aloft(tester).single;
        expect(waiting.$1, 'pawn_white');
        expect(waiting.$2.center.dy, closeTo(_square('a8').center.dy, 6));
        expect(tester.binding.hasScheduledFrame, isFalse);

        choice.complete(accepted);
        await _settle(tester);
        final resting = _resting(tester);
        expect(resting['a8'], accepted ? 'queen_white' : null);
        expect(resting['a7'], accepted ? null : 'pawn_white');
      }
      expect(lesson.sounds.last, UiSound.piecePromote);
    });

    testWidgets('a cancelled drag returns the piece', (tester) async {
      final lesson = await _mount(tester);
      final gesture = await _pickUp(tester, 'e2');
      await gesture.moveTo(tester.getCenter(_tile('e4')));
      await tester.pump(_frame);
      await gesture.cancel();
      await _settle(tester);
      expect(lesson.taps, ['e2']);
      expect(_resting(tester)['e2'], 'pawn_white');
    });

    testWidgets('a page that stops accepting moves returns the piece', (
      tester,
    ) async {
      final lesson = await _mount(tester);
      final gesture = await _pickUp(tester, 'e2');
      await gesture.moveTo(tester.getCenter(_tile('e4')));
      await tester.pump(_frame);
      lesson.change(() => lesson.interactive = false);
      await _settle(tester);
      expect(_resting(tester)['e2'], 'pawn_white');
      await gesture.up();
      await _settle(tester);
      expect(lesson.taps, ['e2']);
      expect(lesson.board.moveStack, isEmpty);
    });

    testWidgets('changes the selection to the piece that is picked up', (
      tester,
    ) async {
      final lesson = await _mount(
        tester,
        fen: 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1',
      );
      await tester.tap(_tile('e1'));
      await tester.pump();
      final gesture = await _pickUp(tester, 'h1');
      expect(lesson.selected, squareFromName('h1'));
      expect(lesson.board.moveStack, isEmpty);
      await gesture.moveTo(tester.getCenter(_tile('h5')));
      await gesture.up();
      await _settle(tester);
      expect(_resting(tester)['h5'], 'rook_white');
    });

    testWidgets('ticks as a piece settles over a legal square', (tester) async {
      final lesson = await _mount(tester);
      final hits = _recordHaptics(tester, includeSelection: true);
      final gesture = await _pickUp(tester, 'g1');
      hits.clear();
      await gesture.moveTo(tester.getCenter(_tile('f3')));
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(_frame);
      }
      expect(lesson.sounds, [UiSound.pieceLift, UiSound.pieceGuide]);
      expect(hits, ['selectionClick']);
      await gesture.moveTo(tester.getCenter(_tile('d4')));
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(_frame);
      }
      expect(lesson.sounds, hasLength(2));
      await gesture.cancel();
      await _settle(tester);
    });

    testWidgets('scrolls the page from anywhere but a movable piece', (
      tester,
    ) async {
      final lesson = await _mount(tester);
      Future<double> swipe(String square) async {
        final before = lesson.scroll.offset;
        final gesture = await tester.startGesture(
          tester.getCenter(_tile(square)),
        );
        for (var step = 0; step < 6; step++) {
          await gesture.moveBy(const Offset(0, -12));
          await tester.pump(_frame);
        }
        await gesture.up();
        await tester.pumpAndSettle();
        final moved = lesson.scroll.offset - before;
        lesson.scroll.jumpTo(0);
        await tester.pump();
        return moved;
      }

      expect(await swipe('e4'), greaterThan(20));
      expect(await swipe('e7'), greaterThan(20));
      // It has no square to go to.
      expect(await swipe('a1'), greaterThan(20));
      expect(await swipe('e2'), 0);
      lesson.change(() => lesson.side = null);
      await tester.pump();
      expect(await swipe('d2'), greaterThan(20));
    });

    testWidgets('works on a flipped board without motion', (tester) async {
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      final lesson = await _mount(
        tester,
        side: Player.player2,
        moves: ['e2e4'],
        flipped: true,
      );
      final gesture = await _pickUp(tester, 'e7');
      await gesture.moveTo(tester.getCenter(_tile('e5')));
      await tester.pump(_frame);
      expect(_aloft(tester).last.$2.width, 38);
      await gesture.up();
      await tester.pump();
      expect(_resting(tester)['e5'], 'pawn_black');
      expect(_aloft(tester), isEmpty);
      expect(lesson.sounds, [UiSound.pieceLift, UiSound.pieceMove]);
      await _settle(tester);
    });
  });

  group('on its page', () {
    testWidgets('a puzzle solved earlier opens in silence', (tester) async {
      final sounds = <UiSound>[];
      final hits = _recordHaptics(tester);
      await _mountPage(
        tester,
        DailyPuzzlePage(
          puzzle: dailyPuzzles.firstWhere((puzzle) => puzzle.mateIn == 1),
          progressStore: _DailyStore(solved: true),
        ),
        sounds,
        size: const Size(400, 900),
      );
      expect(find.byKey(const ValueKey('correct-move')), findsOneWidget);
      expect(_aloft(tester), isEmpty);
      expect(_resting(tester), _placed(_boardOf(tester)));
      await tester.pumpAndSettle();
      expect(sounds, isEmpty);
      expect(hits, isEmpty);
    });

    testWidgets('a puzzle can be solved by dragging', (tester) async {
      final sounds = <UiSound>[];
      final hits = _recordHaptics(tester);
      final store = _DailyStore();
      final puzzle = dailyPuzzles.firstWhere((puzzle) => puzzle.mateIn == 2);
      await _mountPage(
        tester,
        DailyPuzzlePage(puzzle: puzzle, progressStore: store),
        sounds,
        size: const Size(400, 900),
      );
      Future<void> drag(Move move) async {
        final gesture = await _pickUp(tester, squareName(move.from));
        await gesture.moveTo(tester.getCenter(_tile(squareName(move.to))));
        await tester.pump(_frame);
        await gesture.up();
        await tester.pump();
      }

      final [first, reply, last] = puzzle.solutionLine;
      await drag(moveFromUci(first));
      expect(_aloft(tester), isNotEmpty);
      expect(sounds, [UiSound.pieceLift]);
      expect(hits, isEmpty);
      final landing = await _until(tester, () => sounds.length == 2);
      expect(landing, lessThan(120));
      expect(hits, isNotEmpty);

      // The reply is played like any other move.
      await _until(tester, () => _boardOf(tester).moveStack.length == 2);
      expect(
        _aloft(tester).map((piece) => piece.$1),
        contains(_placed(_boardOf(tester))[reply.substring(2, 4)]),
      );
      await _settle(tester);
      expect(sounds, hasLength(3));

      await drag(moveFromUci(last));
      await tester.pumpAndSettle();
      expect(sounds.last.endsMatch, isTrue);
      expect(store.saved, 1);
      expect(_resting(tester), _placed(_boardOf(tester)));
    });

    testWidgets('every move of an opening is played', (tester) async {
      final sounds = <UiSound>[];
      await _mountPage(
        tester,
        OpeningSessionPage(
          course: openingCourses.first,
          progressStore: _OpeningStore(),
        ),
        sounds,
        size: const Size(400, 900),
      );
      for (final uci in openingCourses.first.moves.take(4)) {
        sounds.clear();
        final move = moveFromUci(uci);
        await tester.tap(_tile(squareName(move.from)));
        await tester.pump();
        await tester.tap(_tile(squareName(move.to)));
        await tester.pump();
        expect(_aloft(tester), isNotEmpty, reason: uci);
        await _settle(tester);
        expect(sounds, hasLength(2));
        expect(sounds.first, UiSound.pieceLift);
        expect(_resting(tester), _placed(_boardOf(tester)));
      }
    });

    testWidgets('a dragged pawn waits for the choice of its new piece', (
      tester,
    ) async {
      final sounds = <UiSound>[];
      ChessPosition position() =>
          chessPositionFromFen('8/P7/8/8/8/8/4k3/7K w - - 0 1');
      await _mountPage(
        tester,
        TurningPointPage(
          record: MoveReviewRecord(
            moveIndex: 0,
            player: Player.player1,
            playedMove: moveFromUci('h1g1'),
            bestMove: moveFromUci('a7a8q'),
            evaluationLoss: 900,
            positionBeforeFen: '8/P7/8/8/8/8/4k3/7K w - - 0 1',
          ),
          createPosition: position,
          pieceTheme: 'Classic',
        ),
        sounds,
        size: const Size(400, 900),
      );
      Future<void> drag() async {
        final gesture = await _pickUp(tester, 'a7');
        await gesture.moveTo(tester.getCenter(_tile('a8')));
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(_aloft(tester).single.$1, 'pawn_white');
      }

      await drag();
      await tester.tap(find.text(S.current.Cancel));
      await tester.pumpAndSettle();
      expect(_resting(tester)['a7'], 'pawn_white');

      await drag();
      await tester.tap(
        find.byKey(const ValueKey('turning-point-promote-knight')),
      );
      await tester.pumpAndSettle();
      expect(_resting(tester)['a8'], 'knight_white');
      expect(sounds.last, UiSound.piecePromote);

      // Comparing with the suggestion takes one back and plays the other.
      await tester.tap(find.byKey(const ValueKey('turning-point-suggested')));
      await tester.pump();
      expect(_aloft(tester).single.$1, 'pawn_white');
      await tester.pumpAndSettle();
      expect(_resting(tester)['a8'], 'queen_white');
    });

    testWidgets('a replay plays single steps and jumps the rest', (
      tester,
    ) async {
      final sounds = <UiSound>[];
      final hits = _recordHaptics(tester);
      await _mountPage(
        tester,
        GameReplayPage(
          game: SavedGame.fromPgn(
            '[Result "1-0"]\n\n1. e4 d5 2. exd5 Qxd5 1-0',
          ),
        ),
        sounds,
        size: const Size(400, 1000),
      );
      Future<void> press(String button) async {
        await tester.tap(find.byKey(ValueKey('replay-$button')));
        await tester.pump();
      }

      await press('next');
      expect(_aloft(tester).single.$1, 'pawn_white');
      await _settle(tester);
      expect(sounds, [UiSound.selection, UiSound.pieceMove]);
      sounds.clear();
      await press('last');
      expect(_aloft(tester), isEmpty);
      await press('previous');
      expect(_aloft(tester).map((piece) => piece.$1), contains('queen_black'));
      await _settle(tester);
      expect(_resting(tester), _placed(_boardOf(tester)));
      expect(sounds.toSet(), {UiSound.selection});
      expect(hits, isEmpty);
    });
  });

  testWidgets('a review plays the game from move to move', (tester) async {
    const moves = ['e2e4', 'd7d5', 'e4d5'];
    const best = ['d2d4', 'e7e6', 'b1c3'];
    final board = ChessBoard();
    final records = <MoveReviewRecord>[];
    for (final (index, uci) in moves.indexed) {
      final player = index.isEven ? Player.player1 : Player.player2;
      records.add(
        MoveReviewRecord(
          moveIndex: index,
          player: player,
          playedMove: moveFromUci(uci),
          bestMove: moveFromUci(best[index]),
          evaluationLoss: 40,
          positionBeforeFen: chessPositionToFen(board, player),
        ),
      );
      push(moveFromUci(uci), board);
    }
    final sounds = <UiSound>[];
    final hits = _recordHaptics(tester);
    await _mountPage(
      tester,
      GameReviewPage(records: records, moves: moves),
      sounds,
      size: const Size(400, 800),
    );
    final next = find.byKey(const ValueKey('review-next-move'));
    expect(_showsArrow(tester), isTrue);

    // The next arrow does not appear before the last move has been made.
    await tester.tap(find.text('Played').first);
    await tester.pump();
    expect(_showsArrow(tester), isFalse);
    sounds.clear();
    await tester.tap(next);
    await tester.pump();
    expect(
      tester.widget<PositionBoard>(find.byType(PositionBoard)).flipped,
      isTrue,
    );
    expect(_aloft(tester).single.$1, 'pawn_white');
    expect(_showsArrow(tester), isFalse);
    expect(sounds, [UiSound.selection]);
    await _until(tester, () => sounds.length == 2);
    expect(sounds.last, UiSound.pieceMove);
    await tester.pump();
    expect(_showsArrow(tester), isTrue);
    await _settle(tester);

    await tester.tap(next);
    await tester.pump();
    expect(_aloft(tester).single.$1, 'pawn_black');
    await _settle(tester);
    expect(_resting(tester).keys, containsAll(['e4', 'd5']));

    // Back again without a sound, and further than a move at once.
    sounds.clear();
    await tester.tap(find.byKey(const ValueKey('review-previous-move')));
    await tester.pump();
    expect(_aloft(tester).single.$1, 'pawn_black');
    await _settle(tester);
    expect(_resting(tester)['d7'], 'pawn_black');
    await tester.tap(next);
    await _settle(tester);
    sounds.clear();
    await tester.tap(find.byKey(const ValueKey('review-timeline-0')));
    await tester.pump();
    expect(_aloft(tester), isEmpty);
    expect(_showsArrow(tester), isTrue);
    await _settle(tester);
    expect(_resting(tester), _placed(ChessBoard()));
    expect(sounds, [UiSound.selection]);
    expect(hits, isEmpty);
  });
}

/// Plays the part of the page around a board.
class _Lesson extends ChangeNotifier {
  ChessBoard board;
  Player? side;
  bool animate;
  bool flipped;
  bool interactive = true;
  int? selected;
  final taps = <String>[];
  final sounds = <UiSound>[];
  final scroll = ScrollController();

  /// Decides on an attempted move, as a puzzle or a dialog does.
  FutureOr<bool> Function(Move move) accept = (_) => true;

  _Lesson(
    this.board, {
    required this.side,
    required this.animate,
    required this.flipped,
  });

  bool get isHeard => sounds.any((sound) => sound != UiSound.pieceLift);

  void change(VoidCallback change) {
    change();
    notifyListeners();
  }

  void play(String uci) => change(() {
    final move = moveFromUci(uci);
    push(move, board, promotionType: move.promotionType);
  });

  void takeBack() => change(() => pop(board));

  Future<void> tap(int tile) async {
    taps.add(squareName(tile));
    final from = selected;
    if (board.tiles[tile]?.player == side) {
      return change(() => selected = from == tile ? null : tile);
    }
    if (from == null) return;
    final answer = accept(Move(from, tile));
    final accepted = answer is bool ? answer : await answer;
    change(() {
      selected = null;
      if (!accepted) return;
      final promotes =
          board.tiles[from]!.type == ChessPieceType.pawn &&
          (tile < 8 || tile >= 56);
      push(
        Move(from, tile),
        board,
        promotionType: promotes
            ? ChessPieceType.queen
            : ChessPieceType.promotion,
      );
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }
}

Future<_Lesson> _mount(
  WidgetTester tester, {
  String? fen,
  List<String> moves = const [],
  Player? side = Player.player1,
  bool animate = true,
  bool flipped = false,
  bool highContrast = false,
  String theme = 'Classic',
  Map<String, Object> preferences = const {},
}) async {
  final board = fen == null ? ChessBoard() : chessPositionFromFen(fen).board;
  for (final uci in moves) {
    final move = moveFromUci(uci);
    push(move, board, promotionType: move.promotionType);
  }
  final lesson = _Lesson(board, side: side, animate: animate, flipped: flipped);
  addTearDown(lesson.dispose);
  await _mountPage(
    tester,
    SingleChildScrollView(
      controller: lesson.scroll,
      child: Column(
        children: [
          const SizedBox(height: 40),
          ListenableBuilder(
            listenable: lesson,
            builder: (context, _) => PositionBoard(
              board: lesson.board,
              pieceTheme: theme,
              flipped: lesson.flipped,
              selectedTile: lesson.selected,
              movablePlayer: lesson.side,
              animateMoves: lesson.animate,
              onTileTap: lesson.interactive ? lesson.tap : null,
            ),
          ),
          const SizedBox(height: 600),
        ],
      ),
    ),
    lesson.sounds,
    preferences: {...preferences, 'highContrastBoardCues': highContrast},
  );
  return lesson;
}

Future<void> _mountPage(
  WidgetTester tester,
  Widget page,
  List<UiSound> sounds, {
  Size size = const Size(400, 600),
  Map<String, Object> preferences = const {},
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues(preferences);
  await tester.runAsync(() => ChessPieceSprite.preload('Classic'));
  final model = AppModel(uiSoundPlayer: _RecordingSoundPlayer(sounds));
  addTearDown(model.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  await tester.pumpWidget(
    ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: CupertinoApp(
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.delegate.supportedLocales,
        home: page,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Finder _tile(String square) =>
    find.byKey(ValueKey('position-tile-${squareFromName(square)}'));

Finder get _stage => find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter != null,
);

Rect _areaOf(WidgetTester tester) => tester.getRect(
  find.descendant(of: find.byType(PositionBoard), matching: _stage),
);

/// Where a square is on an unflipped board of 44 points a square.
Rect _square(String name) {
  final tile = squareFromName(name);
  return Rect.fromLTWH(tile % 8 * 44, tile ~/ 8 * 44, 44, 44);
}

/// The pictures drawn above the squares, in order, on that same board.
List<(String, Rect, Paint?)> _calls(WidgetTester tester) {
  final names = {
    for (final type in ChessPieceType.values)
      if (type != ChessPieceType.promotion)
        for (final color in ['white', 'black'])
          Flame.images.fromCache('pieces/classic/${type.name}_$color.png'):
              '${type.name}_$color',
  };
  final canvas = TestRecordingCanvas();
  tester
      .widget<CustomPaint>(
        find.descendant(of: find.byType(PositionBoard), matching: _stage),
      )
      .painter!
      .paint(canvas, const Size.square(352));
  return [
    for (final recorded in canvas.invocations)
      if (recorded.invocation.memberName == #drawImageRect)
        (
          names[recorded.invocation.positionalArguments[0]]!,
          recorded.invocation.positionalArguments[2] as Rect,
          recorded.invocation.positionalArguments[3] as Paint?,
        ),
  ];
}

List<(String, Rect)> _aloft(WidgetTester tester) => [
  for (final (name, rect, _) in _calls(tester)) (name, rect),
];

/// The piece each square shows itself.
Map<String, String> _resting(WidgetTester tester) {
  final shown = <String, String>{};
  final pictures = find.descendant(
    of: find.byType(PositionBoard),
    matching: find.byType(Image),
  );
  for (final element in pictures.evaluate()) {
    final image = (element.widget as Image).image as ResizeImage;
    final asset = (image.imageProvider as AssetImage).assetName;
    element.visitAncestorElements((ancestor) {
      final key = ancestor.widget.key;
      if (key is! ValueKey<String> || !key.value.startsWith('position-tile-')) {
        return true;
      }
      final square = squareName(int.parse(key.value.split('-').last));
      shown[square] = asset.split('/').last.split('.').first;
      return false;
    });
  }
  return shown;
}

/// Whether the board points out a move.
bool _showsArrow(WidgetTester tester) {
  final painted = find.descendant(
    of: find.byType(PositionBoard),
    matching: find.byType(CustomPaint),
  );
  return tester.widgetList<CustomPaint>(painted).any((paint) {
    final canvas = TestRecordingCanvas();
    paint.foregroundPainter?.paint(canvas, const Size.square(352));
    return canvas.invocations.any(
      (call) => call.invocation.memberName == #drawPath,
    );
  });
}

ChessBoard _boardOf(WidgetTester tester) =>
    tester.widget<PositionBoard>(find.byType(PositionBoard)).board;

/// The piece each square should show.
Map<String, String> _placed(ChessBoard board) => {
  for (final piece in board.tiles.whereType<ChessPiece>())
    squareName(piece.tile):
        '${piece.type.name}_'
        '${piece.player == Player.player1 ? 'white' : 'black'}',
};

/// Runs frames until [reached], and returns how many milliseconds it took.
Future<int> _until(WidgetTester tester, bool Function() reached) async {
  var elapsed = 0;
  while (!reached()) {
    expect(elapsed, lessThan(2000), reason: 'Nothing happened');
    await tester.pump(_frame);
    elapsed += 16;
  }
  return elapsed;
}

/// Runs frames until the board is still, and checks that it then rests.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await _until(tester, () => !tester.binding.hasScheduledFrame);
  expect(_aloft(tester), isEmpty);
  expect(tester.binding.transientCallbackCount, 0);
}

Future<TestGesture> _pickUp(WidgetTester tester, String square) async {
  final gesture = await tester.startGesture(tester.getCenter(_tile(square)));
  await gesture.moveBy(const Offset(0, -22));
  await tester.pump(_frame);
  return gesture;
}

List<String> _recordHaptics(
  WidgetTester tester, {
  bool includeSelection = false,
}) {
  final hits = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') {
      final type = call.arguments.toString().split('.').last;
      if (includeSelection || type != 'selectionClick') hits.add(type);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return hits;
}

class _DailyStore implements PuzzleProgressStore {
  final bool solved;
  int saved = 0;

  _DailyStore({this.solved = false});

  @override
  Future<PuzzleProgress> load(DateTime today) async =>
      PuzzleProgress(streak: solved ? 1 : 0, solvedToday: solved);

  @override
  Future<PuzzleProgress> markSolved(DateTime today) async {
    saved++;
    return const PuzzleProgress(streak: 1, solvedToday: true);
  }
}

class _OpeningStore implements OpeningProgressStore {
  @override
  Future<Set<String>> loadCompletedIds() async => {};

  @override
  Future<void> markCompleted(String id) async {}
}

class _RecordingSoundPlayer implements UiSoundPlayer {
  final List<UiSound> played;

  _RecordingSoundPlayer(this.played);

  @override
  void play(UiSound sound) => played.add(sound);

  @override
  void preload() {}

  @override
  void stop() {}

  @override
  Future<void> dispose() async {}
}
