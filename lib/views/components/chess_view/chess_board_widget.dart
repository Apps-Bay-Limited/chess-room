import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:chess_room/views/components/shared/board_coordinates.dart';
import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';

class ChessBoardWidget extends StatelessWidget {
  final AppModel appModel;
  final bool showCoordinates;

  const ChessBoardWidget(
    this.appModel, {
    super.key,
    this.showCoordinates = false,
  });

  @override
  Widget build(BuildContext context) {
    // Flame stores its own logical board size at game creation. Scale the whole
    // GameWidget rather than changing that coordinate space on tablets.
    final logicalSize = appModel.game?.width ??
        (MediaQuery.sizeOf(context).width - 44).clamp(240.0, 560.0);
    final isRetro = appModel.theme.name == 'Video Chess';
    final frameInset = isRetro ? 0.0 : 15.0;

    return LayoutBuilder(builder: (context, constraints) {
      final available = constraints.maxWidth.clamp(0.0, 600.0);
      final boardSize = (logicalSize + frameInset).clamp(0.0, available);
      return BoardCoordinates(
        visible: showCoordinates,
        flipped: appModel.flip &&
            appModel.playingWithAI &&
            appModel.playerSide == Player.player2,
        child: SizedBox(
          width: boardSize,
          height: boardSize,
          child: FittedBox(
            fit: BoxFit.contain,
            child: Container(
              padding: isRetro ? EdgeInsets.zero : const EdgeInsets.all(6),
              decoration: !isRetro
                  ? BoxDecoration(
                      color: appModel.theme.frameColor ?? AppColors.boardFrame,
                      border: Border.all(
                        color: appModel.theme.border.withValues(alpha: 0.45),
                        width: 1.3,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [
                        BoxShadow(
                          blurRadius: 24,
                          offset: Offset(0, 10),
                          color: Color(0x70000000),
                        ),
                        BoxShadow(
                          blurRadius: 4,
                          offset: Offset(0, 2),
                          color: Color(0x38000000),
                        ),
                      ],
                    )
                  : const BoxDecoration(),
              child: ClipRRect(
                borderRadius: !isRetro
                    ? BorderRadius.circular(9)
                    : BorderRadius.zero,
                child: SizedBox(
                  width: logicalSize,
                  height: logicalSize,
                  child: appModel.game != null
                      ? GameWidget(
                          key: ValueKey(appModel.game),
                          game: appModel.game!,
                        )
                      : const SizedBox(),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
