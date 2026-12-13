import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';

/// Compact horizontally scrollable SAN move strip shown during a match.
class MoveList extends StatefulWidget {
  final AppModel appModel;

  const MoveList(this.appModel, {super.key});

  @override
  State<MoveList> createState() => _MoveListState();
}

class _MoveListState extends State<MoveList> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToLatest() {
    if (!mounted || !_scrollController.hasClients) return;
    if (widget.appModel.moveListUpdated) {
      widget.appModel.moveListUpdated = false;
      final maxExtent = _scrollController.position.maxScrollExtent;
      if (maxExtent > 0) {
        _scrollController.jumpTo(maxExtent);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appModel = widget.appModel;
    final moves = appModel.moveMetaList;
    if (moves.isEmpty) return const SizedBox.shrink();

    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToLatest());

    final resultBadge = appModel.gameOver
        ? appModel.isDraw
              ? '½–½'
              : appModel.turn == Player.player2
              ? '1–0'
              : '0–1'
        : null;

    return Semantics(
      label: S.of(context).Move_History,
      child: GameCard(
        key: const ValueKey('live-move-history-strip'),
        radius: AppRadius.md,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            height: 30,
            child: ListView.separated(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            itemCount: moves.length + (resultBadge == null ? 0 : 1),
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, index) {
              if (index == moves.length && resultBadge != null) {
                return Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft,
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                      border: Border.all(color: AppColors.accentBorder),
                    ),
                    child: Text(
                      resultBadge,
                      style: AppTypography.caption.copyWith(
                        color: AppColors.accentBright,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                );
              }
              final isWhiteMove = index.isEven;
              final moveNumber = index ~/ 2 + 1;
              final san = moveMetaToSan(moves[index]);
              final isLatest = index == moves.length - 1;
              return Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isWhiteMove)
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
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isLatest
                            ? AppColors.accentSoft
                            : AppColors.surfaceDeep,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                        border: Border.all(
                          color: isLatest
                              ? AppColors.accentBorder
                              : AppColors.dividerSoft,
                        ),
                      ),
                      child: Text(
                        san,
                        style: AppTypography.caption.copyWith(
                          color: isLatest
                              ? AppColors.accentBright
                              : AppColors.textPrimary,
                          fontWeight: isLatest
                              ? FontWeight.w700
                              : FontWeight.w500,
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
      ),
    );
  }
}
