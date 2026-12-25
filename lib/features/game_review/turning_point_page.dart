import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/board_move_targets.dart';
import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/chess_piece_labels.dart';
import 'package:chess_room/logic/move_calculation/move_calculation.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move.dart';
import 'package:chess_room/logic/shared_functions.dart';
import 'package:chess_room/model/game_review.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/chess_view/promotion_dialog.dart'
    show PROMOTIONS;
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/app_page.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:chess_room/views/components/shared/menu_button.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:chess_room/views/components/shared/position_board_layout.dart';
import 'package:chess_room/views/components/shared/ui_sound.dart';
import 'package:flutter/cupertino.dart';

class TurningPointPage extends StatefulWidget {
  final MoveReviewRecord record;
  final ChessPosition Function() createPosition;
  final String pieceTheme;

  const TurningPointPage({
    super.key,
    required this.record,
    required this.createPosition,
    required this.pieceTheme,
  });

  @override
  State<TurningPointPage> createState() => _TurningPointPageState();
}

class _TurningPointPageState extends State<TurningPointPage> {
  late ChessPosition _position;
  late int? _initialCheckedTile;
  _EvaluatedMove? _suggested;
  _EvaluatedMove? _attempt;
  bool _showSuggested = false;
  bool _choosingPromotion = false;
  int? _selectedTile;
  BoardMoveTargets _targets = const BoardMoveTargets.empty();

  @override
  void initState() {
    super.initState();
    _reset(widget.createPosition());
  }

  void _reset(ChessPosition position) {
    _position = position;
    _attempt = null;
    _showSuggested = false;
    _clearSelection();
    _initialCheckedTile = _checkedKingTile(position.activePlayer);

    final recorded = widget.record.bestMove;
    final tiles = position.board.tiles;
    final piece = recorded.from >= 0 && recorded.from < tiles.length
        ? tiles[recorded.from]
        : null;
    Move? suggestion;
    if (piece?.player == position.activePlayer) {
      final targets = BoardMoveTargets(piece!, position.board);
      final destination = targets.engineTarget(recorded.to);
      if (destination != null) {
        final promotes = _promotes(piece, destination);
        final choose = recorded.promotionType;
        if (promotes
            ? PROMOTIONS.contains(choose)
            : choose == ChessPieceType.promotion) {
          suggestion = Move(recorded.from, destination, promotionType: choose);
        }
      }
    }
    suggestion ??= allMoves(
      position.activePlayer,
      position.board,
      1,
    ).firstOrNull;
    _suggested = suggestion == null ? null : _evaluateAndPlay(suggestion);
    if (suggestion != null) pop(position.board);
  }

  int? _checkedKingTile(Player player) => kingInCheck(player, _position.board)
      ? kingForPlayer(player, _position.board)?.tile
      : null;

  bool _promotes(ChessPiece piece, int destination) =>
      piece.type == ChessPieceType.pawn &&
      (tileToRow(destination) == 0 || tileToRow(destination) == 7);

  void _clearSelection() {
    _selectedTile = null;
    _targets = const BoardMoveTargets.empty();
  }

  Future<void> _handleTap(int tile) async {
    if (_attempt != null || _choosingPromotion || _suggested == null) return;
    if (_selectedTile == tile) {
      setState(_clearSelection);
      return;
    }

    final board = _position.board;
    final from = _selectedTile;
    final target = _targets.engineTarget(tile);
    if (from != null && target != null) {
      final piece = board.tiles[from]!;
      var promotion = ChessPieceType.promotion;
      if (_promotes(piece, target)) {
        _choosingPromotion = true;
        final choice = await _choosePromotion();
        _choosingPromotion = false;
        if (!mounted || choice == null) return;
        promotion = choice;
      }
      setState(() {
        _attempt = _evaluateAndPlay(
          Move(from, target, promotionType: promotion),
        );
        _clearSelection();
      });
      return;
    }

    final piece = board.tiles[tile];
    if (piece == null || piece.player != _position.activePlayer) return;
    setState(() {
      _selectedTile = tile;
      _targets = BoardMoveTargets(piece, board);
    });
  }

  Future<ChessPieceType?> _choosePromotion() {
    final strings = S.of(context);
    return showCupertinoDialog<ChessPieceType>(
      context: context,
      builder: (context) {
        var answered = false;
        void close(ChessPieceType? choice) {
          if (answered || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
          answered = true;
          Navigator.of(context).pop(choice);
        }

        return CupertinoAlertDialog(
          title: Text(strings.Theme_Promotion),
          actions: [
            for (final type in PROMOTIONS)
              CupertinoDialogAction(
                key: ValueKey('turning-point-promote-${type.name}'),
                onPressed: () => close(type),
                child: Text(
                  chessPieceLabel(strings, type, _position.activePlayer),
                ),
              ),
            CupertinoDialogAction(
              onPressed: () => close(null),
              child: Text(strings.Cancel),
            ),
          ],
        );
      },
    );
  }

  _EvaluatedMove _evaluateAndPlay(Move move) {
    final board = _position.board;
    final meta = push(
      move,
      board,
      promotionType: move.promotionType,
      getMeta: true,
    );
    final defender = oppositePlayer(_position.activePlayer);
    final checkedTile = _checkedKingTile(defender);
    final mates = checkedTile != null && hasNoLegalMoves(defender, board);
    meta.isCheckmate = mates;
    meta.isCheck = checkedTile != null && !mates;
    final score = boardValue(board);
    return _EvaluatedMove(
      move: move,
      notation: moveMetaToSan(meta),
      score: _position.activePlayer == Player.player1 ? score : -score,
      mates: mates,
      checkedTile: checkedTile,
      highlightedTiles: {move.from, board.moveStack.last.movedPiece.tile},
    );
  }

  void _showMove(bool suggested) {
    if (suggested == _showSuggested) return;
    final move = (suggested ? _suggested : _attempt)!.move;
    setState(() {
      final board = _position.board;
      pop(board);
      push(move, board, promotionType: move.promotionType);
      _showSuggested = suggested;
    });
  }

  void _retry() {
    setState(() {
      if (_attempt != null) pop(_position.board);
      _attempt = null;
      _showSuggested = false;
      _clearSelection();
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final attempt = _attempt;
    final suggested = _suggested;
    final visible = _showSuggested ? suggested : attempt;
    final compare = attempt != null && suggested != null;
    final prompt = !compare
        ? strings.Turning_Point_Prompt
        : attempt.matchesOrImproves(suggested)
        ? strings.Turning_Point_Found
        : strings.Turning_Point_Compare;

    return AppPage(
      title: strings.Retry_Turning_Point,
      child: PositionBoardLayout(
        maxStackedWidth: 520,
        spacing: AppSpacing.md,
        beforeBoard: [
          Semantics(
            liveRegion: true,
            child: Text(
              prompt,
              textAlign: TextAlign.center,
              style: AppTypography.cardTitle,
            ),
          ),
        ],
        board: PositionBoard(
          key: const ValueKey('turning-point-board'),
          board: _position.board,
          pieceTheme: widget.pieceTheme,
          flipped: _position.activePlayer == Player.player2,
          selectedTile: _selectedTile,
          highlightedTiles: visible?.highlightedTiles ?? const {},
          highlightColor: _showSuggested
              ? AppColors.success.withValues(alpha: 0.62)
              : const Color(0x9994C973),
          moveTargets: _targets,
          checkedTile: visible == null
              ? _initialCheckedTile
              : visible.checkedTile,
          movablePlayer: _position.activePlayer,
          animateMoves: true,
          onTileTap: attempt == null && suggested != null ? _handleTap : null,
        ),
        afterBoard: [
          if (compare) ...[
            const SizedBox(height: AppSpacing.md),
            GameCard(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  _VariationButton(
                    key: const ValueKey('turning-point-attempt'),
                    label: strings.Your_Move,
                    notation: attempt.notation,
                    isSelected: !_showSuggested,
                    onPressed: () => _showMove(false),
                  ),
                  _VariationButton(
                    key: const ValueKey('turning-point-suggested'),
                    label: strings.Best_Move,
                    notation: suggested.notation,
                    isSelected: _showSuggested,
                    onPressed: () => _showMove(true),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            MenuButton(
              key: const ValueKey('turning-point-retry'),
              label: strings.Retry,
              icon: CupertinoIcons.arrow_counterclockwise,
              width: double.infinity,
              onTap: _retry,
            ),
          ],
        ],
      ),
    );
  }
}

class _EvaluatedMove {
  final Move move;
  final String notation;
  final int score;
  final bool mates;
  final int? checkedTile;
  final Set<int> highlightedTiles;

  const _EvaluatedMove({
    required this.move,
    required this.notation,
    required this.score,
    required this.mates,
    required this.checkedTile,
    required this.highlightedTiles,
  });

  bool matchesOrImproves(_EvaluatedMove other) =>
      mates || (!other.mates && score >= other.score);
}

class _VariationButton extends StatelessWidget {
  final String label;
  final String notation;
  final bool isSelected;
  final VoidCallback onPressed;

  const _VariationButton({
    super.key,
    required this.label,
    required this.notation,
    required this.isSelected,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = isSelected ? AppColors.onAccent : AppColors.textPrimary;
    return Semantics(
      selected: isSelected,
      child: CupertinoButton(
        minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        color: isSelected ? AppColors.accent : CupertinoColors.transparent,
        onPressed: withUiSound(context, onPressed, sound: UiSound.selection),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppTypography.caption.copyWith(color: foreground),
            ),
            Text(
              notation,
              textDirection: TextDirection.ltr,
              style: AppTypography.cardTitle.copyWith(color: foreground),
            ),
          ],
        ),
      ),
    );
  }
}
