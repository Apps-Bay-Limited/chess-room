import 'dart:math' as math;
import 'dart:ui';

import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/sprite.dart';

import 'chess_piece.dart';
import 'shared_functions.dart';

enum _Landing {
  rest(0.045),
  quiet(0.075, rebound: 0.016),
  accent(0.11),
  strike(0.15, rebound: 0.035, duration: 0.18),
  mate(0.18, rebound: 0.035, duration: 0.18);

  const _Landing(this.compression, {this.rebound = 0, this.duration = 0.14});

  final double compression;
  final double rebound;
  final double duration;
}

class ChessPieceSprite {
  static const double dragScale = 1.1;

  late ChessPieceType type;
  final String pieceTheme;
  late int tile;
  Sprite? sprite;
  Sprite? pawnSprite;
  late final Future<void> ready;
  double spriteX = 0;
  double spriteY = 0;
  double _startX = 0;
  double _startY = 0;
  double _glideDuration = 0.15;
  double _animProgress = 1.0;
  bool _fromDrag = false;
  bool _castling = false;
  bool _striking = false;
  double _settleProgress = 1.0;
  _Landing _landing = _Landing.rest;
  bool _selected = false;
  double _pickupStart = 0;
  double _pickupProgress = 1;
  int _pendingImages = 0;

  ChessPieceSprite(ChessPiece piece, this.pieceTheme) {
    tile = piece.tile;
    type = piece.type;
    ready = initSprite(piece);
  }

  bool get isMoving => _animProgress < 1;
  bool get isCastling => _castling && isMoving;

  /// Whether the next frame may differ from this one.
  bool get isBusy =>
      isMoving ||
      _settleProgress < 1 ||
      _pickupProgress < 1 ||
      _pendingImages > 0;
  bool get isElevated => isMoving || _settleProgress < 1 || pickup > 0;
  double get contactWeight =>
      _landing == _Landing.quiet ? 1 - _settleProgress : 0;

  // Keep the lift on the sprite so a tap-to-move or a change of selection
  // starts at the visible pose, including when a finger moves very quickly.
  double get pickup {
    final remaining = 1 - _pickupProgress;
    if (!_selected) return _pickupStart * remaining * remaining;
    final eased = 1 + remaining * remaining * (1.65 - 2.65 * remaining);
    return _pickupStart + (1 - _pickupStart) * eased;
  }

  // A released piece is already in the air. Bring it straight down from
  // the drag pose instead of starting another hop at the pointer.
  double get releaseWeight {
    if (!_fromDrag || !isMoving) return 0;
    return 1 - _travel;
  }

  static double _smoothStep(double t) => t * t * (3 - 2 * t);

  double get _travel {
    final t = _animProgress;
    if (_striking) {
      // Keep speed through contact without overshooting the square. A knight
      // still crosses the midpoint at the top of its jump.
      if (!_fromDrag && type == ChessPieceType.knight) {
        return 0.6 * t + 0.4 * _smoothStep(t);
      }
      return t + 0.35 * t * (1 - t);
    }
    if (_fromDrag || _castling || type == ChessPieceType.knight) {
      return _smoothStep(t);
    }
    // Decelerate into a quiet landing without hovering over the last few
    // pixels while the player waits for the contact sound.
    return t + 0.68 * t * (1 - t);
  }

  double get lift {
    if (!isMoving || _fromDrag) return 0;
    final arc = math.sin(math.pi * _animProgress);
    return _striking && type != ChessPieceType.knight ? 0.6 * arc : arc;
  }

  double get liftHeight {
    // Let the rook pass on the inside of the rank, even on a flipped board.
    if (isCastling && type == ChessPieceType.rook) {
      // Leave the last bit of height for the rook's own landing beat.
      final height = 0.38 * lift + castleLift * _smoothStep(_animProgress);
      return (_startY == 0 ? -1 : 1) * height;
    }
    return (type == ChessPieceType.knight ? 0.18 : 0.075) * lift;
  }

  double get settle {
    if (_settleProgress >= 1) return 0;
    final strength = _landing.compression;
    final rebound = _landing.rebound;
    if (rebound > 0) {
      // Contact is on the sound frame. Quiet moves have a shorter rebound.
      final peak = _landing == _Landing.quiet ? 0.5 : 0.085 / _landing.duration;
      if (_settleProgress < peak) {
        final t = _smoothStep(_settleProgress / peak);
        return strength - (strength + rebound) * t;
      }
      return -rebound * _smoothStep((1 - _settleProgress) / (1 - peak));
    }
    // Compress over the first 28 ms of contact, then ease back to rest.
    if (_settleProgress < 0.2) {
      final t = _settleProgress / 0.2;
      return strength * t * (2 - t);
    }
    final remaining = (1 - _settleProgress) / 0.8;
    return strength * remaining * remaining;
  }

  void landQuietly() {
    _landing = _Landing.quiet;
    _settleProgress = 0;
  }

  void emphasizeLanding({bool striking = false, bool mate = false}) {
    _settleProgress = 0;
    _landing = mate
        ? _Landing.mate
        : striking
        ? _Landing.strike
        : _Landing.accent;
  }

  void glideFrom(
    Offset origin, {
    required int destination,
    required double duration,
    bool fromDrag = false,
    bool castling = false,
    bool striking = false,
  }) {
    _fromDrag = fromDrag;
    _castling = castling;
    _striking = striking && !castling;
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
    bool selected = false,
  }) {
    // An immediate AI choice must not turn the moving pawn into a jumping
    // knight before it has reached the back rank.
    final pawnInFlight =
        !reduceMotion &&
        type == ChessPieceType.pawn &&
        (piece.tile != tile || isMoving);
    if (piece.type != type && !pawnInFlight) {
      type = piece.type;
      initSprite(piece);
    }
    final destX = getXFromTile(piece.tile, tileSize, appModel);
    final destY = getYFromTile(piece.tile, tileSize, appModel);

    if (reduceMotion) {
      tile = piece.tile;
      spriteX = destX;
      spriteY = destY;
      _striking = false;
      _selected = false;
      _pickupStart = 0;
      _pickupProgress = 1;
      _animProgress = _settleProgress = 1;
      return;
    }

    if (selected != _selected) {
      _pickupStart = pickup;
      _selected = selected;
      _pickupProgress = 0;
    }
    if (_pickupProgress < 1) {
      final duration = selected ? 0.14 : 0.075;
      _pickupProgress = (_pickupProgress + dt / duration).clamp(0.0, 1.0);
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
      final eased = _travel;
      spriteX = _startX + (destX - _startX) * eased;
      spriteY = _startY + (destY - _startY) * eased;

      if (!isMoving) {
        spriteX = destX;
        spriteY = destY;
        // Only a confirmed landing can trigger the stronger rebound.
        // A pending promotion or a check already answered stays quiet.
        _striking = false;
        _settleProgress = 0;
        _landing = _Landing.rest;
      }
    } else {
      spriteX = destX;
      spriteY = destY;
      if (_settleProgress < 1.0) {
        _settleProgress = (_settleProgress + dt / _landing.duration).clamp(
          0.0,
          1.0,
        );
      }
    }
  }

  static const castleLift = 0.14;

  // Enough for an 85-point square at 3x, including lift and drag scaling.
  static const imageWidth = 320;

  static Future<void> preload(String theme) async {
    await Future.wait([
      for (final type in ChessPieceType.values)
        if (type != ChessPieceType.promotion)
          for (final player in [Player.player1, Player.player2])
            _image(theme, type, player),
    ]);
  }

  static Future<Image> _image(
    String theme,
    ChessPieceType type,
    Player player,
  ) {
    final color = player == Player.player1 ? 'white' : 'black';
    final name = type == ChessPieceType.promotion ? 'pawn' : type.name;
    final path = 'pieces/${formatPieceTheme(theme)}/${name}_$color.png';
    // Multiple pawns, or a quick start during preload, share the same future.
    // Cache the board-sized image instead of a full 1000–1200 px original.
    final images = Flame.images;
    return images.fetchOrGenerate(path, () async {
      final bytes = await images.bundle.load('${images.prefix}$path');
      final codec = await instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        targetWidth: imageWidth,
        allowUpscaling: false,
      );
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    });
  }

  Future<void> initSprite(ChessPiece piece) async {
    final requestedType = piece.type;
    final Image image;
    _pendingImages++;
    try {
      image = await _image(pieceTheme, requestedType, piece.player);
    } finally {
      _pendingImages--;
    }
    if (type != requestedType) return;
    sprite = Sprite(image)..paint.filterQuality = FilterQuality.medium;
    if (requestedType == ChessPieceType.pawn ||
        requestedType == ChessPieceType.promotion) {
      pawnSprite = sprite;
    }
  }

  void initSpritePosition(double tileSize, AppModel appModel) {
    spriteX = getXFromTile(tile, tileSize, appModel);
    spriteY = getYFromTile(tile, tileSize, appModel);
    _startX = spriteX;
    _startY = spriteY;
    _animProgress = 1.0;
    _settleProgress = 1.0;
    _striking = false;
  }
}
