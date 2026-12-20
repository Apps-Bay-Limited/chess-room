import 'dart:async';
import 'dart:math' as math;

import 'package:chess_room/features/game_review/game_review_access.dart';
import 'package:chess_room/features/share_result/result_share_section.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/model/in_progress_game.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/chess_view/chess_board_widget.dart';
import 'package:chess_room/views/components/chess_view/game_controls.dart';
import 'package:chess_room/views/components/chess_view/promotion_dialog.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../generated/l10n.dart';
import 'components/chess_view/game_info_and_controls/game_status.dart';
import 'components/chess_view/game_info_and_controls/moves_undo_redo_row/move_list.dart';
import 'components/chess_view/game_info_and_controls/timers.dart';
import 'components/shared/app_page.dart';
import 'components/shared/banner_ad_slot.dart';
import 'components/shared/board_coordinates.dart';
import 'components/shared/game_surface.dart';
import 'components/shared/menu_button.dart';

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
  ChessGame? _routeGame;
  bool _didLeave = false;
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

  void _triggerUndoShortcut(AppModel appModel) {
    final game = appModel.game;
    if (!appModel.allowUndoRedo ||
        game == null ||
        (appModel.playingWithAI && appModel.isAIsTurn)) {
      return;
    }
    final requiredMoves = appModel.playingWithAI ? 2 : 1;
    if (game.board.moveStack.length < requiredMoves) return;
    if (appModel.playingWithAI) {
      game.undoTwoMoves();
    } else {
      game.undoMove();
    }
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
                _triggerUndoShortcut(appModel),
            const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () =>
                _triggerUndoShortcut(appModel),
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
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            _buildMatchContent(context, appModel, constraints),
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
    // iOS reports Reduce Motion separately from Android’s animation flag.
    final reduceMotion = View.of(
      context,
    ).platformDispatcher.accessibilityFeatures.reduceMotion;
    return MediaQuery(
      data: reduceMotion ? media.copyWith(disableAnimations: true) : media,
      child: match,
    );
  }

  Widget _buildMatchContent(
    BuildContext context,
    AppModel appModel,
    BoxConstraints constraints,
  ) {
    final width = constraints.maxWidth;
    final height = constraints.maxHeight;
    final timed = appModel.timeLimit != 0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final checkmateRevealPending =
        appModel.game?.checkmateRevealPending ??
        const AlwaysStoppedAnimation(false);
    // Reserve the coordinate gutter even when hidden to keep the touch grid
    // stationary when the player toggles labels.
    final gutter = BoardCoordinates.gutterHeight(context);
    final controlsHeight =
        2 * kMinTouchTarget +
        2 * AppSpacing.md +
        AppSpacing.lg +
        gutter +
        (timed ? 98 : 40);
    final stackedWidth = (height - controlsHeight).clamp(240.0, 575.0);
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

    final controls = GameControls(
      appModel: appModel,
      compact: sideBySide && boardSide < 440,
    );
    final clocks = Timers(appModel);
    final statusRow = LayoutBuilder(
      builder: (context, constraints) {
        final status = ValueListenableBuilder<bool>(
          valueListenable: checkmateRevealPending,
          builder: (context, pending, _) =>
              GameStatus(showResult: !pending || reduceMotion),
        );
        final coordinates = _BoardCoordinatesButton(
          isSelected: appModel.showBoardCoordinates,
          onPressed: () {
            HapticFeedback.selectionClick();
            unawaited(
              appModel.setShowBoardCoordinates(!appModel.showBoardCoordinates),
            );
          },
        );
        final captionSize = MediaQuery.textScalerOf(context).scale(12);
        if (constraints.maxWidth < 340 || captionSize > 16) {
          return Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [status, coordinates],
          );
        }
        return Row(
          children: [
            Expanded(child: status),
            const SizedBox(width: AppSpacing.sm),
            coordinates,
          ],
        );
      },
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
          visibleRows: sideBySide && !appModel.gameOver && boardSide >= 440
              ? ((boardSide - 340) / 30).floor().clamp(3, 10)
              : 0,
        ),
      ],
      if (appModel.gameOver)
        ValueListenableBuilder<bool>(
          valueListenable: checkmateRevealPending,
          builder: (context, pending, _) {
            if (pending && !reduceMotion) return const SizedBox.shrink();
            return _buildMatchResult(context, appModel, reduceMotion);
          },
        ),
    ];
    if (sideBySide) {
      // A scrollable sidebar keeps the entire board in reach, even while the
      // player reads a long result or uses large accessibility text.
      return Center(
        child: SizedBox(
          height: boardSide + gutter,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: boardSide, child: board),
              const SizedBox(width: gap),
              SizedBox(
                width: panelWidth,
                child: SingleChildScrollView(
                  controller: _matchScrollController,
                  child: Column(
                    children: [
                      statusRow,
                      const SizedBox(height: AppSpacing.sm),
                      clocks,
                      const SizedBox(height: AppSpacing.md),
                      controls,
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
            controls,
            const SizedBox(height: AppSpacing.sm),
            clocks,
            const SizedBox(height: AppSpacing.xs),
            statusRow,
            board,
            ...footer,
          ],
        ),
      ),
    );
  }

  Widget _buildMatchResult(
    BuildContext context,
    AppModel appModel,
    bool reduceMotion,
  ) {
    final finishedGame = appModel.game;
    if (finishedGame == null) return const SizedBox.shrink();
    final strings = S.of(context);
    final result = Column(
      children: [
        const SizedBox(height: AppSpacing.xl),
        LayoutBuilder(
          builder: (context, constraints) {
            final hasReview = appModel.moveReviewRecords.isNotEmpty;
            final showSideBySide =
                hasReview &&
                constraints.maxWidth >= 360 &&
                MediaQuery.textScalerOf(context).scale(16) <= 20;
            final actionWidth = showSideBySide
                ? (constraints.maxWidth - AppSpacing.sm) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MenuButton(
                  key: const ValueKey('rematch-button'),
                  label: strings.Rematch,
                  icon: CupertinoIcons.arrow_2_circlepath,
                  width: actionWidth,
                  onTap: () {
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
                ),
                if (hasReview)
                  MenuButton(
                    key: const ValueKey('review-game-button'),
                    label: strings.Review_Game,
                    icon: CupertinoIcons.chart_bar_alt_fill,
                    width: actionWidth,
                    onTap: () => unawaited(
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
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        ResultShareSection(appModel: appModel),
      ],
    );
    final isCheckmate =
        !appModel.stalemate &&
        appModel.moveMetaList.lastOrNull?.isCheckmate == true;
    if (reduceMotion || !isCheckmate) return result;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppDurations.medium,
      curve: Curves.easeOutCubic,
      child: result,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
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
  final VoidCallback onPressed;

  const _BoardCoordinatesButton({
    required this.isSelected,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? AppColors.accentBright : AppColors.textSecondary;
    return Semantics(
      toggled: isSelected,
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
                  Icon(CupertinoIcons.number, size: 13, color: color),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      S.of(context).Board_Coordinates,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(
                        color: color,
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
    );
  }
}
