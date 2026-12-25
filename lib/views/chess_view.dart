import 'dart:async';
import 'dart:math' as math;

import 'package:chess_room/features/game_review/game_review_access.dart';
import 'package:chess_room/features/share_result/result_share_section.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/in_progress_game.dart';
import 'package:chess_room/model/match_result.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/chess_view/chess_board_widget.dart';
import 'package:chess_room/views/components/chess_view/game_controls.dart';
import 'package:chess_room/views/components/chess_view/match_result_panel.dart';
import 'package:chess_room/views/components/chess_view/promotion_dialog.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../generated/l10n.dart';
import 'components/chess_view/game_info_and_controls/game_status.dart';
import 'components/chess_view/game_info_and_controls/moves_undo_redo_row/move_list.dart';
import 'components/chess_view/game_info_and_controls/timer_widget.dart';
import 'components/chess_view/game_info_and_controls/timers.dart';
import 'components/shared/app_page.dart';
import 'components/shared/banner_ad_slot.dart';
import 'components/shared/board_coordinates.dart';
import 'components/shared/game_surface.dart';

class ChessView extends StatefulWidget {
  final AppModel appModel;

  const ChessView({super.key, required this.appModel});

  @override
  _ChessViewState createState() => _ChessViewState(appModel);
}

class _ChessViewState extends State<ChessView> with WidgetsBindingObserver {
  AppModel appModel;
  final _matchScrollController = ScrollController();
  // Reparent the live Flame widget when the window crosses the layout breakpoint.
  final _boardKey = GlobalKey();
  final _shareKey = GlobalKey<ResultShareSectionState>();
  ChessGame? _routeGame;
  bool _didLeave = false;
  bool _resultShown = false;
  Widget? _lastRenderedView;

  _ChessViewState(this.appModel);

  @override
  void initState() {
    super.initState();
    _routeGame = appModel.game;
    if (menuOrientations.isNotEmpty) {
      unawaited(SystemChrome.setPreferredOrientations(const []));
    }
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_didLeave || !identical(appModel.game, _routeGame)) return;
    if (state == AppLifecycleState.resumed) {
      appModel.resumeGameSession();
    } else {
      _routeGame?.finishAnimations();
      unawaited(appModel.pauseGame());
    }
  }

  @override
  void didChangeAccessibilityFeatures() {
    if (!_didLeave) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _leaveGame();
    _matchScrollController.dispose();
    super.dispose();
  }

  void _leaveGame() {
    if (_didLeave) return;
    _didLeave = true;
    if (identical(appModel.game, _routeGame)) {
      if (menuOrientations.isNotEmpty) {
        unawaited(SystemChrome.setPreferredOrientations(menuOrientations));
      }
      appModel.exitChessView(notify: false);
    }
  }

  /// Takes the last move back, or against the AI the last two. Null when the
  /// player may not or there is nothing to take back.
  VoidCallback? _undoAction(AppModel appModel) {
    final game = appModel.game;
    if (!appModel.allowUndoRedo ||
        game == null ||
        (appModel.playingWithAI && appModel.isAIsTurn)) {
      return null;
    }
    final moves = game.board.moveStack.length;
    if (appModel.playingWithAI) return moves >= 2 ? game.undoTwoMoves : null;
    return moves >= 1 ? game.undoMove : null;
  }

  void _triggerRedoShortcut(AppModel appModel) {
    final game = appModel.game;
    if (!appModel.allowUndoRedo ||
        game == null ||
        (appModel.playingWithAI && appModel.isAIsTurn)) {
      return;
    }
    final requiredMoves = appModel.playingWithAI ? 2 : 1;
    if (game.board.redoStack.length < requiredMoves) return;
    if (appModel.playingWithAI) {
      game.redoTwoMoves();
    } else {
      game.redoMove();
    }
  }

  void _triggerTipShortcut(AppModel appModel) {
    final game = appModel.game;
    if (game == null ||
        appModel.gameOver ||
        !appModel.showTipButton ||
        appModel.isAIsTurn ||
        appModel.tipInProgress) {
      return;
    }
    unawaited(game.showTip());
  }

  @override
  Widget build(BuildContext context) {
    final match = Consumer<AppModel>(
      builder: (context, appModel, child) {
        // Keep the outgoing route bound to its original GameWidget while its
        // pop animation finishes. A new match may already be opening on Home.
        if (_didLeave) return _lastRenderedView ?? const SizedBox.shrink();
        // Reset creates a new game in this route. An outgoing route must never
        // take ownership of a match started after it was popped.
        if (!_didLeave && (ModalRoute.of(context)?.isCurrent ?? true)) {
          _routeGame = appModel.game;
        }
        if (appModel.promotionRequested) {
          appModel.promotionRequested = false;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && identical(appModel.game, _routeGame)) {
              _showPromotionDialog(appModel);
            }
          });
        }
        final strings = S.of(context);
        return _lastRenderedView = CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): () =>
                _undoAction(appModel)?.call(),
            const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () =>
                _undoAction(appModel)?.call(),
            const SingleActivator(
              LogicalKeyboardKey.keyZ,
              meta: true,
              shift: true,
            ): () =>
                _triggerRedoShortcut(appModel),
            const SingleActivator(LogicalKeyboardKey.keyY, control: true): () =>
                _triggerRedoShortcut(appModel),
            const SingleActivator(LogicalKeyboardKey.keyH): () =>
                _triggerTipShortcut(appModel),
            const SingleActivator(LogicalKeyboardKey.keyC): () => unawaited(
              appModel.setShowBoardCoordinates(!appModel.showBoardCoordinates),
            ),
          },
          child: Focus(
            autofocus: true,
            child: PopScope(
              onPopInvokedWithResult: (didPop, result) {
                if (didPop) _leaveGame();
              },
              child: AppPage(
                title: appModel.playingWithAI
                    ? strings.Chess_Room
                    : strings.Two_Players,
                leading: CupertinoNavigationBarBackButton(
                  onPressed: withUiSound(context, () => Navigator.pop(context)),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: ValueListenableBuilder<bool>(
                        valueListenable:
                            appModel.game?.resultPending ??
                            const AlwaysStoppedAnimation(false),
                        builder: (context, pending, _) => LayoutBuilder(
                          builder: (context, constraints) => _buildMatchContent(
                            context,
                            appModel,
                            constraints,
                            showResult:
                                appModel.gameOver &&
                                (!pending ||
                                    MediaQuery.disableAnimationsOf(context)),
                          ),
                        ),
                      ),
                    ),
                    const BannerAdSlot(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(disableAnimations: reduceMotionOf(context)),
      child: match,
    );
  }

  Widget _buildMatchContent(
    BuildContext context,
    AppModel appModel,
    BoxConstraints constraints, {
    required bool showResult,
  }) {
    final width = constraints.maxWidth;
    final height = constraints.maxHeight;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final clocksHeight = TimerWidget.heightOf(
      context,
      showTime: appModel.timeLimit != 0,
    );
    // Reserve the coordinate gutter even when hidden to keep the touch grid
    // stationary when the player toggles labels.
    final gutter = BoardCoordinates.gutterHeight(context);
    // Everything around the board. None of it changes size during a match, so
    // the board never moves under the player's finger.
    double heightAroundBoard(int controlRows) =>
        AppSpacing.md +
        GameControls.heightOf(controlRows) +
        AppSpacing.sm +
        clocksHeight +
        AppSpacing.xs +
        kMinTouchTarget +
        gutter;
    final fullWidth = math.min(width - 2 * AppSpacing.xl, 575.0);
    var controlRows = GameControls.rowsFor(context, appModel, fullWidth);
    // A larger board is worth more than the suggestion button's label.
    if (height - heightAroundBoard(controlRows) < fullWidth) controlRows = 1;
    final stackedWidth = (height - heightAroundBoard(controlRows)).clamp(
      240.0,
      575.0,
    );
    const gap = AppSpacing.xl + AppSpacing.xs;
    final usableWidth = width - 2 * AppSpacing.xl - gap;
    final maxBoard = math.min(680.0, height - 2 * AppSpacing.md - gutter);
    final panelWidth = math
        .max(usableWidth * 0.36, usableWidth - maxBoard)
        .clamp(248.0, 390.0);
    final boardSide = math.min(maxBoard, usableWidth - panelWidth);
    final sideBySide =
        width >= 560 &&
        width > height &&
        boardSide > 0 &&
        (boardSide >= stackedWidth || height < 480);
    if (sideBySide) {
      controlRows =
          boardSide < 440 && GameControls.iconsFit(appModel, panelWidth)
          ? 1
          : GameControls.rowsFor(context, appModel, panelWidth);
    }
    final controlsHeight = GameControls.heightOf(controlRows);
    _scrollToNewResult(showResult, reduceMotion: reduceMotion);

    final controls = GameControls(
      appModel: appModel,
      singleRow: controlRows == 1,
    );
    final clocks = Timers(appModel);
    final statusRow = SizedBox(
      height: kMinTouchTarget,
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            Expanded(child: GameStatus(showResult: showResult)),
            const SizedBox(width: AppSpacing.sm),
            _BoardCoordinatesButton(
              isSelected: appModel.showBoardCoordinates,
              iconOnly:
                  constraints.maxWidth < 340 ||
                  MediaQuery.textScalerOf(context).scale(12) > 16,
              onPressed: () {
                HapticFeedback.selectionClick();
                unawaited(
                  appModel.setShowBoardCoordinates(
                    !appModel.showBoardCoordinates,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
    final board = ChessBoardWidget(
      appModel,
      key: _boardKey,
      showCoordinates: appModel.showBoardCoordinates,
    );
    final footer = <Widget>[
      if (appModel.showMoveHistory && appModel.moveMetaList.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.md),
        MoveList(
          appModel,
          showResult: showResult,
          visibleRows: sideBySide && !showResult && boardSide >= 440
              ? ((boardSide - 340) / 30).floor().clamp(3, 10)
              : 0,
        ),
      ],
      if (showResult) ...[
        const SizedBox(height: AppSpacing.xl),
        _FadeIn(
          child: ResultShareSection(key: _shareKey, appModel: appModel),
        ),
      ],
    ];

    if (sideBySide) {
      final resultHeight = MatchResultPanel.heightOf(context);
      // Usually the result takes the place of the controls. A short window
      // shows it first instead, where it needs no scrolling.
      final resultInPlace =
          kMinTouchTarget +
              AppSpacing.sm +
              clocksHeight +
              AppSpacing.md +
              resultHeight <=
          boardSide + gutter;
      final result = showResult ? _buildResultPanel(context, appModel) : null;
      return Center(
        child: SizedBox(
          height: boardSide + gutter,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: boardSide, child: board),
              const SizedBox(width: gap),
              // A scrollable sidebar keeps the entire board in reach, even
              // while the player uses large accessibility text.
              SizedBox(
                width: panelWidth,
                child: SingleChildScrollView(
                  controller: _matchScrollController,
                  child: Column(
                    children: [
                      if (result != null && !resultInPlace) ...[
                        SizedBox(
                          height: resultHeight,
                          child: _FadeIn(child: result),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      statusRow,
                      const SizedBox(height: AppSpacing.sm),
                      clocks,
                      if (result == null || resultInPlace) ...[
                        const SizedBox(height: AppSpacing.md),
                        _ResultSwitcher(
                          liveHeight: controlsHeight,
                          live: controls,
                          resultHeight: resultHeight,
                          result: result,
                        ),
                      ],
                      ...footer,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // The result covers the controls, and the clocks too where a small screen
    // or large text leaves it no room otherwise.
    final coversClocks = !MatchResultPanel.fits(context, controlsHeight);
    final slotHeight =
        controlsHeight + (coversClocks ? AppSpacing.sm + clocksHeight : 0);
    final clocksBelow = <Widget>[const SizedBox(height: AppSpacing.sm), clocks];
    return SingleChildScrollView(
      controller: _matchScrollController,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        AppSpacing.lg,
      ),
      child: AppContent(
        maxWidth: stackedWidth,
        child: Column(
          children: [
            _ResultSwitcher(
              liveHeight: slotHeight,
              live: coversClocks
                  ? Column(children: [controls, ...clocksBelow])
                  : controls,
              resultHeight: slotHeight,
              result: showResult ? _buildResultPanel(context, appModel) : null,
            ),
            if (!coversClocks) ...clocksBelow,
            const SizedBox(height: AppSpacing.xs),
            statusRow,
            board,
            ...footer,
          ],
        ),
      ),
    );
  }

  /// Brings the result into view if the player had scrolled down.
  void _scrollToNewResult(bool showResult, {required bool reduceMotion}) {
    if (_resultShown == showResult) return;
    _resultShown = showResult;
    if (!showResult) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_matchScrollController.hasClients ||
          _matchScrollController.offset <= 0) {
        return;
      }
      if (reduceMotion) {
        _matchScrollController.jumpTo(0);
      } else {
        unawaited(
          _matchScrollController.animateTo(
            0,
            duration: AppDurations.medium,
            curve: Curves.easeOutCubic,
          ),
        );
      }
    });
  }

  Widget? _buildResultPanel(BuildContext context, AppModel appModel) {
    final finishedGame = appModel.game;
    if (finishedGame == null) return null;
    return MatchResultPanel(
      result: MatchResult.of(appModel, S.of(context)),
      pieceTheme: appModel.pieceTheme,
      onRematch: () {
        if (_didLeave ||
            !(ModalRoute.of(context)?.isCurrent ?? true) ||
            !appModel.rematch(context, finishedGame)) {
          return;
        }
        _routeGame = appModel.game;
        if (_matchScrollController.hasClients) {
          _matchScrollController.jumpTo(0);
        }
      },
      onReview: appModel.moveReviewRecords.isEmpty
          ? null
          : () => unawaited(
              openGameReview(
                context,
                records: appModel.moveReviewRecords,
                pieceTheme: appModel.pieceTheme,
                moves: finishedGame.board.moveStack
                    .map(InProgressGame.copyStackMove)
                    .map(moveToUci)
                    .toList(growable: false),
                reviewPlayer: appModel.playingWithAI
                    ? appModel.playerSide
                    : null,
              ),
            ),
      onShare: (origin) async =>
          await _shareKey.currentState?.share(origin: origin),
      onUndo: _undoAction(appModel),
    );
  }

  void _showPromotionDialog(AppModel appModel) {
    showCupertinoDialog(
      context: context,
      builder: (BuildContext context) {
        return PromotionDialog(appModel);
      },
    );
  }
}

class _BoardCoordinatesButton extends StatelessWidget {
  final bool isSelected;
  final bool iconOnly;
  final VoidCallback onPressed;

  const _BoardCoordinatesButton({
    required this.isSelected,
    required this.iconOnly,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? AppColors.accentBright : AppColors.textSecondary;
    final label = S.of(context).Board_Coordinates;
    final button = Semantics(
      toggled: isSelected,
      label: iconOnly ? label : null,
      child: TactilePress(
        child: CupertinoButton(
          key: const ValueKey('board-coordinates-button'),
          padding: EdgeInsets.zero,
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
          onPressed: withUiSound(context, onPressed, sound: UiSound.selection),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: isSelected ? AppColors.accentSoft : AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: isSelected ? AppColors.accent : AppColors.dividerSoft,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.number,
                    size: iconOnly ? 16 : 13,
                    color: color,
                  ),
                  if (!iconOnly) ...[
                    const SizedBox(width: 5),
                    Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: AppTypography.caption.copyWith(
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!iconOnly) return button;
    return Tooltip(message: label, excludeFromSemantics: true, child: button);
  }
}

/// Swaps the live controls for the result in one slot.
class _ResultSwitcher extends StatelessWidget {
  final double liveHeight;
  final Widget live;
  final double resultHeight;
  final Widget? result;

  const _ResultSwitcher({
    required this.liveHeight,
    required this.live,
    required this.resultHeight,
    required this.result,
  });

  @override
  Widget build(BuildContext context) {
    final height = result == null ? liveHeight : resultHeight;
    return SizedBox(
      height: height,
      child: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppDurations.medium,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [
            // What is fading out no longer answers to a tap.
            for (final child in previous)
              ExcludeSemantics(
                key: child.key,
                child: IgnorePointer(child: child),
              ),
            ?current,
          ],
        ),
        child: OverflowBox(
          key: ValueKey(result != null),
          // Keeps its own size while the slot already has that of the other.
          alignment: Alignment.topCenter,
          minHeight: height,
          maxHeight: height,
          child: result ?? live,
        ),
      ),
    );
  }
}

class _FadeIn extends StatelessWidget {
  final Widget child;

  const _FadeIn({required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppDurations.medium,
      curve: Curves.easeOutCubic,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: child,
    );
  }
}
