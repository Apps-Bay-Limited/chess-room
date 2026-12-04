import 'dart:math' as math;

const chessClockTenthsThreshold = Duration(seconds: 10);

String formatChessClock(Duration remaining, {String decimalSeparator = '.'}) {
  if (remaining < chessClockTenthsThreshold) {
    // A positive clock always displays at least one tenth.
    final tenths = remaining <= Duration.zero
        ? 0
        : math.max(1, remaining.inMilliseconds ~/ 100);
    return '0:0${tenths ~/ 10}$decimalSeparator${tenths % 10}';
  }

  final totalSeconds =
      (remaining.inMicroseconds + Duration.microsecondsPerSecond - 1) ~/
      Duration.microsecondsPerSecond;
  final seconds = totalSeconds.remainder(60).toString().padLeft(2, '0');
  final minutes = totalSeconds ~/ 60;
  final hours = minutes ~/ 60;
  if (hours > 0) {
    final minutePart = minutes.remainder(60).toString().padLeft(2, '0');
    return '$hours:$minutePart:$seconds';
  }
  return '$minutes:$seconds';
}
