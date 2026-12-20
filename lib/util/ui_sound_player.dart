import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

enum UiSound {
  tap('audio/ui_tap.wav'),
  selection('audio/ui_select.wav'),
  pieceLift('audio/piece_lift.wav', volume: 0.43),
  pieceGuide('audio/piece_guide.wav', volume: 0.33),
  pieceMove('audio/piece_move.wav', volume: 0.52),
  pieceCapture('audio/piece_capture.wav', volume: 0.56),
  pieceCastle('audio/piece_castle.wav', volume: 0.56),
  pieceEnPassant('audio/piece_en_passant.wav', volume: 0.59),
  pieceCheck('audio/piece_check.wav', volume: 0.58),
  pieceCaptureCheck('audio/piece_capture_check.wav', volume: 0.58),
  checkmate('audio/checkmate.wav', volume: 0.56),
  captureCheckmate('audio/capture_checkmate.wav', volume: 0.56),
  piecePromote('audio/piece_promote.wav', volume: 0.52),
  gameOver('audio/game_over.wav', volume: 0.75);

  const UiSound(this.asset, {this.volume = 1.0});

  final String asset;
  final double volume;

  bool get endsMatch =>
      this == gameOver || this == checkmate || this == captureCheckmate;

  // Positions of the second notes in tool/generate_move_sounds.py.
  // Animation and haptics share these offsets even on mute.
  Duration? get secondBeat => switch (this) {
    pieceCastle => const Duration(milliseconds: 95),
    piecePromote => const Duration(milliseconds: 135),
    pieceEnPassant => const Duration(milliseconds: 70),
    pieceCheck || pieceCaptureCheck => const Duration(milliseconds: 85),
    checkmate || captureCheckmate => const Duration(milliseconds: 155),
    _ => null,
  };

  // A result can arrive in the same frame as a button or a quick reply.
  int get _priority => switch (this) {
    tap || selection || pieceLift || pieceGuide => 0,
    pieceMove => 1,
    pieceCastle || piecePromote || pieceEnPassant || pieceCapture => 2,
    pieceCheck || pieceCaptureCheck => 3,
    gameOver || checkmate || captureCheckmate => 4,
  };
}

/// Keeps one prepared player per sound so taps and chess moves never wait for
/// audio. Rapid inputs do not build up a queue of stale cues.
class UiSoundPlayer {
  final _players = <UiSound, Future<AudioPlayer?>>{};
  final _clock = Stopwatch()..start();
  Future<void> _pending = Future<void>.value();
  ({Duration time, UiSound sound})? _lastRequest;
  int _generation = 0;
  bool _disposed = false;

  void preload() {
    if (_disposed) return;
    for (final sound in UiSound.values) {
      unawaited(_prepare(sound));
    }
  }

  void play(UiSound sound) {
    if (_disposed) return;
    final requestedAt = _clock.elapsed;
    final lastRequest = _lastRequest;
    if (lastRequest != null &&
        requestedAt - lastRequest.time < const Duration(milliseconds: 45) &&
        sound._priority <= lastRequest.sound._priority) {
      return;
    }
    _lastRequest = (time: requestedAt, sound: sound);
    final generation = ++_generation;

    bool isCurrent() =>
        generation == _generation &&
        !_disposed &&
        _clock.elapsed - requestedAt < const Duration(milliseconds: 350);

    unawaited(
      _enqueue(() async {
        if (!isCurrent()) return;
        final player = await _prepare(sound);
        if (player == null || !isCurrent()) return;
        if (player.state == PlayerState.completed) {
          // Darwin can report completion before its automatic rewind finishes.
          await player.seek(Duration.zero);
        } else if (player.state != PlayerState.stopped) {
          await player.stop();
        }
        if (isCurrent()) await player.resume();
      }),
    );
  }

  void stop() {
    if (_disposed) return;
    _generation++;
    _lastRequest = null;
    unawaited(
      _enqueue(() async {
        await Future.wait(
          _players.values.map((ready) async {
            await (await ready)?.stop();
          }),
        );
      }),
    );
  }

  Future<void> dispose() {
    _disposed = true;
    return _enqueue(() async {
      await Future.wait(
        _players.values.map((ready) async {
          await (await ready)?.dispose();
        }),
      );
      _players.clear();
    });
  }

  Future<AudioPlayer?> _prepare(UiSound sound) =>
      _players.putIfAbsent(sound, () async {
        final player = AudioPlayer()..positionUpdater = null;
        try {
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
            await player.setPlayerMode(PlayerMode.lowLatency);
            await player.setAudioContext(
              AudioContext(
                android: const AudioContextAndroid(
                  contentType: AndroidContentType.sonification,
                  usageType: AndroidUsageType.assistanceSonification,
                  audioFocus: AndroidAudioFocus.none,
                ),
              ),
            );
          } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
            // iOS shares a session across players. Keep its current playback
            // category and let short effects mix with other apps' audio.
            await player.setAudioContext(
              AudioContext(
                iOS: AudioContextIOS(
                  options: const {AVAudioSessionOptions.mixWithOthers},
                ),
              ),
            );
          }
          await player.setReleaseMode(ReleaseMode.stop);
          if (sound.volume != 1.0) await player.setVolume(sound.volume);
          await player.setSource(AssetSource(sound.asset));
          return player;
        } on Exception {
          try {
            await player.dispose();
          } on Exception {
            // The platform may have failed before creating the native player.
          }
          return null;
        }
      });

  Future<void> _enqueue(Future<void> Function() operation) {
    return _pending = _pending.then((_) async {
      try {
        await operation();
      } on Exception {
        // Play continues when local audio is unavailable.
      }
    });
  }
}
