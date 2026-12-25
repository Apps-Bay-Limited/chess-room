import 'dart:math' as math;
import 'dart:ui';

import 'package:chess_room/model/app_model.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/sprite.dart';

import 'chess_piece.dart';
import 'piece_motion.dart';
import 'shared_functions.dart';

/// A piece on the match board: its picture, and where that is drawn.
class ChessPieceSprite extends PieceMotion {
  final String pieceTheme;
  Sprite? sprite;
  Sprite? pawnSprite;
  late final Future<void> ready;
  int _pendingImages = 0;

  ChessPieceSprite(ChessPiece piece, this.pieceTheme)
    : super(piece.type, piece.tile) {
    ready = initSprite(piece);
  }

  @override
  bool get isBusy => super.isBusy || _pendingImages > 0;

  void update(
    double dt,
    double tileSize,
    AppModel appModel,
    ChessPiece piece, {
    required bool reduceMotion,
    bool selected = false,
  }) {
    // An immediate AI choice must not turn the moving pawn into a jumping
    // knight before it has reached the back rank. A promoted piece likewise
    // stays what it is until its own step back begins.
    final keepsShape =
        !reduceMotion &&
        (isWaiting ||
            type == ChessPieceType.pawn && (piece.tile != tile || isMoving));
    if (piece.type != type && !keepsShape) {
      type = piece.type;
      initSprite(piece);
    }
    final home = Offset(
      getXFromTile(piece.tile, tileSize, appModel),
      getYFromTile(piece.tile, tileSize, appModel),
    );

    if (reduceMotion) {
      tile = piece.tile;
      rest(home);
      return;
    }

    if (piece.tile != tile) {
      final distance = math.max(
        (home.dx - spriteX).abs(),
        (home.dy - spriteY).abs(),
      );
      glideFrom(
        Offset(spriteX, spriteY),
        destination: piece.tile,
        duration: PieceMotion.travelSeconds(distance / tileSize),
      );
    }
    advance(dt, home, selected: selected);
  }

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

  /// The picture of a piece, from the images [preload] already prepared.
  static Future<Sprite> load(
    String theme,
    ChessPieceType type,
    Player player,
  ) async =>
      Sprite(await _image(theme, type, player))
        ..paint.filterQuality = FilterQuality.medium;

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
    final Sprite loaded;
    _pendingImages++;
    try {
      loaded = await load(pieceTheme, requestedType, piece.player);
    } finally {
      _pendingImages--;
    }
    if (type != requestedType) return;
    sprite = loaded;
    if (requestedType == ChessPieceType.pawn ||
        requestedType == ChessPieceType.promotion) {
      pawnSprite = sprite;
    }
  }

  void initSpritePosition(double tileSize, AppModel appModel) => rest(
    Offset(
      getXFromTile(tile, tileSize, appModel),
      getYFromTile(tile, tileSize, appModel),
    ),
  );
}
