import 'dart:math' as math;

import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/shared/position_board.dart';
import 'package:flutter/cupertino.dart';

/// Keeps the position in view while the player scrolls the lesson or replay.
/// The enclosing page has already removed the navigation bar and unsafe edges.
class PositionBoardLayout extends StatelessWidget {
  final PositionBoard board;
  final List<Widget> beforeBoard;
  final List<Widget> afterBoard;
  final double maxStackedWidth;
  final double spacing;

  const PositionBoardLayout({
    super.key,
    required this.board,
    required this.beforeBoard,
    required this.afterBoard,
    this.maxStackedWidth = 640,
    this.spacing = 14,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        const gap = AppSpacing.xl;
        const horizontal = 18.0;
        final usableWidth = width - horizontal * 2 - gap;
        final usableHeight = math.max(0.0, height - 2 * AppSpacing.md);
        // Leave room across the window for a 240pt board and 248pt panel.
        final split = usableWidth >= 488 && width >= height;
        final content = SingleChildScrollView(
          padding: EdgeInsets.symmetric(vertical: spacing),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...beforeBoard,
              if (!split) ...[
                if (beforeBoard.isNotEmpty) SizedBox(height: spacing),
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: usableHeight),
                    child: board,
                  ),
                ),
              ],
              ...afterBoard,
            ],
          ),
        );
        if (!split) {
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxStackedWidth),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: horizontal),
                child: content,
              ),
            ),
          );
        }

        final panel = (usableWidth * .38).clamp(248.0, 420.0);
        final side = math.min(
          usableWidth - panel,
          math.min(usableHeight, 640.0),
        );
        return Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(dimension: side, child: board),
              const SizedBox(width: gap),
              SizedBox(
                width: math.min(420.0, usableWidth - side),
                // Controls that open the panel stay level with the board,
                // however long the text below them is.
                height: beforeBoard.isEmpty ? side : null,
                child: content,
              ),
            ],
          ),
        );
      },
    );
  }
}
