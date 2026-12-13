import 'dart:async';

import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_game.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';

import 'rounded_icon_button.dart';

/// Prompts to resign the current match while pausing the clock safely.
class ResignGameButton extends StatelessWidget {
  final AppModel appModel;

  const ResignGameButton({super.key, required this.appModel});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return _MatchActionButton(
      buttonKey: const ValueKey('resign-game-button'),
      cancelKey: const ValueKey('cancel-resign-button'),
      confirmKey: const ValueKey('confirm-resign-button'),
      appModel: appModel,
      icon: CupertinoIcons.flag,
      label: strings.Resign,
      dialogTitle: strings.Resign_Game_Title,
      dialogMessage: strings.Resign_Game_Message,
      confirmLabel: strings.Resign,
      isDestructive: true,
      onConfirm: appModel.resign,
    );
  }
}

/// Prompts both players in a local match to agree to a draw.
class OfferDrawButton extends StatelessWidget {
  final AppModel appModel;

  const OfferDrawButton({super.key, required this.appModel});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return _MatchActionButton(
      buttonKey: const ValueKey('offer-draw-button'),
      cancelKey: const ValueKey('cancel-draw-button'),
      confirmKey: const ValueKey('confirm-draw-button'),
      appModel: appModel,
      icon: CupertinoIcons.equal_circle,
      label: strings.Offer_Draw,
      dialogTitle: strings.Offer_Draw_Title,
      dialogMessage: strings.Offer_Draw_Message,
      confirmLabel: strings.Agree_Draw,
      isDestructive: false,
      onConfirm: appModel.agreeDraw,
    );
  }
}

class _MatchActionButton extends StatefulWidget {
  final Key buttonKey;
  final Key cancelKey;
  final Key confirmKey;
  final AppModel appModel;
  final IconData icon;
  final String label;
  final String dialogTitle;
  final String dialogMessage;
  final String confirmLabel;
  final bool isDestructive;
  final VoidCallback onConfirm;

  const _MatchActionButton({
    required this.buttonKey,
    required this.cancelKey,
    required this.confirmKey,
    required this.appModel,
    required this.icon,
    required this.label,
    required this.dialogTitle,
    required this.dialogMessage,
    required this.confirmLabel,
    required this.isDestructive,
    required this.onConfirm,
  });

  @override
  State<_MatchActionButton> createState() => _MatchActionButtonState();
}

class _MatchActionButtonState extends State<_MatchActionButton>
    with WidgetsBindingObserver {
  bool _confirming = false;
  ChessGame? _confirmingGame;
  ModalRoute<dynamic>? _ownerRoute;
  ModalRoute<dynamic>? _dialogRoute;
  NavigatorState? _dialogNavigator;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final dialog = _dialogRoute;
    final navigator = _dialogNavigator;
    if (dialog != null && navigator != null) {
      scheduleMicrotask(() {
        if (navigator.mounted && dialog.isActive) {
          navigator.removeRoute(dialog);
        }
      });
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_confirming &&
        identical(widget.appModel.game, _confirmingGame) &&
        (_ownerRoute?.isActive ?? mounted)) {
      unawaited(widget.appModel.pauseGame(notify: false));
    }
  }

  bool get _ownsCurrentMatch =>
      mounted &&
      identical(widget.appModel.game, _confirmingGame) &&
      (_ownerRoute?.isCurrent ?? true);

  Future<void> _confirmAction() async {
    final appModel = widget.appModel;
    final game = appModel.game;
    if (_confirming || game == null || appModel.gameOver) return;
    final ownerRoute = ModalRoute.of(context);
    if (ownerRoute != null && !ownerRoute.isCurrent) return;
    _confirmingGame = game;
    _ownerRoute = ownerRoute;
    final wasPaused = appModel.isGamePaused;
    setState(() => _confirming = true);

    try {
      await appModel.pauseGame();
      if (!mounted || !_ownsCurrentMatch) return;
      final strings = S.of(context);
      var answered = false;
      final confirmed = await showCupertinoDialog<bool>(
        context: context,
        builder: (dialogContext) {
          _dialogRoute = ModalRoute.of(dialogContext);
          _dialogNavigator = Navigator.of(dialogContext);
          void answer(bool value) {
            if (answered ||
                !dialogContext.mounted ||
                !(ModalRoute.of(dialogContext)?.isCurrent ?? false)) {
              return;
            }
            answered = true;
            playUiSound(dialogContext);
            Navigator.of(dialogContext).pop(value);
          }

          return PopScope<bool>(
            onPopInvokedWithResult: (didPop, result) {
              if (didPop) answered = true;
            },
            child: CupertinoAlertDialog(
              title: Text(widget.dialogTitle),
              content: Text(widget.dialogMessage),
              actions: [
                CupertinoDialogAction(
                  key: widget.cancelKey,
                  isDefaultAction: true,
                  onPressed: () => answer(false),
                  child: Text(strings.Cancel),
                ),
                CupertinoDialogAction(
                  key: widget.confirmKey,
                  isDestructiveAction: widget.isDestructive,
                  onPressed: () => answer(true),
                  child: Text(widget.confirmLabel),
                ),
              ],
            ),
          );
        },
      );
      if (!mounted || !_ownsCurrentMatch) return;
      if (confirmed == true) {
        widget.onConfirm();
      } else if (!wasPaused &&
          (WidgetsBinding.instance.lifecycleState == null ||
              WidgetsBinding.instance.lifecycleState ==
                  AppLifecycleState.resumed)) {
        appModel.resumeGameSession();
      }
    } finally {
      _confirmingGame = null;
      _ownerRoute = null;
      _dialogRoute = null;
      _dialogNavigator = null;
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled =
        !_confirming &&
        widget.appModel.game != null &&
        !widget.appModel.gameOver;
    return RoundedIconButton(
      key: widget.buttonKey,
      icon: widget.icon,
      label: widget.label,
      onPressed: enabled ? _confirmAction : null,
    );
  }
}
