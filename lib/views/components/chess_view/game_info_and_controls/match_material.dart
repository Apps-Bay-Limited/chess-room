import 'dart:math' as math;

import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/chess_piece_labels.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:intl/intl.dart' show NumberFormat;

class MatchMaterial {
  final Map<ChessPieceType, int> _whiteCaptures;
  final Map<ChessPieceType, int> _blackCaptures;
  final int _whiteLead;

  MatchMaterial.fromBoard(ChessBoard board)
    : _whiteCaptures = {},
      _blackCaptures = {},
      _whiteLead = _points(board.player1Pieces) - _points(board.player2Pieces) {
    for (final turn in board.moveStack) {
      if (turn.castled) continue;
      final victim = turn.enPassant ? turn.enPassantPiece : turn.takenPiece;
      if (victim == null) continue;
      final captures = victim.player == Player.player1
          ? _blackCaptures
          : _whiteCaptures;
      captures.update(victim.type, (count) => count + 1, ifAbsent: () => 1);
    }
  }

  int capturedCount(Player player, ChessPieceType type) =>
      (player == Player.player1 ? _whiteCaptures : _blackCaptures)[type] ?? 0;

  int leadFor(Player player) =>
      math.max(0, player == Player.player1 ? _whiteLead : -_whiteLead);

  bool hasDetailsFor(Player player) =>
      leadFor(player) > 0 ||
      (player == Player.player1 ? _whiteCaptures : _blackCaptures).isNotEmpty;

  // Use standard whole-point material for the HUD.
  static int _points(Iterable<ChessPiece> pieces) => pieces.fold(
    0,
    (total, piece) =>
        total +
        switch (piece.type) {
          ChessPieceType.pawn || ChessPieceType.promotion => 1,
          ChessPieceType.knight || ChessPieceType.bishop => 3,
          ChessPieceType.rook => 5,
          ChessPieceType.queen => 9,
          ChessPieceType.king => 0,
        },
  );
}

class CapturedMaterial extends StatelessWidget {
  static const lineHeight = 19.0;

  final MatchMaterial material;
  final Player player;
  final String pieceTheme;

  const CapturedMaterial({
    super.key,
    required this.material,
    required this.player,
    required this.pieceTheme,
  });

  static const _pieceOrder = [
    ChessPieceType.queen,
    ChessPieceType.rook,
    ChessPieceType.bishop,
    ChessPieceType.knight,
    ChessPieceType.pawn,
  ];

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final numbers = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    );
    final imageWidth = (lineHeight * MediaQuery.devicePixelRatioOf(context))
        .ceil();
    final capturedSide = oppositePlayer(player);
    final capturedColor = capturedSide == Player.player1 ? 'white' : 'black';
    final captured = [
      for (final type in _pieceOrder)
        if (material.capturedCount(player, type) > 0)
          (type, material.capturedCount(player, type)),
    ];
    final side = player == Player.player1
        ? strings.Clock_White
        : strings.Clock_Black;
    final lead = material.leadFor(player);
    final description = [
      captured.isEmpty ? side : strings.Captured_By_Player(side),
      for (final (type, count) in captured)
        [
          if (count > 1) '${numbers.format(count)} ×',
          chessPieceLabel(strings, type, capturedSide),
        ].join(' '),
      if (lead > 0) strings.Material_Advantage(lead),
    ].join(', ');

    return Semantics(
      container: true,
      label: description,
      excludeSemantics: true,
      child: Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (type, count) in captured)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: lineHeight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: capturedSide == Player.player1
                          ? AppColors.surfaceDeep
                          : const Color(0xff857B6D),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(1.5),
                      child: Image.asset(
                        'assets/images/pieces/${formatPieceTheme(pieceTheme)}/'
                        '${type.name}_$capturedColor.png',
                        cacheWidth: imageWidth,
                      ),
                    ),
                  ),
                ),
                if (count > 1)
                  Text(
                    '×${numbers.format(count)}',
                    textDirection: TextDirection.ltr,
                    style: AppTypography.caption.copyWith(fontSize: 10),
                  ),
              ],
            ),
          if (lead > 0)
            Text(
              '+${numbers.format(lead)}',
              textDirection: TextDirection.ltr,
              style: AppTypography.caption.copyWith(
                color: AppColors.accentBright,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }
}
