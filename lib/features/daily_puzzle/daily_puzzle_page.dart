import 'dart:async';

import 'package:chess_room/features/daily_puzzle/daily_puzzle.dart';
import 'package:chess_room/features/daily_puzzle/daily_puzzle_progress.dart';
import 'package:chess_room/features/daily_puzzle/puzzle_labels.dart';
import 'package:chess_room/features/daily_puzzle/puzzle_session.dart';
import 'package:chess_room/features/puzzle_library/puzzle_library_page.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/in_app_reviewer_helper.dart';
import 'package:chess_room/util/practice_session_scope.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/app_page.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/menu_button.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

class DailyPuzzlePage extends StatefulWidget {
  final DailyPuzzle? puzzle;
  final DateTime? today;
  final DateTime Function()? now;
  final PuzzleProgressStore? progressStore;
  final String pieceTheme;

  const DailyPuzzlePage({
    super.key,
    this.puzzle,
    this.today,
    this.now,
    this.progressStore,
    this.pieceTheme = 'Classic',
  });

  @override
  State<DailyPuzzlePage> createState() => _DailyPuzzlePageState();
}

class _DailyPuzzlePageState extends State<DailyPuzzlePage>
    with WidgetsBindingObserver {
  late DateTime _today;
  late DailyPuzzle _puzzle;
  late final PuzzleProgressStore _progressStore;
  late PuzzleSession _session;
  int? _selectedTile;
  int _streak = 0;
  bool _wrongMove = false;
  bool _loading = true;
  bool _showHint = false;
  bool _progressFailed = false;
  bool _savingProgress = false;
  int _progressReadRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _progressStore =
        widget.progressStore ?? SharedPreferencesPuzzleProgressStore();
    _resetForDate(widget.today ?? _now);
    _loadProgress();
  }

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshDate();
  }

  bool _refreshDate() {
    if (widget.today != null) return false;
    final current = _now;
    if (current.year == _today.year &&
        current.month == _today.month &&
        current.day == _today.day) {
      return false;
    }
    setState(() => _resetForDate(current));
    _loadProgress();
    return true;
  }

  void _resetForDate(DateTime date) {
    _today = DateTime(date.year, date.month, date.day);
    _puzzle = widget.puzzle ?? puzzleForDate(_today);
    _session =
        PuzzleSession(fen: _puzzle.fen, solutionLine: _puzzle.solutionLine);
    _selectedTile = null;
    _streak = 0;
    _wrongMove = false;
    _loading = true;
    _showHint = false;
    _progressFailed = false;
    _savingProgress = false;
  }

  Future<void> _loadProgress() async {
    final session = _session;
    final revision = ++_progressReadRevision;
    setState(() => _loading = true);
    try {
      final progress = await _progressStore.load(_today);
      if (!mounted ||
          !identical(_session, session) ||
          revision != _progressReadRevision) {
        return;
      }
      setState(() {
        _streak = progress.streak;
        _loading = false;
        _progressFailed = false;
        if (progress.solvedToday) session.showCompletedLine();
      });
    } catch (_) {
      if (!mounted ||
          !identical(_session, session) ||
          revision != _progressReadRevision) {
        return;
      }
      setState(() {
        _loading = false;
        _progressFailed = true;
      });
    }
  }

  Future<void> _onTileTap(int tile) async {
    if (_refreshDate()) return;
    final session = _session;
    final today = _today;
    if (_loading || session.isComplete || session.awaitingReply) return;
    final piece = session.position.board.tiles[tile];
    if (piece?.player == session.player) {
      setState(() {
        _selectedTile = _selectedTile == tile ? null : tile;
        _wrongMove = false;
      });
      return;
    }
    final selected = _selectedTile;
    if (selected == null) return;
    final correct = session.tryMove(selected, tile);
    if (correct) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
    setState(() {
      _selectedTile = null;
      _wrongMove = !correct;
      _showHint = false;
    });
    if (!correct) return;
    if (session.awaitingReply) {
      // Keep the player's checking move visible before showing the defense.
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (!mounted || !identical(_session, session)) return;
      setState(session.playReply);
    }
    if (session.isComplete) {
      await _saveCompletion(session, today);
    }
  }

  Future<void> _saveCompletion(PuzzleSession session, DateTime today) async {
    if (_savingProgress) return;
    setState(() => _savingProgress = true);
    try {
      final progress = await _progressStore.markSolved(today);
      if (mounted && identical(_session, session)) {
        setState(() {
          _streak = progress.streak;
          _progressFailed = false;
        });
      }
      unawaited(InAppReviewHelper.shared.recordCompletedPuzzle(today));
    } catch (_) {
      if (mounted && identical(_session, session)) {
        setState(() => _progressFailed = true);
      }
    } finally {
      if (mounted && identical(_session, session)) {
        setState(() => _savingProgress = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final solved = _session.isComplete;
    final lastMove = _session.lastMove;
    return PracticeSessionScope(
      child: AppPage(
        title: strings.Daily_Puzzle,
        leading: CupertinoNavigationBarBackButton(
          key: const ValueKey('daily-puzzle-back-button'),
          color: AppColors.accent,
          onPressed: withUiSound(context, () => Navigator.maybePop(context)),
        ),
        child: AppContent(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GameCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _puzzle.mateIn == 1
                                ? strings.Mate_In_One
                                : strings.Mate_In_Two,
                            style: AppTypography.heading.copyWith(fontSize: 19),
                          ),
                          if (!_progressFailed)
                            StatusPill(
                              label: strings.Puzzle_Streak(_streak),
                              icon: CupertinoIcons.flame_fill,
                              color: AppColors.warning,
                              background: AppColors.warningSoft,
                              dense: true,
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${puzzleDifficultyLabel(strings, _puzzle.difficulty)} · '
                        '${puzzleMotifLabel(strings, _puzzle.motif)}',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        solved
                            ? strings.Puzzle_Solved
                            : _session.movesPlayed > 0
                                ? strings.Puzzle_Line_Progress
                                : _puzzle.mateIn == 1
                                    ? strings.Puzzle_Instruction
                                    : strings.Find_Best_Move,
                        style: AppTypography.bodyMuted,
                      ),
                    ],
                  ),
                ),
                if (_progressFailed) ...[
                  const SizedBox(height: AppSpacing.sm),
                  GameCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          strings.Training_Progress_Unavailable,
                          style: AppTypography.bodyMuted,
                        ),
                        CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          onPressed: _savingProgress || _loading
                              ? null
                              : () {
                                  playUiSound(context);
                                  if (_session.isComplete) {
                                    _saveCompletion(_session, _today);
                                  } else {
                                    _loadProgress();
                                  }
                                },
                          child: Text(strings.Retry),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                PositionBoard(
                  key: ValueKey('daily-puzzle-${_puzzle.id}'),
                  board: _session.position.board,
                  pieceTheme: widget.pieceTheme,
                  flipped: _session.player == Player.player2,
                  selectedTile: _selectedTile,
                  highlightedTiles: _showHint && !solved
                      ? {_session.expectedMove.from}
                      : lastMove == null
                          ? const {}
                          : {lastMove.from, lastMove.to},
                  onTileTap: _onTileTap,
                ),
                const SizedBox(height: 14),
                Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: _wrongMove
                        ? StatusPill(
                            key: const ValueKey('wrong-move'),
                            label: strings.Try_Again,
                            icon: CupertinoIcons.exclamationmark_triangle_fill,
                            color: AppColors.warning,
                            background: AppColors.warningSoft,
                          )
                        : solved
                            ? StatusPill(
                                key: const ValueKey('correct-move'),
                                label: strings.Correct,
                                icon: CupertinoIcons.check_mark_circled_solid,
                                color: AppColors.success,
                                background: AppColors.successSoft,
                              )
                            : const SizedBox.shrink(),
                  ),
                ),
                if (!solved && !_session.awaitingReply) ...[
                  const SizedBox(height: 10),
                  Center(
                    child: TactilePress(
                      enabled: !_loading,
                      child: CupertinoButton(
                        key: const ValueKey('daily-puzzle-hint'),
                        padding: EdgeInsets.zero,
                        minimumSize:
                            const Size(kMinTouchTarget, kMinTouchTarget),
                        onPressed: _loading
                            ? null
                            : () {
                                playUiSound(context, sound: UiSound.selection);
                                HapticFeedback.selectionClick();
                                setState(() => _showHint = !_showHint);
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: _showHint
                                ? AppColors.accentSoft
                                : AppColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: _showHint
                                  ? AppColors.accent
                                  : AppColors.dividerSoft,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                CupertinoIcons.lightbulb_fill,
                                size: 16,
                                color: AppColors.accentBright,
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  strings.Puzzle_Hint,
                                  style: const TextStyle(
                                    fontFamily: AppTypography.fontFamily,
                                    color: AppColors.textPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (solved) ...[
                  const SizedBox(height: 14),
                  GameCard(
                    highlighted: true,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              CupertinoIcons.sparkles,
                              size: 16,
                              color: AppColors.accentBright,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                strings.Puzzle_Why_This_Works,
                                style: AppTypography.cardTitle,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          puzzlePositionExplanation(
                            strings,
                            fen: _puzzle.fen,
                            solutionLine: _puzzle.solutionLine,
                            motif: _puzzle.motif,
                          ),
                          style: AppTypography.bodyMuted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  MenuButton(
                    key: const ValueKey('daily-puzzle-practice'),
                    label: strings.Puzzle_Practice_Next,
                    icon: CupertinoIcons.arrow_right_circle_fill,
                    width: double.infinity,
                    onTap: () => Navigator.push(
                      context,
                      CupertinoPageRoute(
                        builder: (_) => PuzzleLibraryPage(
                          pieceTheme: widget.pieceTheme,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
