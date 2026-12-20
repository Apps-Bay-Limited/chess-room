import 'dart:math' as math;
import 'dart:ui';

/// One landing. All distances are relative to a square, including on a
/// flipped board. The second beat belongs to the king, even on a capture.
class MoveImpact {
  MoveImpact({
    required this.contact,
    required this.heading,
    required this.capture,
    required this.king,
    required this.mate,
    this.kingOnly = false,
    required Duration? secondBeat,
  }) : _beat = (secondBeat?.inMilliseconds ?? 0) / 1000;

  final Offset contact;
  final double heading;
  final bool capture;
  final Offset? king;
  final bool mate;
  final bool kingOnly;
  final double _beat;
  double _age = 0;

  static const _gold = Color(0xffffdf91);
  static const _ivory = Color(0xfffff4cd);
  static const _umber = Color(0xff7c3d16);
  static const _contactSeconds = 0.22;
  double get _release => mate ? 0.20 : 0.18;

  bool advance(double seconds) {
    _age += seconds;
    return _age >= math.max(_contactSeconds, _beat + _release);
  }

  // Rotate around the base of the king, never its logical hit box.
  double get kingTilt {
    final center = king;
    if (center == null || _age < _beat) return 0;
    final t = ((_age - _beat) / _release).clamp(0.0, 1.0);
    final side = center.dx < contact.dx ? -1.0 : 1.0;
    return side * (mate ? 0.20 : 0.105) * (1 - t) * (1 - t) * math.cos(t * 5.2);
  }

  void paint(Canvas canvas, double size, Color checkColor) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    if (!kingOnly && _age < _contactSeconds) {
      final left = 1 - _age / _contactSeconds;
      final travel = 1 - left * left;
      final radius = size * (0.41 + (capture ? 0.24 : 0.14) * travel);
      _ring(
        canvas,
        stroke,
        contact,
        radius,
        size * 0.045 * left,
        _umber,
        _ivory,
        left * (capture ? 1 : 0.78),
      );
      if (capture) {
        _sparks(canvas, stroke, contact, size, heading, travel, left);
      }
    }

    final center = king;
    if (center == null) return;
    // Close four broken arcs around the threatened king on the first note.
    // The second note releases them into a wider ring.
    final rim = Color.lerp(checkColor, const Color(0xffb44521), 0.38)!;
    if (_age < _beat) {
      final t = _age / _beat;
      // The four arcs fit inside a corner square even during the wind-up.
      final radius = size * (0.46 + (mate ? 0.105 : 0.07) * (1 - t) * (1 - t));
      final bounds = Rect.fromCircle(center: center, radius: radius);
      final sweep = 0.27 + t * 0.69;
      for (var i = 0; i < 4; ++i) {
        final start = math.pi * (0.25 + i / 2) - sweep / 2;
        stroke
          ..color = rim.withValues(alpha: 0.92)
          ..strokeWidth = size * 0.077;
        canvas.drawArc(bounds, start, sweep, false, stroke);
        stroke
          ..color = (mate ? _gold : _ivory).withValues(alpha: 0.95)
          ..strokeWidth = size * 0.035;
        canvas.drawArc(bounds, start, sweep, false, stroke);
      }
      return;
    }

    final left = 1 - (_age - _beat) / _release;
    final travel = 1 - left * left;
    final radius = size * (0.46 + (mate ? 0.38 : 0.21) * travel);
    _ring(
      canvas,
      stroke,
      center,
      radius,
      size * 0.052 * left,
      rim,
      mate ? _gold : _ivory,
      left,
    );
    if (mate) {
      if (travel > 0.23) {
        _ring(
          canvas,
          stroke,
          center,
          size * (0.43 + 0.16 * travel),
          size * 0.034 * left,
          _umber,
          _ivory,
          left,
        );
      }
      _sparks(canvas, stroke, center, size, math.pi / 8, travel, left);
    }
  }

  // A darker rim keeps the light stroke visible on both wood and marble.
  static void _ring(
    Canvas canvas,
    Paint stroke,
    Offset center,
    double radius,
    double width,
    Color rim,
    Color core,
    double opacity,
  ) {
    stroke
      ..color = rim.withValues(alpha: 0.80 * opacity)
      ..strokeWidth = width * 2.2;
    canvas.drawCircle(center, radius, stroke);
    stroke
      ..color = core.withValues(alpha: opacity)
      ..strokeWidth = width;
    canvas.drawCircle(center, radius, stroke);
  }

  static void _sparks(
    Canvas canvas,
    Paint stroke,
    Offset center,
    double size,
    double heading,
    double travel,
    double left,
  ) {
    // Longer flecks follow the strike. Fixed angles keep the paths stable.
    final flecks = Path();
    for (final (angle, length) in const [
      (-0.62, 0.78),
      (-0.27, 0.50),
      (0.12, 1.00),
      (0.94, 0.74),
      (1.54, 0.46),
      (2.46, 0.67),
      (3.76, 0.48),
      (4.82, 0.84),
    ]) {
      final axis = Offset.fromDirection(heading + angle, size);
      final base = center + axis * (0.49 + travel * (0.20 + length * 0.25));
      final tip = base + axis * (length * left * 0.21);
      final edge = Offset(-axis.dy, axis.dx) * (left * 0.034);
      flecks
        ..moveTo(base.dx + edge.dx, base.dy + edge.dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(base.dx - edge.dx, base.dy - edge.dy)
        ..close();
    }
    stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = size * 0.028 * left
      ..color = _umber.withValues(alpha: left * 0.80);
    canvas.drawPath(flecks, stroke);
    canvas.drawPath(flecks, Paint()..color = _ivory.withValues(alpha: left));
  }
}
