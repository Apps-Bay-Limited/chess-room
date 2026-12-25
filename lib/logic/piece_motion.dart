import 'dart:math' as math;
import 'dart:ui';

import 'chess_piece.dart';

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

/// How one piece glides, lands and is picked up, on the match board and on
/// the practice boards alike. Its position is the top left corner of the
/// square it is over.
class PieceMotion {
  static const double dragScale = 1.1;
  static const castleLift = 0.14;
  static const castleSeconds = 0.17;
  static const dropSeconds = 0.085;
  static const returnSeconds = 0.16;

  ChessPieceType type;

  /// The square the piece belongs to, even while it is still on its way.
  int tile;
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
  bool _selected;
  double _pickupStart = 0;
  double _pickupProgress = 1;
  double _glideDelay = 0;
  double _appearDelay = 0;
  double _appearDuration = 0.15;
  double _appearProgress = 1;

  PieceMotion(this.type, this.tile, {bool pickedUp = false})
    : _selected = pickedUp;

  /// How long a quiet move over [squares] squares stays in the air.
  static double travelSeconds(double squares) =>
      0.115 + 0.015 * squares.clamp(1, 5);

  /// How long a capture or a check takes to hit a square at [distance].
  static double strikeSeconds(double distance) =>
      0.112 + 0.013 * distance.clamp(1, 6);

  bool get isMoving => _animProgress < 1;
  bool get isCastling => _castling && isMoving;

  /// Whether the piece still stands on its old square, waiting for its turn.
  bool get isWaiting => isMoving && _glideDelay > 0;

  /// Whether the next frame may differ from this one.
  bool get isBusy =>
      isMoving ||
      _settleProgress < 1 ||
      _pickupProgress < 1 ||
      _appearProgress < 1;
  bool get isElevated =>
      (isMoving && !isWaiting) || _settleProgress < 1 || pickup > 0;

  /// Below 1 while a captured piece returns to the board.
  double get opacity => _smoothStep(_appearProgress);
  double get contactWeight =>
      _landing == _Landing.quiet ? 1 - _settleProgress : 0;

  /// 1 in the air, and back to 0 as the landing comes to rest.
  double get airWeight => isWaiting
      ? 0
      : isMoving
      ? 1
      : 1 - _settleProgress;

  // Keep the lift on the piece so a tap-to-move or a change of selection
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

  /// Moves the piece from [origin], after standing there for [delay] seconds.
  void glideFrom(
    Offset origin, {
    required int destination,
    required double duration,
    double delay = 0,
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
    _glideDelay = delay;
    _animProgress = 0;
    _settleProgress = 1;
  }

  /// Fades a restored piece in while its capturer leaves the square.
  void appear({required double duration, double delay = 0}) {
    _appearDuration = duration;
    _appearDelay = delay;
    _appearProgress = 0;
  }

  /// Puts the piece down on [home], the corner of its square, at once.
  void rest(Offset home) {
    spriteX = _startX = home.dx;
    spriteY = _startY = home.dy;
    _striking = false;
    _selected = false;
    _pickupStart = 0;
    _pickupProgress = 1;
    _animProgress = _settleProgress = _appearProgress = 1;
    _glideDelay = 0;
  }

  /// Carries on for [dt] seconds towards [home], the corner of its square.
  void advance(double dt, Offset home, {bool selected = false}) {
    if (selected != _selected) {
      _pickupStart = pickup;
      _selected = selected;
      _pickupProgress = 0;
    }
    if (_pickupProgress < 1) {
      final duration = selected ? 0.14 : 0.075;
      _pickupProgress = (_pickupProgress + dt / duration).clamp(0.0, 1.0);
    }

    if (_appearProgress < 1) {
      final visible = math.max(0.0, dt - _appearDelay);
      _appearDelay = math.max(0, _appearDelay - dt);
      _appearProgress = (_appearProgress + visible / _appearDuration).clamp(
        0.0,
        1.0,
      );
    }

    if (isWaiting) {
      final waited = _glideDelay;
      _glideDelay = math.max(0, _glideDelay - dt);
      if (_glideDelay > 0) return;
      dt -= waited;
    }

    if (isMoving) {
      _animProgress = (_animProgress + dt / _glideDuration).clamp(0.0, 1.0);
      final eased = _travel;
      spriteX = _startX + (home.dx - _startX) * eased;
      spriteY = _startY + (home.dy - _startY) * eased;

      if (!isMoving) {
        spriteX = home.dx;
        spriteY = home.dy;
        // Only a confirmed landing can trigger the stronger rebound.
        // A pending promotion or a check already answered stays quiet.
        _striking = false;
        _settleProgress = 0;
        _landing = _Landing.rest;
      }
    } else {
      spriteX = home.dx;
      spriteY = home.dy;
      if (_settleProgress < 1.0) {
        _settleProgress = (_settleProgress + dt / _landing.duration).clamp(
          0.0,
          1.0,
        );
      }
    }
  }
}
