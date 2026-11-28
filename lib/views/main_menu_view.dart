import 'dart:async';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:chess_room/features/daily_puzzle/daily_puzzle_page.dart';
import 'package:chess_room/features/daily_puzzle/daily_puzzle_progress.dart';
import 'package:chess_room/features/training/training_hub_page.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/in_app_reviewer_helper.dart';
import 'package:chess_room/views/settings_view.dart';
import 'package:chess_room/views/single_player_page.dart';
import 'package:chess_room/views/chess_view.dart';
import 'package:chess_room/views/components/main_menu_view/confirm_new_game.dart';
import 'package:chess_room/views/components/main_menu_view/home_play_actions.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

import '../generated/l10n.dart';
import '../util/ads_manager.dart';
import '../util/app_design.dart';
import 'components/shared/app_page.dart';
import 'components/shared/banner_ad_slot.dart';
import 'components/shared/game_surface.dart';
import 'package:flutter/services.dart';

class MainMenuView extends StatefulWidget {
  final bool initializeServices;

  const MainMenuView({super.key, this.initializeServices = true});

  @override
  State<MainMenuView> createState() => _MainMenuViewState();
}

class _MainMenuViewState extends State<MainMenuView>
    with WidgetsBindingObserver {
  AppLifecycleReactor? _appLifecycleReactor;
  AppOpenAdManager? _appOpenAdManager;
  AppModel? _appModel;
  PuzzleProgress _dailyProgress =
      const PuzzleProgress(streak: 0, solvedToday: false);
  bool _openingGame = false;
  bool _ready = false;
  late final VoidCallback _practiceListener;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AdsManager.practiceSessionCount.removeListener(_practiceListener);
    _appModel?.purchaseService.removeListener(_handlePremiumChanged);
    _stopAppOpenAds();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _practiceListener = () {
      if (!AdsManager.isPracticeInProgress) _requestRatingAtRest();
    };
    AdsManager.practiceSessionCount.addListener(_practiceListener);
    if (widget.initializeServices) {
      unawaited(InAppReviewHelper.shared.initialize());
    }
    _refreshDailyProgress();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final appModel = context.read<AppModel>();
      await appModel.initialization;
      if (mounted) setState(() => _ready = true);
    });

    if (!kIsWeb && widget.initializeServices) {
      _initAppServices();
    }
  }

  void _requestRatingAtRest() {
    if (!widget.initializeServices || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final model = context.read<AppModel>();
      unawaited(InAppReviewHelper.shared.maybeRequestReview(
        isBlocked: () =>
            !mounted ||
            WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed ||
            !(ModalRoute.of(context)?.isCurrent ?? false) ||
            model.gameInProgress ||
            AdsManager.isPracticeInProgress ||
            AdsManager.isFullScreenAdShowing ||
            model.purchaseService.isStoreFlowActive,
      ));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshDailyProgress();
  }

  Future<void> _refreshDailyProgress() async {
    try {
      final progress =
          await SharedPreferencesPuzzleProgressStore().load(DateTime.now());
      if (mounted) setState(() => _dailyProgress = progress);
    } catch (_) {
      // Keep Home usable and retain its last known progress if local storage
      // is unavailable or contains values written with an incompatible type.
    }
  }

  Future<void> _openGame(AppModel appModel, {bool resume = false}) async {
    if (_openingGame) return;
    setState(() => _openingGame = true);
    try {
      await appModel.initialization;
      if (!mounted) return;
      if (resume) {
        final restored = await appModel.resumeGame(context);
        if (!mounted) return;
        if (!restored) {
          await showCupertinoDialog<void>(
            context: context,
            builder: (dialogContext) => CupertinoAlertDialog(
              content: Text(S.of(context).Resume_Game_Unavailable),
              actions: [
                CupertinoDialogAction(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(S.of(context).Done),
                ),
              ],
            ),
          );
          return;
        }
      } else {
        if (!await confirmNewGame(context, appModel) || !mounted) return;
        await appModel.prepareQuickPlay();
        if (!mounted) return;
        appModel.newGame(context, notify: false);
      }
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        CupertinoPageRoute(builder: (_) => ChessView(appModel: appModel)),
      );
    } finally {
      if (mounted) setState(() => _openingGame = false);
      _requestRatingAtRest();
    }
  }

  Future<void> _openDailyPuzzle(AppModel appModel) async {
    await Navigator.push<void>(
      context,
      CupertinoPageRoute(
        builder: (_) => DailyPuzzlePage(pieceTheme: appModel.pieceTheme),
      ),
    );
    if (mounted) await _refreshDailyProgress();
    _requestRatingAtRest();
  }

  Future<void> _openSetup(AppModel model, int players) async {
    model.setPlayerCount(players);
    await Navigator.push<void>(
      context,
      CupertinoPageRoute(builder: (_) => const SinglePlayerView()),
    );
    _requestRatingAtRest();
  }

  Future<void> _initAppServices() async {
    // Show ATT prompt after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        return;
      }

      _appModel = Provider.of<AppModel>(context, listen: false);
      _appModel?.purchaseService.addListener(_handlePremiumChanged);
      await _appModel!.purchaseInitialization;
      if (!mounted) {
        return;
      }

      AdsManager.setAdsRemoved(_appModel!.isPremium);
      if (_appModel!.isPremium || !AdsManager.isSupportedPlatform) {
        _stopAppOpenAds();
        return;
      }

      final consentAllowsAds = await AdsManager.gatherConsent();
      if (!mounted) {
        return;
      }
      if (!consentAllowsAds) {
        return;
      }

      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final status =
            await AppTrackingTransparency.trackingAuthorizationStatus;
        if (status == TrackingStatus.notDetermined) {
          await AppTrackingTransparency.requestTrackingAuthorization();
        }
      }

      await AdsManager.initialize(adsRemoved: _appModel!.isPremium);
      if (!mounted) {
        return;
      }

      _appOpenAdManager = AppOpenAdManager()..loadAd();
      _appLifecycleReactor = AppLifecycleReactor(
        appOpenAdManager: _appOpenAdManager!,
        isGameInProgress: () => _appModel!.gameInProgress,
        isPurchaseFlowActive: () =>
            _appModel!.purchaseService.isStoreFlowActive,
      );
      WidgetsBinding.instance.addObserver(_appLifecycleReactor!);
    });
  }

  void _handlePremiumChanged() {
    final appModel = _appModel;
    if (appModel == null) {
      return;
    }

    AdsManager.setAdsRemoved(appModel.isPremium);
    AdsManager.setPurchaseFlowActive(
        appModel.purchaseService.isStoreFlowActive);
    if (appModel.isPremium) {
      _stopAppOpenAds();
    }
  }

  void _stopAppOpenAds() {
    final reactor = _appLifecycleReactor;
    if (reactor != null) {
      WidgetsBinding.instance.removeObserver(reactor);
      _appLifecycleReactor = null;
    }
    _appOpenAdManager?.dispose();
    _appOpenAdManager = null;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppModel>(
      builder: (context, appModel, child) {
        final strings = S.of(context);
        return AppPage(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  child: AppContent(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xff352E22),
                                    AppColors.surface,
                                  ],
                                ),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                border: Border.all(
                                  color: AppColors.accentBorder,
                                  width: 1.1,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x33D0AD7A),
                                    blurRadius: 12,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Image.asset(
                                'assets/images/chess-piece.png',
                                fit: BoxFit.contain,
                                excludeFromSemantics: true,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    strings.Chess_Room,
                                    style: AppTypography.title,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    strings.Home_Subtitle,
                                    style: AppTypography.caption.copyWith(
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Semantics(
                              label: strings.Settings,
                              button: true,
                              child: TactilePress(
                                child: CupertinoButton(
                                  key: const ValueKey('settings-button'),
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(
                                    kMinTouchTarget,
                                    kMinTouchTarget,
                                  ),
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    Navigator.push(
                                      context,
                                      CupertinoPageRoute(
                                        builder: (context) =>
                                            SettingsView(appModel: appModel),
                                      ),
                                    );
                                  },
                                  child: Container(
                                    width: 44,
                                    height: 44,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceElevated,
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.md),
                                      border: Border.all(
                                        color: AppColors.dividerSoft,
                                        width: 0.85,
                                      ),
                                    ),
                                    child: const Icon(
                                      CupertinoIcons.gear_alt_fill,
                                      color: AppColors.accent,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        HomePlayActions(
                          hasSavedGame: appModel.hasResumableGame,
                          solvedToday: _dailyProgress.solvedToday,
                          streak: _dailyProgress.streak,
                          isLoading: !_ready || _openingGame,
                          onContinue: () => _openGame(appModel, resume: true),
                          onQuickPlay: () => _openGame(appModel),
                          onDailyPuzzle: () => _openDailyPuzzle(appModel),
                        ),
                        const SizedBox(height: 20),
                        GameSectionLabel(strings.Home_Play_Options),
                        const SizedBox(height: 10),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final scale =
                                MediaQuery.textScalerOf(context).scale(16) / 16;
                            final sideBySide =
                                scale <= 1.35 && constraints.maxWidth >= 300;
                            final aiTile = _HomeModeTile(
                              key: const ValueKey('vs-ai-button'),
                              title: strings.Vs_AI_Player,
                              detail: strings.Home_AI_Description,
                              icon: CupertinoIcons.slider_horizontal_3,
                              compact: sideBySide,
                              onTap: () => _openSetup(appModel, 1),
                            );
                            final twoPlayerTile = _HomeModeTile(
                              key: const ValueKey('two-players-button'),
                              title: strings.Two_Players,
                              detail: strings.Home_Local_Description,
                              icon: CupertinoIcons.person_2_fill,
                              compact: sideBySide,
                              onTap: () => _openSetup(appModel, 2),
                            );
                            if (sideBySide) {
                              return IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(child: aiTile),
                                    const SizedBox(width: 10),
                                    Expanded(child: twoPlayerTile),
                                  ],
                                ),
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                aiTile,
                                const SizedBox(height: 10),
                                twoPlayerTile,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        _HomeDestination(
                          key: const ValueKey('training-button'),
                          title: strings.Training,
                          detail: strings.Home_Training_Description,
                          icon: CupertinoIcons.book_fill,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.push(
                              context,
                              CupertinoPageRoute(
                                builder: (context) => TrainingHubPage(
                                  pieceTheme: appModel.pieceTheme,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const BannerAdSlot(),
            ],
          ),
        );
      },
    );
  }
}

class _HomeModeTile extends StatelessWidget {
  final String title;
  final String detail;
  final IconData icon;
  final bool compact;
  final VoidCallback onTap;

  const _HomeModeTile({
    super.key,
    required this.title,
    required this.detail,
    required this.icon,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (!compact) {
      return _HomeDestination(
        title: title,
        detail: detail,
        icon: icon,
        onTap: onTap,
      );
    }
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconMedallion(icon: icon, size: 34, iconSize: 17),
                  const Spacer(),
                  const Icon(
                    CupertinoIcons.chevron_forward,
                    color: AppColors.textSecondary,
                    size: 14,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: AppTypography.cardTitle,
              ),
              const SizedBox(height: 3),
              Text(
                detail,
                style: AppTypography.caption.copyWith(height: 1.35),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeDestination extends StatelessWidget {
  final String title;
  final String detail;
  final IconData icon;
  final VoidCallback onTap;

  const _HomeDestination({
    super.key,
    required this.title,
    required this.detail,
    required this.icon,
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              IconMedallion(icon: icon, size: 38, iconSize: 18),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.cardTitle),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: AppTypography.caption.copyWith(
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(
                CupertinoIcons.chevron_forward,
                color: AppColors.textSecondary,
                size: 15,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
