import 'package:chess_room/features/game_review/turning_point_page.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'a legal attempt reveals the comparison and Retry restores the board',
    (tester) async {
      const fen = 'q6k/8/8/8/8/8/7K/Q7 w - - 0 1';
      await _mount(
        tester,
        () => chessPositionFromFen(fen),
        played: 'a1a2',
        suggested: 'a1a8',
      );

      expect(find.text(S.current.Turning_Point_Prompt), findsOneWidget);
      expect(
        find.byKey(const ValueKey('turning-point-suggested')),
        findsNothing,
      );
      await _tapSquare(tester, 'a1');
      await _tapSquare(tester, 'b3');
      expect(
        find.byKey(const ValueKey('turning-point-suggested')),
        findsNothing,
      );

      await _tapSquare(tester, 'a2');
      expect(find.text(S.current.Turning_Point_Compare), findsOneWidget);
      expect(find.text('Qa2'), findsOneWidget);
      expect(find.text('Qxa8+'), findsOneWidget);
      expect(_piece(tester, 'a2')?.player, Player.player1);

      await tester.tap(find.byKey(const ValueKey('turning-point-suggested')));
      await tester.pumpAndSettle();
      expect(_piece(tester, 'a2'), isNull);
      expect(_piece(tester, 'a8')?.player, Player.player1);

      await tester.tap(find.byKey(const ValueKey('turning-point-attempt')));
      await tester.pumpAndSettle();
      expect(_piece(tester, 'a8')?.player, Player.player2);
      expect(_piece(tester, 'a2')?.player, Player.player1);

      await tester.tap(find.byKey(const ValueKey('turning-point-retry')));
      await tester.pumpAndSettle();
      expect(_piece(tester, 'a1')?.player, Player.player1);
      expect(_piece(tester, 'a8')?.player, Player.player2);
      expect(
        find.byKey(const ValueKey('turning-point-suggested')),
        findsNothing,
      );
    },
  );

  testWidgets('the supplied position retains en passant across retry', (
    tester,
  ) async {
    ChessPosition createPosition() {
      final position = chessPositionFromFen(
        '4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1',
      );
      push(moveFromUci('d7d5'), position.board);
      return ChessPosition(position.board, Player.player1);
    }

    await _mount(tester, createPosition, played: 'e5e6', suggested: 'e5d6');
    await _tapSquare(tester, 'e5');
    await _tapSquare(tester, 'd6');

    expect(_piece(tester, 'd5'), isNull);
    expect(_piece(tester, 'd6')?.player, Player.player1);
    expect(find.text(S.current.Turning_Point_Found), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('turning-point-retry')));
    await tester.pumpAndSettle();
    expect(_piece(tester, 'd5')?.player, Player.player2);
    await _tapSquare(tester, 'e5');
    await _tapSquare(tester, 'd6');
    expect(_piece(tester, 'd5'), isNull);
  });

  testWidgets(
    'castling accepts the king destination and reveals castling SAN',
    (tester) async {
      ChessPosition createPosition() {
        final board = ChessBoard();
        for (final move in ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1e2', 'g8f6']) {
          push(moveFromUci(move), board);
        }
        return ChessPosition(board, Player.player1);
      }

      await _mount(tester, createPosition, played: 'e1f1', suggested: 'e1h1');
      await _tapSquare(tester, 'e1');
      await _tapSquare(tester, 'g1');

      expect(_piece(tester, 'g1')?.type, ChessPieceType.king);
      expect(_piece(tester, 'f1')?.type, ChessPieceType.rook);
      expect(find.text('O-O'), findsNWidgets(2));
    },
  );

  testWidgets(
    'an underpromotion is distinct from the suggested queen promotion',
    (tester) async {
      await _mount(
        tester,
        () => chessPositionFromFen('7k/P7/8/8/8/8/8/7K w - - 0 1'),
        played: 'a7a8r',
        suggested: 'a7a8q',
      );
      await _tapSquare(tester, 'a7');
      await _tapSquare(tester, 'a8');
      expect(
        find.byKey(const ValueKey('turning-point-suggested')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey('turning-point-promote-knight')),
      );
      await tester.pumpAndSettle();
      expect(_piece(tester, 'a8')?.type, ChessPieceType.knight);
      expect(find.text('a8=N'), findsOneWidget);
      expect(find.text('a8=Q+'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('turning-point-suggested')));
      await tester.pumpAndSettle();
      expect(_piece(tester, 'a8')?.type, ChessPieceType.queen);
    },
  );
}

Future<void> _mount(
  WidgetTester tester,
  ChessPosition Function() createPosition, {
  required String played,
  required String suggested,
}) async {
  tester.view.physicalSize = const Size(390, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final original = createPosition();
  await tester.pumpWidget(
    CupertinoApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.delegate.supportedLocales,
      home: TurningPointPage(
        record: MoveReviewRecord(
          moveIndex: original.board.moveCount,
          player: original.activePlayer,
          playedMove: moveFromUci(played),
          bestMove: moveFromUci(suggested),
          evaluationLoss: 300,
          positionBeforeFen: chessPositionToFen(
            original.board,
            original.activePlayer,
          ),
        ),
        createPosition: createPosition,
        pieceTheme: 'Classic',
      ),
    ),
  );
}

Future<void> _tapSquare(WidgetTester tester, String square) async {
  await tester.tap(
    find.byKey(ValueKey('position-tile-${squareFromName(square)}')),
  );
  await tester.pumpAndSettle();
}

ChessPiece? _piece(WidgetTester tester, String square) => tester
    .widget<PositionBoard>(find.byType(PositionBoard))
    .board
    .tiles[squareFromName(square)];
