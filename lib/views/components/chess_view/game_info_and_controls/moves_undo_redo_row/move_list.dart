import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/logic/chess_notation.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';

/// Live SAN notation, in a horizontal strip or paired rows in the match sidebar.
class MoveList extends StatefulWidget {
  final AppModel appModel;
  final int visibleRows;

  /// Whether a finished match may already show its score.
  final bool showResult;

  const MoveList(
    this.appModel, {
    super.key,
    this.visibleRows = 0,
    this.showResult = true,
  });

  @override
  State<MoveList> createState() => _MoveListState();
}

class _MoveListState extends State<MoveList> {
  // Both lists build from the latest move at offset zero. This also works for
  // long histories where offscreen SAN chip widths are unknown.
  final _controller = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.appModel;
    final moves = model.moveMetaList;
    if (moves.isEmpty) return const SizedBox.shrink();
    if (model.moveListUpdated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_controller.hasClients) return;
        model.moveListUpdated = false;
        if (_controller.offset != 0) _controller.jumpTo(0);
      });
    }

    final offset = moves.first.player == Player.player2 ? 1 : 0;
    final firstNumber = model.game?.board.initialFullmoveNumber ?? 1;
    final strings = S.of(context);
    return GameCard(
      key: const ValueKey('live-move-history-strip'),
      radius: AppRadius.md,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: widget.visibleRows > 0
          ? _pairedList(strings, offset, firstNumber)
          : Semantics(
              label: strings.Move_History,
              child: _strip(offset, firstNumber),
            ),
    );
  }

  Widget _strip(int offset, int firstNumber) {
    final model = widget.appModel;
    final moves = model.moveMetaList;
    final finished = model.gameOver && widget.showResult;
    final result = !finished
        ? null
        : model.isDraw
        ? '½–½'
        : model.turn == Player.player2
        ? '1–0'
        : '0–1';
    final count = moves.length + (result == null ? 0 : 1);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        height: 30,
        child: Align(
          alignment: Alignment.centerLeft,
          child: ListView.separated(
            key: ValueKey(finished),
            controller: _controller,
            padding: EdgeInsets.zero,
            scrollDirection: Axis.horizontal,
            reverse: true,
            shrinkWrap: true,
            itemCount: count,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, item) {
              final index = count - 1 - item;
              if (index == moves.length && result != null) {
                return Center(child: _chip(result, highlighted: true));
              }
              final ply = index + offset;
              final number = firstNumber + ply ~/ 2;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ply.isEven || index == 0)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: _caption(ply.isEven ? '$number.' : '$number...'),
                    ),
                  _chip(
                    moveMetaToSan(moves[index]),
                    highlighted: index == moves.length - 1,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _pairedList(S strings, int offset, int firstNumber) {
    final moves = widget.appModel.moveMetaList;
    final count = (moves.length + offset + 1) ~/ 2;
    const rowHeight = 30.0;

    Widget cell(int index) {
      if (index < 0 || index >= moves.length) return const SizedBox.shrink();
      final san = moveMetaToSan(moves[index]);
      return Center(
        child: index == moves.length - 1
            ? _chip(san, highlighted: true)
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(san, style: AppTypography.body),
              ),
      );
    }

    Widget columns(String number, Widget white, Widget black) {
      return Row(
        textDirection: TextDirection.ltr,
        children: [
          SizedBox(width: 32, child: _caption(number)),
          Expanded(child: white),
          Expanded(child: black),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 24,
          child: FittedBox(
            alignment: AlignmentDirectional.centerStart,
            fit: BoxFit.scaleDown,
            child: Text(strings.Move_History, style: AppTypography.cardTitle),
          ),
        ),
        SizedBox(
          height: 24,
          child: columns(
            '#',
            _sideLabel(strings.Clock_White, CupertinoColors.white),
            _sideLabel(strings.Clock_Black, CupertinoColors.black),
          ),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            height: rowHeight * count.clamp(1, widget.visibleRows),
            child: ListView.builder(
              key: ValueKey(widget.visibleRows),
              controller: _controller,
              padding: EdgeInsets.zero,
              reverse: true,
              itemExtent: rowHeight,
              itemCount: count,
              itemBuilder: (context, item) {
                final row = count - 1 - item;
                final white = row * 2 - offset;
                return columns(
                  '${firstNumber + row}.',
                  cell(white),
                  cell(white + 1),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _sideLabel(String label, Color color) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 10,
            width: 10,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(label, style: AppTypography.caption),
        ],
      ),
    );
  }

  Widget _caption(String text) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, style: AppTypography.caption),
  );

  Widget _chip(String text, {required bool highlighted}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: highlighted ? AppColors.accentSoft : AppColors.surfaceDeep,
      borderRadius: BorderRadius.circular(AppRadius.xs),
      border: Border.all(
        color: highlighted ? AppColors.accentBorder : AppColors.dividerSoft,
      ),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: AppTypography.caption.copyWith(
          color: highlighted ? AppColors.accentBright : AppColors.textPrimary,
          fontWeight: highlighted ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    ),
  );
}
