import 'dart:async';

import 'package:chess_room/util/ui_sound_player.dart';
import 'package:flutter/services.dart';

/// The sound of a move, on the match board and on the practice boards.
UiSound moveSound({
  required bool capture,
  bool castled = false,
  bool enPassant = false,
  bool promotion = false,
  bool check = false,
  bool mate = false,
  bool draw = false,
}) {
  if (draw) return UiSound.gameOver;
  if (mate) return capture ? UiSound.captureCheckmate : UiSound.checkmate;
  if (check) return capture ? UiSound.pieceCaptureCheck : UiSound.pieceCheck;
  if (promotion) return UiSound.piecePromote;
  if (castled) return UiSound.pieceCastle;
  if (enPassant) return UiSound.pieceEnPassant;
  return capture ? UiSound.pieceCapture : UiSound.pieceMove;
}

/// The touch of a landing. The second impulse coincides with the second note
/// in the sound file. It never blocks a reply or depends on an animation.
class MoveHaptics {
  Timer? _second;

  /// [stillCurrent] is asked again before the second impulse.
  void play(UiSound sound, {bool Function()? stillCurrent}) {
    cancel();
    final impact = switch (sound) {
      UiSound.checkmate ||
      UiSound.captureCheckmate => HapticFeedback.heavyImpact,
      UiSound.pieceCaptureCheck ||
      UiSound.pieceCapture ||
      UiSound.pieceCastle ||
      UiSound.gameOver => HapticFeedback.mediumImpact,
      _ => HapticFeedback.lightImpact,
    };
    unawaited(impact());
    final secondBeat = sound.secondBeat;
    if (secondBeat == null) return;
    _second = Timer(secondBeat, () {
      _second = null;
      if (!(stillCurrent?.call() ?? true)) return;
      unawaited(
        sound == UiSound.pieceCastle
            ? HapticFeedback.lightImpact()
            : HapticFeedback.mediumImpact(),
      );
    });
  }

  void cancel() {
    _second?.cancel();
    _second = null;
  }
}
