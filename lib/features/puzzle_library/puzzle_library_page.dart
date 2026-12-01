import 'dart:async';

import 'package:chess_room/features/daily_puzzle/daily_puzzle.dart';
import 'package:chess_room/features/daily_puzzle/puzzle_labels.dart';
import 'package:chess_room/features/daily_puzzle/puzzle_session.dart';
import 'package:chess_room/features/puzzle_library/themed_puzzle.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/in_app_reviewer_helper.dart';
import 'package:chess_room/util/practice_session_scope.dart';
import 'package:chess_room/util/premium.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/premium/premium_locked_panel.dart';
import 'package:chess_room/views/components/premium/premium_scope.dart';
import 'package:chess_room/views/components/shared/app_page.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/menu_button.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

class PuzzleLibraryPage extends StatefulWidget {
  final PuzzleLibraryProgressStore? progressStore;
  final String pieceTheme;

  const PuzzleLibraryPage({
    super.key,
    this.progressStore,
    this.pieceTheme = 'Classic',
  });

  @override
  State<PuzzleLibraryPage> createState() => _PuzzleLibraryPageState();
}

class _PuzzleLibraryPageState extends State<PuzzleLibraryPage> {
  late final PuzzleLibraryProgressStore _store;
  Set<String> _solvedIds = {};
  bool _progressFailed = false;
  int _loadRevision = 0;

  @override
  void initState() {
    super.initState();
    _store =
        widget.progressStore ?? SharedPreferencesPuzzleLibraryProgressStore();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    final revision = ++_loadRevision;
    try {
      final solved = await _store.loadSolvedIds();
      if (!mounted || revision != _loadRevision) return;
      setState(() {
        _solvedIds = solved;
        _progressFailed = false;
      });
    } catch (_) {
      if (!mounted || revision != _loadRevision) return;
      setState(() => _progressFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final access = premiumAccessOf(context);
    return PracticeSessionScope(
      child: AppPage(
        title: strings.Puzzle_Library,
        child: AppContent(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            children: [
              Text(
                strings.Puzzle_Library_Description,
                style: AppTypography.bodyMuted,
              ),
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: PremiumAllowanceLabel(
                  key: const ValueKey('library-allowance'),
                  remaining: access.libraryPuzzlesLeft,
                  isPremium: access.isPremium,
                  describeRemaining: (strings, remaining) => remaining > 0
                      ? strings.Premium_Puzzles_Left(remaining)
                      : strings.Premium_Puzzles_Spent,
                ),
              ),
              const SizedBox(height: 14),
              if (_progressFailed) ...[
                Text(
                  strings.Training_Progress_Unavailable,
                  style: AppTypography.caption,
                ),
                CupertinoButton(
                  onPressed: withUiSound(context, _loadProgress),
                  child: Text(strings.Retry),
                ),
              ],
              for (final theme in PuzzleTheme.values) ...[
                _ThemeCard(
                  theme: theme,
                  solved: _progressFailed
                      ? null
                      : themedPuzzles
                          .where((puzzle) =>
                              puzzle.theme == theme &&
                              _solvedIds.contains(puzzle.id))
                          .length,
                  total: themedPuzzles
                      .where((puzzle) => puzzle.theme == theme)
                      .length,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      CupertinoPageRoute(
                        builder: (_) => PuzzleSessionPage(
                          theme: theme,
                          progressStore: _store,
                          pieceTheme: widget.pieceTheme,
                        ),
                      ),
                    );
                    if (mounted) _loadProgress();
                  },
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  final PuzzleTheme theme;
  final int? solved;
  final int total;
  final VoidCallback onTap;

  const _ThemeCard({
    required this.theme,
    required this.solved,
    required this.total,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final complete = solved != null && total > 0 && solved! >= total;
    return TactilePress(
      child: CupertinoButton(
        key: ValueKey('puzzle-theme-${theme.name}'),
        padding: EdgeInsets.zero,
        minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        onPressed: () {
          playUiSound(context);
          HapticFeedback.selectionClick();
          onTap();
        },
        child: GameCard(
          highlighted: complete,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              IconMedallion(
                icon: _themeIcon(theme),
                size: 38,
                iconSize: 19,
                color: complete ? AppColors.success : AppColors.accent,
                background:
                    complete ? AppColors.successSoft : AppColors.accentSoft,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _themeName(strings, theme),
                      style: AppTypography.cardTitle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      solved == null
                          ? strings.Training_Progress_Unavailable
                          : strings.Puzzles_Solved(solved!, total),
                      style: AppTypography.caption,
                    ),
                    if (solved != null && total > 0) ...[
                      const SizedBox(height: 6),
                      GameProgressBar(
                        progress: solved! / total,
                        color: complete ? AppColors.success : AppColors.accent,
                        height: 4.5,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(
                complete
                    ? CupertinoIcons.check_mark_circled_solid
                    : CupertinoIcons.chevron_forward,
                size: complete ? 19 : 16,
                color: complete ? AppColors.success : AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PuzzleSessionPage extends StatefulWidget {
  final PuzzleTheme theme;
  final PuzzleLibraryProgressStore progressStore;
  final String pieceTheme;

  const PuzzleSessionPage({
    super.key,
    required this.theme,
    required this.progressStore,
    this.pieceTheme = 'Classic',
  });

  @override
  State<PuzzleSessionPage> createState() => _PuzzleSessionPageState();
}

class _PuzzleSessionPageState extends State<PuzzleSessionPage> {
  List<ThemedPuzzle> _puzzles = [];
  late PuzzleSession _session;
  int _index = 0;
  int? _selectedTile;
  bool _wrong = false;
  bool _showHint = false;
  bool _progressFailed = false;
  bool _savingProgress = false;
  bool _allowanceSpent = false;
  bool _claimingAllowance = false;
  final Set<String> _pendingCompletions = {};

  ThemedPuzzle get _puzzle => _puzzles[_index];

  @override
  void initState() {
    super.initState();
    _loadPuzzles();
  }

  /// Spends one of the day's free positions. Premium players always get one;
  /// a free player who has run out sees the upgrade panel in place of the
  /// board, with the position they were on left untouched.
  Future<bool> _claimPuzzle() async {
    if (_claimingAllowance) return !_allowanceSpent;
    _claimingAllowance = true;
    try {
      final granted = await claimPremiumAllowance(
        context,
        PremiumDailyAllowance.libraryPuzzles,
      );
      if (mounted) setState(() => _allowanceSpent = !granted);
      return granted;
    } finally {
      _claimingAllowance = false;
    }
  }

  Future<void> _loadPuzzles() async {
    Set<String> solved = {};
    try {
      solved = await widget.progressStore.loadSolvedIds();
    } catch (_) {
      _progressFailed = true;
    }
    if (!mounted) return;
    final allowed = await _claimPuzzle();
    if (!mounted || !allowed) return;
    final candidates = themedPuzzles
        .where((puzzle) => puzzle.theme == widget.theme)
        .toList(growable: false);
    setState(() {
      // Returning players start with an unsolved position rather than
      // repeatedly solving the first three positions in the same order.
      _puzzles = [
        ...candidates.where((puzzle) => !solved.contains(puzzle.id)),
        ...candidates.where((puzzle) => solved.contains(puzzle.id)),
      ];
      if (_puzzles.isNotEmpty) _startPuzzle();
    });
  }

  void _startPuzzle() {
    _session = PuzzleSession(
      fen: _puzzle.fen,
      solutionLine: _puzzle.solutionLine,
      checkmateGoal: _puzzle.motif != PuzzleMotif.fork &&
          _puzzle.motif != PuzzleMotif.promotion,
    );
    _selectedTile = null;
    _wrong = false;
    _showHint = false;
  }

  Future<void> _onTileTap(int tile) async {
    final session = _session;
    final completedId = _puzzle.id;
    if (_savingProgress || session.isComplete || session.awaitingReply) return;
    final piece = session.position.board.tiles[tile];
    if (piece?.player == session.player) {
      setState(() {
        _selectedTile = _selectedTile == tile ? null : tile;
        _wrong = false;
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
      _wrong = !correct;
      _showHint = false;
    });
    if (!correct) return;
    if (session.awaitingReply) {
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (!mounted || !identical(session, _session)) return;
      setState(session.playReply);
    }
    if (session.isComplete) {
      _pendingCompletions.add(completedId);
      await _savePendingCompletions();
    }
  }

  Future<void> _savePendingCompletions() async {
    if (_savingProgress) return;
    setState(() => _savingProgress = true);
    try {
      while (_pendingCompletions.isNotEmpty) {
        final completedId = _pendingCompletions.first;
        await widget.progressStore.markSolved(completedId);
        _pendingCompletions.remove(completedId);
        // Eligibility accounting is independent of the saved practice result.
        unawaited(InAppReviewHelper.shared
            .recordCompletedActivity('puzzle:$completedId')
            .catchError((Object _) {}));
      }
      if (mounted) setState(() => _progressFailed = false);
    } catch (_) {
      if (mounted) setState(() => _progressFailed = true);
    } finally {
      if (mounted) setState(() => _savingProgress = false);
    }
  }

  Future<void> _retryProgress() async {
    if (_savingProgress) return;
    if (_pendingCompletions.isNotEmpty) {
      await _savePendingCompletions();
      return;
    }
    setState(() => _savingProgress = true);
    try {
      // Refresh availability without replacing the player's current position.
      await widget.progressStore.loadSolvedIds();
      if (mounted) setState(() => _progressFailed = false);
    } catch (_) {
      if (mounted) setState(() => _progressFailed = true);
    } finally {
      if (mounted) setState(() => _savingProgress = false);
    }
  }

  Future<void> _nextPuzzle() async {
    if (!await _claimPuzzle() || !mounted) return;
    setState(() {
      _index = (_index + 1) % _puzzles.length;
      _startPuzzle();
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return PracticeSessionScope(
      child: AppPage(
        title: _themeName(strings, widget.theme),
        child: AppContent(
          child: _allowanceSpent
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: PremiumLockedPanel(
                      message: strings.Premium_Puzzles_Spent,
                      feature: PremiumFeature.libraryPuzzles,
                    ),
                  ),
                )
              : _puzzles.isEmpty
                  ? const Center(child: CupertinoActivityIndicator())
                  : _buildPuzzle(strings),
        ),
      ),
    );
  }

  Widget _buildPuzzle(S strings) {
    final solved = _session.isComplete;
    final lastMove = _session.lastMove;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_progressFailed) ...[
            GameCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                    key: const ValueKey('retry-library-progress'),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    onPressed: withUiSound(
                      context,
                      _savingProgress ? null : _retryProgress,
                    ),
                    child: Text(strings.Retry),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          GameCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                      strings.Puzzle_Number(_index + 1, _puzzles.length),
                      style: AppTypography.heading,
                    ),
                    StatusPill(
                      label: puzzleDifficultyLabel(strings, _puzzle.difficulty),
                      dense: true,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _session.movesPlayed > 0 && !solved
                      ? strings.Puzzle_Line_Progress
                      : _puzzle.continuation.isNotEmpty
                          ? strings.Mate_In_Two
                          : strings.Find_Best_Move,
                  style: AppTypography.bodyMuted,
                ),
                const SizedBox(height: 8),
                GameProgressBar(
                  progress: (_index + (solved ? 1 : 0)) / _puzzles.length,
                  height: 4.5,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          PositionBoard(
            key: ValueKey('library-puzzle-${_puzzle.id}'),
            board: _session.position.board,
            pieceTheme: widget.pieceTheme,
            flipped: _session.player == Player.player2,
            selectedTile: _selectedTile,
            highlightedTiles: _showHint && !solved
                ? {_session.expectedMove.from}
                : lastMove == null
                    ? const {}
                    : {lastMove.from, lastMove.to},
            onTileTap: _savingProgress ? null : _onTileTap,
          ),
          const SizedBox(height: 14),
          if (_wrong)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: StatusPill(
                  label: strings.Try_Again,
                  icon: CupertinoIcons.exclamationmark_triangle_fill,
                  color: AppColors.warning,
                  background: AppColors.warningSoft,
                ),
              ),
            ),
          if (!solved && !_session.awaitingReply)
            Center(
              child: TactilePress(
                child: CupertinoButton(
                  key: const ValueKey('library-puzzle-hint'),
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
                  onPressed: () {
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
                        color:
                            _showHint ? AppColors.accent : AppColors.dividerSoft,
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
          if (solved) ...[
            Center(
              child: StatusPill(
                label: strings.Puzzle_Complete,
                icon: CupertinoIcons.check_mark_circled_solid,
                color: AppColors.success,
                background: AppColors.successSoft,
              ),
            ),
            const SizedBox(height: 12),
            GameCard(
              highlighted: true,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.Puzzle_Why_This_Works,
                    style: AppTypography.cardTitle,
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
              key: const ValueKey('next-library-puzzle'),
              label: strings.Next_Puzzle,
              icon: CupertinoIcons.arrow_right_circle_fill,
              width: double.infinity,
              onTap: _savingProgress ? null : () => unawaited(_nextPuzzle()),
            ),
          ],
        ],
      ),
    );
  }
}

String _themeName(S strings, PuzzleTheme theme) => switch (theme) {
      PuzzleTheme.checkmate => strings.Theme_Checkmate,
      PuzzleTheme.fork => strings.Theme_Forks,
      PuzzleTheme.promotion => strings.Theme_Promotion,
      PuzzleTheme.queenNet => strings.Theme_Queen_Net,
      PuzzleTheme.backRank => strings.Theme_Back_Rank,
      PuzzleTheme.knightMate => strings.Theme_Knight_Mate,
      PuzzleTheme.rookMate => strings.Theme_Rook_Mate,
      PuzzleTheme.bishopMate => strings.Theme_Bishop_Mate,
    };

IconData _themeIcon(PuzzleTheme theme) => switch (theme) {
      PuzzleTheme.checkmate => CupertinoIcons.flag_fill,
      PuzzleTheme.fork => CupertinoIcons.arrow_branch,
      PuzzleTheme.promotion => CupertinoIcons.arrow_up_circle_fill,
      PuzzleTheme.queenNet => CupertinoIcons.square_grid_2x2_fill,
      PuzzleTheme.backRank => CupertinoIcons.rectangle_fill,
      PuzzleTheme.knightMate => CupertinoIcons.bolt_fill,
      PuzzleTheme.rookMate => CupertinoIcons.arrow_up_right,
      PuzzleTheme.bishopMate => CupertinoIcons.arrow_up_right_square_fill,
    };
