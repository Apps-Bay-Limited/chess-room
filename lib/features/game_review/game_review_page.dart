import 'dart:async';

import 'package:chess_room/features/game_review/review_position.dart';
import 'package:chess_room/features/game_review/turning_point_page.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/board_move_targets.dart';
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
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:chess_room/views/components/shared/position_board_layout.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class GameReviewPage extends StatefulWidget {
  final MoveReviewRecord? record;
  final List<MoveReviewRecord> records;
  final String pieceTheme;
  final List<String> moves;
  final String initialFen;
  final String? pgn;
  final Player? reviewPlayer;
  final bool enableDeepAnalysis;

  const GameReviewPage({
    super.key,
    this.record,
    this.records = const [],
    this.pieceTheme = 'Classic',
    this.moves = const [],
    this.initialFen = standardStartingFen,
    this.pgn,
    this.reviewPlayer,
    this.enableDeepAnalysis = false,
  }) : assert(record != null || records.length > 0);

  @override
  State<GameReviewPage> createState() => _GameReviewPageState();
}

class _GameReviewPageState extends State<GameReviewPage> {
  bool _showBestMove = true;
  int _recordIndex = 0;
  late List<MoveReviewRecord> _records;
  late ChessPosition _position;
  (MoveReviewRecord, String)? _turningPoint;
  bool _analyzingDeep = false;

  @override
  void initState() {
    super.initState();
    _records = widget.records.isNotEmpty
        ? List<MoveReviewRecord>.of(widget.records)
        : [widget.record!];
    _position = _positionBefore(_record);
    _turningPoint = _findTurningPoint(_records);
    if (widget.enableDeepAnalysis && _records.length > 1) {
      unawaited(_runDeepAnalysis());
    }
  }

  Future<void> _runDeepAnalysis() async {
    setState(() => _analyzingDeep = true);
    try {
      final encoded = _records.map((r) => r.toJson()).toList(growable: false);
      final refinedRaw = await compute(analyzeGameReviewRecords, encoded);
      if (!mounted) return;
      final refined = refinedRaw
          .map(MoveReviewRecord.fromJson)
          .toList(growable: false);
      setState(() {
        _records = refined;
        _turningPoint = _findTurningPoint(refined);
        _analyzingDeep = false;
      });
    } catch (_) {
      if (mounted) setState(() => _analyzingDeep = false);
    }
  }

  MoveReviewRecord get _record => _records[_recordIndex];

  /// The position a move was made in. It knows the moves that led to it where
  /// they are recorded, so the board can play on from one to the next.
  ChessPosition _positionBefore(MoveReviewRecord record) =>
      positionBeforeReviewMove(
        record,
        moves: widget.moves,
        initialFen: widget.initialFen,
        pgn: widget.pgn,
      );

  (MoveReviewRecord, String)? _findTurningPoint(
    List<MoveReviewRecord> source,
  ) {
    final candidates = source.toList();
    while (candidates.isNotEmpty) {
      final record = MoveReviewRecord.biggestMistake(
        candidates,
        player: widget.reviewPlayer,
      );
      if (record == null) return null;
      candidates.remove(record);
      final position = _positionBefore(record);
      final fen = chessPositionToFen(position.board, position.activePlayer);
      if (_canPlay(position, record.playedMove)) {
        if (MoveReviewRecord.isImmediateMate(
          position.board,
          record.playedMove,
          position.activePlayer,
        )) {
          continue;
        }
        if (record.evaluationLoss > 0) return (record, fen);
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
      if (nextIndex != _recordIndex) {
        _recordIndex = nextIndex;
        _position = _positionBefore(_record);
      }
      _showBestMove = true;
    });
  }

  void _showMove({required bool best}) {
    if (_showBestMove != best) {
      playUiSound(context, sound: UiSound.selection);
    }
    HapticFeedback.selectionClick();
    setState(() => _showBestMove = best);
  }

  /// A castling king is shown on the square it goes to, not on its rook's.
  Move _asShown(Move move, String? san) => san == null
      ? move
      : BoardMoveTargets.displaySuggestion(move, _position.board);

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final record = _record;
    final board = _position.board;
    final player = _position.activePlayer;
    final playedSan = sanForMove(board, record.playedMove, player);
    final bestSan = sanForMove(board, record.bestMove, player);
    final playedMove = _asShown(record.playedMove, playedSan);
    final bestMove = _asShown(record.bestMove, bestSan);
    final displayedMove = _showBestMove ? bestMove : playedMove;
    final accent = _showBestMove ? AppColors.success : AppColors.error;
    final lossColor = _lossColor(record.evaluationLoss);
    final turningPoint = _turningPoint;
    final whiteAccuracy = MoveReviewRecord.accuracyPercent(
      _records,
      player: Player.player1,
    );
    final blackAccuracy = MoveReviewRecord.accuracyPercent(
      _records,
      player: Player.player2,
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (_recordIndex > 0) _showRecord(_recordIndex - 1);
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (_recordIndex < _records.length - 1) _showRecord(_recordIndex + 1);
        },
      },
      child: Focus(
        autofocus: true,
        child: AppPage(
          title: strings.Full_Game_Review,
          child: PositionBoardLayout(
            spacing: 10,
            // The texts differ in length from move to move. Below the board
            // and the controls they cannot push either of them around.
            beforeBoard: const [],
            board: PositionBoard(
              key: const ValueKey('review-board'),
              board: board,
              pieceTheme: widget.pieceTheme,
              flipped: record.player == Player.player2,
              suggestion: _showBestMove && bestSan != null ? bestMove : null,
              highlightedTiles: {displayedMove.from, displayedMove.to},
              highlightColor: accent.withValues(alpha: 0.62),
              animateMoves: true,
            ),
            afterBoard: [
              const SizedBox(height: 10),
              Row(
                children: [
                  if (_records.length > 1)
                    _StepButton(
                      key: const ValueKey('review-previous-move'),
                      label: strings.Previous_Move,
                      forward: false,
                      onPressed: _recordIndex > 0
                          ? () => _showRecord(_recordIndex - 1)
                          : null,
                    ),
                  Expanded(
                    child: Center(
                      child: _MoveToggle(
                        showBestMove: _showBestMove,
                        onChanged: (best) => _showMove(best: best),
                      ),
                    ),
                  ),
                  if (_records.length > 1)
                    _StepButton(
                      key: const ValueKey('review-next-move'),
                      label: strings.Next_Move,
                      forward: true,
                      onPressed: _recordIndex < _records.length - 1
                          ? () => _showRecord(_recordIndex + 1)
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (_records.length > 1) ...[
                _ReviewTimeline(
                  records: _records,
                  selectedIndex: _recordIndex,
                  onSelected: _showRecord,
                ),
                const SizedBox(height: 10),
              ],
              GameCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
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
                              fontSize: 15,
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
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _explanation(strings, record.evaluationLoss),
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: GameDivider(indent: 0),
                    ),
                    _MoveComparisonRow(
                      label: strings.Played_Move,
                      san: playedSan,
                      coordinates: readableMove(playedMove),
                      color: AppColors.error,
                    ),
                    const SizedBox(height: 6),
                    _MoveComparisonRow(
                      label: strings.Best_Move,
                      san: bestSan,
                      coordinates: readableMove(bestMove),
                      color: AppColors.success,
                    ),
                  ],
                ),
              ),
              if ((_records.length > 1 &&
                      (whiteAccuracy != null || blackAccuracy != null)) ||
                  turningPoint != null) ...[
                const SizedBox(height: 10),
                _ReviewOverviewCard(
                  whiteAccuracy: _records.length > 1 ? whiteAccuracy : null,
                  blackAccuracy: _records.length > 1 ? blackAccuracy : null,
                  records: _records,
                  selectedIndex: _recordIndex,
                  onSelectMove: _showRecord,
                  analyzing: _analyzingDeep,
                  onRetryTurningPoint: turningPoint == null
                      ? null
                      : () => _openTurningPoint(
                          turningPoint.$2,
                          turningPoint.$1,
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final String label;
  final bool forward;
  final VoidCallback? onPressed;

  const _StepButton({
    super.key,
    required this.label,
    required this.forward,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final pointsRight =
        forward == (Directionality.of(context) == TextDirection.ltr);
    return Semantics(
      label: label,
      button: true,
      enabled: enabled,
      child: TactilePress(
        enabled: enabled,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: const Size.square(kMinTouchTarget),
          onPressed: onPressed,
          child: Icon(
            pointsRight
                ? CupertinoIcons.chevron_right
                : CupertinoIcons.chevron_left,
            size: 24,
            color: enabled ? AppColors.accentBright : AppColors.disabled,
          ),
        ),
      ),
    );
  }
}

/// Chooses which of the two moves the board marks.
class _MoveToggle extends StatelessWidget {
  final bool showBestMove;
  final ValueChanged<bool> onChanged;

  const _MoveToggle({required this.showBestMove, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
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
          for (final best in [false, true])
            Semantics(
              selected: showBestMove == best,
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                minimumSize: const Size(88, 36),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                color: showBestMove == best
                    ? AppColors.accent
                    : CupertinoColors.transparent,
                onPressed: () => onChanged(best),
                child: Text(
                  best ? strings.Best_Move : strings.Played_Move,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: showBestMove == best
                        ? AppColors.onAccent
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReviewOverviewCard extends StatelessWidget {
  final int? whiteAccuracy;
  final int? blackAccuracy;
  final List<MoveReviewRecord> records;
  final int selectedIndex;
  final ValueChanged<int> onSelectMove;
  final bool analyzing;
  final VoidCallback? onRetryTurningPoint;

  const _ReviewOverviewCard({
    required this.whiteAccuracy,
    required this.blackAccuracy,
    required this.records,
    required this.selectedIndex,
    required this.onSelectMove,
    required this.analyzing,
    required this.onRetryTurningPoint,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final hasAccuracy = whiteAccuracy != null || blackAccuracy != null;
    var blunders = 0;
    var mistakes = 0;
    var inaccuracies = 0;
    for (final record in records) {
      if (record.evaluationLoss >= 300) {
        blunders++;
      } else if (record.evaluationLoss >= 100) {
        mistakes++;
      } else if (record.evaluationLoss >= 50) {
        inaccuracies++;
      }
    }

    return GameCard(
      key: hasAccuracy ? const ValueKey('review-accuracy-card') : null,
      padding: EdgeInsets.fromLTRB(
        12,
        hasAccuracy ? 10 : 4,
        12,
        onRetryTurningPoint != null ? 4 : 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasAccuracy) ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  strings.Accuracy,
                  style: AppTypography.cardTitle.copyWith(fontSize: 15),
                ),
                if (analyzing)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CupertinoActivityIndicator(radius: 6),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          strings.Analyzing_Game,
                          style: AppTypography.caption,
                        ),
                      ),
                    ],
                  )
                else if (blunders > 0 || mistakes > 0 || inaccuracies > 0)
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      if (inaccuracies > 0)
                        StatusPill(
                          label: '$inaccuracies ${strings.Inaccuracy}',
                          color: AppColors.accentBright,
                          dense: true,
                        ),
                      if (mistakes > 0)
                        StatusPill(
                          label: '$mistakes ${strings.Mistake}',
                          color: AppColors.warning,
                          dense: true,
                        ),
                      if (blunders > 0)
                        StatusPill(
                          label: '$blunders ${strings.Blunder}',
                          color: AppColors.error,
                          dense: true,
                        ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final metrics = [
                  if (whiteAccuracy != null)
                    _AccuracyMetric(
                      label: strings.Clock_White,
                      percent: whiteAccuracy!,
                      dotColor: AppColors.textPrimary,
                    ),
                  if (blackAccuracy != null)
                    _AccuracyMetric(
                      label: strings.Clock_Black,
                      percent: blackAccuracy!,
                      dotColor: AppColors.surfaceDeep,
                    ),
                ];
                if (constraints.maxWidth <
                    MediaQuery.textScalerOf(context).scale(250)) {
                  return Column(spacing: AppSpacing.sm, children: metrics);
                }
                return Row(
                  spacing: AppSpacing.sm,
                  children: [
                    for (final metric in metrics) Expanded(child: metric),
                  ],
                );
              },
            ),
            if (records.length > 1) ...[
              const SizedBox(height: 8),
              _ReviewQualitySparkline(
                records: records,
                selectedIndex: selectedIndex,
                onSelectMove: onSelectMove,
              ),
            ],
          ],
          if (hasAccuracy && onRetryTurningPoint != null) ...[
            const SizedBox(height: 8),
            const GameDivider(indent: 0),
          ],
          if (onRetryTurningPoint != null)
            TactilePress(
              child: CupertinoButton(
                key: const ValueKey('review-retry-turning-point'),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                minimumSize: const Size(kMinTouchTarget, 40),
                onPressed: withUiSound(context, onRetryTurningPoint),
                child: Row(
                  children: [
                    const Icon(
                      CupertinoIcons.arrow_counterclockwise,
                      size: 16,
                      color: AppColors.accentBright,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        strings.Retry_Turning_Point,
                        style: AppTypography.cardTitle.copyWith(
                          fontSize: 14,
                          color: AppColors.accentBright,
                        ),
                      ),
                    ),
                    Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? CupertinoIcons.chevron_left
                          : CupertinoIcons.chevron_right,
                      size: 15,
                      color: AppColors.accent,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AccuracyMetric extends StatelessWidget {
  final String label;
  final int percent;
  final Color dotColor;

  const _AccuracyMetric({
    required this.label,
    required this.percent,
    required this.dotColor,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final barColor = percent >= 80
        ? AppColors.success
        : percent >= 60
        ? AppColors.accentBright
        : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceDeep,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.dividerSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.textSecondary, width: 0.8),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(label, style: AppTypography.caption)),
              Text(
                strings.Accuracy_Percent(percent),
                style: AppTypography.cardTitle.copyWith(
                  fontSize: 14,
                  color: barColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          GameProgressBar(progress: percent / 100, height: 3.5, color: barColor),
        ],
      ),
    );
  }
}

class _ReviewQualitySparkline extends StatelessWidget {
  final List<MoveReviewRecord> records;
  final int selectedIndex;
  final ValueChanged<int> onSelectMove;

  const _ReviewQualitySparkline({
    required this.records,
    required this.selectedIndex,
    required this.onSelectMove,
  });

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        key: const ValueKey('review-quality-sparkline'),
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.surfaceDeep,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: AppColors.dividerSoft),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var index = 0; index < records.length; index++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelectMove(index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: AnimatedContainer(
                        duration: AppDurations.fast,
                        height: _barHeight(records[index].evaluationLoss),
                        decoration: BoxDecoration(
                          color: _lossColor(records[index].evaluationLoss)
                              .withValues(
                                alpha: index == selectedIndex ? 1.0 : 0.62,
                              ),
                          borderRadius: BorderRadius.circular(2),
                          border: index == selectedIndex
                              ? Border.all(
                                  color: AppColors.textPrimary,
                                  width: 1,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  double _barHeight(int loss) {
    if (loss >= 300) return 18;
    if (loss >= 100) return 13;
    if (loss >= 50) return 9;
    return 5;
  }
}

class _ReviewTimeline extends StatefulWidget {
  final List<MoveReviewRecord> records;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const _ReviewTimeline({
    required this.records,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  State<_ReviewTimeline> createState() => _ReviewTimelineState();
}

class _ReviewTimelineState extends State<_ReviewTimeline> {
  static const _gap = 6.0;

  final _scrollController = ScrollController();

  @override
  void didUpdateWidget(_ReviewTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  double _extent(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(16) + 24).clamp(
        kMinTouchTarget,
        120.0,
      );

  void _revealSelected() {
    if (!mounted || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    final extent = _extent(context);
    final center = widget.selectedIndex * (extent + _gap) + extent / 2;
    final offset = (center - position.viewportDimension / 2).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (reduceMotionOf(context)) {
      _scrollController.jumpTo(offset);
    } else {
      _scrollController.animateTo(
        offset,
        duration: AppDurations.medium,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final records = widget.records;
    final extent = _extent(context);
    return SizedBox(
      height: extent,
      child: ListView.separated(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        itemCount: records.length,
        separatorBuilder: (_, _) => const SizedBox(width: _gap),
        itemBuilder: (context, index) {
          final loss = records[index].evaluationLoss;
          final selected = index == widget.selectedIndex;
          return Semantics(
            label:
                '${strings.Move_Of(index + 1, records.length)}. '
                '${_classification(strings, loss)}',
            selected: selected,
            child: CupertinoButton(
              key: ValueKey('review-timeline-$index'),
              padding: EdgeInsets.zero,
              onPressed: () => widget.onSelected(index),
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
  final String? san;
  final String coordinates;
  final Color color;

  const _MoveComparisonRow({
    required this.label,
    required this.san,
    required this.coordinates,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.xs,
        children: [
          Text(label, style: AppTypography.bodyMuted),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(
              spacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (san != null)
                  Text(
                    san!,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                Text(
                  coordinates,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: san != null ? 13 : 15,
                    fontWeight: san != null ? FontWeight.w500 : FontWeight.w700,
                    color: san != null ? AppColors.textSecondary : color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
