import 'package:chess_room/features/game_review/review_position.dart';
import 'package:chess_room/features/game_review/turning_point_page.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/app_page.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/menu_button.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

class GameReviewPage extends StatefulWidget {
  final MoveReviewRecord? record;
  final List<MoveReviewRecord> records;
  final String pieceTheme;
  final List<String> moves;
  final String initialFen;
  final String? pgn;
  final Player? reviewPlayer;

  const GameReviewPage({
    super.key,
    this.record,
    this.records = const [],
    this.pieceTheme = 'Classic',
    this.moves = const [],
    this.initialFen = standardStartingFen,
    this.pgn,
    this.reviewPlayer,
  }) : assert(record != null || records.length > 0);

  @override
  State<GameReviewPage> createState() => _GameReviewPageState();
}

class _GameReviewPageState extends State<GameReviewPage> {
  bool _showBestMove = true;
  int _recordIndex = 0;
  late final _turningPoint = _findTurningPoint();

  List<MoveReviewRecord> get _records =>
      widget.records.isNotEmpty ? widget.records : [widget.record!];

  MoveReviewRecord get _record => _records[_recordIndex];

  (MoveReviewRecord, String)? _findTurningPoint() {
    final candidates = _records.toList();
    while (candidates.isNotEmpty) {
      final record = MoveReviewRecord.biggestMistake(
        candidates,
        player: widget.reviewPlayer,
      );
      if (record == null) return null;
      candidates.remove(record);
      final position = positionBeforeReviewMove(
        record,
        moves: widget.moves,
        initialFen: widget.initialFen,
        pgn: widget.pgn,
      );
      final fen = chessPositionToFen(position.board, position.activePlayer);
      if (_canPlay(position, record.playedMove)) {
        // Older reviews considered only material and positional scores, so a
        // move that already delivered mate could have been marked a mistake.
        final updated = MoveReviewRecord.analyze(
          board: position.board,
          playedMove: record.playedMove,
          player: position.activePlayer,
          moveIndex: record.moveIndex,
        );
        if (updated.evaluationLoss > 0) return (updated, fen);
      } else if (_canPlay(position, record.bestMove)) {
        return (record, fen);
      }
    }
    return null;
  }

  bool _canPlay(ChessPosition position, Move move) {
    final board = position.board;
    if (move.from < 0 || move.from >= board.tiles.length) return false;
    final piece = board.tiles[move.from];
    if (piece == null || piece.player != position.activePlayer) return false;
    final promotes =
        piece.type == ChessPieceType.pawn &&
        (move.to ~/ 8 == 0 || move.to ~/ 8 == 7);
    final validPromotion = switch (move.promotionType) {
      ChessPieceType.queen ||
      ChessPieceType.rook ||
      ChessPieceType.bishop ||
      ChessPieceType.knight => promotes,
      ChessPieceType.promotion => !promotes,
      _ => false,
    };
    return validPromotion && movesForPiece(piece, board).contains(move.to);
  }

  void _openTurningPoint(String fen, MoveReviewRecord record) {
    Navigator.of(context).push<void>(
      CupertinoPageRoute(
        builder: (_) => TurningPointPage(
          record: record,
          createPosition: () => chessPositionFromFen(fen),
          pieceTheme: widget.pieceTheme,
        ),
      ),
    );
  }

  void _showRecord(int index) {
    final nextIndex = index.clamp(0, _records.length - 1);
    if (nextIndex != _recordIndex || !_showBestMove) {
      playUiSound(context, sound: UiSound.selection);
    }
    HapticFeedback.selectionClick();
    setState(() {
      _recordIndex = nextIndex;
      _showBestMove = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final record = _record;
    final position = chessPositionFromFen(record.positionBeforeFen);
    final displayedMove = _showBestMove ? record.bestMove : record.playedMove;
    final accent = _showBestMove ? AppColors.success : AppColors.error;
    final lossColor = _lossColor(record.evaluationLoss);
    final turningPoint = _turningPoint;

    return AppPage(
      title: strings.Full_Game_Review,
      child: AppContent(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (turningPoint != null) ...[
                MenuButton(
                  key: const ValueKey('review-retry-turning-point'),
                  label: strings.Retry_Turning_Point,
                  onTap: () =>
                      _openTurningPoint(turningPoint.$2, turningPoint.$1),
                  icon: CupertinoIcons.arrow_counterclockwise,
                  width: double.infinity,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              GameCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          strings.Review_Move_Title(
                            _recordIndex + 1,
                            _records.length,
                            _classification(strings, record.evaluationLoss),
                          ),
                          style: AppTypography.cardTitle.copyWith(
                            color: lossColor,
                          ),
                        ),
                        StatusPill(
                          label: strings.Pawns_Lost(
                            record.pawnsLost.toStringAsFixed(1),
                          ),
                          color: lossColor,
                          dense: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _explanation(strings, record.evaluationLoss),
                      style: AppTypography.bodyMuted,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceDeep,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.dividerSoft),
                  ),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final showBest in [false, true])
                        Semantics(
                          selected: _showBestMove == showBest,
                          child: CupertinoButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            minimumSize: const Size(88, 40),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            color: _showBestMove == showBest
                                ? AppColors.accent
                                : CupertinoColors.transparent,
                            onPressed: () {
                              if (_showBestMove != showBest) {
                                playUiSound(context, sound: UiSound.selection);
                              }
                              HapticFeedback.selectionClick();
                              setState(() => _showBestMove = showBest);
                            },
                            child: Text(
                              showBest
                                  ? strings.Best_Move
                                  : strings.Played_Move,
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _showBestMove == showBest
                                    ? AppColors.onAccent
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              PositionBoard(
                key: ValueKey(
                  _showBestMove ? 'review-best-board' : 'review-played-board',
                ),
                board: position.board,
                pieceTheme: widget.pieceTheme,
                flipped: record.player == Player.player2,
                highlightedTiles: {displayedMove.from, displayedMove.to},
                highlightColor: accent.withValues(alpha: 0.62),
              ),
              const SizedBox(height: 12),
              GameCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Column(
                  children: [
                    _MoveComparisonRow(
                      label: strings.Played_Move,
                      move: readableMove(record.playedMove),
                      color: AppColors.error,
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: GameDivider(indent: 0),
                    ),
                    _MoveComparisonRow(
                      label: strings.Best_Move,
                      move: readableMove(record.bestMove),
                      color: AppColors.success,
                    ),
                  ],
                ),
              ),
              if (_records.length > 1) ...[
                const SizedBox(height: 12),
                _ReviewTimeline(
                  records: _records,
                  selectedIndex: _recordIndex,
                  onSelected: _showRecord,
                ),
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    CupertinoButton(
                      key: const ValueKey('review-previous-move'),
                      onPressed: _recordIndex > 0
                          ? () => _showRecord(_recordIndex - 1)
                          : null,
                      child: Text(strings.Previous),
                    ),
                    CupertinoButton(
                      key: const ValueKey('review-next-move'),
                      onPressed: _recordIndex < _records.length - 1
                          ? () => _showRecord(_recordIndex + 1)
                          : null,
                      child: Text(strings.Next),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewTimeline extends StatelessWidget {
  final List<MoveReviewRecord> records;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const _ReviewTimeline({
    required this.records,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final extent = (MediaQuery.textScalerOf(context).scale(16) + 24).clamp(
      kMinTouchTarget,
      120.0,
    );
    return SizedBox(
      height: extent + AppSpacing.sm,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: records.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final loss = records[index].evaluationLoss;
          final selected = index == selectedIndex;
          return Semantics(
            label:
                '${strings.Move_Of(index + 1, records.length)}. '
                '${_classification(strings, loss)}',
            selected: selected,
            child: CupertinoButton(
              key: ValueKey('review-timeline-$index'),
              padding: EdgeInsets.zero,
              onPressed: () => onSelected(index),
              child: Container(
                width: extent,
                height: extent,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.accent
                      : _lossColor(loss).withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: selected
                      ? Border.all(color: AppColors.accentBright, width: 1.5)
                      : null,
                ),
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    color: AppColors.onAccent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

String _classification(S strings, int loss) {
  if (loss >= 300) return strings.Blunder;
  if (loss >= 100) return strings.Mistake;
  if (loss >= 50) return strings.Inaccuracy;
  return strings.Good_Move;
}

String _explanation(S strings, int loss) {
  if (loss >= 300) return strings.Blunder_Explanation;
  if (loss >= 100) return strings.Mistake_Explanation;
  if (loss >= 50) return strings.Inaccuracy_Explanation;
  return strings.Good_Move_Explanation;
}

Color _lossColor(int loss) {
  if (loss >= 300) return AppColors.error;
  if (loss >= 100) return AppColors.warning;
  if (loss >= 50) return AppColors.accentBright;
  return AppColors.success;
}

class _MoveComparisonRow extends StatelessWidget {
  final String label;
  final String move;
  final Color color;

  const _MoveComparisonRow({
    required this.label,
    required this.move,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.xs,
        children: [
          Text(label, style: AppTypography.bodyMuted),
          Text(
            move,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
