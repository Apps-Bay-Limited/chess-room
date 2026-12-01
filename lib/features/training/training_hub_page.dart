import 'package:chess_room/features/opening_trainer/opening_course.dart';
import 'package:chess_room/features/opening_trainer/opening_trainer_page.dart';
import 'package:chess_room/features/puzzle_library/puzzle_library_page.dart';
import 'package:chess_room/features/puzzle_library/themed_puzzle.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/practice_session_scope.dart';
import 'package:chess_room/views/components/shared/app_page.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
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
    _puzzleStore =
        widget.puzzleProgressStore ??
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
        _puzzlesSolved = themedPuzzles
            .where((puzzle) => solved.contains(puzzle.id))
            .length;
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
    final puzzlesSolved = _puzzlesFailed ? null : _puzzlesSolved;
    final openingsCompleted = _openingsFailed ? null : _openingsCompleted;

    return PracticeSessionScope(
      child: AppPage(
        title: strings.Training,
        child: AppContent(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: [
              Text(
                strings.Training_Description,
                style: AppTypography.bodyMuted,
              ),
              const SizedBox(height: AppSpacing.lg),
              GameCard(
                key: const ValueKey('training-progress'),
                radius: AppRadius.lg,
                padding: const EdgeInsets.all(AppSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TrainingCard(
                      key: const ValueKey('training-puzzles-button'),
                      progressKey: const ValueKey('training-puzzle-progress'),
                      icon: CupertinoIcons.square_grid_2x2_fill,
                      title: strings.Puzzle_Library,
                      description: strings.Puzzle_Library_Description,
                      loading: _puzzlesLoading,
                      progress: puzzlesSolved == null || themedPuzzles.isEmpty
                          ? null
                          : puzzlesSolved / themedPuzzles.length,
                      value: puzzlesSolved == null
                          ? null
                          : strings.Puzzles_Completed_Count(
                              puzzlesSolved,
                              themedPuzzles.length,
                            ),
                      onTap: () => _openPractice(
                        PuzzleLibraryPage(
                          pieceTheme: widget.pieceTheme,
                          progressStore: _puzzleStore,
                        ),
                      ),
                    ),
                    const GameDivider(indent: AppSpacing.md),
                    _TrainingCard(
                      key: const ValueKey('training-openings-button'),
                      progressKey: const ValueKey('training-opening-progress'),
                      icon: CupertinoIcons.book_fill,
                      title: strings.Opening_Trainer,
                      description: strings.Opening_Trainer_Description,
                      loading: _openingsLoading,
                      progress:
                          openingsCompleted == null || openingCourses.isEmpty
                          ? null
                          : openingsCompleted / openingCourses.length,
                      value: openingsCompleted == null
                          ? null
                          : strings.Openings_Completed_Count(
                              openingsCompleted,
                              openingCourses.length,
                            ),
                      onTap: () => _openPractice(
                        OpeningTrainerPage(
                          pieceTheme: widget.pieceTheme,
                          progressStore: _openingStore,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_puzzlesFailed || _openingsFailed)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    children: [
                      Text(
                        strings.Training_Progress_Unavailable,
                        style: AppTypography.caption,
                      ),
                      CupertinoButton(
                        key: const ValueKey('training-progress-retry'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                        ),
                        minimumSize: const Size(
                          kMinTouchTarget,
                          kMinTouchTarget,
                        ),
                        focusColor: AppColors.accent,
                        onPressed: withUiSound(context, _loadProgress),
                        child: Text(strings.Retry),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrainingCard extends StatelessWidget {
  final Key progressKey;
  final IconData icon;
  final String title;
  final String description;
  final bool loading;
  final double? progress;
  final String? value;
  final VoidCallback onTap;

  const _TrainingCard({
    super.key,
    required this.progressKey,
    required this.icon,
    required this.title,
    required this.description,
    required this.loading,
    required this.progress,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final progress = this.progress;
    final value = this.value;

    return CupertinoButton(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.lg,
      ),
      borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
      minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
      focusColor: AppColors.accent,
      pressedOpacity: 0.7,
      onPressed: () {
        playUiSound(context);
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconMedallion(icon: icon, size: 42, iconSize: 20),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.heading),
                const SizedBox(height: AppSpacing.xs),
                Text(description, style: AppTypography.bodyMuted),
                const SizedBox(height: AppSpacing.md),
                Column(
                  key: progressKey,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (loading)
                      const CupertinoActivityIndicator(radius: 8)
                    else if (value != null)
                      Text(value, style: AppTypography.caption)
                    else
                      Icon(
                        CupertinoIcons.exclamationmark_circle,
                        size: 16,
                        color: AppColors.warning,
                        semanticLabel: S
                            .of(context)
                            .Training_Progress_Unavailable,
                      ),
                    if (!loading && progress != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      GameProgressBar(
                        progress: progress,
                        height: 4,
                        color: progress == 1
                            ? AppColors.success
                            : AppColors.accent,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.xs),
            child: Icon(
              CupertinoIcons.forward,
              color: AppColors.textSecondary,
              size: 16,
            ),
          ),
        ],
      ),
    );
  }
}
