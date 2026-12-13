import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/app_design.dart';
import 'package:flutter/cupertino.dart';

import 'game_options/ai_difficulty_picker.dart';
import 'game_options/side_picker.dart';
import 'game_options/time_limit_picker.dart';

class GameOptions extends StatelessWidget {
  final AppModel appModel;

  const GameOptions({super.key, required this.appModel});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (appModel.playerCount == 1) ...[
          AIDifficultyPicker(
            appModel.aiDifficulty,
            (value) => appModel.setAIDifficulty(value ?? 1),
          ),
          const SizedBox(height: AppSpacing.lg),
          SidePicker(
            appModel.selectedSide,
            (value) => appModel.setPlayerSide(value ?? Player.player1),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        TimeLimitPicker(
          selectedTime: appModel.timeLimit,
          setFunc: (value) => appModel.setTimeLimit(value ?? 0),
          selectedIncrement: appModel.timeIncrement,
          onIncrementChanged: appModel.setTimeIncrement,
        ),
      ],
    );
  }
}
