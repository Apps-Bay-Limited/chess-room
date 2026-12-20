import 'dart:math' as math;
import 'dart:ui';

import 'chess_piece_sprite.dart';

enum SpecialMove { castle, promotion, enPassant }

/// Runs from first contact, independently of the chess clock. During
/// castling the primary square is always the king's, even for a rook tap.
class SpecialMoveEffect {
  final SpecialMove kind;
  final int primary;
  final int? secondary;
  final double direction;
  final double beat;
  double _age = 0;

  SpecialMoveEffect(
    this.kind,
    this.primary,
    this.beat, {
    this.secondary,
    this.direction = 0,
  }) : assert(beat > 0),
       assert(kind != SpecialMove.enPassant || direction.abs() == 1),
       assert(kind == SpecialMove.promotion || secondary != null);

  static const _gold = Color(0xffffd27a);
  static const _light = Color(0xfffff2c7);
  static const _edge = Color(0xff844719);

  double get _approach => (_age / beat).clamp(0.0, 1.0);
  double get _after => math.max(0, _age - beat);
  double get _tail => kind == SpecialMove.promotion ? 0.28 : 0.18;
  double get _opacity => 1 - (_after / _tail).clamp(0.0, 1.0);

  bool advance(double seconds) {
    _age += seconds;
    return _age >= beat + _tail;
  }

  bool showsPawn(int tile) =>
      kind == SpecialMove.promotion && tile == primary && _approach < 0.30;

  Rect pose(int tile, Rect rect, double size) {
    if (kind == SpecialMove.castle && tile == secondary) {
      final offset =
          (rect.center.dy < size * 4 ? 1 : -1) *
          size *
          ChessPieceSprite.castleLift *
          (1 - _approach * _approach);
      final press = _age < beat
          ? 0.0
          : 0.105 * _opacity * _opacity * math.cos(_after * 29);
      return Rect.fromCenter(
        center: rect.center.translate(0, offset + rect.height * press * 0.4),
        width: rect.width * (1 + press * 0.55),
        height: rect.height * (1 - press),
      );
    }
    if (kind != SpecialMove.promotion || tile != primary) return rect;

    // Tuck the pawn in, exchange silhouettes, then open the chosen piece
    // towards the high note. Keep the base planted at either board edge.
    final t = _approach;
    final scale = t < 0.30
        ? 1 - 0.38 * (t / 0.30) * (t / 0.30)
        : 1.075 -
              0.455 * math.pow((1 - t) / 0.70, 2).toDouble() -
              0.075 * (_after / 0.12).clamp(0.0, 1.0);
    final height = rect.height * scale;
    return Rect.fromCenter(
      center: Offset(
        rect.center.dx,
        math.max(height / 2, rect.center.dy + (rect.height - height) * 0.36),
      ),
      width: rect.width * scale,
      height: height,
    );
  }

  void paint(Canvas canvas, double size, Offset Function(int) center) {
    final origin = center(primary);
    final t = _approach;
    final fade = _opacity;
    final paint = Paint()..strokeCap = StrokeCap.round;
    void line(Offset a, Offset b, double width) {
      paint
        ..color = _edge.withValues(alpha: 0.65 * fade)
        ..strokeWidth = size * (width + 0.028);
      canvas.drawLine(a, b, paint);
      paint
        ..color = _light.withValues(alpha: fade)
        ..strokeWidth = size * width;
      canvas.drawLine(a, b, paint);
    }

    switch (kind) {
      case SpecialMove.castle:
        // Pass a small glint between the two bases, then settle the rook.
        final a = origin.translate(0, size * 0.34);
        final b = center(secondary!).translate(0, size * 0.34);
        final head = Offset.lerp(a, b, t * t * (3 - 2 * t))!;
        line(Offset.lerp(a, b, 1 - fade)!, head, 0.038);
        _star(canvas, head, size * 0.115 * fade, fade);
        if (_age >= beat) {
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = size * 0.04 * fade
            ..color = _gold.withValues(alpha: fade);
          canvas.drawOval(
            Rect.fromCenter(
              center: b,
              width: size * (1.08 - 0.45 * fade),
              height: size * 0.24,
            ),
            paint,
          );
        }
      case SpecialMove.promotion:
        final spread = 1 - fade;
        final level = (0.24 + 0.76 * t) * fade;
        for (final sign in const [-1.0, 1.0]) {
          final x = sign * size * (0.26 + 0.17 * t + 0.11 * spread);
          final y = size * (0.28 - 0.50 * t - 0.16 * spread);
          _star(canvas, origin.translate(x, y), size * 0.145 * level, level);
          _star(
            canvas,
            origin.translate(x * 1.14, y + size * 0.30),
            size * 0.075 * level,
            level,
          );
        }
        final half = size * (0.16 + 0.24 * t) * fade;
        line(
          origin.translate(-half, size * 0.45),
          origin.translate(half, size * 0.45),
          0.032,
        );
      case SpecialMove.enPassant:
        // A short curved sweep connects the empty landing square to the
        // pawn that is actually removed on the adjacent rank.
        final victim = center(secondary!);
        final side = (victim.dy - origin.dy).sign;
        final arc = Rect.fromCircle(
          center: origin.translate(0, side * size * 0.57),
          radius: size * 0.29,
        );
        final sweep = -direction * side * t * math.pi;
        final start = -side * math.pi / 2;
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * 0.067
          ..color = _edge.withValues(alpha: 0.65 * fade * fade);
        canvas.drawArc(
          arc,
          start + sweep * (1 - fade),
          sweep * fade,
          false,
          paint,
        );
        paint
          ..strokeWidth = size * 0.033
          ..color = _light.withValues(alpha: fade * fade);
        canvas.drawArc(
          arc,
          start + sweep * (1 - fade),
          sweep * fade,
          false,
          paint,
        );
        if (_age < beat) {
          final tip =
              arc.center + Offset.fromDirection(start + sweep, arc.width / 2);
          _star(canvas, tip, size * 0.10, 1);
        }
        if (_age >= beat) {
          final r = size * (0.61 - 0.39 * fade * fade);
          for (final angle in const [-0.65, 0.0, 0.65]) {
            final ray = Offset.fromDirection(angle, -direction * r);
            line(victim + ray * 0.52, victim + ray, 0.045 * fade);
          }
        }
    }
  }

  static void _star(Canvas canvas, Offset at, double r, double alpha) {
    final star = Path();
    for (var i = 0; i < 8; i++) {
      final p =
          at + Offset.fromDirection(i * math.pi / 4, i.isEven ? r : r * 0.36);
      if (i == 0) {
        star.moveTo(p.dx, p.dy);
      } else {
        star.lineTo(p.dx, p.dy);
      }
    }
    star.close();
    canvas.drawPath(star, Paint()..color = _gold.withValues(alpha: alpha));
    canvas.drawCircle(
      at,
      r * 0.32,
      Paint()..color = _light.withValues(alpha: alpha),
    );
  }
}
