import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/model/in_progress_game.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls/match_material.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls/timer_widget.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

void main() {
  test('en passant material follows restored moves, undo and redo', () {
    final board = _play(ChessBoard(), ['e2e4', 'a7a6', 'e4e5', 'd7d5', 'e5d6']);
    final saved = InProgressGame(
      playerCount: 2,
      aiDifficulty: 3,
      selectedSide: Player.player1,
      playerSide: Player.player1,
      timeLimit: 0,
      turn: Player.player2,
      whiteTimeMs: 0,
      blackTimeMs: 0,
      moves: board.moveStack.map(InProgressGame.copyStackMove).toList(),
      redoMoves: const [],
      reviews: const [],
    );
    final restored = InProgressGame.fromJson(saved.toJson()).restore().board;
    var material = MatchMaterial.fromBoard(restored);
    expect(material.capturedCount(Player.player1, ChessPieceType.pawn), 1);
    expect(material.leadFor(Player.player1), 1);
    expect(material.hasDetailsFor(Player.player2), isFalse);

    final capture = pop(restored);
    material = MatchMaterial.fromBoard(restored);
    expect(material.hasDetailsFor(Player.player1), isFalse);

    pushMSO(capture, restored);
    material = MatchMaterial.fromBoard(restored);
    expect(material.capturedCount(Player.player1, ChessPieceType.pawn), 1);
    expect(material.leadFor(Player.player1), 1);
  });

  test('castling counts neither the king nor the rook as a capture', () {
    final board = _play(ChessBoard(), [
      'e2e4',
      'e7e5',
      'g1f3',
      'b8c6',
      'f1e2',
      'g8f6',
      'e1h1',
    ]);
    expect(board.moveStack.last.castled, isTrue);
    final material = MatchMaterial.fromBoard(board);
    expect(material.hasDetailsFor(Player.player1), isFalse);
    expect(material.hasDetailsFor(Player.player2), isFalse);
  });

  test(
    'a promotion changes material and its capture uses the promoted type',
    () {
      final board = chessPositionFromFen(
        '1r5k/P7/8/8/8/8/8/7K w - - 0 1',
      ).board;
      push(moveFromUci('a7a8q'), board, promotionType: ChessPieceType.queen);

      var material = MatchMaterial.fromBoard(board);
      expect(material.leadFor(Player.player1), 4);
      expect(material.capturedCount(Player.player1, ChessPieceType.rook), 0);
      push(moveFromUci('b8a8'), board);

      material = MatchMaterial.fromBoard(board);
      expect(material.leadFor(Player.player2), 5);
      expect(material.capturedCount(Player.player2, ChessPieceType.queen), 1);
      expect(material.capturedCount(Player.player2, ChessPieceType.pawn), 0);
    },
  );

  testWidgets('material fits small RTL player cards at 2× text scale', (
    tester,
  ) async {
    final board = _play(
      chessPositionFromFen('k7/6bn/8/8/3r2n1/8/8/3Q3K w - - 0 1').board,
      ['d1d4', 'a8b8', 'd4g4', 'b8a8', 'g4g7', 'a8b8', 'g7h7'],
    );
    final material = MatchMaterial.fromBoard(board);
    final semantics = tester.ensureSemantics();
    try {
      for (final showTime in [true, false]) {
        await tester.pumpWidget(
          CupertinoApp(
            locale: const Locale('ar'),
            localizationsDelegates: const [
              S.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: S.delegate.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Builder(
              builder: (context) {
                final strings = S.of(context);
                return Center(
                  child: SizedBox(
                    width: 240,
                    child: Row(
                      children: [
                        TimerWidget(
                          timeLeft: const Duration(minutes: 5),
                          color: CupertinoColors.white,
                          label: strings.Clock_White,
                          showTime: showTime,
                          material: CapturedMaterial(
                            material: material,
                            player: Player.player1,
                            pieceTheme: 'Classic',
                          ),
                        ),
                        const SizedBox(width: 10),
                        TimerWidget(
                          timeLeft: const Duration(minutes: 5),
                          color: CupertinoColors.black,
                          label: strings.Clock_Black,
                          showTime: showTime,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final numbers = NumberFormat.decimalPattern('ar');
        expect(find.text('×${numbers.format(2)}'), findsOneWidget);
        expect(find.text('+${numbers.format(9)}'), findsOneWidget);
        expect(find.text('5:00'), showTime ? findsNWidgets(2) : findsNothing);
        expect(
          find.bySemanticsLabel(
            RegExp(
              RegExp.escape(
                S.current.Captured_By_Player(S.current.Clock_White),
              ),
            ),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
    } finally {
      semantics.dispose();
    }
  });
}

ChessBoard _play(ChessBoard board, List<String> moves) {
  for (final uci in moves) {
    push(moveFromUci(uci), board);
  }
  return board;
}
