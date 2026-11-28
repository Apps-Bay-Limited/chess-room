import 'dart:async';

import 'package:chess_room/features/game_review/game_review_access.dart';
import 'package:chess_room/features/share_result/result_share_section.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/chess_view/chess_board_widget.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls.dart';
import 'package:chess_room/views/components/chess_view/game_tip_button.dart';
import 'package:chess_room/views/components/chess_view/promotion_dialog.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../generated/l10n.dart';
import 'components/chess_view/game_info_and_controls/game_status.dart';
import 'components/shared/app_page.dart';
import 'components/shared/banner_ad_slot.dart';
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
  ChessGame? _routeGame;
  bool _didLeave = false;
  Widget? _lastRenderedView;
  bool _showCoordinates = false;

  _ChessViewState(this.appModel);

  @override
  void initState() {
    super.initState();
    _routeGame = appModel.game;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_didLeave || !identical(appModel.game, _routeGame)) return;
    if (state == AppLifecycleState.resumed) {
      appModel.resumeGameSession();
    } else {
      unawaited(appModel.pauseGame());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _leaveGame();
    super.dispose();
  }

  void _leaveGame() {
    if (_didLeave) return;
    _didLeave = true;
    if (identical(appModel.game, _routeGame)) {
      appModel.exitChessView(notify: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppModel>(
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
        return _lastRenderedView = PopScope(
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) _leaveGame();
          },
          child: AppPage(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      _showCoordinates ? 26 : 18,
                      8,
                      18,
                      14,
                    ),
                    child: AppContent(
                      maxWidth: 600,
                      child: Column(
                        children: [
                          GameInfoAndControls(appModel: appModel),
                          const SizedBox(height: 8),
                          // Compact HUD strip: turn status + coordinates toggle.
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final status = GameStatus();
                              final coordsBtn = Semantics(
                                toggled: _showCoordinates,
                                label: strings.Board_Coordinates,
                                child: TactilePress(
                                  child: CupertinoButton(
                                    key: const ValueKey(
                                        'board-coordinates-button'),
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(
                                        kMinTouchTarget, kMinTouchTarget),
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _showCoordinates =
                                          !_showCoordinates);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _showCoordinates
                                            ? AppColors.accentSoft
                                            : AppColors.surfaceElevated,
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.pill),
                                        border: Border.all(
                                          color: _showCoordinates
                                              ? AppColors.accent
                                              : AppColors.dividerSoft,
                                          width: 0.9,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            CupertinoIcons.number,
                                            size: 14,
                                            color: _showCoordinates
                                                ? AppColors.accentBright
                                                : AppColors.textSecondary,
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              strings.Board_Coordinates,
                                              style: TextStyle(
                                                fontFamily:
                                                    AppTypography.fontFamily,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: _showCoordinates
                                                    ? AppColors.accentBright
                                                    : AppColors.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                              return SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [status, coordsBtn],
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 6),
                          ChessBoardWidget(
                            appModel,
                            showCoordinates: _showCoordinates,
                          ),
                          if (!appModel.gameOver && appModel.showTipButton) ...[
                            const SizedBox(height: 14),
                            GameTipButton(
                              key: const ValueKey('game-tip-button'),
                              label: strings.Tip,
                              isLoading: appModel.tipInProgress,
                              onTap:
                                  appModel.isAIsTurn || appModel.tipInProgress
                                      ? null
                                      : appModel.game?.showTip,
                            ),
                          ],
                          if (appModel.gameOver) ...[
                            const SizedBox(height: 18),
                            if (appModel.moveReviewRecords.isNotEmpty) ...[
                              MenuButton(
                                key: const ValueKey('review-game-button'),
                                label: strings.Review_Game,
                                icon: CupertinoIcons.chart_bar_alt_fill,
                                width: double.infinity,
                                onTap: () => unawaited(openGameReview(
                                  context,
                                  records: appModel.moveReviewRecords,
                                  pieceTheme: appModel.pieceTheme,
                                )),
                              ),
                              const SizedBox(height: 16),
                            ],
                            ResultShareSection(appModel: appModel),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const BannerAdSlot(),
              ],
            ),
          ),
        );
      },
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
