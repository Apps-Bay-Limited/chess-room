import 'package:chess_room/generated/l10n.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls/match_material.dart';
import 'package:chess_room/views/components/chess_view/game_info_and_controls/timer_widget.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flutter/material.dart';

class Timers extends StatelessWidget {
  final AppModel appModel;

  const Timers(this.appModel, {super.key});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    String label(Player side) {
      final sideName = side == Player.player1
          ? strings.Clock_White
          : strings.Clock_Black;
      if (!appModel.playingWithAI || appModel.playerSide == side) {
        return sideName;
      }
      final difficulty = switch (appModel.aiDifficulty) {
        1 => strings.Easy,
        5 => strings.Hard,
        6 => strings.Extreme,
        _ => strings.Medium,
      };
      return '$sideName · $difficulty';
    }

    final game = appModel.game;
    if (game == null) return const SizedBox.shrink();
    final material = MatchMaterial.fromBoard(game.board);
    final showTime = appModel.timeLimit != 0;
    final hasAnyMaterial =
        material.hasDetailsFor(Player.player1) ||
        material.hasDetailsFor(Player.player2);

    Widget playerCard(Player side, Duration timeLeft, Color color) {
      return TimerWidget(
        timeLeft: timeLeft,
        color: color,
        label: label(side),
        isActive: !appModel.gameOver && appModel.turn == side,
        activeLabel: strings.Clock_Active,
        showTime: showTime,
        materialLineHeight: hasAnyMaterial ? CapturedMaterial.lineHeight : 0,
        material: material.hasDetailsFor(side)
            ? CapturedMaterial(
                material: material,
                player: side,
                pieceTheme: appModel.pieceTheme,
              )
            : null,
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          playerCard(Player.player1, appModel.player1TimeLeft, Colors.white),
          const SizedBox(width: 10),
          playerCard(Player.player2, appModel.player2TimeLeft, Colors.black),
        ],
      ),
    );
  }
}
