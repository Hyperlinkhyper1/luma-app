import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../gallery/gallery_cloud_files.dart';
import 'music_playback_backend.dart';
import 'music_source.dart';
import 'music_store.dart';
import 'music_tag_reader.dart';
import 'music_track.dart';

/// Where the library scan has got to.
enum MusicStatus { idle, askingAccess, scanning, ready, noAccess, empty }

/// Owns the Music Player at app level (created in `main.dart`, after the
/// AutoClickerRepository pattern): the library scan, playlists, and the
/// playback queue. Because the repository and its audio backend outlive
/// the plugin page, music keeps playing while the user is elsewhere in
/// luma — the page is only a view over this object.
class MusicPlayerRepository extends ChangeNotifier {
  MusicPlayerRepository({
    MusicSource? source,
    MusicStore? store,
    MusicPlaybackBackend? backend,
    MusicTagReader? tagReader,
    math.Random? random,
  })  : _source = source ?? MusicSource.forPlatform(),
        _store = store ?? MusicStore(),
        _backend = backend ?? AudioplayersMusicBackend(),
        _tagReader = tagReader ?? readMusicTags,
        _random = random ?? math.Random() {
    _subs.add(_backend.onPositionChanged.listen((p) {
      if (_disposed) return;
      _position = p;
      notifyListeners();
    }));
    _subs.add(_backend.onDurationChanged.listen((d) {
      if (_disposed) return;
      _duration = d;
      final track = currentTrack;
      if (track != null && track.duration == null && d > Duration.zero) {
        _replaceTrack(track.copyWith(duration: d));
      }
      notifyListeners();
    }));
    _subs.add(_backend.onComplete.listen((_) {
      if (!_disposed) _handleTrackComplete();
    }));
    _lifecycle = AppLifecycleListener(
      onDetach: () => _savePlayback(flush: true),
      onPause: () => _savePlayback(),
    );
  }

  final MusicSource _source;
  final MusicStore _store;
  final MusicPlaybackBackend _backend;
  final MusicTagReader _tagReader;
  final math.Random _random;
  final List<StreamSubscription<dynamic>> _subs = [];
  AppLifecycleListener? _lifecycle;

  bool _disposed = false;
  bool _initialised = false;

  MusicStatus _status = MusicStatus.idle;
  MusicAccess _access = MusicAccess.denied;
  final Map<String, MusicTrack> _tracksByPath = {};

  int _scannedCount = 0;
  int? _scanTotal;
  String? _scanError;

  // Playback state.
  List<MusicTrack> _queue = const [];
  int _currentIndex = -1;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _volume = 1;
  bool _shuffle = false;
  MusicRepeatMode _repeat = MusicRepeatMode.off;
  String? _errorPath;
  final Set<String> _unplayablePaths = {};
  bool _hasSourceForCurrent = false;
  int _pendingSeekMs = 0;

  /// Queue indices already played in the current shuffle cycle. A track
  /// is never picked twice until every other queue entry has played.
  final Set<int> _shufflePlayed = {};
  final List<String> _playHistory = [];

  // ------------------------------------------------------------ library

  MusicStore get store => _store;

  MusicStatus get status => _status;
  MusicAccess get access => _access;
  bool get isScanning => _status == MusicStatus.scanning;
  int get scannedCount => _scannedCount;
  int? get scanTotal => _scanTotal;
  String? get scanError => _scanError;
  bool get supportsCustomFolders => _source.supportsCustomFolders;
  List<String> get customRoots => _source.customRoots;
  List<MusicPlaylist> get playlists => List.unmodifiable(_store.playlists);

  /// The visible library. Pages sort/filter copies of this.
  List<MusicTrack> get tracks => List.unmodifiable(_tracksByPath.values);

  MusicTrack? trackByPath(String path) =>
      _tracksByPath[path] ?? _store.cache[path];

  void _replaceTrack(MusicTrack track) {
    if (_tracksByPath.containsKey(track.path)) {
      _tracksByPath[track.path] = track;
    }
    if (_store.cache.containsKey(track.path)) {
      _store.cache[track.path] = track;
    }
    final qi = _queue.indexWhere((t) => t.path == track.path);
    if (qi >= 0) {
      _queue = [..._queue]..[qi] = track;
    }
  }

  /// Loads the persisted store, restores the last queue paused at its
  /// saved position and volume, and subscribes everything. Called once
  /// from `main.dart`. The library scan itself waits until the plugin
  /// page first opens (see GalleryRepository.initialise) so app startup
  /// pays no folder-walk cost for a plugin nobody opened.
  Future<void> init() async {
    if (_initialised) return;
    _initialised = true;
    await _store.load();
    _source.restoreRoots(_store.customRoots);
    _tracksByPath.addAll(_store.cache);
    _restorePlayback();
    notifyListeners();
  }

  void _restorePlayback() {
    final saved = _store.playback;
    _volume = saved.volume;
    _shuffle = saved.shuffle;
    _repeat = saved.repeat;
    unawaited(_backend.setVolume(_volume).catchError((_) {}));
    final restored = <MusicTrack>[];
    for (final path in saved.queuePaths) {
      final track = trackByPath(path);
      if (track != null) restored.add(track);
    }
    _queue = restored;
    if (restored.isEmpty) {
      _currentIndex = -1;
      return;
    }
    var index = saved.currentIndex;
    if (index < 0 || index >= restored.length) index = 0;
    _currentIndex = index;
    _position = Duration(milliseconds: saved.positionMs.clamp(0, 1 << 62));
    _pendingSeekMs = saved.positionMs.clamp(0, 1 << 62);
    _duration = restored[index].duration ?? Duration.zero;
    if (_shuffle) _shufflePlayed.add(index);
    _playHistory.add(restored[index].path);
  }

  /// First call asks for access and scans; later calls are a no-op
  /// unless [force]. Restored cache entries are visible immediately so
  /// the page never flashes empty while a rescan runs.
  Future<void> initialise({bool force = false}) async {
    if (_status == MusicStatus.scanning) return;
    if (!force &&
        _status != MusicStatus.idle &&
        _status != MusicStatus.noAccess) {
      return;
    }
    if (!_initialised) await init();

    _setStatus(MusicStatus.askingAccess);
    _access = await _source.requestAccess();
    if (_access == MusicAccess.denied ||
        _access == MusicAccess.unsupported) {
      _setStatus(MusicStatus.noAccess);
      return;
    }
    await _scan();
  }

  Future<void> refresh() async {
    if (_status == MusicStatus.scanning) return;
    if (_access == MusicAccess.denied && _status == MusicStatus.noAccess) {
      await initialise(force: true);
      return;
    }
    if (!_initialised) await init();
    _access = await _source.requestAccess();
    if (_access == MusicAccess.denied ||
        _access == MusicAccess.unsupported) {
      _setStatus(MusicStatus.noAccess);
      return;
    }
    await _scan();
  }

  Future<void> _scan() async {
    _setStatus(MusicStatus.scanning);
    _scannedCount = 0;
    _scanTotal = null;
    _scanError = null;

    final List<MusicFileEntry> files;
    try {
      files = await _source.load(onProgress: (found, total) {
        if (_disposed) return;
        _scannedCount = found;
        _scanTotal = total;
        notifyListeners();
      });
    } catch (error) {
      if (_disposed) return;
      _scanError = '$error';
      _setStatus(_tracksByPath.isEmpty ? MusicStatus.empty : MusicStatus.ready);
      return;
    }
    if (_disposed) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final fresh = <String, MusicTrack>{};
    var sinceYield = 0;

    for (final entry in files) {
      if (_disposed) return;
      final cached = _store.cache[entry.path];
      final unchanged = cached != null &&
          cached.sizeBytes == entry.sizeBytes &&
          cached.modifiedMs == entry.modifiedMs &&
          // A zero size from MediaStore resolution failure must not make
          // every scan a cache miss loop; only trust the key when the
          // entry actually knows its size.
          entry.sizeBytes > 0;

      MusicTrack track;
      if (unchanged) {
        track = cached.copyWith(
          folder: entry.folder,
          duration: cached.duration ??
              (entry.durationMs > 0
                  ? Duration(milliseconds: entry.durationMs)
                  : null),
          firstSeenMs: cached.firstSeenMs > 0 ? cached.firstSeenMs : now,
          lastPlayedMs: _store.lastPlayedMs[entry.path] ?? cached.lastPlayedMs,
        );
      } else {
        // Never open a OneDrive placeholder to read its tags: that would
        // download the song. It lists with filename-derived titles.
        var tags = const MusicTags();
        if (!CloudFiles.isCloudOnly(entry.path)) {
          try {
            tags = _tagReader(File(entry.path));
          } catch (_) {
            tags = const MusicTags();
          }
        }
        final merged = tagsWithFileNameFallback(tags, entry.path);
        String? coverFile;
        if (merged.coverBytes != null) {
          final key = '${entry.path}|${entry.sizeBytes}|${entry.modifiedMs}';
          coverFile = await _store.writeCover(key, merged.coverBytes!);
        }
        track = MusicTrack(
          path: entry.path,
          title: merged.title ?? musicFileBaseName(entry.path),
          artist: merged.artist ?? '',
          album: merged.album ?? '',
          folder: entry.folder,
          trackNumber: merged.trackNumber,
          duration: merged.duration ??
              (entry.durationMs > 0
                  ? Duration(milliseconds: entry.durationMs)
                  : null),
          sizeBytes: entry.sizeBytes,
          modifiedMs: entry.modifiedMs,
          firstSeenMs: cached?.firstSeenMs != null && cached!.firstSeenMs > 0
              ? cached.firstSeenMs
              : now,
          lastPlayedMs: _store.lastPlayedMs[entry.path] ?? 0,
          coverFile: coverFile ?? cached?.coverFile,
        );
      }
      fresh[entry.path] = track;

      if (++sinceYield >= 16) {
        sinceYield = 0;
        _scannedCount = fresh.length;
        notifyListeners();
        await Future<void>.delayed(Duration.zero);
      }
    }

    // Keep cache entries for queue/playlist paths that fell out of the
    // scan so restoring a queue can still title them.
    final referenced = <String>{
      ..._queue.map((t) => t.path),
      for (final p in _store.playlists) ...p.trackPaths,
    };
    final retained = {
      for (final e in _store.cache.entries)
        if (!fresh.containsKey(e.key) && referenced.contains(e.key)) e.key: e.value,
    };
    _store.cache
      ..clear()
      ..addAll(fresh)
      ..addAll(retained);
    _tracksByPath
      ..clear()
      ..addAll(fresh);

    // Re-point the queue at the freshly scanned track objects.
    if (_queue.isNotEmpty) {
      _queue = [
        for (final t in _queue) fresh[t.path] ?? _store.cache[t.path] ?? t,
      ];
    }

    _scannedCount = files.length;
    _scanTotal = files.length;
    _setStatus(fresh.isEmpty ? MusicStatus.empty : MusicStatus.ready);
    unawaited(_store.save());
  }

  Future<void> addFolder(String path) async {
    if (!_source.supportsCustomFolders) return;
    await _source.addRoot(path);
    _store.customRoots
      ..clear()
      ..addAll(_source.customRoots);
    await _store.save(flush: true);
    await refresh();
  }

  Future<void> removeFolder(String path) async {
    if (!_source.supportsCustomFolders) return;
    await _source.removeRoot(path);
    _store.customRoots
      ..clear()
      ..addAll(_source.customRoots);
    await _store.save(flush: true);
    await refresh();
  }

  Future<void> openSettings() => _source.openSettings();

  void _setStatus(MusicStatus status) {
    _status = status;
    if (!_disposed) notifyListeners();
  }

  // ---------------------------------------------------------- playlists

  int _playlistCounter = 0;

  MusicPlaylist createPlaylist(String name) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final playlist = MusicPlaylist(
      id: 'pl-$now-${_playlistCounter++}-${_random.nextInt(1 << 30)}',
      name: name.trim().isEmpty ? name : name.trim(),
      createdMs: now,
      updatedMs: now,
    );
    _store.playlists.add(playlist);
    unawaited(_store.save(flush: true));
    notifyListeners();
    return playlist;
  }

  MusicPlaylist? playlistById(String id) {
    for (final p in _store.playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  void renamePlaylist(String id, String name) {
    final playlist = playlistById(id);
    if (playlist == null || name.trim().isEmpty) return;
    playlist.name = name.trim();
    playlist.updatedMs = DateTime.now().millisecondsSinceEpoch;
    unawaited(_store.save(flush: true));
    notifyListeners();
  }

  void deletePlaylist(String id) {
    _store.playlists.removeWhere((p) => p.id == id);
    unawaited(_store.save(flush: true));
    notifyListeners();
  }

  void addToPlaylist(String id, String trackPath) {
    final playlist = playlistById(id);
    if (playlist == null || playlist.trackPaths.contains(trackPath)) return;
    playlist.trackPaths.add(trackPath);
    playlist.updatedMs = DateTime.now().millisecondsSinceEpoch;
    unawaited(_store.save(flush: true));
    notifyListeners();
  }

  void removeFromPlaylist(String id, String trackPath) {
    final playlist = playlistById(id);
    if (playlist == null) return;
    playlist.trackPaths.remove(trackPath);
    playlist.updatedMs = DateTime.now().millisecondsSinceEpoch;
    unawaited(_store.save(flush: true));
    notifyListeners();
  }

  /// Moves the track at [from] to [to], where [to] is the index in the
  /// list once the item has been removed (ReorderableListView's
  /// `onReorderItem` convention).
  void moveInPlaylist(String id, int from, int to) {
    final playlist = playlistById(id);
    if (playlist == null) return;
    final list = playlist.trackPaths;
    if (from < 0 || from >= list.length || to < 0 || to >= list.length) return;
    if (to == from) return;
    final item = list.removeAt(from);
    list.insert(to, item);
    playlist.updatedMs = DateTime.now().millisecondsSinceEpoch;
    unawaited(_store.save(flush: true));
    notifyListeners();
  }

  List<MusicTrack> playlistTracks(MusicPlaylist playlist) => [
        for (final path in playlist.trackPaths)
          if (trackByPath(path) != null) trackByPath(path)!,
      ];

  // ----------------------------------------------------------- playback

  List<MusicTrack> get queue => List.unmodifiable(_queue);
  int get currentIndex => _currentIndex;
  MusicTrack? get currentTrack =>
      _currentIndex >= 0 && _currentIndex < _queue.length
          ? _queue[_currentIndex]
          : null;
  bool get hasQueue => _queue.isNotEmpty && currentTrack != null;
  bool get isPlaying => _playing;
  Duration get position => _position;
  Duration get duration {
    if (_duration > Duration.zero) return _duration;
    return currentTrack?.duration ?? Duration.zero;
  }

  double get volume => _volume;
  bool get shuffle => _shuffle;
  MusicRepeatMode get repeatMode => _repeat;

  /// Path whose playback most recently failed on this device.
  String? get playbackErrorPath => _errorPath;
  bool isUnplayable(String path) =>
      path == _errorPath || _unplayablePaths.contains(path);

  Future<void> playQueue(List<MusicTrack> tracks, int startIndex) async {
    if (tracks.isEmpty) return;
    _queue = List<MusicTrack>.from(tracks);
    _currentIndex = startIndex.clamp(0, _queue.length - 1);
    _shufflePlayed
      ..clear()
      ..add(_currentIndex);
    _playHistory
      ..clear()
      ..add(_queue[_currentIndex].path);
    _hasSourceForCurrent = false;
    _pendingSeekMs = 0;
    await _playCurrent();
  }

  Future<void> playTrack(MusicTrack track) => playQueue([track], 0);

  /// Jumps to an existing queue entry and plays it (now-playing queue taps).
  Future<void> jumpToQueueIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    _hasSourceForCurrent = false;
    _pendingSeekMs = 0;
    _shufflePlayed.add(index);
    await _playCurrent();
  }

  Future<void> playPlaylist(MusicPlaylist playlist, {int startIndex = 0}) async {
    final tracks = playlistTracks(playlist);
    if (tracks.isEmpty) return;
    await playQueue(tracks, startIndex);
  }

  Future<void> _playCurrent({bool recordPlay = true}) async {
    final track = currentTrack;
    if (track == null) return;
    _errorPath = null;
    _position = Duration.zero;
    _duration = track.duration ?? Duration.zero;
    try {
      await _backend.play(track.path);
    } catch (_) {
      _playing = false;
      _hasSourceForCurrent = false;
      _errorPath = track.path;
      _unplayablePaths.add(track.path);
      _savePlayback();
      notifyListeners();
      return;
    }
    _playing = true;
    _hasSourceForCurrent = true;
    _unplayablePaths.remove(track.path);
    if (_pendingSeekMs > 0) {
      final seekTo = Duration(milliseconds: _pendingSeekMs);
      _pendingSeekMs = 0;
      _position = seekTo;
      unawaited(_backend.seek(seekTo).catchError((_) {}));
    }
    if (_playHistory.isEmpty || _playHistory.last != track.path) {
      _playHistory.add(track.path);
    }
    _shufflePlayed.add(_currentIndex);
    if (recordPlay) _recordPlay(track);
    _savePlayback();
    notifyListeners();
  }

  void _recordPlay(MusicTrack track) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _store.lastPlayedMs[track.path] = now;
    _replaceTrack(track.copyWith(lastPlayedMs: now));
  }

  Future<void> togglePlayPause() async {
    if (currentTrack == null) return;
    if (_playing) {
      await pause();
    } else if (_hasSourceForCurrent) {
      await resume();
    } else {
      await _playCurrent();
    }
  }

  Future<void> play() async {
    if (currentTrack == null) return;
    if (_playing) return;
    if (_hasSourceForCurrent) {
      await resume();
    } else {
      await _playCurrent();
    }
  }

  Future<void> pause() async {
    if (!_playing) {
      _savePlayback();
      return;
    }
    _playing = false;
    try {
      await _backend.pause();
    } catch (_) {}
    _savePlayback();
    notifyListeners();
  }

  Future<void> resume() async {
    final track = currentTrack;
    if (track == null) return;
    if (!_hasSourceForCurrent) {
      await _playCurrent();
      return;
    }
    try {
      await _backend.resume();
      _playing = true;
      _errorPath = null;
    } catch (_) {
      await _playCurrent();
      return;
    }
    if (_playHistory.isEmpty || _playHistory.last != track.path) {
      _playHistory.add(track.path);
    }
    _recordPlay(track);
    _savePlayback();
    notifyListeners();
  }

  /// Manual next. Wraps at the end of the queue (unlike auto-advance,
  /// which stops there unless repeat-all is on).
  Future<void> next() async {
    if (_queue.isEmpty || currentTrack == null) return;
    final target = _nextIndex(auto: false);
    if (target == null || target == _currentIndex) {
      if (_queue.length == 1) {
        await _replayCurrent();
      }
      return;
    }
    _currentIndex = target;
    _hasSourceForCurrent = false;
    _pendingSeekMs = 0;
    _shufflePlayed.add(target);
    await _playCurrent();
  }

  Future<void> previous() async {
    if (_queue.isEmpty || currentTrack == null) return;
    if (_position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    int? target;
    if (_shuffle) {
      // Walk back through what actually played.
      final currentPath = currentTrack!.path;
      while (_playHistory.isNotEmpty) {
        final last = _playHistory.removeLast();
        if (last == currentPath) continue;
        final idx = _queue.indexWhere((t) => t.path == last);
        if (idx >= 0) {
          target = idx;
          break;
        }
      }
    }
    target ??= (_currentIndex - 1 + _queue.length) % _queue.length;
    if (target == _currentIndex) {
      await seek(Duration.zero);
      return;
    }
    _currentIndex = target;
    _hasSourceForCurrent = false;
    _pendingSeekMs = 0;
    await _playCurrent();
  }

  Future<void> _replayCurrent() async {
    _position = Duration.zero;
    await _playCurrent(recordPlay: false);
  }

  void _handleTrackComplete() {
    if (_queue.isEmpty || currentTrack == null) return;
    if (_repeat == MusicRepeatMode.one) {
      unawaited(_replayCurrent());
      return;
    }
    final target = _nextIndex(auto: true);
    if (target == null) {
      _stopAtEnd();
      return;
    }
    if (target != _currentIndex) {
      _currentIndex = target;
      _hasSourceForCurrent = false;
      _pendingSeekMs = 0;
      _shufflePlayed.add(target);
    }
    unawaited(_playCurrent());
  }

  void _stopAtEnd() {
    _playing = false;
    _hasSourceForCurrent = true;
    unawaited(_backend.stop().catchError((_) {}));
    _savePlayback();
    notifyListeners();
  }

  /// The index `next` would move to, or null when auto-advance must stop
  /// (end of queue, repeat off). Shuffle never repeats a track until the
  /// whole queue has played once: [_shufflePlayed] tracks the cycle.
  int? _nextIndex({required bool auto}) {
    if (_queue.isEmpty) return null;
    if (_shuffle && _queue.length > 1) {
      final candidates = [
        for (var i = 0; i < _queue.length; i++)
          if (i != _currentIndex && !_shufflePlayed.contains(i)) i,
      ];
      if (candidates.isEmpty) {
        if (auto && _repeat != MusicRepeatMode.all) return null;
        // New cycle: everything except the current track is fair game.
        _shufflePlayed
          ..clear()
          ..add(_currentIndex);
        final fresh = [
          for (var i = 0; i < _queue.length; i++)
            if (i != _currentIndex) i,
        ];
        return fresh[_random.nextInt(fresh.length)];
      }
      return candidates[_random.nextInt(candidates.length)];
    }
    if (_currentIndex < _queue.length - 1) return _currentIndex + 1;
    // At the last track.
    if (!auto) return 0; // manual next wraps
    return _repeat == MusicRepeatMode.all ? 0 : null;
  }

  Future<void> seek(Duration position) async {
    if (currentTrack == null) return;
    final clamped = position < Duration.zero ? Duration.zero : position;
    _position = clamped;
    _pendingSeekMs = 0;
    if (_hasSourceForCurrent) {
      try {
        await _backend.seek(clamped);
      } catch (_) {}
    } else {
      _pendingSeekMs = clamped.inMilliseconds;
    }
    _savePlayback();
    notifyListeners();
  }

  void setVolume(double value) {
    _volume = value.clamp(0, 1);
    unawaited(_backend.setVolume(_volume).catchError((_) {}));
    _savePlayback();
    notifyListeners();
  }

  void setShuffle(bool value) {
    if (_shuffle == value) return;
    _shuffle = value;
    _shufflePlayed.clear();
    if (value && _currentIndex >= 0) _shufflePlayed.add(_currentIndex);
    _savePlayback();
    notifyListeners();
  }

  void toggleShuffle() => setShuffle(!_shuffle);

  void setRepeatMode(MusicRepeatMode mode) {
    if (_repeat == mode) return;
    _repeat = mode;
    _savePlayback();
    notifyListeners();
  }

  void cycleRepeat() {
    setRepeatMode(switch (_repeat) {
      MusicRepeatMode.off => MusicRepeatMode.all,
      MusicRepeatMode.all => MusicRepeatMode.one,
      MusicRepeatMode.one => MusicRepeatMode.off,
    });
  }

  /// Appends [track] to the queue without disturbing playback.
  void addToQueue(MusicTrack track) {
    _queue = [..._queue, track];
    if (_currentIndex < 0) _currentIndex = 0;
    _savePlayback();
    notifyListeners();
  }

  /// Inserts [track] right after the current one.
  void playNext(MusicTrack track) {
    if (_queue.isEmpty) {
      _queue = [track];
      _currentIndex = 0;
    } else {
      final insertAt = _currentIndex + 1;
      _queue = [..._queue]..insert(insertAt, track);
      _remapShuffleForInsert(insertAt);
    }
    _savePlayback();
    notifyListeners();
  }

  /// Removes the queue entry at [index]. Removing the current track
  /// advances to the next one (playing it when playback was running).
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    final wasCurrent = index == _currentIndex;
    final wasPlaying = _playing;
    final removedPath = _queue[index].path;
    _queue = [..._queue]..removeAt(index);
    _playHistory.removeWhere((p) => p == removedPath);
    _remapShuffleAfterRemoval(index);

    if (_queue.isEmpty) {
      _currentIndex = -1;
      _playing = false;
      _hasSourceForCurrent = false;
      _position = Duration.zero;
      _duration = Duration.zero;
      if (_errorPath == removedPath) _errorPath = null;
      unawaited(_backend.stop().catchError((_) {}));
      _savePlayback();
      notifyListeners();
      return;
    }

    if (index < _currentIndex) {
      _currentIndex -= 1;
    } else if (wasCurrent) {
      _currentIndex = index < _queue.length ? index : _queue.length - 1;
      _position = Duration.zero;
      _pendingSeekMs = 0;
      if (wasPlaying) {
        _hasSourceForCurrent = false;
        _savePlayback();
        await _playCurrent();
        return;
      }
      _hasSourceForCurrent = false;
    }
    _savePlayback();
    notifyListeners();
  }

  void moveInQueue(int from, int to) {
    if (from < 0 || from >= _queue.length || to < 0 || to >= _queue.length) {
      return;
    }
    if (from == to) return;
    final playedPaths = {
      for (final i in _shufflePlayed)
        if (i >= 0 && i < _queue.length) _queue[i].path,
    };
    final currentPath = currentTrack?.path;
    final item = _queue[from];
    _queue = [..._queue]
      ..removeAt(from)
      ..insert(to, item);
    if (currentPath != null) {
      _currentIndex = _queue.indexWhere((t) => t.path == currentPath);
    }
    _shufflePlayed
      ..clear()
      ..addAll({
        for (var i = 0; i < _queue.length; i++)
          if (playedPaths.contains(_queue[i].path)) i,
      });
    _savePlayback();
    notifyListeners();
  }

  Future<void> clearQueue() async {
    _queue = const [];
    _currentIndex = -1;
    _playing = false;
    _hasSourceForCurrent = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _errorPath = null;
    _shufflePlayed.clear();
    _playHistory.clear();
    _pendingSeekMs = 0;
    try {
      await _backend.stop();
    } catch (_) {}
    _savePlayback();
    notifyListeners();
  }

  void _remapShuffleAfterRemoval(int removed) {
    final remapped = <int>{
      for (final i in _shufflePlayed)
        if (i != removed) i > removed ? i - 1 : i,
    };
    _shufflePlayed
      ..clear()
      ..addAll(remapped);
  }

  void _remapShuffleForInsert(int insertedAt) {
    final remapped = <int>{
      for (final i in _shufflePlayed) i >= insertedAt ? i + 1 : i,
    };
    _shufflePlayed
      ..clear()
      ..addAll(remapped);
  }

  // ------------------------------------------------------- persistence

  void _savePlayback({bool flush = false}) {
    if (_disposed && !flush) return;
    _store.playback = MusicPlaybackState(
      queuePaths: [for (final t in _queue) t.path],
      currentIndex: _currentIndex,
      positionMs: _position.inMilliseconds,
      volume: _volume,
      shuffle: _shuffle,
      repeat: _repeat,
    );
    unawaited(_store.save(flush: flush));
  }

  /// Persists the current queue/position/volume now (app close).
  Future<void> savePlaybackNow() async {
    _store.playback = MusicPlaybackState(
      queuePaths: [for (final t in _queue) t.path],
      currentIndex: _currentIndex,
      positionMs: _position.inMilliseconds,
      volume: _volume,
      shuffle: _shuffle,
      repeat: _repeat,
    );
    await _store.save(flush: true);
  }

  /// Test hook: installs a visible library without scanning.
  @visibleForTesting
  void debugSeedTracks(List<MusicTrack> tracks) {
    _tracksByPath
      ..clear()
      ..addEntries([for (final t in tracks) MapEntry(t.path, t)]);
    for (final t in tracks) {
      _store.cache[t.path] = t;
    }
    _status = MusicStatus.ready;
    _access = MusicAccess.granted;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle?.dispose();
    _savePlayback(flush: true);
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    unawaited(_backend.dispose());
    _source.dispose();
    _store.dispose();
    super.dispose();
  }
}
