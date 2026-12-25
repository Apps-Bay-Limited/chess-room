import 'dart:math' as math;

import 'package:chess_room/util/app_design.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import 'piece_drag.dart';
import 'piece_motion.dart';

/// The shadow under a piece in the air.
Paint elevatedPieceShadow({double opacity = 1}) => Paint()
  ..color = Color.fromRGBO(0, 0, 0, 0x48 / 0xff * opacity)
  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);

/// The outline of a [player]'s rook as it passes the king.
Color castlingRim(Player player) => player == Player.player1
    ? const Color(0xffa46127)
    : const Color(0xffffd27a);

/// Draws one piece and its [shadow] in the pose of its [motion]. [size] is
/// that of a piece at rest. [reshape] may change the final rectangle, and
/// [rim] outlines a piece that crosses others of its own colour.
void paintPiece(
  Canvas canvas,
  Sprite sprite,
  PieceMotion motion, {
  required double tileSize,
  required double size,
  required Paint shadow,
  required Color rim,
  double pickupHeight = 0.075,
  double tilt = 0,
  Rect Function(Rect rect)? reshape,
}) {
  final opacity = motion.opacity;
  final release = motion.releaseWeight;
  final selection = motion.pickup * (1 - release);
  final lift = motion.lift;
  final settle = motion.settle;
  final drawSize =
      size *
      (1 +
          0.07 * lift * (1 - selection.clamp(0.0, 1.0)) +
          0.08 * selection +
          (PieceMotion.dragScale - 1) * release);
  final center = Offset(
    motion.spriteX + tileSize / 2,
    motion.spriteY + tileSize / 2,
  );
  final drawHeight = drawSize * (1 - settle);
  // Keep the base near the square as the piece compresses on contact.
  final drawCenter = Offset(
    center.dx,
    math.max(
      drawHeight / 2,
      center.dy -
          tileSize * (motion.liftHeight + pickupHeight * selection) +
          (drawSize - drawHeight) / 3,
    ),
  );

  canvas.drawOval(
    Rect.fromCenter(
      center: center.translate(
        0,
        tileSize * (0.36 + 0.04 * selection + 0.13 * release),
      ),
      width:
          tileSize * (0.54 + 0.08 * selection + 0.08 * release + 0.38 * settle),
      height: tileSize * 0.22,
    ),
    shadow,
  );
  // A quiet move sends a short ripple across the board under the base.
  final contact = motion.contactWeight;
  if (contact > 0) {
    final spread = 1 - contact * contact;
    canvas.drawOval(
      Rect.fromCenter(
        center: center.translate(0, tileSize * 0.34),
        width: tileSize * (0.64 + 0.48 * spread),
        height: tileSize * (0.16 + 0.13 * spread),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = tileSize * (0.016 + 0.027 * contact)
        ..color = const Color(0xffffe2a7).withValues(alpha: contact * 0.86),
    );
  }
  if (tilt != 0) {
    _rotateAbout(canvas, center.translate(0, drawSize * 0.38), tilt);
  }
  final rect = Rect.fromCenter(
    center: drawCenter,
    width: drawSize * (1 + 0.65 * settle),
    height: drawHeight,
  );
  // Separate same-colour silhouettes while the rook crosses the king
  // and the pawns behind it. The rim shrinks away before contact.
  if (motion.isCastling && lift > 0) {
    sprite.renderRect(
      canvas,
      rect.inflate(drawSize * 0.043 * lift),
      overridePaint: Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = ColorFilter.mode(rim, BlendMode.srcIn),
    );
  }
  sprite.renderRect(
    canvas,
    reshape?.call(rect) ?? rect,
    overridePaint: opacity == 1
        ? null
        : (Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Color.fromRGBO(255, 255, 255, opacity)),
  );
  if (tilt != 0) canvas.restore();
}

/// Draws a captured piece at [progress] (0 to 1) of being knocked off the
/// board along [travel], the way its capturer came.
void paintCapturedPiece(
  Canvas canvas,
  Sprite sprite,
  PieceMotion motion, {
  required double tileSize,
  required double size,
  required Offset travel,
  required bool enPassant,
  required double progress,
}) {
  final remaining = 1 - progress;
  final eased = 1 - remaining * remaining;
  final drawSize = size * (1 - 0.46 * eased);
  final push = enPassant
      ? Offset(travel.dx.sign * tileSize * 0.56 * eased, 0)
      : Offset.fromDirection(travel.direction, tileSize * 0.54 * eased);
  final center = Offset(
    motion.spriteX + tileSize / 2 + push.dx,
    motion.spriteY +
        tileSize / 2 +
        push.dy -
        tileSize * (motion.liftHeight + 0.095 * math.sin(math.pi * progress)),
  );
  if (progress > 0) {
    _rotateAbout(canvas, center, (push.dx < 0 ? -0.43 : 0.43) * eased);
  }
  sprite.renderRect(
    canvas,
    Rect.fromCenter(center: center, width: drawSize, height: drawSize),
    overridePaint: Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(255, 255, 255, remaining),
  );
  if (progress > 0) canvas.restore();
}

/// Draws the piece under a finger, at the [center] its [drag] gives.
void paintDraggedPiece(
  Canvas canvas,
  Sprite sprite,
  PieceDrag drag, {
  required Offset center,
  required double tileSize,
  required double size,
  required bool reduceMotion,
}) {
  canvas.drawOval(
    Rect.fromCenter(
      center: center.translate(
        0,
        tileSize * (0.36 + (reduceMotion ? 0 : drag.lift)),
      ),
      width: tileSize * (reduceMotion ? 0.54 : 0.60 + 0.04 * drag.focus),
      height: tileSize * 0.22,
    ),
    elevatedPieceShadow(),
  );
  sprite.renderRect(
    canvas,
    Rect.fromCenter(center: center, width: size, height: size),
  );
}

/// Marks the square a held piece is over, while [pulse] fades from 1 to 0.
void paintDropTarget(
  Canvas canvas,
  Rect square, {
  required bool legal,
  required double pulse,
}) {
  final side = square.width;
  final color = legal ? AppColors.accentBright : AppColors.error;
  canvas.drawRect(
    square,
    Paint()..color = color.withValues(alpha: 0.22 + 0.16 * pulse),
  );
  canvas.drawRect(
    square.deflate(1.5),
    Paint()
      ..color = color.withValues(alpha: 0.9)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke,
  );
  if (pulse <= 0) return;
  // A small pinch at the corners is visible beyond the finger.
  final inset = side * (0.075 + 0.06 * pulse);
  final arm = side * (0.105 + 0.09 * pulse);
  final highlight = Paint()
    ..color = const Color(0xfffff2c9).withValues(alpha: pulse)
    ..strokeWidth = side * 0.05
    ..strokeCap = StrokeCap.round;
  for (final dx in const [-1.0, 1.0]) {
    for (final dy in const [-1.0, 1.0]) {
      final corner = square.center + Offset(dx, dy) * (side / 2 - inset);
      canvas.drawLine(corner, corner.translate(-arm * dx, 0), highlight);
      canvas.drawLine(corner, corner.translate(0, -arm * dy), highlight);
    }
  }
}

/// A quiet silhouette on the square a held piece came from, for when several
/// pieces look alike.
void paintOriginGhost(Canvas canvas, Sprite sprite, Rect rect) =>
    sprite.renderRect(
      canvas,
      rect,
      overridePaint: Paint()
        ..filterQuality = FilterQuality.medium
        ..color = const Color(0x40FFFFFF),
    );

void _rotateAbout(Canvas canvas, Offset pivot, double angle) {
  canvas.save();
  canvas.translate(pivot.dx, pivot.dy);
  canvas.rotate(angle);
  canvas.translate(-pivot.dx, -pivot.dy);
}
