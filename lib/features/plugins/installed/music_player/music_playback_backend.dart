import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

/// The audio engine behind the repository. The repository owns every
/// queue decision (what plays next, shuffle, repeat); the backend only
/// turns those decisions into sound — which is what lets tests drive the
/// whole queue with a recording fake and no audio device.
abstract class MusicPlaybackBackend {
  Stream<Duration> get onPositionChanged;
  Stream<Duration> get onDurationChanged;
  Stream<void> get onComplete;

  /// Plays the file at [path] from the start. Throws when the platform
  /// cannot decode it; the repository turns that into "cannot play".
  Future<void> play(String path);

  /// Loads [path] paused at [position] (queue restore). May be a no-op
  /// beyond remembering the seek target.
  Future<void> loadPaused(String path, Duration position);

  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> dispose();
}

/// Production backend over `audioplayers` (already used by the converter's
/// audio editor). Windows goes through Media Foundation, Android through
/// MediaPlayer/ExoPlayer — neither path is assumed capable of every
/// format; failures surface as thrown errors to the repository.
class AudioplayersMusicBackend implements MusicPlaybackBackend {
  AudioplayersMusicBackend() {
    _subs.add(_player.onPositionChanged.listen(_position.add));
    _subs.add(_player.onDurationChanged.listen(_duration.add));
    _subs.add(_player.onPlayerComplete.listen((_) => _complete.add(null)));
  }

  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<dynamic>> _subs = [];

  // Broadcast so the repository (and only it) can resubscribe freely.
  final StreamController<Duration> _position =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _duration =
      StreamController<Duration>.broadcast();
  final StreamController<void> _complete = StreamController<void>.broadcast();

  @override
  Stream<Duration> get onPositionChanged => _position.stream;

  @override
  Stream<Duration> get onDurationChanged => _duration.stream;

  @override
  Stream<void> get onComplete => _complete.stream;

  @override
  Future<void> play(String path) async {
    await _player.stop();
    await _player.setReleaseMode(ReleaseMode.stop);
    await _player.play(DeviceFileSource(path));
  }

  @override
  Future<void> loadPaused(String path, Duration position) async {
    await _player.stop();
    await _player.setSource(DeviceFileSource(path));
    if (position > Duration.zero) {
      await _player.seek(position);
    }
    await _player.pause();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> dispose() async {
    for (final sub in _subs) {
      await sub.cancel();
    }
    await _position.close();
    await _duration.close();
    await _complete.close();
    await _player.dispose();
  }
}

/// A recording fake for tests: no device, no platform channels. Set
/// [failPaths] to make `play` throw for a path (the "cannot play" case),
/// drive positions and completion manually.
class FakeMusicBackend implements MusicPlaybackBackend {
  final List<String> playedPaths = [];
  final List<String> pausedPaths = [];
  final List<Duration> seeks = [];
  final List<double> volumes = [];
  final Set<String> failPaths = {};
  String? loadedPausedPath;
  Duration? loadedPausedPosition;
  int pauseCalls = 0;
  int resumeCalls = 0;
  int stopCalls = 0;
  bool disposed = false;
  bool available = true;

  final StreamController<Duration> _position =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _duration =
      StreamController<Duration>.broadcast();
  final StreamController<void> _complete = StreamController<void>.broadcast();

  void emitPosition(Duration p) => _position.add(p);
  void emitDuration(Duration d) => _duration.add(d);
  void emitComplete() => _complete.add(null);

  @override
  Stream<Duration> get onPositionChanged => _position.stream;
  @override
  Stream<Duration> get onDurationChanged => _duration.stream;
  @override
  Stream<void> get onComplete => _complete.stream;

  @override
  Future<void> play(String path) async {
    if (!available) throw StateError('no device');
    if (failPaths.contains(path)) {
      throw StateError('cannot decode $path');
    }
    playedPaths.add(path);
  }

  @override
  Future<void> loadPaused(String path, Duration position) async {
    loadedPausedPath = path;
    loadedPausedPosition = position;
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
  }

  @override
  Future<void> resume() async {
    resumeCalls++;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
  }

  @override
  Future<void> setVolume(double volume) async {
    volumes.add(volume);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _position.close();
    await _duration.close();
    await _complete.close();
  }
}
