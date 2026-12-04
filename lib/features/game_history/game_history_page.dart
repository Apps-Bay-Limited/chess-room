import 'package:chess_room/features/game_history/game_replay_page.dart';
import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/features/game_review/game_review_access.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/util/premium.dart';
import 'package:chess_room/views/components/premium/premium_locked_panel.dart';
import 'package:chess_room/views/components/premium/premium_scope.dart';
import 'package:chess_room/views/components/shared/app_page.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class GameHistoryPage extends StatefulWidget {
  final GameHistoryStore store;
  final String pieceTheme;

  const GameHistoryPage({
    super.key,
    required this.store,
    this.pieceTheme = 'Classic',
  });

  @override
  State<GameHistoryPage> createState() => _GameHistoryPageState();
}

class _GameHistoryPageState extends State<GameHistoryPage> {
  List<SavedGame> _games = const [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _deletePending = false;
  bool _importPending = false;
  bool _messageOpen = false;
  int _loadRevision = 0;

  @override
  void initState() {
    super.initState();
    _loadGames();
  }

  Future<void> _loadGames() async {
    final revision = ++_loadRevision;
    try {
      final games = await widget.store.loadGames();
      if (!mounted || revision != _loadRevision) return;
      setState(() {
        _games = games;
        _loading = false;
        _loadFailed = false;
      });
    } catch (_) {
      if (!mounted || revision != _loadRevision) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _importPgn() async {
    if (_importPending || _deletePending) return;
    setState(() => _importPending = true);
    try {
      final pgn = await showCupertinoDialog<String>(
        context: context,
        builder: (_) => const _PgnImportDialog(),
      );
      if (pgn == null || pgn.trim().isEmpty || !mounted) return;
      await widget.store.saveGame(SavedGame.fromPgn(pgn));
      if (!mounted) return;
      await _loadGames();
      if (mounted) _showMessage(S.of(context).PGN_Imported);
    } on FormatException {
      if (mounted) _showMessage(S.of(context).PGN_Invalid);
    } catch (_) {
      if (mounted) _showMessage(S.of(context).Local_Data_Unavailable);
    } finally {
      if (mounted) setState(() => _importPending = false);
    }
  }

  Future<void> _exportPgn(SavedGame game) async {
    await Clipboard.setData(ClipboardData(text: game.pgn));
    if (mounted) _showMessage(S.of(context).PGN_Copied);
  }

  void _showMessage(String message) {
    if (_messageOpen) return;
    _messageOpen = true;
    var answered = false;
    showCupertinoDialog<void>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () {
              if (answered ||
                  !context.mounted ||
                  !(ModalRoute.of(context)?.isCurrent ?? false)) return;
              answered = true;
              playUiSound(context);
              Navigator.pop(context);
            },
            child: Text(S.of(context).Done),
          ),
        ],
      ),
    ).whenComplete(() => _messageOpen = false);
  }

  Future<void> _delete(SavedGame game) async {
    if (_deletePending || _importPending) return;
    setState(() => _deletePending = true);
    try {
      final strings = S.of(context);
      var answered = false;
      final confirmed = await showCupertinoDialog<bool>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(strings.Delete_Game_Title),
          content: Text(strings.Delete_Game_Message),
          actions: [
            CupertinoDialogAction(
              key: const ValueKey('cancel-delete-game'),
              onPressed: () {
                if (answered ||
                    !dialogContext.mounted ||
                    !(ModalRoute.of(dialogContext)?.isCurrent ?? false)) return;
                answered = true;
                playUiSound(dialogContext);
                Navigator.pop(dialogContext, false);
              },
              child: Text(strings.Cancel),
            ),
            CupertinoDialogAction(
              key: const ValueKey('confirm-delete-game'),
              isDestructiveAction: true,
              onPressed: () {
                if (answered ||
                    !dialogContext.mounted ||
                    !(ModalRoute.of(dialogContext)?.isCurrent ?? false)) return;
                answered = true;
                playUiSound(dialogContext);
                Navigator.pop(dialogContext, true);
              },
              child: Text(strings.Delete),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await widget.store.deleteGame(game.id);
      if (mounted) {
        setState(() =>
            _games = _games.where((saved) => saved.id != game.id).toList());
        await _loadGames();
      }
    } catch (_) {
      if (mounted) _showMessage(S.of(context).Delete_Game_Failed);
    } finally {
      if (mounted) setState(() => _deletePending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final access = premiumAccessOf(context);
    // Older games stay saved; the free tier only stops listing them, so an
    // upgrade brings the whole archive straight back.
    final visibleLimit = access.visibleSavedGameLimit;
    final visibleGames = visibleLimit == null || _games.length <= visibleLimit
        ? _games
        : _games.sublist(0, visibleLimit);
    final hiddenCount = _games.length - visibleGames.length;
    return AppPage(
      title: strings.Game_History,
      trailing: Semantics(
        label: strings.Import_PGN,
        button: true,
        child: CupertinoButton(
          key: const ValueKey('import-pgn-button'),
          padding: EdgeInsets.zero,
          onPressed: withUiSound(
            context,
            _importPending || _deletePending ? null : _importPgn,
          ),
          child: const Icon(CupertinoIcons.doc_on_doc),
        ),
      ),
      child: AppContent(
        child: _loading
            ? const Center(child: CupertinoActivityIndicator())
            : _games.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xxl),
                      child: GameCard(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const IconMedallion(
                              icon: CupertinoIcons.doc_text_fill,
                              size: 48,
                              iconSize: 22,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              _loadFailed
                                  ? strings.Local_Data_Unavailable
                                  : strings.No_Saved_Games,
                              textAlign: TextAlign.center,
                              style: AppTypography.bodyMuted,
                            ),
                            if (_loadFailed) ...[
                              const SizedBox(height: 8),
                              CupertinoButton(
                                onPressed: withUiSound(context, _loadGames),
                                child: Text(strings.Retry),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    itemCount: visibleGames.length +
                        (_loadFailed ? 1 : 0) +
                        (hiddenCount > 0 ? 1 : 0),
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (_loadFailed && index == 0) {
                        return GameCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Text(strings.Local_Data_Unavailable),
                              CupertinoButton(
                                onPressed: withUiSound(context, _loadGames),
                                child: Text(strings.Retry),
                              ),
                            ],
                          ),
                        );
                      }
                      final gameIndex = index - (_loadFailed ? 1 : 0);
                      if (gameIndex == visibleGames.length) {
                        return PremiumLockedPanel(
                          message: strings
                              .Premium_Locked_History(hiddenCount.toString()),
                          feature: PremiumFeature.gameHistory,
                        );
                      }
                      final game = visibleGames[gameIndex];
                      return _GameHistoryCard(
                        game: game,
                        result: _localizedResult(strings, game.result),
                        onReplay: () => Navigator.push(
                          context,
                          CupertinoPageRoute(
                            builder: (_) => GameReplayPage(
                              game: game,
                              pieceTheme: widget.pieceTheme,
                            ),
                          ),
                        ),
                        onReview: game.reviews.isEmpty
                            ? null
                            : () => openGameReview(
                                  context,
                                  records: game.reviews,
                                  pieceTheme: widget.pieceTheme,
                                  moves: game.moves,
                                  initialFen: game.initialFen,
                                  pgn: game.pgn,
                                ),
                        onExport: () => _exportPgn(game),
                        onDelete: _deletePending || _importPending
                            ? null
                            : () => _delete(game),
                      );
                    },
                  ),
      ),
    );
  }
}

/// The controller follows the dialog route's lifetime, including its closing
/// animation. A popped dialog can still build its text field before disposal.
class _PgnImportDialog extends StatefulWidget {
  const _PgnImportDialog();

  @override
  State<_PgnImportDialog> createState() => _PgnImportDialogState();
}

class _PgnImportDialogState extends State<_PgnImportDialog> {
  final _controller = TextEditingController();
  bool _answered = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish(String? pgn) {
    if (!mounted ||
        _answered ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _answered = true;
    playUiSound(context);
    Navigator.pop(context, pgn);
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return PopScope<String>(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) _answered = true;
      },
      child: CupertinoAlertDialog(
        title: Text(strings.Import_PGN),
        content: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.lg),
          child: CupertinoTextField(
            key: const ValueKey('pgn-import-field'),
            controller: _controller,
            minLines: 5,
            maxLines: 9,
            placeholder: strings.Paste_PGN,
          ),
        ),
        actions: [
          CupertinoDialogAction(
            key: const ValueKey('pgn-import-cancel'),
            onPressed: () => _finish(null),
            child: Text(strings.Cancel),
          ),
          CupertinoDialogAction(
            key: const ValueKey('pgn-import-confirm'),
            onPressed: () => _finish(_controller.text),
            child: Text(strings.Import),
          ),
        ],
      ),
    );
  }
}

class _GameHistoryCard extends StatelessWidget {
  final SavedGame game;
  final String result;
  final VoidCallback onReplay;
  final VoidCallback? onReview;
  final VoidCallback onExport;
  final VoidCallback? onDelete;

  const _GameHistoryCard({
    required this.game,
    required this.result,
    required this.onReplay,
    required this.onReview,
    required this.onExport,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final resultColor = switch (game.result) {
      SavedGameResult.whiteWin => AppColors.accentBright,
      SavedGameResult.blackWin => AppColors.textPrimary,
      SavedGameResult.draw => AppColors.success,
      SavedGameResult.unfinished => AppColors.textSecondary,
    };

    return GameCard(
      key: ValueKey('saved-game-${game.id}'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result,
                      style: AppTypography.cardTitle.copyWith(
                        fontSize: 16.5,
                        color: resultColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${DateFormat.yMMMd().add_jm().format(game.playedAt)} · '
                      '${strings.Move_Count((game.moves.length / 2).ceil())}',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
              Semantics(
                label: strings.Delete,
                button: true,
                child: CupertinoButton(
                  key: ValueKey('delete-saved-game-${game.id}'),
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
                  onPressed: withUiSound(context, onDelete),
                  child: const Icon(
                    CupertinoIcons.delete,
                    color: AppColors.error,
                    size: 19,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _CompactActionChip(
                label: strings.Replay,
                icon: CupertinoIcons.play_fill,
                primary: true,
                onPressed: onReplay,
              ),
              if (onReview != null)
                _CompactActionChip(
                  label: strings.Review_Game,
                  icon: CupertinoIcons.chart_bar_alt_fill,
                  onPressed: onReview,
                ),
              _CompactActionChip(
                label: strings.Export_PGN,
                icon: CupertinoIcons.doc_on_clipboard,
                onPressed: onExport,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactActionChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool primary;
  final VoidCallback? onPressed;

  const _CompactActionChip({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    return TactilePress(
      enabled: onPressed != null,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(kMinTouchTarget, 40),
        onPressed: withUiSound(context, onPressed),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: primary ? AppColors.accentSoft : AppColors.surfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: primary ? AppColors.accentBorder : AppColors.dividerSoft,
              width: 0.85,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: primary ? AppColors.accentBright : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  color:
                      primary ? AppColors.accentBright : AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _localizedResult(S strings, SavedGameResult result) => switch (result) {
      SavedGameResult.whiteWin => strings.White_Wins,
      SavedGameResult.blackWin => strings.Black_Wins,
      SavedGameResult.draw => strings.Draw,
      SavedGameResult.unfinished => strings.Unfinished,
    };
