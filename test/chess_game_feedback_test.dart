import 'dart:async';

import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/board_move_targets.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/chess_piece_sprite.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/ui_sound_player.dart';
import 'package:chess_room/views/chess_view.dart';
import 'package:chess_room/views/components/chess_view/game_controls.dart';
import 'package:chess_room/views/components/chess_view/promotion_option.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _gameWidget = find.byWidgetPredicate(
  (widget) => widget is GameWidget<ChessGame>,
);
const _frame = Duration(milliseconds: 16);

void main() {
  for (final (line, cue, first, gapMs) in const [
    ('e2e4 d7d5 e4d5', UiSound.pieceCapture, 'mediumImpact', 0),
    ('e2e4 a7a6 e4e5 d7d5 e5d6', UiSound.pieceEnPassant, 'lightImpact', 70),
    (
      'e2e4 a7a6 g1f3 a6a5 f1e2 b7b6 e1g1',
      UiSound.pieceCastle,
      'mediumImpact',
      95,
    ),
    ('e2e4 d7d6 f1b5', UiSound.pieceCheck, 'lightImpact', 85),
    ('e2e4 e7e5 f1c4 a7a6 c4f7', UiSound.pieceCaptureCheck, 'mediumImpact', 85),
    ('f2f3 e7e5 g2g4 d8h4', UiSound.checkmate, 'heavyImpact', 155),
    (
      'e2e4 e7e5 d1h5 b8c6 f1c4 g8f6 h5f7',
      UiSound.captureCheckmate,
      'heavyImpact',
      155,
    ),
  ]) {
    testWidgets('${cue.name} has one landing sound and a distinct pulse', (
      tester,
    ) async {
      final sounds = _RecordingSoundPlayer();
      final game = await _mountBoard(tester, sounds: sounds);
      final moves = line.split(' ');
      for (final move in moves.take(moves.length - 1)) {
        await _playMove(tester, game, move);
      }
      await _pumpFrames(tester);
      sounds.played.clear();
      final hits = _recordHaptics(tester);

      await _playMove(tester, game, moves.last);
      expect(sounds.played, [UiSound.pieceLift]);
      expect(hits, isEmpty);
      await _pumpFrames(tester, 28);
      expect(sounds.played, [UiSound.pieceLift, cue]);
      expect(hits.map((hit) => hit.$1), [
        first,
        if (gapMs > 0)
          cue == UiSound.pieceCastle ? 'lightImpact' : 'mediumImpact',
      ]);
      if (gapMs > 0) {
        expect(hits.last.$2 - hits.first.$2, closeTo(gapMs, 4));
      }
    });
  }

  testWidgets('a capture compresses on contact and knocks the victim away', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(tester, sounds: sounds);
    await _playMove(tester, game, 'e2e4');
    await _playMove(tester, game, 'd7d5');
    await _pumpFrames(tester);
    sounds.played.clear();
    final tile = squareFromName('d5');
    final victim = game.board.tiles[tile]!;
    final origin = _squareRect(game, tile).center;
    final pawn = await _playToLanding(tester, game, 'e4d5');
    expect(sounds.played, [UiSound.pieceLift, UiSound.pieceCapture]);
    expect(pawn.settle, greaterThanOrEqualTo(.14));

    await _pumpFrames(tester, 3);
    final displaced = _spriteRectsOn(game, victim, tile).single.center;
    expect(displaced.dx, lessThan(origin.dx));
    expect(displaced.dy, lessThan(origin.dy));
    await _pumpFrames(tester, 2);
    expect(pawn.settle, lessThan(0));
    await _pumpFrames(tester, 15);
    expect(pawn.settle, 0);
    expect(_spriteRectsOn(game, victim, tile), isEmpty);
  });

  for (final (line, king, beatMs, endMs) in const [
    ('e2e4 d7d6 f1b5', 'e8', 85, 320),
    ('f2f3 e7e5 g2g4 d8h4', 'e1', 155, 360),
  ]) {
    testWidgets('muted king reacts on the ${beatMs}ms beat and settles', (
      tester,
    ) async {
      final game = await _mountBoard(tester);
      game.appModel.moveHaptics = false;
      final moves = line.split(' ');
      for (final move in moves.take(moves.length - 1)) {
        await _playMove(tester, game, move);
      }
      await _pumpFrames(tester);
      final attacker = await _playToLanding(tester, game, moves.last);
      if (game.appModel.gameOver) {
        expect(attacker.settle, greaterThanOrEqualTo(.18));
      }

      // A slow frame must not stretch the animation past the second note.
      await tester.pump(Duration(milliseconds: beatMs - 10));
      final warning = _kingEffects(game, king);
      expect(warning, contains(#drawArc));
      expect(warning, isNot(contains(#rotate)));
      expect(attacker.settle, lessThan(0));
      await tester.pump(_frame);
      expect(_kingEffects(game, king), containsAll([#rotate, #drawCircle]));
      await tester.pump(Duration(milliseconds: endMs - beatMs));
      expect(_kingEffects(game, king), isEmpty);
      expect(attacker.settle, 0);
    });
  }

  for (final (cue, reduced) in const [
    (UiSound.piecePromote, false),
    (UiSound.piecePromote, true),
    (UiSound.captureCheckmate, false),
    (UiSound.captureCheckmate, true),
  ]) {
    testWidgets(
      '${cue.name} waits for a promotion choice (reduced: $reduced)',
      (tester) async {
        final mate = cue == UiSound.captureCheckmate;
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(reduceMotion: reduced);
        final sounds = _RecordingSoundPlayer();
        final game = await _mountBoard(
          tester,
          sounds: sounds,
          fen: mate
              ? '6rk/5Ppp/8/8/2B5/8/8/K7 w - - 0 1'
              : '8/P7/7k/8/8/8/8/K7 w - - 0 1',
        );
        game.appModel.setPlayerCount(2);
        final hits = _recordHaptics(tester);
        await _playMove(tester, game, mate ? 'f7g8' : 'a7a8');
        await _pumpFrames(tester);
        expect(sounds.played, [UiSound.pieceLift]);
        expect(hits, isEmpty);
        await tester.tap(
          find.byWidgetPredicate(
            (widget) =>
                widget is PromotionOption &&
                widget.promotionType == ChessPieceType.queen,
          ),
        );
        await tester.pump(_frame);
        expect(sounds.played, [UiSound.pieceLift, cue]);
        final first = mate ? 'heavyImpact' : 'lightImpact';
        expect(hits.single.$1, first);
        if (mate) {
          expect(
            _kingEffects(game, 'h8'),
            reduced ? isEmpty : contains(#drawArc),
          );
        }
        await _pumpFrames(tester);
        expect(hits.map((hit) => hit.$1), [first, 'mediumImpact']);
        expect(hits.last.$2 - hits.first.$2, closeTo(mate ? 155 : 135, 4));
        expect(sounds.played, [UiSound.pieceLift, cue]);
      },
    );
  }

  testWidgets('an immediate knight promotion still travels as a pawn', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(
      tester,
      sounds: sounds,
      fen: '8/5pk1/8/8/7P/K7/4p3/8 b - - 0 50',
    );
    game.appModel.setPlayerCount(2);
    game.appModel.moveHaptics = false;
    final from = squareFromName('e2');
    final to = squareFromName('e1');
    final pawn = game.board.tiles[from]!;
    final pose = game.spriteMap[pawn]!;
    game.tapSquareAt(_squareRect(game, from).center);
    game.tapSquareAt(_squareRect(game, to).center);
    game.appModel.promotionRequested = false;
    game.promote(ChessPieceType.knight);

    await _pumpFrames(tester, 4);
    expect(pawn.type, ChessPieceType.knight);
    expect(pose.isMoving, isTrue);
    expect(pose.type, ChessPieceType.pawn);
    expect(pose.liftHeight, lessThanOrEqualTo(0.075));
    expect(sounds.played, [UiSound.pieceLift]);
    for (var frame = 0; pose.isMoving && frame < 12; frame++) {
      await tester.pump(_frame);
    }
    expect(pose.isMoving, isFalse);
    expect(_spriteRectsOn(game, pawn, to), hasLength(1));
    // The pawn tucks in for 30% of the 135 ms beat before the swap.
    await _pumpFrames(tester, 3);
    expect(pose.type, ChessPieceType.knight);
    expect(pose.sprite!.image, isNot(same(pose.pawnSprite!.image)));
    expect(
      _spriteRectsOn(game, pawn, to).single.width,
      lessThan(game.tileSize - 4),
    );
    await _pumpFrames(tester, 20);
    expect(
      _spriteRectsOn(game, pawn, to).single.width,
      closeTo(game.tileSize - 4, 0.01),
    );
    expect(sounds.played, [UiSound.pieceLift, UiSound.piecePromote]);
  });

  testWidgets('en passant uses the check cue and undo cancels its next beat', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(
      tester,
      sounds: sounds,
      fen: '8/8/8/R2pP2k/8/8/8/4K3 w - d6 0 20',
    );
    game.appModel.setPlayerCount(2);
    final hits = _recordHaptics(tester);
    await _playToLanding(tester, game, 'e5d6');
    expect(game.appModel.moveMetaList.last.isCheck, isTrue);
    expect(sounds.played, [UiSound.pieceLift, UiSound.pieceCaptureCheck]);
    expect(hits.single.$1, 'mediumImpact');
    game.undoMove();
    await _pumpFrames(tester);
    expect(hits, hasLength(1));
    expect(sounds.played, [UiSound.pieceLift, UiSound.pieceCaptureCheck]);
  });

  for (final (pawns, target, direction) in const [
    ('3pP3', 'd', -1),
    ('4Pp2', 'f', 1),
  ]) {
    testWidgets('en passant on $target waits then clears the adjacent pawn', (
      tester,
    ) async {
      final game = await _mountBoard(
        tester,
        fen: '4k3/8/8/$pawns/8/8/8/4K3 w - ${target}6 0 20',
      );
      game.appModel.setPlayerCount(2);
      game.appModel.moveHaptics = false;
      final tile = squareFromName('${target}5');
      final victim = game.board.tiles[tile]!;
      final center = _squareRect(game, tile).center;
      await _playToLanding(tester, game, 'e5${target}6');
      expect(game.board.tiles[tile], isNull);
      await _pumpFrames(tester, 4);
      expect(_spriteRectsOn(game, victim, tile).single.center, center);
      await _pumpFrames(tester, 3);
      final shifted = _spriteRectsOn(game, victim, tile).single.center;
      expect((shifted.dx - center.dx).sign, direction);
      await _pumpFrames(tester, 12);
      expect(_spriteRectsOn(game, victim, tile), isEmpty);
    });
  }

  testWidgets('checking castle keeps the rook arc and uses the check beat', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(
      tester,
      sounds: sounds,
      fen: '5k2/8/8/8/8/8/8/4K2R w K - 0 20',
    );
    game.appModel.setPlayerCount(2);
    final hits = _recordHaptics(tester);
    await _playToLanding(tester, game, 'e1g1');
    final tile = squareFromName('f1');
    final rook = game.board.tiles[tile]!;
    Rect painted() => _spriteRectsOn(game, rook, tile).single;
    final center = _squareRect(game, tile).center;
    expect(painted().center.dy, lessThan(center.dy));
    expect(sounds.played, [UiSound.pieceLift, UiSound.pieceCheck]);
    expect(_kingEffects(game, 'f8'), contains(#drawArc));
    await _pumpFrames(tester, 6);
    expect(painted().center.dy, greaterThan(center.dy));
    expect(hits.map((h) => h.$1), ['lightImpact', 'mediumImpact']);
    await _pumpFrames(tester, 18);
    expect(painted().center, center);
  });

  testWidgets('a quick block suppresses a check that has not landed yet', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(tester, sounds: sounds);
    await _playMove(tester, game, 'e2e4');
    await _playMove(tester, game, 'd7d6');
    await _pumpFrames(tester);
    sounds.played.clear();
    final hits = _recordHaptics(tester);
    await _playMove(tester, game, 'f1b5');
    await _playMove(tester, game, 'c7c6');
    await _pumpFrames(tester, 28);
    expect(sounds.played, [
      UiSound.pieceLift,
      UiSound.pieceLift,
      UiSound.pieceMove,
    ]);
    expect(hits.map((hit) => hit.$1), ['lightImpact']);
  });

  testWidgets('undo cancels the second pulse even with sound disabled', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    await _playMove(tester, game, 'e2e4');
    await _playMove(tester, game, 'd7d6');
    await _pumpFrames(tester);
    final hits = _recordHaptics(tester);
    await _playMove(tester, game, 'f1b5');
    for (var i = 0; hits.isEmpty && i < 20; i++) {
      await tester.pump(_frame);
    }
    expect(hits.single.$1, 'lightImpact');
    game.undoMove();
    expect(_kingEffects(game, 'e8'), isEmpty);
    await _pumpFrames(tester);
    expect(_kingEffects(game, 'e8'), isEmpty);
    expect(hits, hasLength(1));
  });

  testWidgets('muting board haptics still plays the stalemate sound', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(
      tester,
      sounds: sounds,
      fen: '7k/5K2/8/6Q1/8/8/8/8 w - - 0 1',
    );
    game.appModel.moveHaptics = false;
    final hits = _recordHaptics(tester, includeSelection: true);
    await _playMove(tester, game, 'g5g6');
    await _pumpFrames(tester, 28);
    expect(game.appModel.stalemate, isTrue);
    expect(sounds.played, [UiSound.pieceLift, UiSound.gameOver]);
    expect(hits, isEmpty);
  });

  testWidgets('only a fresh selection plays a lift and clicks once', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(tester, sounds: sounds);
    final hits = _recordHaptics(tester, includeSelection: true);
    await _tapTile(tester, game, squareFromName('e2'));
    expect(sounds.played, [UiSound.pieceLift]);
    final other = squareFromName('d2');
    await _tapTile(tester, game, other);
    expect(game.selectedPiece?.tile, other);
    expect(sounds.played, [UiSound.pieceLift, UiSound.pieceLift]);
    expect(hits.map((hit) => hit.$1), ['selectionClick', 'selectionClick']);

    sounds.played.clear();
    hits.clear();
    await _tapTile(tester, game, other);
    expect(game.selectedPiece, isNull);
    expect(sounds.played, isEmpty);
    expect(hits, isEmpty);

    game.appModel.setSoundEnabled(false);
    await _tapTile(tester, game, other);
    expect(game.selectedPiece?.tile, other);
    expect(sounds.played, isEmpty);
    expect(hits.single.$1, 'selectionClick');
  });

  testWidgets('a held piece keeps its pose until it moves and taps down once', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(tester, sounds: sounds);
    final hits = _recordHaptics(tester, includeSelection: true);
    final move = moveFromUci('e2e4');
    final pawn = game.board.tiles[move.from]!;
    final pose = game.spriteMap[pawn]!;
    final resting = _spriteRectsOn(game, pawn, move.from).single;
    await _tapTile(tester, game, move.from);
    await _pumpFrames(tester, 10);
    final held = _spriteRectsOn(game, pawn, move.from).single;
    expect(held.center.dy, lessThan(resting.center.dy));
    expect(held.width, greaterThan(resting.width));
    game.tapSquareAt(_squareRect(game, move.to).center);
    expect(_spriteRectsOn(game, pawn, move.from).single, held);
    for (var i = 0; i < 16 && sounds.played.length == 1; ++i) {
      await tester.pump(_frame);
    }
    expect(sounds.played, [UiSound.pieceLift, UiSound.pieceMove]);
    expect(hits.map((hit) => hit.$1), ['selectionClick', 'lightImpact']);
    expect(pose.isMoving, isFalse);
    expect(pose.settle, inExclusiveRange(0.05, 0.1));
    expect(pose.contactWeight, 1);
    await _pumpFrames(tester, 4);
    expect(pose.settle, lessThan(0));
    await _pumpFrames(tester, 6);
    expect(pose.isElevated, isFalse);
    expect(pose.contactWeight, 0);
    expect(sounds.played, hasLength(2));
  });

  testWidgets('drag ticks only on a settled legal target, even with jitter', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(tester, sounds: sounds);
    final hits = _recordHaptics(tester, includeSelection: true);
    Rect square(String name) => _squareRect(game, squareFromName(name));
    game.tapSquareAt(square('e2').center);
    game.startDrag(square('e2').center);
    game.updateDrag(square('e3').center);
    await _pumpFrames(tester, 2);
    game.updateDrag(square('f4').center);
    await _pumpFrames(tester, 10);
    // A continuous sweep takes longer than the dwell interval but should
    // still be silent while the pointer is travelling through the square.
    for (var step = -3; step <= 3; step++) {
      game.updateDrag(
        square('e3').center.translate(step * game.tileSize * 0.11, 0),
      );
      await tester.pump(_frame);
    }
    expect(sounds.played, [UiSound.pieceLift]);

    game.updateDrag(square('e4').center);
    await _pumpFrames(tester, 5);
    expect(sounds.played, [UiSound.pieceLift, UiSound.pieceGuide]);
    for (final edge in [-0.5, 0.5, -0.5]) {
      game.updateDrag(square('e4').bottomCenter.translate(0, edge));
      await _pumpFrames(tester, 6);
    }
    game.updateDrag(square('e4').center);
    await _pumpFrames(tester, 10);
    expect(sounds.played, hasLength(2));
    game.updateDrag(square('e3').center);
    await _pumpFrames(tester, 8);
    game.endDrag(square('e3').center);
    expect(sounds.played.last, UiSound.pieceGuide);
    await _pumpFrames(tester);
    expect(sounds.played, [
      UiSound.pieceLift,
      UiSound.pieceGuide,
      UiSound.pieceGuide,
      UiSound.pieceMove,
    ]);
    expect(hits.map((hit) => hit.$1), [
      'selectionClick',
      'selectionClick',
      'selectionClick',
      'lightImpact',
    ]);
    expect(game.latestMove, moveFromUci('e2e3'));
  });

  testWidgets('cancel and fast drop leave no pending drag tick', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(tester, sounds: sounds);
    game.appModel.moveHaptics = false;
    final hits = _recordHaptics(tester, includeSelection: true);
    final from = _squareRect(game, squareFromName('g1')).center;
    final to = _squareRect(game, squareFromName('f3')).center;
    game.startDrag(from);
    game.updateDrag(to);
    await _pumpFrames(tester, 2);
    game.cancelDrag();
    await _pumpFrames(tester);
    expect(game.board.moveCount, 0);
    expect(sounds.played, [UiSound.pieceLift]);
    game.startDrag(from);
    game.updateDrag(to);
    game.endDrag(to);
    await _pumpFrames(tester);
    expect(sounds.played, [UiSound.pieceLift, UiSound.pieceMove]);
    expect(hits, isEmpty);
  });

  testWidgets('blocked taps give brief feedback without selecting or moving', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(tester, showHints: false, sounds: sounds);
    final rook = squareFromName('a1');
    await _tapTile(tester, game, rook);
    expect(game.rejectedTile, rook);
    expect(game.selectedPiece, isNull);
    expect(game.validMoves, isEmpty);
    await _tapTile(tester, game, squareFromName('d4'));
    expect(game.rejectedTile, isNull);

    await _tapTile(tester, game, rook);
    expect(game.rejectedTile, rook);
    await _pumpFrames(tester, 24);
    expect(game.rejectedTile, isNull);
    expect(game.board.moveCount, 0);
    expect(sounds.played, isEmpty);
  });

  testWidgets('an illegal target allows immediate retry or deselection', (
    tester,
  ) async {
    final sounds = _RecordingSoundPlayer();
    final game = await _mountBoard(tester, sounds: sounds);
    final move = moveFromUci('e2e4');
    final illegal = squareFromName('e5');
    final pawn = game.board.tiles[move.from]!;
    await _tapTile(tester, game, move.from);
    await _tapTile(tester, game, illegal);
    expect(game.rejectedTile, illegal);
    expect(game.selectedPiece, same(pawn));
    expect(game.validMoves, contains(move.to));
    expect(game.board.moveStack, isEmpty);
    expect(sounds.played, [UiSound.pieceLift]);

    await _tapTile(tester, game, move.to);
    expect(game.rejectedTile, isNull);
    expect(game.board.tiles[move.to], same(pawn));
    await _pumpFrames(tester);
    expect(sounds.played, [UiSound.pieceLift, UiSound.pieceMove]);

    final black = squareFromName('e7');
    await _tapTile(tester, game, black);
    await _tapTile(tester, game, move.to);
    expect(game.rejectedTile, move.to);
    await _tapTile(tester, game, black);
    expect(game.rejectedTile, isNull);
    expect(game.selectedPiece, isNull);
    expect(game.board.moveCount, 1);
    expect(sounds.played, [
      UiSound.pieceLift,
      UiSound.pieceMove,
      UiSound.pieceLift,
    ]);
  });

  testWidgets('reduced motion keeps the rejection mark still until it clears', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    final game = await _mountBoard(tester);
    final illegal = squareFromName('e5');
    await _tapTile(tester, game, squareFromName('e2'));
    await _tapTile(tester, game, illegal);
    final mark = _strokeAt(game, illegal);
    expect(mark, isNotNull);
    await _pumpFrames(tester, 6);
    expect(_strokeAt(game, illegal), mark);
    await _pumpFrames(tester, 18);
    expect(_strokeAt(game, illegal), isNull);
    expect(game.rejectedTile, isNull);
  });

  testWidgets(
    'castling highlights the landing square and accepts a fast reply',
    (tester) async {
      final sounds = _RecordingSoundPlayer();
      final game = await _mountBoard(tester, sounds: sounds);
      for (final move in ['e2e4', 'a7a6', 'g1f3', 'a6a5', 'f1e2', 'b7b6']) {
        await _playMove(tester, game, move);
      }
      await _pumpFrames(tester);
      sounds.played.clear();

      final king = game.board.tiles[squareFromName('e1')]!;
      final rook = game.board.tiles[squareFromName('h1')]!;
      await _playMove(tester, game, 'e1h1');

      expect(game.latestMove, moveFromUci('e1g1'));
      expect(game.board.moveStack.last.move, moveFromUci('e1h1'));
      expect(game.board.tiles[squareFromName('g1')], same(king));
      expect(game.board.tiles[squareFromName('f1')], same(rook));
      expect(game.spriteMap[king]!.isMoving, isTrue);
      expect(sounds.played, [UiSound.pieceLift]);

      await _playMove(tester, game, 'g8f6');

      expect(game.latestMove, moveFromUci('g8f6'));
      expect(
        game.board.tiles[squareFromName('f6')]?.type,
        ChessPieceType.knight,
      );
      expect(sounds.played, [UiSound.pieceLift, UiSound.pieceLift]);
      await _pumpFrames(tester);
      expect(sounds.played, [
        UiSound.pieceLift,
        UiSound.pieceLift,
        UiSound.pieceCastle,
        UiSound.pieceMove,
      ]);
    },
  );

  testWidgets('tapping the king landing square castles on either side', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    for (final move in [
      'd2d4',
      'e7e5',
      'c1f4',
      'g8f6',
      'b1c3',
      'f8e7',
      'd1d2',
      'd7d6',
    ]) {
      await _playMove(tester, game, move);
    }
    await game.appModel.setHighContrastBoardCues(true);
    await _tapTile(tester, game, squareFromName('e1'));
    expect(_cueWidthsAt(game, 'c1'), hasLength(2));
    expect(_cueWidthsAt(game, 'a1'), isEmpty);
    expect(game.validMoves, isNot(contains(squareFromName('g1'))));
    await _tapTile(tester, game, squareFromName('c1'));
    expect(moveMetaToSan(game.appModel.moveMetaList.last), 'O-O-O');
    expect(game.latestMove, moveFromUci('e1c1'));
    await _pumpFrames(tester, 4);
    final whiteRook = game.spriteMap[game.board.tiles[squareFromName('d1')]]!;
    final whiteKing = game.spriteMap[game.board.tiles[squareFromName('c1')]]!;
    expect(whiteRook.liftHeight, greaterThan(whiteKing.liftHeight));
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(_frame);
      expect(whiteRook.isMoving, whiteKing.isMoving);
    }
    expect(whiteKing.isMoving, isFalse);
    for (final uci in ['e8h8', 'h8e8']) {
      expect(
        BoardMoveTargets.displaySuggestion(moveFromUci(uci), game.board),
        moveFromUci('e8g8'),
      );
    }
    await _playMove(tester, game, 'e8g8');
    expect(moveMetaToSan(game.appModel.moveMetaList.last), 'O-O');
    expect(game.board.tiles[squareFromName('g8')]?.type, ChessPieceType.king);
    expect(game.board.tiles[squareFromName('f8')]?.type, ChessPieceType.rook);
    await _pumpFrames(tester, 4);
    final blackRook = game.spriteMap[game.board.tiles[squareFromName('f8')]]!;
    expect(blackRook.liftHeight, lessThan(0));
    await _pumpFrames(tester);
    expect(blackRook.liftHeight, 0);
    expect(blackRook.settle, 0);
  });

  testWidgets('a knight peaks midway through the jump and settles fully', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    final from = _squareRect(game, squareFromName('g1'));
    final to = _squareRect(game, squareFromName('f3'));
    final knight = game.spriteMap[game.board.tiles[squareFromName('g1')]]!;
    game.tapSquareAt(from.center);
    game.tapSquareAt(to.center);
    var peak = 0.0;
    var peakX = 0.0;
    var compression = 0.0;
    for (var i = 0; i < 40; i++) {
      game.update(.01);
      if (knight.liftHeight > peak) {
        peak = knight.liftHeight;
        peakX = knight.spriteX;
      }
      if (knight.settle > compression) compression = knight.settle;
    }
    expect(peakX, closeTo((from.left + to.left) / 2, game.tileSize * .1));
    expect(peak, greaterThan(.15));
    expect(compression, greaterThan(0));
    expect(knight.liftHeight, 0);
    expect(knight.settle, 0);
    expect(knight.isElevated, isFalse);
  });

  testWidgets('a hint stays visible while following it and can be dismissed', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    final tip = moveFromUci('e2e4');
    game.tipMove = tip;
    await _tapTile(tester, game, tip.from);
    expect(game.tipMove, tip);
    await game.showTip();
    expect(game.tipMove, isNull);
    expect(game.appModel.tipInProgress, isFalse);
    game.tipMove = tip;
    await _tapTile(tester, game, tip.to);
    expect(game.tipMove, isNull);
    expect(game.latestMove, tip);
  });

  testWidgets('a selected piece survives rotation and desktop resizing', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    final boardState = tester.state(_gameWidget);
    final move = moveFromUci('e2e4');
    await _tapTile(tester, game, move.from);
    for (final size in [
      const Size(844, 390),
      const Size(1280, 720),
      const Size(2560, 1080),
    ]) {
      tester.view.physicalSize = size;
      await tester.pump();
      await tester.pump(_frame);
      expect(tester.state(_gameWidget), same(boardState));
      expect(game.selectedPiece?.tile, move.from);
      final board = tester.getRect(_gameWidget);
      expect(
        board.right,
        lessThan(tester.getRect(find.byType(GameControls)).left),
      );
      expect(board.bottom, lessThan(size.height));
      expect(board.width, greaterThan(size.height > 400 ? 540 : 240));
      await tester.tap(find.byKey(const ValueKey('board-coordinates-button')));
      await tester.pump();
      expect(tester.getRect(_gameWidget), board);
      expect(tester.takeException(), isNull);
    }
    await _tapTile(tester, game, move.to);
    expect(game.latestMove, move);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    await tester.pump(_frame);
    expect(tester.state(_gameWidget), same(boardState));
    await _playMove(tester, game, 'c7c5');
    expect(game.latestMove, moveFromUci('c7c5'));
  });

  testWidgets('wide RTL match keeps the board accessible with large text', (
    tester,
  ) async {
    final game = await _mountBoard(
      tester,
      locale: const Locale('ar'),
      viewport: const Size(740, 360),
      textScaler: const TextScaler.linear(2),
    );
    final bounds = tester.getRect(_gameWidget);
    expect(
      bounds.left,
      greaterThan(tester.getRect(find.byType(GameControls)).right),
    );
    await _playMove(tester, game, 'e2e4');
    expect(game.latestMove, moveFromUci('e2e4'));
    expect(tester.getRect(_gameWidget), bounds);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en passant renders the victim on its own square until undo', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    for (final move in ['e2e4', 'a7a6', 'e4e5', 'd7d5']) {
      await _playMove(tester, game, move);
    }
    await _pumpFrames(tester);

    final victimTile = squareFromName('d5');
    final victim = game.board.tiles[victimTile]!;
    final movingPawn = game.board.tiles[squareFromName('e5')]!;
    await _playMove(tester, game, 'e5d6');

    expect(game.board.tiles[victimTile], isNull);
    expect(game.board.tiles[squareFromName('d6')], same(movingPawn));
    expect(game.appModel.moveMetaList.last.took, isTrue);
    expect(game.spriteMap[movingPawn]!.isMoving, isTrue);
    expect(_spriteRectsOn(game, victim, victimTile), hasLength(1));

    game.undoMove();
    await tester.pump(_frame);

    expect(game.board.tiles[victimTile], same(victim));
    expect(game.board.tiles[squareFromName('e5')], same(movingPawn));
    expect(_spriteRectsOn(game, victim, victimTile), hasLength(1));
  });

  testWidgets('contrast separates quiet moves and en passant captures', (
    tester,
  ) async {
    final game = await _mountBoard(tester);
    for (final move in ['e2e4', 'a7a6', 'e4e5', 'd7d5']) {
      await _playMove(tester, game, move);
    }
    final source = _squareRect(game, squareFromName('e5')).center / game.width;
    final board = tester.getRect(_gameWidget);
    await tester.tapAt(
      board.topLeft + Offset(source.dx * board.width, source.dy * board.height),
    );
    await tester.pump();

    expect(_cueWidthsAt(game, 'e6'), isEmpty);
    expect(_cueWidthsAt(game, 'd6'), isEmpty);
    await game.appModel.setHighContrastBoardCues(true);
    await tester.pump();

    final quietMark = _cueWidthsAt(game, 'e6');
    final captureMark = _cueWidthsAt(game, 'd6');
    expect(quietMark, hasLength(2));
    expect(captureMark, hasLength(2));
    expect(captureMark.first, greaterThan(quietMark.first));

    game.appModel.setShowHints(false);
    await tester.pump();
    expect(game.validMoves, contains(squareFromName('d6')));
    expect(_cueWidthsAt(game, 'd6'), isEmpty);
  });

  testWidgets('RTL check status follows the board with legal-move hints off', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      final game = await _mountBoard(
        tester,
        locale: const Locale('ar'),
        viewport: const Size(320, 820),
        textScaler: const TextScaler.linear(2),
        showHints: false,
      );
      final warning = find.text('الأسود في كش');
      expect(warning, findsNothing);

      for (final move in ['e2e4', 'd7d6', 'f1b5']) {
        await _playMove(tester, game, move);
      }
      // Announced at once, shown when the bishop has landed.
      expect(find.bySemanticsLabel('دور الأسود. الأسود في كش'), findsOneWidget);
      expect(warning, findsNothing);
      await _pumpFrames(tester);
      expect(warning, findsOneWidget);
      expect(Directionality.of(tester.element(warning)), TextDirection.rtl);
      expect(_cueWidthsAt(game, 'e8'), isEmpty);
      await game.appModel.setHighContrastBoardCues(true);
      await tester.pump();
      expect(_cueWidthsAt(game, 'e8'), hasLength(2));

      await _playMove(tester, game, 'c7c6');
      expect(warning, findsNothing);

      game.undoMove();
      await _pumpFrames(tester);
      expect(warning, findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  const reducedMotionSettings = {
    'Android': FakeAccessibilityFeatures(disableAnimations: true),
    'iOS': FakeAccessibilityFeatures(reduceMotion: true),
  };
  for (final setting in reducedMotionSettings.entries) {
    testWidgets('${setting.key} reduced motion snaps pieces without a fade', (
      tester,
    ) async {
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final game = await _mountBoard(tester);
      final pawn = game.board.tiles[squareFromName('e2')]!;
      final sprite = game.spriteMap[pawn]!;
      await _playMove(tester, game, 'e2e4');
      expect(sprite.isMoving, isTrue);

      tester.platformDispatcher.accessibilityFeaturesTestValue = setting.value;
      await tester.pump(_frame);

      expect(sprite.isMoving, isFalse);
      expect(sprite.spriteY, _squareRect(game, squareFromName('e4')).top);
      expect(sprite.isElevated, isFalse);

      final victimTile = squareFromName('d5');
      final victim = game.board.tiles[squareFromName('d7')]!;
      await _playMove(tester, game, 'd7d5');
      await _playMove(tester, game, 'e4d5');

      final destination = _squareRect(game, victimTile);
      expect(sprite.isMoving, isFalse);
      expect(sprite.spriteX, destination.left);
      expect(sprite.spriteY, destination.top);
      expect(_spriteRectsOn(game, victim, victimTile), isEmpty);
    });
  }
}

Future<ChessGame> _mountBoard(
  WidgetTester tester, {
  UiSoundPlayer? sounds,
  String? fen,
  Locale locale = const Locale('en'),
  Size viewport = const Size(430, 932),
  TextScaler textScaler = TextScaler.noScaling,
  bool showHints = true,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({
    'soundEnabled': sounds != null,
    'showHints': showHints,
  });
  await tester.runAsync(
    () => Flame.images.loadAll([
      for (final color in ['white', 'black'])
        for (final piece in ChessPieceType.values)
          if (piece != ChessPieceType.promotion)
            'pieces/classic/${piece.name}_$color.png',
    ]),
  );
  final model = AppModel(uiSoundPlayer: sounds);
  addTearDown(model.dispose);
  await model.initialization;
  await model.purchaseInitialization;
  model.setPlayerCount(2);

  late BuildContext matchContext;
  await tester.pumpWidget(
    ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: CupertinoApp(
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: child!,
        ),
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.delegate.supportedLocales,
        home: Builder(
          builder: (context) {
            matchContext = context;
            return const CupertinoPageScaffold(child: SizedBox.expand());
          },
        ),
      ),
    ),
  );
  if (fen == null) {
    model.newGame(matchContext, notify: false);
  } else {
    model.startFromPosition(matchContext, fen: fen, notify: false);
  }
  unawaited(
    Navigator.of(matchContext).push<void>(
      CupertinoPageRoute(builder: (_) => ChessView(appModel: model)),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  final game = model.game!;
  for (var frame = 0; frame < 10 && !game.isAttached; frame++) {
    await tester.pump(_frame);
  }
  expect(game.isAttached, isTrue);
  expect(_gameWidget, findsOneWidget);
  return game;
}

Future<void> _pumpFrames(WidgetTester tester, [int count = 20]) async {
  for (var frame = 0; frame < count; frame++) {
    await tester.pump(_frame);
  }
}

List<(String, int)> _recordHaptics(
  WidgetTester tester, {
  bool includeSelection = false,
}) {
  final hits = <(String, int)>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') {
      final type = call.arguments.toString().split('.').last;
      if (includeSelection || type != 'selectionClick') {
        hits.add((type, tester.binding.clock.now().millisecondsSinceEpoch));
      }
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return hits;
}

Future<void> _playMove(WidgetTester tester, ChessGame game, String uci) async {
  final move = moveFromUci(uci);
  final previousMoveCount = game.board.moveCount;
  for (final tile in [move.from, move.to]) {
    await _tapTile(tester, game, tile);
  }
  expect(game.board.moveCount, previousMoveCount + 1, reason: 'Playing $uci');
}

Future<ChessPieceSprite> _playToLanding(
  WidgetTester tester,
  ChessGame game,
  String uci,
) async {
  final sprite = game.spriteMap[game.board.tiles[moveFromUci(uci).from]]!;
  await _playMove(tester, game, uci);
  for (var frame = 0; sprite.isMoving && frame < 20; frame++) {
    await tester.pump(_frame);
  }
  expect(sprite.isMoving, isFalse);
  return sprite;
}

Future<void> _tapTile(WidgetTester tester, ChessGame game, int tile) async {
  final board = tester.getRect(_gameWidget);
  final center = _squareRect(game, tile).center / game.width;
  await tester.tapAt(
    board.topLeft + Offset(center.dx * board.width, center.dy * board.height),
  );
  await tester.pump(_frame);
}

Rect _squareRect(ChessGame game, int tile) => Rect.fromLTWH(
  getXFromTile(tile, game.tileSize, game.appModel),
  getYFromTile(tile, game.tileSize, game.appModel),
  game.tileSize,
  game.tileSize,
);

(Rect, Color)? _strokeAt(ChessGame game, int tile) {
  final canvas = TestRecordingCanvas();
  game.render(canvas);
  final square = _squareRect(game, tile);
  for (final recorded in canvas.invocations) {
    final call = recorded.invocation;
    if (call.memberName != #drawRRect) continue;
    final rect = (call.positionalArguments.first as RRect).outerRect;
    final paint = call.positionalArguments[1] as Paint;
    if (square.contains(rect.center) && paint.style == PaintingStyle.stroke) {
      return (rect, paint.color);
    }
  }
  return null;
}

List<double> _cueWidthsAt(ChessGame game, String square) {
  final canvas = TestRecordingCanvas();
  game.render(canvas);
  final tile = _squareRect(game, squareFromName(square));
  return canvas.invocations
      .where((recorded) => recorded.invocation.memberName == #drawPath)
      .map((recorded) {
        final path = recorded.invocation.positionalArguments.first as Path;
        return path.getBounds();
      })
      .where((bounds) => tile.contains(bounds.center))
      .map((bounds) => bounds.width)
      .toList();
}

Set<Symbol> _kingEffects(ChessGame game, String square) {
  final canvas = TestRecordingCanvas();
  game.render(canvas);
  final tile = _squareRect(game, squareFromName(square));
  final effects = <Symbol>{};
  for (final recorded in canvas.invocations) {
    final call = recorded.invocation;
    final args = call.positionalArguments;
    // The non-capturing check lines have no moving victim to rotate.
    if ((call.memberName == #drawArc &&
            tile.contains((args.first as Rect).center)) ||
        (call.memberName == #drawCircle &&
            tile.contains(args.first as Offset)) ||
        (call.memberName == #rotate && args.first != 0)) {
      effects.add(call.memberName);
    }
  }
  return effects;
}

Iterable<Rect> _spriteRectsOn(
  ChessGame game,
  ChessPiece piece,
  int tile,
) sync* {
  final canvas = TestRecordingCanvas();
  game.render(canvas);
  final image = game.spriteMap[piece]!.sprite!.image;
  final square = _squareRect(game, tile);
  for (final recorded in canvas.invocations) {
    final call = recorded.invocation;
    if (call.memberName != #drawImageRect ||
        !identical(call.positionalArguments.first, image)) {
      continue;
    }
    final rect = call.positionalArguments[2] as Rect;
    if (square.contains(rect.center)) yield rect;
  }
}

class _RecordingSoundPlayer implements UiSoundPlayer {
  final played = <UiSound>[];

  @override
  void play(UiSound sound) => played.add(sound);

  @override
  void preload() {}

  @override
  void stop() {}

  @override
  Future<void> dispose() async {}
}
