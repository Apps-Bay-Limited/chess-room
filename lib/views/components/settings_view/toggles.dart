import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/views/components/shared/game_surface.dart';
import 'package:flutter/cupertino.dart';

import '../../../generated/l10n.dart';
import 'toggle.dart';

class Toggles extends StatelessWidget {
  final AppModel appModel;

  const Toggles(this.appModel, {super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        BoardDisplayToggles(appModel),
        const GameDivider(indent: 14),
        AssistsAndFeedbackToggles(appModel),
      ],
    );
  }
}

class BoardDisplayToggles extends StatelessWidget {
  final AppModel appModel;

  const BoardDisplayToggles(this.appModel, {super.key});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return Column(
      children: [
        Toggle(
          key: const ValueKey('settings-hints-toggle'),
          label: strings.Hints,
          description: strings.Hints_Description,
          toggle: appModel.showHints,
          setFunc: appModel.setShowHints,
        ),
        const GameDivider(indent: 14),
        Toggle(
          key: const ValueKey('settings-high-contrast-board-cues-toggle'),
          label: strings.High_Contrast_Board_Cues,
          description: strings.High_Contrast_Board_Cues_Description,
          toggle: appModel.highContrastBoardCues,
          setFunc: appModel.setHighContrastBoardCues,
        ),
        const GameDivider(indent: 14),
        Toggle(
          key: const ValueKey('settings-board-coordinates-toggle'),
          label: strings.Board_Coordinates,
          description: strings.Board_Coordinates_Description,
          toggle: appModel.showBoardCoordinates,
          setFunc: appModel.setShowBoardCoordinates,
        ),
        const GameDivider(indent: 14),
        Toggle(
          key: const ValueKey('settings-move-history-toggle'),
          label: strings.Move_History,
          description: strings.Move_History_Description,
          toggle: appModel.showMoveHistory,
          setFunc: appModel.setShowMoveHistory,
        ),
      ],
    );
  }
}

class AssistsAndFeedbackToggles extends StatelessWidget {
  final AppModel appModel;

  const AssistsAndFeedbackToggles(this.appModel, {super.key});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return Column(
      children: [
        Toggle(
          key: const ValueKey('settings-sound-toggle'),
          label: strings.Sound,
          description: strings.Sound_Description,
          toggle: appModel.soundEnabled,
          setFunc: appModel.setSoundEnabled,
        ),
        const GameDivider(indent: 14),
        Toggle(
          key: const ValueKey('settings-move-haptics-toggle'),
          label: strings.Move_Haptics,
          description: strings.Move_Haptics_Description,
          toggle: appModel.moveHaptics,
          setFunc: appModel.setMoveHaptics,
        ),
        const GameDivider(indent: 14),
        Toggle(
          key: const ValueKey('settings-tip-toggle'),
          label: strings.Tip_Button,
          description: strings.Tip_Button_Description,
          toggle: appModel.showTipButton,
          setFunc: appModel.setShowTipButton,
        ),
        const GameDivider(indent: 14),
        Toggle(
          key: const ValueKey('settings-undo-toggle'),
          label: strings.Undo,
          description: strings.Undo_Description,
          toggle: appModel.allowUndoRedo,
          setFunc: appModel.setAllowUndoRedo,
        ),
        const GameDivider(indent: 14),
        Toggle(
          key: const ValueKey('settings-low-time-haptics-toggle'),
          label: strings.Low_Time_Vibration,
          description: strings.Low_Time_Vibration_Description,
          toggle: appModel.lowTimeHaptics,
          setFunc: appModel.setLowTimeHaptics,
        ),
      ],
    );
  }
}
