import 'package:chess_room/features/game_review/game_review_page.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/util/premium.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/premium/premium_paywall.dart';
import 'package:chess_room/views/components/premium/premium_scope.dart';
import 'package:flutter/cupertino.dart';

/// Opens the review screen after spending one of the day's free reviews, or
/// offers the upgrade when the free tier is out. Both the end-of-match button
/// and Game History go through here so one rule governs the limit.
Future<void> openGameReview(
  BuildContext context, {
  required List<MoveReviewRecord> records,
  required String pieceTheme,
  List<String> moves = const [],
  String initialFen = standardStartingFen,
  String? pgn,
  Player? reviewPlayer,
}) async {
  if (records.isEmpty) return;
  final reviewRecords = List<MoveReviewRecord>.unmodifiable(records);
  final reviewMoves = List<String>.unmodifiable(moves);

  final granted = await claimPremiumAllowance(
    context,
    PremiumDailyAllowance.gameReviews,
  );
  if (!context.mounted) return;

  if (!granted) {
    await showPremiumPaywall(context, feature: PremiumFeature.gameReview);
    return;
  }

  await Navigator.push(
    context,
    CupertinoPageRoute<void>(
      builder: (_) => GameReviewPage(
        records: reviewRecords,
        pieceTheme: pieceTheme,
        moves: reviewMoves,
        initialFen: initialFen,
        pgn: pgn,
        reviewPlayer: reviewPlayer ?? _humanPlayer(pgn),
        enableDeepAnalysis: true,
      ),
    ),
  );
}

Player? _humanPlayer(String? pgn) {
  if (pgn == null) return null;
  final whiteIsAi = RegExp(
    r'^\[White "Chess Room AI"\]\s*$',
    multiLine: true,
  ).hasMatch(pgn);
  final blackIsAi = RegExp(
    r'^\[Black "Chess Room AI"\]\s*$',
    multiLine: true,
  ).hasMatch(pgn);
  if (whiteIsAi == blackIsAi) return null;
  return whiteIsAi ? Player.player2 : Player.player1;
}
