import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/util/ui_sound_player.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

export 'package:chess_room/util/ui_sound_player.dart' show UiSound;

VoidCallback? withUiSound(
  BuildContext context,
  VoidCallback? action, {
  UiSound sound = UiSound.tap,
}) {
  if (action == null) return null;
  return () {
    playUiSound(context, sound: sound);
    action();
  };
}

void playUiSound(BuildContext context, {UiSound sound = UiSound.tap}) {
  if (context.mounted) context.read<AppModel?>()?.playUiSound(sound);
}
