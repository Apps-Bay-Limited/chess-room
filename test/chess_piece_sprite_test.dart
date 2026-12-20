import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/chess_piece_sprite.dart';
import 'package:chess_room/model/app_model.dart';
import 'package:flame/flame.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('strike carries speed into contact and rebounds once', (
    tester,
  ) async {
    final rook = ChessBoard().tiles[56]!;
    final pose = await _loadPose(tester, rook);
    final model = _UnflippedModel();
    void advance(double dt) =>
        pose.update(dt, 50, model, rook, reduceMotion: false);

    pose.glideFrom(
      Offset.zero,
      destination: rook.tile,
      duration: 0.16,
      striking: true,
    );
    advance(0.14);
    expect(pose.spriteY, inExclusiveRange(300, 340));
    expect(pose.settle, 0);
    advance(0.02);
    expect(pose.spriteY, 350);
    expect(pose.isMoving, isFalse);
    pose.emphasizeLanding(striking: true);
    expect(pose.settle, closeTo(0.15, 0.001));
    advance(0.085);
    expect(pose.settle, closeTo(-0.035, 0.001));
    advance(0.095);
    expect(pose.settle, 0);
    expect(pose.isElevated, isFalse);

    pose.emphasizeLanding(mate: true);
    expect(pose.settle, closeTo(0.18, 0.001));
    advance(0.03);
    pose.glideFrom(Offset.zero, destination: rook.tile, duration: 0.16);
    expect(pose.settle, 0);
    advance(0.08);
    expect(pose.spriteY, closeTo(350 * 0.67, 0.001));
    advance(0.08);
    pose.emphasizeLanding();
    expect(pose.settle, 0);
    advance(0.028);
    expect(pose.settle, closeTo(0.11, 0.001));
  });

  testWidgets('knight strikes keep the apex and drag releases stay low', (
    tester,
  ) async {
    final knight = ChessBoard().tiles[62]!;
    final pose = await _loadPose(tester, knight);
    final model = _UnflippedModel();
    pose.glideFrom(
      const Offset(250, 250),
      destination: knight.tile,
      duration: 0.16,
      striking: true,
    );
    pose.update(0.08, 50, model, knight, reduceMotion: false);
    expect(Offset(pose.spriteX, pose.spriteY), const Offset(275, 300));
    expect(pose.liftHeight, closeTo(0.18, 0.001));
    pose.glideFrom(
      const Offset(298, 340),
      destination: knight.tile,
      duration: 0.085,
      fromDrag: true,
      striking: true,
    );
    expect(pose.releaseWeight, 1);
    pose.update(0.0425, 50, model, knight, reduceMotion: false);
    expect(pose.liftHeight, 0);
    expect(pose.releaseWeight, inExclusiveRange(0, 1));
    expect(pose.spriteY, closeTo(350 - 10 * pose.releaseWeight, 0.001));
    pose.update(0, 50, model, knight, reduceMotion: true);
    expect(Offset(pose.spriteX, pose.spriteY), const Offset(300, 350));
    expect(pose.releaseWeight, 0);
    expect(pose.settle, 0);
    expect(pose.isElevated, isFalse);
  });

  testWidgets('a quick start shares the in-flight theme preload', (
    tester,
  ) async {
    addTearDown(Flame.images.clearCache);
    await tester.runAsync(() async {
      const theme = 'Classic';
      final loading = ChessPieceSprite.preload(theme);
      final board = ChessBoard();
      final pawn = ChessPieceSprite(board.tiles[52]!, theme);
      final neighbor = ChessPieceSprite(board.tiles[51]!, theme);
      await Future.wait([loading, pawn.ready, neighbor.ready]);
      expect(Flame.images.keys, hasLength(12));
      expect(Flame.images.keys, everyElement(startsWith('pieces/classic/')));
      final image = pawn.sprite!.image;
      expect(image, same(neighbor.sprite!.image));
      expect(image.width, ChessPieceSprite.imageWidth);
      expect(image.height, image.width);

      final marble = ChessPieceSprite(board.tiles[52]!, 'Polished Marble');
      await marble.ready;
      expect(Flame.images.keys, hasLength(13));
      expect(marble.sprite!.image, isNot(same(image)));
    });
  });
}

class _UnflippedModel extends Fake implements AppModel {
  @override
  bool get flip => false;
}

Future<ChessPieceSprite> _loadPose(
  WidgetTester tester,
  ChessPiece piece,
) async {
  addTearDown(Flame.images.clearCache);
  late ChessPieceSprite pose;
  await tester.runAsync(() async {
    pose = ChessPieceSprite(piece, 'Classic');
    await pose.ready;
  });
  return pose;
}
