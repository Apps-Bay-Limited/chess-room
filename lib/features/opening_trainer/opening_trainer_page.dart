import 'dart:async';

import 'package:chess_room/features/opening_trainer/opening_course.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece_labels.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/in_app_reviewer_helper.dart';
import 'package:chess_room/util/practice_session_scope.dart';
import 'package:chess_room/util/premium.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/premium/premium_paywall.dart';
import 'package:chess_room/views/components/premium/premium_scope.dart';
import 'package:chess_room/views/components/shared/app_page.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:chess_room/views/components/shared/position_board_layout.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

class OpeningTrainerPage extends StatefulWidget {
  final OpeningProgressStore? progressStore;
  final String pieceTheme;

  const OpeningTrainerPage({
    super.key,
    this.progressStore,
    this.pieceTheme = 'Classic',
  });

  @override
  State<OpeningTrainerPage> createState() => _OpeningTrainerPageState();
}

class _OpeningTrainerPageState extends State<OpeningTrainerPage> {
  late final OpeningProgressStore _store;
  Set<String> _completed = {};
  bool _progressFailed = false;
  int _loadRevision = 0;

  @override
  void initState() {
    super.initState();
    _store = widget.progressStore ?? SharedPreferencesOpeningProgressStore();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    final revision = ++_loadRevision;
    try {
      final completed = await _store.loadCompletedIds();
      if (!mounted || revision != _loadRevision) return;
      setState(() {
        _completed = completed;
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
        title: strings.Opening_Trainer,
        child: AppContent(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            itemCount: openingCourses.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.Opening_Trainer_Description,
                        style: AppTypography.bodyMuted,
                      ),
                      if (_progressFailed) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          strings.Training_Progress_Unavailable,
                          style: AppTypography.caption,
                        ),
                        CupertinoButton(
                          onPressed: withUiSound(context, _loadProgress),
                          child: Text(strings.Retry),
                        ),
                      ],
                    ],
                  ),
                );
              }
              final course = openingCourses[index - 1];
              final complete =
                  !_progressFailed && _completed.contains(course.id.name);
              final unlocked = access.isOpeningCourseUnlocked(index - 1);
              return TactilePress(
                child: CupertinoButton(
                  key: ValueKey('opening-${course.id.name}'),
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
                  onPressed: () async {
                    playUiSound(context);
                    HapticFeedback.selectionClick();
                    if (!unlocked) {
                      await showPremiumPaywall(
                        context,
                        feature: PremiumFeature.openingCourses,
                      );
                      return;
                    }
                    await Navigator.push(
                      context,
                      CupertinoPageRoute(
                        builder: (_) => OpeningSessionPage(
                          course: course,
                          progressStore: _store,
                          pieceTheme: widget.pieceTheme,
                        ),
                      ),
                    );
                    if (mounted) _loadProgress();
                  },
                  child: GameCard(
                    highlighted: complete,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        IconMedallion(
                          icon: CupertinoIcons.book_fill,
                          size: 38,
                          iconSize: 18,
                          color: !unlocked
                              ? AppColors.textSecondary
                              : complete
                                  ? AppColors.success
                                  : AppColors.accent,
                          background: !unlocked
                              ? AppColors.surfaceRaised
                              : complete
                                  ? AppColors.successSoft
                                  : AppColors.accentSoft,
                          borderColor:
                              !unlocked ? AppColors.dividerSoft : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                openingName(strings, course.id),
                                style: AppTypography.cardTitle.copyWith(
                                  color: unlocked
                                      ? AppColors.textPrimary
                                      : AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                unlocked
                                    ? openingDescription(strings, course.id)
                                    : strings.Premium_Locked_Opening,
                                style: AppTypography.caption.copyWith(
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Icon(
                          !unlocked
                              ? CupertinoIcons.lock_fill
                              : complete
                                  ? CupertinoIcons.check_mark_circled_solid
                                  : CupertinoIcons.chevron_forward,
                          size: !unlocked || complete ? 18 : 16,
                          color: !unlocked
                              ? AppColors.accent
                              : complete
                                  ? AppColors.success
                                  : AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class OpeningSessionPage extends StatefulWidget {
  final OpeningCourse course;
  final OpeningProgressStore progressStore;
  final String pieceTheme;

  const OpeningSessionPage({
    super.key,
    required this.course,
    required this.progressStore,
    this.pieceTheme = 'Classic',
  });

  @override
  State<OpeningSessionPage> createState() => _OpeningSessionPageState();
}

class _OpeningSessionPageState extends State<OpeningSessionPage> {
  ChessBoard _board = ChessBoard();
  int _moveIndex = 0;
  int? _selectedTile;
  bool _showHint = false;
  bool _wrong = false;
  bool _complete = false;
  bool _savingCompletion = false;
  bool _completionFailed = false;

  Move get _expectedMove => moveFromUci(widget.course.moves[_moveIndex]);

  void _onTileTap(int tile) {
    if (_complete) return;
    final player = _moveIndex.isEven ? Player.player1 : Player.player2;
    if (_board.tiles[tile]?.player == player) {
      setState(() {
        _selectedTile = _selectedTile == tile ? null : tile;
        _wrong = false;
      });
      return;
    }
    final selected = _selectedTile;
    if (selected == null) return;
    final expected = _expectedMove;
    if (Move(selected, tile) == expected) {
      push(expected, _board);
      final finished = _moveIndex == widget.course.moves.length - 1;
      if (finished) {
        _recordCompletion();
      }
      setState(() {
        _moveIndex++;
        _selectedTile = null;
        _showHint = false;
        _wrong = false;
        _complete = finished;
      });
    } else {
      HapticFeedback.lightImpact();
      setState(() {
        _selectedTile = null;
        _wrong = true;
      });
    }
  }

  Future<void> _recordCompletion() async {
    if (_savingCompletion) return;
    setState(() => _savingCompletion = true);
    try {
      await widget.progressStore.markCompleted(widget.course.id.name);
      if (mounted) setState(() => _completionFailed = false);
      // Eligibility accounting must not keep a successfully saved lesson busy.
      unawaited(InAppReviewHelper.shared
          .recordCompletedActivity('opening:${widget.course.id.name}')
          .catchError((Object _) {}));
    } catch (_) {
      if (mounted) setState(() => _completionFailed = true);
    } finally {
      if (mounted) setState(() => _savingCompletion = false);
    }
  }

  void _restart() {
    setState(() {
      _board = ChessBoard();
      _moveIndex = 0;
      _selectedTile = null;
      _showHint = false;
      _wrong = false;
      _complete = false;
    });
  }

  Widget _hintLabel(S strings, Move? move) {
    final style = AppTypography.body.copyWith(fontWeight: FontWeight.w600);
    if (move == null) return Text(strings.Puzzle_Hint, style: style);
    final piece = _board.tiles[move.from]!;
    final name = chessPieceLabel(strings, piece.type, piece.player);
    final from = squareName(move.from);
    final to = squareName(move.to);
    return Semantics(
      label: strings.Puzzle_Position_Move(name, '\u2066$from', '$to\u2069'),
      excludeSemantics: true,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          Text(name, style: style),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(from, style: style),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                  child: Icon(
                    CupertinoIcons.arrow_right,
                    size: 15,
                    color: AppColors.accentBright,
                  ),
                ),
                Text(to, style: style),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _toggleHint() {
    if (_complete) return;
    playUiSound(context, sound: UiSound.selection);
    HapticFeedback.selectionClick();
    setState(() {
      _showHint = !_showHint;
      _wrong = false;
      if (_showHint && _selectedTile != _expectedMove.from) {
        _selectedTile = null;
      }
    });
  }

  Widget _hintButton(S strings, Move? hint) {
    return Semantics(
      toggled: hint != null,
      liveRegion: true,
      child: TactilePress(
        child: CupertinoButton(
          key: const ValueKey('opening-hint'),
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          color: hint == null ? AppColors.surfaceElevated : AppColors.accentSoft,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onPressed: _toggleHint,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                CupertinoIcons.lightbulb_fill,
                size: 16,
                color: AppColors.accentBright,
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(child: _hintLabel(strings, hint)),
              if (hint != null) ...[
                const SizedBox(width: AppSpacing.sm),
                const Icon(
                  CupertinoIcons.xmark,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final player = _moveIndex.isEven ? Player.player1 : Player.player2;
    final hint = _showHint && !_complete ? _expectedMove : null;
    final highlighted = hint ??
        (_moveIndex == 0
            ? null
            : moveFromUci(widget.course.moves[_moveIndex - 1]));
    return PracticeSessionScope(
      child: AppPage(
        title: openingName(strings, widget.course.id),
        child: PositionBoardLayout(
          beforeBoard: [
            GameCard(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _complete
                        ? strings.Opening_Complete
                        : strings.Opening_Move_Prompt(
                            _moveIndex + 1,
                            widget.course.moves.length,
                            player == Player.player1
                                ? strings.White
                                : strings.Black,
                          ),
                    style: AppTypography.cardTitle.copyWith(
                      color: _complete
                          ? AppColors.success
                          : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    openingDescription(strings, widget.course.id),
                    style: AppTypography.caption.copyWith(height: 1.35),
                  ),
                  const SizedBox(height: 8),
                  GameProgressBar(
                    progress: _moveIndex / widget.course.moves.length,
                    color: _complete ? AppColors.success : AppColors.accent,
                    height: 4.5,
                  ),
                ],
              ),
            ),
          ],
          board: PositionBoard(
            key: const ValueKey('opening-board'),
            board: _board,
            pieceTheme: widget.pieceTheme,
            selectedTile: _selectedTile,
            suggestion: hint,
            highlightedTiles: highlighted == null
                ? const {}
                : {highlighted.from, highlighted.to},
            movablePlayer: player,
            animateMoves: true,
            onTileTap: _complete ? null : _onTileTap,
          ),
          afterBoard: [
            const SizedBox(height: 14),
            if (!_complete) Center(child: _hintButton(strings, hint)),
            if (_completionFailed) ...[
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
                      key: const ValueKey('retry-opening-completion'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      onPressed: withUiSound(
                        context,
                        _savingCompletion ? null : _recordCompletion,
                      ),
                      child: Text(strings.Retry),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_wrong) ...[
              const SizedBox(height: AppSpacing.sm),
              Center(
                child: StatusPill(
                  label: strings.Opening_Try_Again,
                  icon: CupertinoIcons.exclamationmark_triangle_fill,
                  color: AppColors.warning,
                  background: AppColors.warningSoft,
                ),
              ),
            ],
            if (_complete) ...[
              const SizedBox(height: 6),
              TactilePress(
                enabled: !_savingCompletion,
                child: SizedBox(
                  width: double.infinity,
                  child: CupertinoButton(
                    key: const ValueKey('restart-opening'),
                    minimumSize:
                        const Size(kMinTouchTarget, kMinTouchTarget),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: 14,
                    ),
                    color: AppColors.accent,
                    disabledColor: AppColors.accent.withValues(alpha: 0.4),
                    onPressed: withUiSound(
                      context,
                      _savingCompletion ? null : _restart,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          CupertinoIcons.arrow_2_circlepath,
                          color: AppColors.onAccent,
                          size: 18,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          child: Text(
                            strings.Practice_Again,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              color: AppColors.onAccent,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String openingName(S strings, OpeningId id) => switch (id) {
      OpeningId.italian => strings.Opening_Italian,
      OpeningId.ruyLopez => strings.Opening_Ruy_Lopez,
      OpeningId.queensGambit => strings.Opening_Queens_Gambit,
      OpeningId.sicilian => strings.Opening_Sicilian,
      OpeningId.london => strings.Opening_London,
    };

String openingDescription(S strings, OpeningId id) => switch (id) {
      OpeningId.italian => strings.Opening_Italian_Description,
      OpeningId.ruyLopez => strings.Opening_Ruy_Lopez_Description,
      OpeningId.queensGambit => strings.Opening_Queens_Gambit_Description,
      OpeningId.sicilian => strings.Opening_Sicilian_Description,
      OpeningId.london => strings.Opening_London_Description,
    };
