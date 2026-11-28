import 'package:chess_room/features/opening_trainer/opening_course.dart';
import 'package:chess_room/features/opening_trainer/opening_trainer_page.dart';
import 'package:chess_room/features/puzzle_library/puzzle_library_page.dart';
import 'package:chess_room/features/puzzle_library/themed_puzzle.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/practice_session_scope.dart';
import 'package:chess_room/views/components/shared/app_page.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

class TrainingHubPage extends StatefulWidget {
  final String pieceTheme;
  final PuzzleLibraryProgressStore? puzzleProgressStore;
  final OpeningProgressStore? openingProgressStore;

  const TrainingHubPage({
    super.key,
    this.pieceTheme = 'Classic',
    this.puzzleProgressStore,
    this.openingProgressStore,
  });

  @override
  State<TrainingHubPage> createState() => _TrainingHubPageState();
}

class _TrainingHubPageState extends State<TrainingHubPage> {
  late final PuzzleLibraryProgressStore _puzzleStore;
  late final OpeningProgressStore _openingStore;
  int? _puzzlesSolved;
  int? _openingsCompleted;
  bool _puzzlesLoading = true;
  bool _openingsLoading = true;
  bool _puzzlesFailed = false;
  bool _openingsFailed = false;
  int _puzzleLoadRevision = 0;
  int _openingLoadRevision = 0;

  @override
  void initState() {
    super.initState();
    _puzzleStore = widget.puzzleProgressStore ??
        SharedPreferencesPuzzleLibraryProgressStore();
    _openingStore =
        widget.openingProgressStore ?? SharedPreferencesOpeningProgressStore();
    _loadProgress();
  }

  void _loadProgress() {
    _loadPuzzles();
    _loadOpenings();
  }

  Future<void> _loadPuzzles() async {
    final revision = ++_puzzleLoadRevision;
    setState(() {
      _puzzlesLoading = true;
      _puzzlesFailed = false;
    });
    try {
      final solved = await _puzzleStore.loadSolvedIds();
      if (!mounted || revision != _puzzleLoadRevision) return;
      setState(() {
        // Ignore IDs from removed content or future versions of the catalog.
        _puzzlesSolved =
            themedPuzzles.where((puzzle) => solved.contains(puzzle.id)).length;
        _puzzlesLoading = false;
      });
    } catch (_) {
      if (!mounted || revision != _puzzleLoadRevision) return;
      setState(() {
        _puzzlesFailed = true;
        _puzzlesLoading = false;
      });
    }
  }

  Future<void> _loadOpenings() async {
    final revision = ++_openingLoadRevision;
    setState(() {
      _openingsLoading = true;
      _openingsFailed = false;
    });
    try {
      final completed = await _openingStore.loadCompletedIds();
      if (!mounted || revision != _openingLoadRevision) return;
      setState(() {
        _openingsCompleted = openingCourses
            .where((course) => completed.contains(course.id.name))
            .length;
        _openingsLoading = false;
      });
    } catch (_) {
      if (!mounted || revision != _openingLoadRevision) return;
      setState(() {
        _openingsFailed = true;
        _openingsLoading = false;
      });
    }
  }

  Future<void> _openPractice(Widget page) async {
    await Navigator.push(
      context,
      CupertinoPageRoute<void>(builder: (_) => page),
    );
    if (mounted) _loadProgress();
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final puzzleFraction = (_puzzlesSolved ?? 0) /
        (themedPuzzles.isEmpty ? 1 : themedPuzzles.length);
    final openingFraction = (_openingsCompleted ?? 0) /
        (openingCourses.isEmpty ? 1 : openingCourses.length);

    return PracticeSessionScope(
      child: AppPage(
        title: strings.Training,
        child: AppContent(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            children: [
              Text(
                strings.Training_Description,
                style: AppTypography.bodyMuted,
              ),
              const SizedBox(height: 14),
              GameCard(
                key: const ValueKey('training-progress'),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GameSectionLabel(strings.Training_Progress),
                    const SizedBox(height: 12),
                    _ProgressRow(
                      key: const ValueKey('training-puzzle-progress'),
                      icon: CupertinoIcons.square_grid_2x2_fill,
                      label: strings.Puzzle_Library,
                      loading: _puzzlesLoading,
                      progress:
                          _puzzlesFailed || _puzzlesSolved == null ? null : puzzleFraction,
                      value: _puzzlesFailed || _puzzlesSolved == null
                          ? null
                          : strings.Puzzles_Completed_Count(
                              _puzzlesSolved!,
                              themedPuzzles.length,
                            ),
                    ),
                    const SizedBox(height: 12),
                    _ProgressRow(
                      key: const ValueKey('training-opening-progress'),
                      icon: CupertinoIcons.book_fill,
                      label: strings.Opening_Trainer,
                      loading: _openingsLoading,
                      progress: _openingsFailed || _openingsCompleted == null
                          ? null
                          : openingFraction,
                      value: _openingsFailed || _openingsCompleted == null
                          ? null
                          : strings.Openings_Completed_Count(
                              _openingsCompleted!,
                              openingCourses.length,
                            ),
                    ),
                    if (_puzzlesFailed || _openingsFailed) ...[
                      const SizedBox(height: 12),
                      const GameDivider(indent: 0),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Text(
                            strings.Training_Progress_Unavailable,
                            style: AppTypography.caption,
                          ),
                          CupertinoButton(
                            key: const ValueKey('training-progress-retry'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            onPressed: _loadProgress,
                            child: Text(strings.Retry),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _TrainingCard(
                key: const ValueKey('training-puzzles-button'),
                icon: CupertinoIcons.square_grid_2x2_fill,
                title: strings.Puzzle_Library,
                description: strings.Puzzle_Library_Description,
                onTap: () => _openPractice(PuzzleLibraryPage(
                  pieceTheme: widget.pieceTheme,
                  progressStore: _puzzleStore,
                )),
              ),
              const SizedBox(height: 10),
              _TrainingCard(
                key: const ValueKey('training-openings-button'),
                icon: CupertinoIcons.book_fill,
                title: strings.Opening_Trainer,
                description: strings.Opening_Trainer_Description,
                onTap: () => _openPractice(OpeningTrainerPage(
                  pieceTheme: widget.pieceTheme,
                  progressStore: _openingStore,
                )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool loading;
  final double? progress;
  final String? value;

  const _ProgressRow({
    super.key,
    required this.icon,
    required this.label,
    required this.loading,
    required this.progress,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        IconMedallion(icon: icon, size: 34, iconSize: 16),
        const SizedBox(width: 12),
        Expanded(
          child: Semantics(
            label: label,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: loading
                      ? const CupertinoActivityIndicator(radius: 9)
                      : value != null
                          ? Text(
                              value!,
                              style: AppTypography.body.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          : const Icon(
                              CupertinoIcons.exclamationmark_circle,
                              size: 18,
                              color: AppColors.textSecondary,
                            ),
                ),
                if (!loading && progress != null) ...[
                  const SizedBox(height: 6),
                  GameProgressBar(progress: progress!),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TrainingCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _TrainingCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TactilePress(
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        onPressed: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: GameCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              IconMedallion(icon: icon, size: 42, iconSize: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.heading),
                    const SizedBox(height: 3),
                    Text(description, style: AppTypography.bodyMuted),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(
                CupertinoIcons.chevron_forward,
                color: AppColors.textSecondary,
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
