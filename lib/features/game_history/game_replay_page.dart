import 'dart:async';

import 'package:chess_room/features/game_history/saved_game.dart';
import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/chess_view.dart';
import 'package:chess_room/views/components/main_menu_view/confirm_new_game.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/app_page.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/menu_button.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class GameReplayPage extends StatefulWidget {
  final SavedGame game;
  final String pieceTheme;

  const GameReplayPage({
    super.key,
    required this.game,
    this.pieceTheme = 'Classic',
  });

  @override
  State<GameReplayPage> createState() => _GameReplayPageState();
}

class _GameReplayPageState extends State<GameReplayPage> {
  static const _autoPlayInterval = Duration(milliseconds: 850);

  late ChessPosition _position;
  late Player _activePlayer;
  late final List<String> _sanMoves;
  int _moveIndex = 0;
  bool _flipped = false;
  bool _startingMatch = false;
  Timer? _autoPlayTimer;

  bool get _isAutoPlaying => _autoPlayTimer != null;

  @override
  void initState() {
    super.initState();
    _sanMoves = _computeSanMoves();
    _rebuildPosition();
  }

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    super.dispose();
  }

  List<String> _computeSanMoves() {
    final start = widget.game.initialFen == standardStartingFen
        ? ChessPosition(ChessBoard(), Player.player1)
        : chessPositionFromFen(widget.game.initialFen);
    final board = start.board;
    var player = start.activePlayer;
    final labels = <String>[];
    for (final uci in widget.game.moves) {
      final move = moveFromUci(uci);
      final san = sanForMove(board, move, player) ?? uci;
      labels.add(san);
      push(move, board, promotionType: move.promotionType);
      player = oppositePlayer(player);
    }
    return labels;
  }

  void _rebuildPosition() {
    _position = widget.game.initialFen == standardStartingFen
        ? ChessPosition(ChessBoard(), Player.player1)
        : chessPositionFromFen(widget.game.initialFen);
    _activePlayer = _position.activePlayer;
    for (var index = 0; index < _moveIndex; index++) {
      final move = moveFromUci(widget.game.moves[index]);
      push(move, _position.board, promotionType: move.promotionType);
      _activePlayer = oppositePlayer(_activePlayer);
    }
  }

  AppModel? _maybeAppModel(BuildContext context) {
    try {
      return Provider.of<AppModel>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  bool get _canPlayFromCurrentPosition =>
      !hasInsufficientMaterial(_position.board) &&
      !hasNoLegalMoves(_activePlayer, _position.board);

  Future<void> _playVsAiFromHere(AppModel appModel) async {
    if (_startingMatch || !_canPlayFromCurrentPosition) return;
    _stopAutoPlay();
    setState(() => _startingMatch = true);
    try {
      if (!await confirmNewGame(context, appModel) || !mounted) return;
      final fen = chessPositionToFen(_position.board, _activePlayer);
      appModel.startFromPosition(context, fen: fen, notify: false);
      await Navigator.push<void>(
        context,
        CupertinoPageRoute(builder: (_) => ChessView(appModel: appModel)),
      );
    } finally {
      if (mounted) setState(() => _startingMatch = false);
    }
  }

  void _stopAutoPlay({bool updateState = true}) {
    if (_autoPlayTimer == null) return;
    _autoPlayTimer?.cancel();
    _autoPlayTimer = null;
    if (updateState && mounted) setState(() {});
  }

  void _toggleAutoPlay() {
    if (widget.game.moves.isEmpty) return;
    if (_isAutoPlaying) {
      _stopAutoPlay();
      return;
    }
    if (_moveIndex >= widget.game.moves.length) {
      _goToMove(0, stopAutoPlay: false);
    }
    setState(() {
      _autoPlayTimer = Timer.periodic(_autoPlayInterval, (_) {
        if (!mounted) {
          _stopAutoPlay(updateState: false);
          return;
        }
        if (_moveIndex >= widget.game.moves.length) {
          _stopAutoPlay();
          return;
        }
        _goToMove(_moveIndex + 1, stopAutoPlay: false);
        if (_moveIndex >= widget.game.moves.length) {
          _stopAutoPlay();
        }
      });
    });
  }

  void _goToMove(int index, {bool stopAutoPlay = true}) {
    if (stopAutoPlay) _stopAutoPlay(updateState: false);
    final clamped = index.clamp(0, widget.game.moves.length);
    if (clamped == _moveIndex) {
      if (stopAutoPlay && mounted) setState(() {});
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _moveIndex = clamped;
      _rebuildPosition();
    });
  }

  void _toggleFlip() {
    playUiSound(context, sound: UiSound.selection);
    HapticFeedback.selectionClick();
    setState(() => _flipped = !_flipped);
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final appModel = _maybeAppModel(context);
    final totalMoves = widget.game.moves.length;
    final lastEntry = _position.board.moveStack.isEmpty
        ? null
        : _position.board.moveStack.last;
    final highlightedTiles = lastEntry == null
        ? const <int>{}
        : lastEntry.castled
        ? {lastEntry.move.from, lastEntry.movedPiece.tile}
        : {lastEntry.move.from, lastEntry.move.to};
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _goToMove(_moveIndex - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _goToMove(_moveIndex + 1),
        const SingleActivator(LogicalKeyboardKey.home): () => _goToMove(0),
        const SingleActivator(LogicalKeyboardKey.end): () =>
            _goToMove(totalMoves),
        const SingleActivator(LogicalKeyboardKey.space): _toggleAutoPlay,
        const SingleActivator(LogicalKeyboardKey.keyF): _toggleFlip,
      },
      child: Focus(
        autofocus: true,
        child: AppPage(
          title: strings.Game_Replay,
          trailing: Semantics(
            label: strings.Flip_Board,
            button: true,
            toggled: _flipped,
            child: CupertinoButton(
              key: const ValueKey('replay-flip-board'),
              padding: EdgeInsets.zero,
              onPressed: _toggleFlip,
              child: const Icon(CupertinoIcons.arrow_2_squarepath),
            ),
          ),
          child: AppContent(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Column(
                children: [
                  StatusPill(
                    label: strings.Move_Of(_moveIndex, totalMoves),
                    icon: CupertinoIcons.clock_fill,
                  ),
                  const SizedBox(height: 12),
                  PositionBoard(
                    key: ValueKey('replay-board-$_moveIndex'),
                    board: _position.board,
                    pieceTheme: widget.pieceTheme,
                    flipped: _flipped,
                    highlightedTiles: highlightedTiles,
                  ),
                  if (_sanMoves.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _ReplayMoveStrip(
                      sanMoves: _sanMoves,
                      currentMoveIndex: _moveIndex,
                      onSelectMove: (ply) => _goToMove(ply),
                    ),
                  ],
                  const SizedBox(height: 12),
                  GameCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Column(
                      children: [
                        if (totalMoves > 0)
                          Semantics(
                            label: strings.Move_Of(_moveIndex, totalMoves),
                            child: SizedBox(
                              width: double.infinity,
                              child: CupertinoSlider(
                                key: const ValueKey('replay-slider'),
                                value: _moveIndex.toDouble(),
                                min: 0,
                                max: totalMoves.toDouble(),
                                divisions: totalMoves,
                                activeColor: AppColors.accent,
                                onChanged: (value) => _goToMove(value.round()),
                              ),
                            ),
                          ),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _ReplayTransportButton(
                              key: const ValueKey('replay-first'),
                              label: strings.First_Move,
                              icon: CupertinoIcons.backward_fill,
                              onPressed: _moveIndex > 0
                                  ? () => _goToMove(0)
                                  : null,
                            ),
                            _ReplayTransportButton(
                              key: const ValueKey('replay-previous'),
                              label: strings.Previous_Move,
                              icon: CupertinoIcons.backward_end_fill,
                              onPressed: _moveIndex > 0
                                  ? () => _goToMove(_moveIndex - 1)
                                  : null,
                            ),
                            _ReplayTransportButton(
                              key: const ValueKey('replay-auto-play'),
                              label: _isAutoPlaying
                                  ? strings.Pause_Replay
                                  : strings.Auto_Play,
                              icon: _isAutoPlaying
                                  ? CupertinoIcons.pause_fill
                                  : CupertinoIcons.play_fill,
                              primary: true,
                              emphasized: _isAutoPlaying,
                              onPressed: totalMoves > 0
                                  ? _toggleAutoPlay
                                  : null,
                            ),
                            _ReplayTransportButton(
                              key: const ValueKey('replay-next'),
                              label: strings.Next_Move,
                              icon: CupertinoIcons.forward_end_fill,
                              onPressed: _moveIndex < totalMoves
                                  ? () => _goToMove(_moveIndex + 1)
                                  : null,
                            ),
                            _ReplayTransportButton(
                              key: const ValueKey('replay-last'),
                              label: strings.Last_Move,
                              icon: CupertinoIcons.forward_fill,
                              onPressed: _moveIndex < totalMoves
                                  ? () => _goToMove(totalMoves)
                                  : null,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (appModel != null && _canPlayFromCurrentPosition) ...[
                    const SizedBox(height: 12),
                    MenuButton(
                      key: const ValueKey('replay-play-vs-ai'),
                      label: strings.Play_Vs_AI_From_Here,
                      icon: CupertinoIcons.play_arrow_solid,
                      width: double.infinity,
                      onTap: _startingMatch
                          ? null
                          : () => unawaited(_playVsAiFromHere(appModel)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReplayTransportButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool emphasized;

  const _ReplayTransportButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final iconColor = !enabled
        ? AppColors.disabled
        : emphasized
        ? AppColors.onAccent
        : primary
        ? AppColors.accentBright
        : AppColors.textSecondary;
    final glyph = Icon(icon, size: primary ? 20 : 19, color: iconColor);
    return Semantics(
      label: label,
      button: true,
      enabled: enabled,
      child: TactilePress(
        enabled: enabled,
        child: CupertinoButton(
          padding: EdgeInsets.symmetric(horizontal: primary ? 4 : 8),
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
          onPressed: withUiSound(
            context,
            onPressed,
            sound: UiSound.selection,
          ),
          child: primary
              ? Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: emphasized
                        ? AppColors.accent
                        : AppColors.accentSoft,
                    border: Border.all(
                      color: emphasized
                          ? AppColors.accentBright
                          : AppColors.accentBorder,
                    ),
                  ),
                  child: glyph,
                )
              : glyph,
        ),
      ),
    );
  }
}

class _ReplayMoveStrip extends StatefulWidget {
  final List<String> sanMoves;
  final int currentMoveIndex;
  final ValueChanged<int> onSelectMove;

  const _ReplayMoveStrip({
    required this.sanMoves,
    required this.currentMoveIndex,
    required this.onSelectMove,
  });

  @override
  State<_ReplayMoveStrip> createState() => _ReplayMoveStripState();
}

class _ReplayMoveStripState extends State<_ReplayMoveStrip> {
  final _scrollController = ScrollController();

  @override
  void didUpdateWidget(covariant _ReplayMoveStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentMoveIndex != widget.currentMoveIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToCurrent() {
    if (!mounted || !_scrollController.hasClients || widget.sanMoves.isEmpty) {
      return;
    }
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (maxExtent <= 0) return;
    final fraction = widget.currentMoveIndex <= 1
        ? 0.0
        : (widget.currentMoveIndex - 1) /
              (widget.sanMoves.length - 1).clamp(1, 10000);
    _scrollController.jumpTo((maxExtent * fraction).clamp(0.0, maxExtent));
  }

  @override
  Widget build(BuildContext context) {
    return GameCard(
      key: const ValueKey('replay-move-strip'),
      radius: AppRadius.md,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          height: 32,
          child: ListView.separated(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          itemCount: widget.sanMoves.length,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (context, index) {
            final ply = index + 1;
            final selected = ply == widget.currentMoveIndex;
            final isWhite = index.isEven;
            final moveNumber = index ~/ 2 + 1;
            return Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isWhite)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        '$moveNumber.',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  CupertinoButton(
                    key: ValueKey('replay-move-chip-$ply'),
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(32, 28),
                    onPressed: () => widget.onSelectMove(ply),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.accent
                            : AppColors.surfaceDeep,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                        border: Border.all(
                          color: selected
                              ? AppColors.accentBright
                              : AppColors.dividerSoft,
                        ),
                      ),
                      child: Text(
                        widget.sanMoves[index],
                        style: AppTypography.caption.copyWith(
                          color: selected
                              ? AppColors.onAccent
                              : AppColors.textPrimary,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
          ),
        ),
      ),
    );
  }
}
