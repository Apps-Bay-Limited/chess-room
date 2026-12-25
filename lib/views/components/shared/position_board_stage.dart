import 'dart:math' as math;

import 'package:chess_room/logic/chess_board.dart';
import 'package:chess_room/logic/chess_piece.dart';
import 'package:chess_room/logic/move_calculation/move_classes/move_stack_object.dart';
import 'package:chess_room/logic/move_impact.dart';
import 'package:chess_room/logic/piece_drag.dart';
import 'package:chess_room/logic/piece_motion.dart';
import 'package:chess_room/logic/piece_painter.dart';
import 'package:chess_room/logic/special_move_effect.dart';
import 'package:chess_room/util/ui_sound_player.dart';
import 'package:chess_room/views/components/main_menu_view/game_options/side_picker.dart';
import 'package:flame/components.dart' show Sprite;
import 'package:flutter/widgets.dart';

/// A piece as a board shows it. The engine reuses and changes its own pieces.
typedef BoardPiece = ({ChessPieceType type, Player player});

BoardPiece _seen(ChessPiece piece) => (type: piece.type, player: piece.player);

List<BoardPiece?> snapshotOf(ChessBoard board) => [
  for (final piece in board.tiles) piece == null ? null : _seen(piece),
];

/// The last move of a board, kept as what can be seen of it.
class BoardStep {
  /// The moved piece, and in castling its partner.
  final List<({int from, int to, BoardPiece before, BoardPiece after})> flights;
  final ({int tile, BoardPiece piece})? victim;
  final bool castled;
  final bool enPassant;
  final bool promotion;

  BoardStep._({
    required this.flights,
    required this.victim,
    required this.castled,
    required this.enPassant,
    required this.promotion,
  });

  /// [entry] has to be the last move made, with its pieces still in place.
  factory BoardStep.of(MoveStackObject entry) {
    final moved = entry.movedPiece;
    final other = entry.enPassant ? entry.enPassantPiece : entry.takenPiece;
    final after = _seen(moved);
    return BoardStep._(
      flights: [
        (
          from: entry.move.from,
          to: moved.tile,
          before: entry.promotion
              ? (type: ChessPieceType.pawn, player: moved.player)
              : after,
          after: after,
        ),
        if (entry.castled)
          (
            from: entry.move.to,
            to: other!.tile,
            before: _seen(other),
            after: _seen(other),
          ),
      ],
      victim: entry.castled || other == null
          ? null
          : (tile: other.tile, piece: _seen(other)),
      castled: entry.castled,
      enPassant: entry.enPassant,
      promotion: entry.promotion,
    );
  }

  Player get player => flights.first.after.player;

  /// What [position] looked like before this move.
  List<BoardPiece?> undo(List<BoardPiece?> position) {
    final before = List.of(position);
    for (final flight in flights) {
      before[flight.to] = null;
    }
    for (final flight in flights) {
      before[flight.from] = flight.before;
    }
    final captured = victim;
    if (captured != null) before[captured.tile] = captured.piece;
    return before;
  }
}

class _Actor {
  final BoardPiece piece;

  /// What the piece looks like until it lands: a pawn, if it promotes.
  final BoardPiece shape;
  final PieceMotion motion;

  _Actor(this.piece, this.motion, {BoardPiece? shape}) : shape = shape ?? piece;
}

class _Arrival {
  final BoardStep step;
  final List<_Actor> movers;
  final _Actor? victim;
  final Offset travel;
  final ({int tile, BoardPiece piece})? checkedKing;

  /// Null once a later move has made this one old news.
  UiSound? sound;

  /// Seconds since the landing.
  double? age;

  _Arrival({
    required this.step,
    required this.movers,
    required this.victim,
    required this.travel,
    required this.checkedKing,
    required this.sound,
  });

  double get removalDelay => step.enPassant ? _secondBeat(step, sound) ?? 0 : 0;
}

/// The piece under a finger. The engine moves its own piece on as soon as a
/// drop is accepted, so this remembers where and as what it was picked up.
class _Held {
  final int tile;
  final BoardPiece piece;
  final PieceDrag drag;

  /// The square under the finger, and whether the piece may go there.
  int? over;
  bool legal = false;

  /// Let go, but not yet on its way to a square. It hangs still until then.
  bool released = false;

  _Held(this.tile, this.piece, this.drag) : over = tile;
}

double? _secondBeat(BoardStep step, UiSound? sound) {
  final beat =
      sound?.secondBeat ??
      (step.promotion ? UiSound.piecePromote.secondBeat : null);
  return beat == null ? null : beat.inMilliseconds / 1000;
}

/// Draws the pieces of a practice board that are on the move, and what their
/// landing sets off. Pieces at rest stay in their squares.
///
/// It moves pieces the way the match board does, at a fixed size that the
/// painting scales to the board on screen.
class BoardStage extends ChangeNotifier {
  static const tileSize = 44.0;

  /// The space around a piece in its square, whatever the size of the board.
  static const pieceMargin = 3.0;
  static const _captureFadeSeconds = 0.14;
  static const _center = Offset(tileSize / 2, tileSize / 2);

  /// Called as a move lands, for its sound and touch.
  final ValueChanged<UiSound> onLanded;

  /// Called as a held piece settles over another legal square.
  final VoidCallback onGuide;

  BoardStage({required this.onLanded, required this.onGuide});

  /// Empty until all pictures are ready. No piece moves before that.
  Map<BoardPiece, Sprite> sprites = const {};
  bool flipped = false;
  bool reduceMotion = false;

  /// The square of the selected piece, which stands a little larger.
  int? selected;

  final _actors = <int, _Actor>{};
  final _arrivals = <_Arrival>[];
  MoveImpact? _impact;
  int? _struckKing;
  SpecialMoveEffect? _special;
  _Held? _held;

  bool get isReady => sprites.isNotEmpty;

  /// Whether the next frame may differ from this one.
  bool get isBusy =>
      _actors.isNotEmpty ||
      _arrivals.isNotEmpty ||
      _impact != null ||
      _special != null ||
      isDragging;
  bool get inFlight => _actors.values.any((actor) => actor.motion.isMoving);

  bool get isHolding => _held != null;
  bool get isDragging => !(_held?.released ?? true);

  /// The squares to leave empty, because their piece is drawn here.
  Set<int> get covered => {..._actors.keys, ?_held?.tile};

  Offset _corner(int tile) {
    final index = flipped ? 63 - tile : tile;
    return Offset(index % 8 * tileSize, index ~/ 8 * tileSize);
  }

  Rect _square(int tile) => _corner(tile) & const Size.square(tileSize);

  int? tileAt(Offset position) {
    if (!(Offset.zero & const Size.square(8 * tileSize)).contains(position)) {
      return null;
    }
    final index = position.dy ~/ tileSize * 8 + position.dx ~/ tileSize;
    return flipped ? 63 - index : index;
  }

  /// Puts every piece down and forgets what was going on.
  void clear() {
    _actors.clear();
    _arrivals.clear();
    _impact = null;
    _special = null;
    _held = null;
    notifyListeners();
  }

  PieceMotion _still(BoardPiece piece, int tile, {bool pickedUp = false}) =>
      PieceMotion(piece.type, tile, pickedUp: pickedUp)
        ..spriteX = _corner(tile).dx
        ..spriteY = _corner(tile).dy;

  /// Takes the piece on [tile] into the air, from wherever it is drawn now.
  ({Offset origin, bool dropped, bool pickedUp}) _lift(int tile) {
    final held = _held;
    if (held != null && held.tile == tile) {
      _held = null;
      return (
        origin: _heldCenter(held, tileSize - 2 * pieceMargin) - _center,
        dropped: true,
        pickedUp: false,
      );
    }
    final motion = _actors.remove(tile)?.motion;
    return (
      origin: motion == null
          ? _corner(tile)
          : Offset(motion.spriteX, motion.spriteY),
      dropped: false,
      pickedUp: motion == null && tile == selected,
    );
  }

  /// Shows [step] being made. Its [sound] waits for the landing.
  void play(
    BoardStep step, {
    required UiSound sound,
    ({int tile, BoardPiece piece})? checkedKing,
  }) {
    // Moves that follow each other quickly are not all heard.
    for (final arrival in _arrivals) {
      arrival.sound = null;
    }

    final victim = step.victim;
    final captured = victim == null
        ? null
        : _actors.remove(victim.tile) ??
              _Actor(victim.piece, _still(victim.piece, victim.tile));
    final striking = victim != null || checkedKing != null;
    final starts = [for (final flight in step.flights) _lift(flight.from)];
    final movers = <_Actor>[];
    for (final (index, flight) in step.flights.indexed) {
      final start = starts[index];
      final motion = PieceMotion(
        flight.before.type,
        flight.to,
        pickedUp: start.pickedUp,
      );
      final path = (_corner(flight.to) - start.origin) / tileSize;
      motion.glideFrom(
        start.origin,
        destination: flight.to,
        duration: step.castled
            ? PieceMotion.castleSeconds
            : start.dropped
            ? PieceMotion.dropSeconds
            : striking
            ? PieceMotion.strikeSeconds(path.distance)
            : PieceMotion.travelSeconds(math.max(path.dx.abs(), path.dy.abs())),
        fromDrag: start.dropped,
        castling: step.castled,
        striking: striking,
      );
      final actor = _Actor(flight.after, motion, shape: flight.before);
      movers.add(actor);
      _actors[flight.to] = actor;
    }
    final first = step.flights.first;
    _arrivals.add(
      _Arrival(
        step: step,
        movers: movers,
        victim: captured,
        travel: _corner(first.to) - _corner(first.from),
        checkedKing: checkedKing,
        sound: sound,
      ),
    );
    notifyListeners();
  }

  /// Shows [step] being taken back, without a sound.
  void takeBack(BoardStep step) {
    _impact = null;
    _special = null;
    // A piece that was never hit is still standing.
    final unfinished = _arrivals
        .where((arrival) => arrival.step == step && arrival.age == null)
        .firstOrNull;
    _arrivals.removeWhere((arrival) => arrival.step == step);
    for (final arrival in _arrivals) {
      arrival.sound = null;
    }

    final starts = [for (final flight in step.flights) _lift(flight.to)];
    var duration = 0.0;
    for (final (index, flight) in step.flights.indexed) {
      final origin = starts[index].origin;
      final path = (_corner(flight.from) - origin) / tileSize;
      duration = PieceMotion.travelSeconds(
        math.max(path.dx.abs(), path.dy.abs()),
      );
      _actors[flight.from] = _Actor(
        flight.before,
        PieceMotion(flight.before.type, flight.from)
          ..glideFrom(origin, destination: flight.from, duration: duration),
      );
    }
    final victim = step.victim;
    if (victim != null) {
      _actors[victim.tile] =
          unfinished?.victim ??
          _Actor(
            victim.piece,
            _still(victim.piece, victim.tile)..appear(duration: duration),
          );
    }
    notifyListeners();
  }

  /// Puts [piece] under a finger at [position].
  void pickUp(ChessPiece piece, Offset position) {
    final home = _corner(piece.tile) + _center;
    _actors.remove(piece.tile);
    _held = _Held(
      piece.tile,
      _seen(piece),
      PieceDrag(piece, position, home: home),
    );
    notifyListeners();
  }

  /// Follows the finger. [legal] tells whether the piece may go to a square.
  void moveHeldPiece(
    Offset position, {
    required bool Function(int tile) legal,
  }) {
    final held = _held;
    if (held == null) return;
    final tile = held.over = tileAt(position);
    held.legal = tile != null && legal(tile);
    held.drag.moveTo(
      position,
      tile: tile,
      square: held.legal ? _square(tile!) : null,
    );
    notifyListeners();
  }

  /// Lets go of the held piece, which hangs in the air until either [play]
  /// takes it on to its new square or [returnHeldPiece] brings it back.
  void release() => _held?.released = true;

  void returnHeldPiece() {
    final held = _held;
    if (held == null) return;
    final origin = _lift(held.tile).origin;
    if (!reduceMotion) {
      _actors[held.tile] = _Actor(
        held.piece,
        PieceMotion(held.piece.type, held.tile)..glideFrom(
          origin,
          destination: held.tile,
          duration: PieceMotion.returnSeconds,
          fromDrag: true,
        ),
      );
    }
    notifyListeners();
  }

  void advance(double seconds) {
    if (_impact?.advance(seconds) ?? false) _impact = null;
    if (_special?.advance(seconds) ?? false) _special = null;
    // Cap travel so a slow frame cannot skip a whole move. What follows the
    // landing keeps up with the sound instead.
    final travel = seconds.clamp(0.0, 0.05);
    void carryOn(_Actor actor) => actor.motion.advance(
      actor.motion.isMoving ? travel : seconds,
      _corner(actor.motion.tile),
      selected: actor.motion.tile == selected,
    );

    final held = _held;
    if (held != null && isDragging && held.drag.advance(travel)) onGuide();
    _actors.values.forEach(carryOn);
    for (final arrival in _arrivals) {
      final victim = arrival.victim;
      if (victim != null && victim.motion.isMoving) carryOn(victim);
      final age = arrival.age;
      if (age != null) {
        arrival.age = age + seconds;
      } else if (!arrival.movers.any(_isUnderway)) {
        arrival.age = 0;
        _land(arrival);
      }
    }
    _arrivals.removeWhere(
      (arrival) =>
          arrival.age != null &&
          (arrival.victim == null ||
              arrival.age! >= _captureFadeSeconds + arrival.removalDelay),
    );
    if (_impact == null && _special == null && _arrivals.isEmpty) {
      _actors.removeWhere((_, actor) => !actor.motion.isBusy);
    }
    notifyListeners();
  }

  /// False once a later move has captured the piece or taken it on.
  bool _isUnderway(_Actor actor) =>
      actor.motion.isMoving && _actors.containsValue(actor);

  /// Follows the match board: see `ChessGame._landMove`.
  void _land(_Arrival arrival) {
    final sound = arrival.sound;
    if (sound == null) return;
    onLanded(sound);

    final step = arrival.step;
    final to = step.flights.first.to;
    final mover = arrival.movers.first.motion;
    final king = arrival.checkedKing;
    final special = _special = _specialEffect(arrival, sound);
    if (special != null) {
      if (special.kind != SpecialMove.promotion) {
        _actors[special.primary]?.motion.landQuietly();
      }
      if (king == null) return;
    }
    if (step.victim != null || king != null) {
      final mate = sound.endsMatch && sound.secondBeat != null;
      if (special == null) mover.emphasizeLanding(striking: true, mate: mate);
      _impact = MoveImpact(
        contact: _corner(to) + _center,
        heading: arrival.travel.direction,
        capture: step.victim != null,
        kingOnly: special != null,
        king: king != null && sound.secondBeat != null
            ? _corner(king.tile) + _center
            : null,
        mate: mate,
        secondBeat: sound.secondBeat,
      );
      // The struck king rocks, so it has to leave its square for a moment.
      _struckKing = king?.tile;
      if (king != null) {
        _actors.putIfAbsent(
          king.tile,
          () => _Actor(king.piece, _still(king.piece, king.tile)),
        );
      }
    } else if (sound == UiSound.pieceMove) {
      mover.landQuietly();
    } else {
      mover.emphasizeLanding();
    }
  }

  SpecialMoveEffect? _specialEffect(_Arrival arrival, UiSound sound) {
    final step = arrival.step;
    final beat = _secondBeat(step, sound);
    if (beat == null) return null;
    final to = step.flights.first.to;
    if (step.castled) {
      final other = step.flights.last.to;
      final kingFirst = step.flights.first.after.type == ChessPieceType.king;
      return SpecialMoveEffect(
        SpecialMove.castle,
        kingFirst ? to : other,
        beat,
        secondary: kingFirst ? other : to,
      );
    }
    if (step.promotion) {
      return SpecialMoveEffect(SpecialMove.promotion, to, beat);
    }
    if (step.enPassant) {
      return SpecialMoveEffect(
        SpecialMove.enPassant,
        to,
        beat,
        secondary: step.victim!.tile,
        direction: arrival.travel.dx.sign,
      );
    }
    return null;
  }

  Offset _heldCenter(_Held held, double pieceSize) => held.drag.centerOn(
    tileSize: tileSize,
    size: _heldSize(pieceSize),
    snap: held.legal ? _corner(held.over!) + _center : null,
    reduceMotion: reduceMotion,
  );

  double _heldSize(double pieceSize) =>
      pieceSize * (reduceMotion ? 1 : PieceMotion.dragScale);

  void paint(Canvas canvas, Size size, Color checkColor) {
    if (!isBusy && !isHolding) return;
    final scale = size.width / (8 * tileSize);
    // Matches the piece in its square, so that nothing jumps on the handover.
    final pieceSize = tileSize - 2 * pieceMargin / scale;
    canvas.save();
    canvas.scale(scale);
    _paintDropTarget(canvas, pieceSize);
    for (final arrival in _arrivals) {
      final victim = arrival.victim;
      final sprite = victim == null ? null : sprites[victim.piece];
      if (victim == null || sprite == null) continue;
      final age = arrival.age;
      final elapsed = (age ?? 0) - arrival.removalDelay;
      paintCapturedPiece(
        canvas,
        sprite,
        victim.motion,
        tileSize: tileSize,
        size: pieceSize,
        travel: arrival.travel,
        enPassant: arrival.step.enPassant,
        progress: age == null || elapsed < 0
            ? 0
            : (0.07 + 0.93 * elapsed / _captureFadeSeconds).clamp(0.0, 1.0),
      );
    }
    // Draw lifted pieces over the others.
    for (final elevated in const [false, true]) {
      for (final MapEntry(key: tile, value: actor) in _actors.entries) {
        if (actor.motion.isElevated == elevated) {
          _paintActor(canvas, tile, actor, pieceSize);
        }
      }
    }
    _special?.paint(canvas, tileSize, (tile) => _corner(tile) + _center);
    _impact?.paint(canvas, tileSize, checkColor);
    final held = _held;
    final sprite = sprites[held?.piece];
    if (held != null && sprite != null) {
      paintDraggedPiece(
        canvas,
        sprite,
        held.drag,
        center: _heldCenter(held, pieceSize),
        tileSize: tileSize,
        size: _heldSize(pieceSize),
        reduceMotion: reduceMotion,
      );
    }
    canvas.restore();
  }

  void _paintActor(Canvas canvas, int tile, _Actor actor, double pieceSize) {
    final motion = actor.motion;
    final special = _special;
    final onItsWay =
        motion.isMoving || (special != null && special.showsPawn(tile));
    final sprite = sprites[onItsWay ? actor.shape : actor.piece];
    if (sprite == null) return;
    paintPiece(
      canvas,
      sprite,
      motion,
      tileSize: tileSize,
      size: pieceSize,
      // Pieces at rest have no shadow here, and none is left on landing.
      shadow: elevatedPieceShadow(opacity: motion.airWeight),
      rim: castlingRim(actor.piece.player),
      pickupHeight: 0,
      tilt: tile == _struckKing ? _impact?.kingTilt ?? 0 : 0,
      reshape: special == null
          ? null
          : (rect) => special.pose(tile, rect, tileSize),
    );
  }

  void _paintDropTarget(Canvas canvas, double pieceSize) {
    final held = _held;
    if (held == null || held.released || held.over == held.tile) return;
    final sprite = sprites[held.piece];
    if (sprite != null) {
      paintOriginGhost(
        canvas,
        sprite,
        _square(held.tile).deflate((tileSize - pieceSize) / 2),
      );
    }
    final over = held.over;
    if (over == null) return;
    paintDropTarget(
      canvas,
      _square(over),
      legal: held.legal,
      pulse: reduceMotion ? 0 : held.drag.pulse,
    );
  }
}
