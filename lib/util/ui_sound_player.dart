import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

enum UiSound {
  tap('audio/ui_tap.wav'),
  selection('audio/ui_select.wav'),
  pieceMove('audio/piece_moved.mp3', volume: 0.45),
  pieceCapture('audio/piece_capture.wav'),
  pieceCastle('audio/piece_castle.wav', volume: 0.7),
  pieceCheck('audio/piece_check.wav', volume: 0.7),
  piecePromote('audio/piece_promote.wav', volume: 0.7),
  gameOver('audio/game_over.wav', volume: 0.75);

  const UiSound(this.asset, {this.volume = 1.0});

  final String asset;
  final double volume;
}

/// Keeps one prepared player per sound so taps and chess moves never wait for
/// audio. Rapid inputs do not build up a queue of stale cues.
class UiSoundPlayer {
  final _players = <UiSound, Future<AudioPlayer?>>{};
  final _clock = Stopwatch()..start();
  Future<void> _pending = Future<void>.value();
  Duration? _lastRequest;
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
        requestedAt - lastRequest < const Duration(milliseconds: 45)) {
      return;
    }
    _lastRequest = requestedAt;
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
