import 'dart:math' as math;
import 'dart:ui';

import 'chess_piece.dart';

/// A piece held by a finger, on the match board or on a practice board.
class PieceDrag {
  final ChessPiece piece;
  final Offset _grabOffset;
  Offset position;

  /// The legal square the piece hovers over, once it is well inside.
  int? target;
  int? _lastGuide;
  Offset _anchor = Offset.zero;
  double _dwell = 0;
  double _cooldown = 0.10;
  double _rise = 0;
  double _focus = 0;
  double pulse = 0;

  /// [home] is the centre of the square the piece was picked up from.
  PieceDrag(this.piece, this.position, {required Offset home})
    : _grabOffset = home - position;

  /// Follows the finger. [square] is the legal square under it, if any.
  void moveTo(Offset next, {int? tile, Rect? square}) {
    position = next;
    if (tile == null || square == null) return _hover(null, 0);
    // Keep the full square droppable, but reserve the tick for its interior.
    final side = square.width;
    final inside = square.deflate(side * (target == tile ? 0.05 : 0.13));
    _hover(inside.contains(next) ? tile : null, side);
  }

  void _hover(int? next, double tileSize) {
    if (next == target) {
      // Crossing a square slowly is still a sweep. Count dwell only while
      // the finger stays within a small radius of the same point.
      final tolerance = tileSize * 0.14;
      if (next == null ||
          next == _lastGuide ||
          (position - _anchor).distanceSquared <= tolerance * tolerance) {
        return;
      }
    }
    target = next;
    _anchor = position;
    pulse = 0;
    _dwell = 0;
  }

  double get focus => _focus * _focus * (3 - 2 * _focus);
  double get lift => 0.07 + 0.11 * _rise * (2 - _rise) - 0.065 * focus;

  // Return true once on settling inside a new legal square. No delayed work
  // survives a pointer cancellation, quick release, or board replacement.
  bool advance(double dt) {
    _rise = (_rise + dt / 0.085).clamp(0.0, 1.0);
    _focus = (_focus + (target == null ? -dt : dt) / 0.085).clamp(0.0, 1.0);
    pulse = (pulse - dt / 0.14).clamp(0.0, 1.0);
    _cooldown -= dt;
    if (target == null || target == _lastGuide) return false;
    _dwell += dt;
    if (_dwell < 0.065 || _cooldown > 0) return false;
    _lastGuide = target;
    _cooldown = 0.14;
    pulse = 1;
    return true;
  }

  /// The centre of the held piece, drawn at [size] and kept on the board.
  /// [snap] is the centre of the legal square under the finger, if any.
  Offset centerOn({
    required double tileSize,
    required double size,
    required Offset? snap,
    required bool reduceMotion,
  }) {
    var center = position + _grabOffset;
    if (!reduceMotion && snap != null) {
      // Ease the preview into a legal square. The pull reaches zero at the
      // boundary, and the unmodified pointer still decides the move.
      final offset = position - snap;
      final distance = math.max(offset.dx.abs(), offset.dy.abs());
      final pull =
          (0.72 + 0.16 * focus) * (1 - 2 * distance / tileSize).clamp(0.0, 1.0);
      center += (snap - center) * pull;
    }
    final height = reduceMotion ? 0.0 : tileSize * lift;
    final margin = size / 2;
    final far = 8 * tileSize - margin;
    return Offset(
      center.dx.clamp(margin, far),
      (center.dy - height).clamp(margin, far),
    );
  }
}
