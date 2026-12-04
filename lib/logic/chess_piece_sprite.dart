import 'dart:math' as math;
import 'dart:ui';

import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/sprite.dart';

import 'chess_piece.dart';
import 'shared_functions.dart';

class ChessPieceSprite {
  static const double _settleDuration = 0.12;

  late ChessPieceType type;
  final String pieceTheme;
  late int tile;
  Sprite? sprite;
  double spriteX = 0;
  double spriteY = 0;
  double _startX = 0;
  double _startY = 0;
  double _glideDuration = 0.15;
  double _animProgress = 1.0;
  double _settleProgress = 1.0;
  double _settleStrength = 0.045;

  ChessPieceSprite(ChessPiece piece, this.pieceTheme) {
    tile = piece.tile;
    type = piece.type;
    initSprite(piece);
  }

  bool get isMoving => _animProgress < 1;
  bool get isElevated => isMoving || _settleProgress < 1;

  double get lift => isMoving ? math.sin(math.pi * _animProgress) : 0;

  double get settle {
    final remaining = 1 - _settleProgress;
    return _settleStrength * remaining * remaining;
  }

  void emphasizeLanding() {
    _settleProgress = 0;
    _settleStrength = 0.11;
  }

  void glideFrom(
    Offset origin, {
    required int destination,
    required double duration,
  }) {
    tile = destination;
    spriteX = _startX = origin.dx;
    spriteY = _startY = origin.dy;
    _glideDuration = duration;
    _animProgress = 0;
    _settleProgress = 1;
  }

  void update(
    double dt,
    double tileSize,
    AppModel appModel,
    ChessPiece piece, {
    required bool reduceMotion,
  }) {
    if (piece.type != type) {
      type = piece.type;
      initSprite(piece);
    }
    final destX = getXFromTile(piece.tile, tileSize, appModel);
    final destY = getYFromTile(piece.tile, tileSize, appModel);

    if (reduceMotion) {
      tile = piece.tile;
      spriteX = destX;
      spriteY = destY;
      _animProgress = _settleProgress = 1;
      return;
    }

    if (piece.tile != tile) {
      final distance = math.max(
        (destX - spriteX).abs(),
        (destY - spriteY).abs(),
      );
      glideFrom(
        Offset(spriteX, spriteY),
        destination: piece.tile,
        duration: 0.115 + 0.015 * (distance / tileSize).clamp(1, 5),
      );
    }

    if (isMoving) {
      _animProgress = (_animProgress + dt / _glideDuration).clamp(0.0, 1.0);
      final remaining = 1 - _animProgress;
      final eased = 1 - remaining * remaining * remaining;
      spriteX = _startX + (destX - _startX) * eased;
      spriteY = _startY + (destY - _startY) * eased;

      if (!isMoving) {
        spriteX = destX;
        spriteY = destY;
        _settleProgress = 0;
        _settleStrength = 0.045;
      }
    } else {
      spriteX = destX;
      spriteY = destY;
      if (_settleProgress < 1.0) {
        _settleProgress = (_settleProgress + dt / _settleDuration).clamp(
          0.0,
          1.0,
        );
      }
    }
  }

  void initSprite(ChessPiece piece) async {
    final color = piece.player == Player.player1 ? 'white' : 'black';
    final requestedType = piece.type;
    final pieceName = requestedType == ChessPieceType.promotion
        ? 'pawn'
        : pieceTypeToString(requestedType);
    final path =
        'pieces/${formatPieceTheme(pieceTheme)}/${pieceName}_$color.png';
    if (Flame.images.containsKey(path)) {
      sprite = Sprite(Flame.images.fromCache(path));
      return;
    }
    final image = await Flame.images.load(path);
    if (type == requestedType) sprite = Sprite(image);
  }

  void initSpritePosition(double tileSize, AppModel appModel) {
    spriteX = getXFromTile(tile, tileSize, appModel);
    spriteY = getYFromTile(tile, tileSize, appModel);
    _startX = spriteX;
    _startY = spriteY;
    _animProgress = 1.0;
    _settleProgress = 1.0;
  }
}
