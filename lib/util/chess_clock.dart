import 'dart:math' as math;

const chessClockTenthsThreshold = Duration(seconds: 10);

int _wholeSeconds(Duration time) =>
    (time.inMicroseconds + Duration.microsecondsPerSecond - 1) ~/
    Duration.microsecondsPerSecond;

int _tenths(Duration time) =>
    time <= Duration.zero ? 0 : math.max(1, time.inMilliseconds ~/ 100);

bool chessClockDisplayChanged(Duration before, Duration after) {
  if (before < chessClockTenthsThreshold) {
    return after >= chessClockTenthsThreshold ||
        _tenths(before) != _tenths(after);
  }
  return after < chessClockTenthsThreshold ||
      _wholeSeconds(before) != _wholeSeconds(after);
}

String formatChessClock(Duration remaining, {String decimalSeparator = '.'}) {
  if (remaining < chessClockTenthsThreshold) {
    // A positive clock always displays at least one tenth.
    final tenths = _tenths(remaining);
    return '0:0${tenths ~/ 10}$decimalSeparator${tenths % 10}';
  }

  final totalSeconds = _wholeSeconds(remaining);
  final seconds = totalSeconds.remainder(60).toString().padLeft(2, '0');
  final minutes = totalSeconds ~/ 60;
  final hours = minutes ~/ 60;
  if (hours > 0) {
    final minutePart = minutes.remainder(60).toString().padLeft(2, '0');
    return '$hours:$minutePart:$seconds';
  }
  return '$minutes:$seconds';
}
