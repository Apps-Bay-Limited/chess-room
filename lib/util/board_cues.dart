import 'dart:ui';

import 'app_design.dart';

enum BoardCue { selected, move, capture, check, highlighted }

const _light = Color(0xFFFFFFFF);
const _dark = Color(0xFF101010);

/// Paints cues with a light mark and dark outline that read on either square.
void paintBoardCue(Canvas canvas, Rect tile, BoardCue cue) {
  final side = tile.shortestSide;
  switch (cue) {
    case BoardCue.selected:
      final frame = RRect.fromRectAndRadius(
        tile.deflate(side * 0.09),
        Radius.circular(side * 0.1),
      );
      canvas.drawRRect(frame, _stroke(_dark, side * 0.12));
      canvas.drawRRect(frame, _stroke(_light, side * 0.055));
    case BoardCue.move:
      final center = tile.center;
      final radius = side * 0.16;
      final diamond = Path()
        ..moveTo(center.dx, center.dy - radius)
        ..lineTo(center.dx + radius, center.dy)
        ..lineTo(center.dx, center.dy + radius)
        ..lineTo(center.dx - radius, center.dy)
        ..close();
      _paintFilledMark(canvas, diamond, side);
    case BoardCue.capture:
      final frame = tile.deflate(side * 0.12);
      final arm = side * 0.17;
      final corners = Path()
        ..moveTo(frame.left, frame.top + arm)
        ..lineTo(frame.left, frame.top)
        ..lineTo(frame.left + arm, frame.top)
        ..moveTo(frame.right - arm, frame.top)
        ..lineTo(frame.right, frame.top)
        ..lineTo(frame.right, frame.top + arm)
        ..moveTo(frame.right, frame.bottom - arm)
        ..lineTo(frame.right, frame.bottom)
        ..lineTo(frame.right - arm, frame.bottom)
        ..moveTo(frame.left + arm, frame.bottom)
        ..lineTo(frame.left, frame.bottom)
        ..lineTo(frame.left, frame.bottom - arm);
      canvas.drawPath(corners, _stroke(_dark, side * 0.12));
      canvas.drawPath(corners, _stroke(_light, side * 0.055));
    case BoardCue.check:
      final centerX = tile.right - side * 0.26;
      final top = tile.top + side * 0.08;
      final bottom = top + side * 0.34;
      final triangle = Path()
        ..moveTo(centerX, top)
        ..lineTo(centerX + side * 0.19, bottom)
        ..lineTo(centerX - side * 0.19, bottom)
        ..close();
      _paintFilledMark(canvas, triangle, side);
      canvas.drawLine(
        Offset(centerX, top + side * 0.13),
        Offset(centerX, top + side * 0.21),
        _stroke(_dark, side * 0.043),
      );
      canvas.drawCircle(
        Offset(centerX, top + side * 0.27),
        side * 0.024,
        Paint()..color = _dark,
      );
    case BoardCue.highlighted:
      final from = tile.bottomLeft + Offset(side * 0.3, -side * 0.11);
      final to = tile.bottomRight + Offset(-side * 0.3, -side * 0.11);
      canvas.drawLine(from, to, _stroke(_dark, side * 0.12));
      canvas.drawLine(from, to, _stroke(_light, side * 0.055));
  }
}

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

void _paintFilledMark(Canvas canvas, Path path, double side) {
  canvas.drawPath(path, Paint()..color = _light);
  canvas.drawPath(path, _stroke(_dark, side * 0.055));
}

/// Shared by the live Flame board and the practice/review boards.
void paintMoveTarget(
  Canvas canvas,
  Rect tile, {
  required bool capture,
  required bool highContrast,
  required Color color,
  double reveal = 1,
}) {
  if (highContrast) {
    paintBoardCue(canvas, tile, capture ? BoardCue.capture : BoardCue.move);
    return;
  }

  final side = tile.shortestSide;
  if (capture) {
    canvas.drawCircle(
      tile.center,
      side * 0.42 * reveal,
      _stroke(color.withValues(alpha: 0.82), (side * 0.085).clamp(2.0, 6.0)),
    );
  } else {
    canvas.drawCircle(
      tile.center,
      side * 0.165 * reveal,
      Paint()..color = const Color(0x33000000),
    );
    canvas.drawCircle(
      tile.center,
      side * 0.145 * reveal,
      Paint()..color = color.withValues(alpha: 0.88),
    );
  }
}

void paintMoveSuggestion(
  Canvas canvas,
  Rect origin,
  Offset to, {
  required bool highContrast,
}) {
  final from = origin.center;
  final tileSize = origin.shortestSide;
  if (from == to) return;
  final direction = (to - from) / (to - from).distance;
  final normal = Offset(-direction.dy, direction.dx);
  final tip = to - direction * tileSize * 0.17;
  final base = tip - direction * tileSize * 0.22;
  final wing = normal * tileSize * 0.15;
  final start = from + direction * tileSize * 0.35;
  final arrow = Path()
    ..moveTo(start.dx, start.dy)
    ..lineTo(tip.dx, tip.dy)
    ..moveTo((base + wing).dx, (base + wing).dy)
    ..lineTo(tip.dx, tip.dy)
    ..lineTo((base - wing).dx, (base - wing).dy);

  // Outline the arrow above the sprites so captures remain legible on both
  // light and dark pieces. The hollow frame identifies the starting piece.
  final paint = _stroke(_dark, 1);
  final frame = RRect.fromRectAndRadius(
    origin.deflate(tileSize * 0.06),
    Radius.circular(tileSize * 0.1),
  );
  for (final outline in [true, false]) {
    paint.color = outline
        ? const Color(0xCC1A140E)
        : highContrast
        ? const Color(0xFFFFFFFF)
        : AppColors.accentBright;
    paint.strokeWidth = tileSize * (outline ? 0.1 : 0.055);
    canvas.drawRRect(frame, paint);
    paint.strokeWidth = tileSize * (outline ? 0.16 : 0.09);
    canvas.drawPath(arrow, paint);
  }
}
