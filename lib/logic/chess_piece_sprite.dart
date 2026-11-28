import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/sprite.dart';

import 'chess_piece.dart';
import 'shared_functions.dart';

class ChessPieceSprite {
  static const double _glideDuration = 0.165;
  static const double _settleDuration = 0.09;

  late ChessPieceType type;
  late String pieceTheme;
  late int tile;
  Sprite? sprite;
  double spriteX = 0;
  double spriteY = 0;
  double _startX = 0;
  double _startY = 0;
  double _animProgress = 1.0;
  double _settleProgress = 1.0;
  bool _animating = false;

  AudioCache audioCache = AudioCache();
  AudioPlayer audioPlayer = AudioPlayer();

  ChessPieceSprite(ChessPiece piece, String pieceTheme) {
    tile = piece.tile;
    type = piece.type;
    this.pieceTheme = pieceTheme;
    initSprite(piece);
  }

  /// Subtle scale multiplier during glide lift and landing settle.
  double get renderScale {
    if (_animating) {
      return 1.0 + 0.11 * math.sin(math.pi * _animProgress);
    }
    if (_settleProgress < 1.0) {
      // Gentle settle bounce after landing on a square.
      return 1.0 + 0.045 * math.sin(math.pi * _settleProgress);
    }
    return 1.0;
  }

  /// Vertical visual lift in logical pixels during glide travel.
  double get liftOffset {
    if (!_animating) return 0;
    return -5.0 * math.sin(math.pi * _animProgress);
  }

  bool get isMoving => _animating;

  void update(double dt, double tileSize, AppModel appModel, ChessPiece piece) {
    if (piece.type != type) {
      type = piece.type;
      initSprite(piece);
    }
    final destX = getXFromTile(piece.tile, tileSize, appModel);
    final destY = getYFromTile(piece.tile, tileSize, appModel);

    if (piece.tile != tile) {
      tile = piece.tile;
      _startX = spriteX;
      _startY = spriteY;
      _animProgress = 0.0;
      _settleProgress = 1.0;
      _animating = true;
    }

    final safeDt = dt.clamp(0.0, 0.05);
    if (_animating) {
      _animProgress = (_animProgress + safeDt / _glideDuration).clamp(0.0, 1.0);
      // Cubic ease-out for crisp deceleration onto the target square.
      final eased = 1.0 - math.pow(1.0 - _animProgress, 3).toDouble();
      spriteX = _startX + (destX - _startX) * eased;
      spriteY = _startY + (destY - _startY) * eased;

      if (_animProgress >= 1.0) {
        spriteX = destX;
        spriteY = destY;
        _animating = false;
        _settleProgress = 0.0;
        _playMoveSound(appModel);
      }
    } else {
      spriteX = destX;
      spriteY = destY;
      if (_settleProgress < 1.0) {
        _settleProgress =
            (_settleProgress + safeDt / _settleDuration).clamp(0.0, 1.0);
      }
    }
  }

  void _playMoveSound(AppModel appModel) async {
    if (appModel.soundEnabled) {
      await audioPlayer.play(AssetSource('audio/piece_moved.mp3'));
    }
  }

  void initSprite(ChessPiece piece) async {
    final color = piece.player == Player.player1 ? 'white' : 'black';
    var pieceName = pieceTypeToString(piece.type);
    if (piece.type == ChessPieceType.promotion) {
      pieceName = 'pawn';
    }
    sprite = Sprite(
      await Flame.images.load(
          'pieces/${formatPieceTheme(pieceTheme)}/${pieceName}_$color.png'),
    );
  }

  void initSpritePosition(double tileSize, AppModel appModel) {
    spriteX = getXFromTile(tile, tileSize, appModel);
    spriteY = getYFromTile(tile, tileSize, appModel);
    _startX = spriteX;
    _startY = spriteY;
    _animProgress = 1.0;
    _settleProgress = 1.0;
    _animating = false;
  }
}
