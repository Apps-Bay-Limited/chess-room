import 'dart:ui';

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
