import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'music_track.dart';

/// The persisted playback state: queue + position + volume + modes, saved
/// on pause and on close, restored paused on the next launch.
class MusicPlaybackState {
  const MusicPlaybackState({
    this.queuePaths = const [],
    this.currentIndex = -1,
    this.positionMs = 0,
    this.volume = 1,
    this.shuffle = false,
    this.repeat = MusicRepeatMode.off,
  });

  final List<String> queuePaths;
  final int currentIndex;
  final int positionMs;
  final double volume;
  final bool shuffle;
  final MusicRepeatMode repeat;

  Map<String, Object?> toJson() => {
        'queue': queuePaths,
        'index': currentIndex,
        'position': positionMs,
        'volume': volume,
        'shuffle': shuffle,
        'repeat': repeat.name,
      };

  static MusicPlaybackState fromJson(Map<String, dynamic> json) {
    final queue = json['queue'];
    return MusicPlaybackState(
      queuePaths:
          queue is List ? [for (final p in queue) if (p is String) p] : const [],
      currentIndex: (json['index'] as num?)?.toInt() ?? -1,
      positionMs: (json['position'] as num?)?.toInt() ?? 0,
      volume: ((json['volume'] as num?)?.toDouble() ?? 1).clamp(0, 1),
      shuffle: json['shuffle'] == true,
      repeat: MusicRepeatMode.values.firstWhere(
        (r) => r.name == json['repeat'],
        orElse: () => MusicRepeatMode.off,
      ),
    );
  }
}

enum MusicRepeatMode { off, all, one }

/// JSON persistence for the Music Player, all inside the app support
/// directory: one store file (library cache, playlists, custom folders,
/// last-played times, playback state) plus a `music_covers/` directory for
/// embedded artwork. Nothing is ever written into the user's music
/// folders, and playlists are deliberately not synced (v1).
class MusicStore {
  MusicStore({Future<Directory> Function()? directoryProvider})
      : _directoryProvider = directoryProvider ??
            (() => getApplicationSupportDirectory());

  final Future<Directory> Function() _directoryProvider;

  Directory? _dir;
  bool _loaded = false;

  /// Library cache keyed by track path. The value carries the size and
  /// modified time the entry was read at, so a rescan can tell a changed
  /// file from an unchanged one without reopening it.
  final Map<String, MusicTrack> cache = {};

  final List<MusicPlaylist> playlists = [];
  final List<String> customRoots = [];

  /// Path -> ms since epoch of the last play start.
  final Map<String, int> lastPlayedMs = {};

  MusicPlaybackState playback = const MusicPlaybackState();

  bool get loaded => _loaded;

  Future<Directory> _baseDir() async {
    final existing = _dir;
    if (existing != null) return existing;
    final support = await _directoryProvider();
    final dir = Directory('${support.path}${Platform.pathSeparator}music_player');
    if (!dir.existsSync()) await dir.create(recursive: true);
    return _dir = dir;
  }

  Future<Directory> coversDir() async {
    final base = await _baseDir();
    final dir = Directory('${base.path}${Platform.pathSeparator}covers');
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  File _storeFile(Directory base) =>
      File('${base.path}${Platform.pathSeparator}music_player.json');

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final base = await _baseDir();
      final file = _storeFile(base);
      if (!await file.exists()) return;
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;

      final tracks = data['tracks'];
      if (tracks is List) {
        for (final entry in tracks) {
          if (entry is Map<String, dynamic>) {
            final path = entry['p'] as String?;
            if (path == null) continue;
            final track = MusicTrack.fromCacheJson(
              entry,
              lastPlayedMs[path] ?? 0,
            );
            if (track != null) cache[path] = track;
          }
        }
      }
      final played = data['lastPlayed'];
      if (played is Map) {
        for (final e in played.entries) {
          if (e.value is num) lastPlayedMs[e.key] = (e.value as num).toInt();
        }
        // Re-fold into the tracks built above.
        for (final path in cache.keys.toList()) {
          cache[path] = cache[path]!.copyWith(
            lastPlayedMs: lastPlayedMs[path] ?? 0,
          );
        }
      }
      final lists = data['playlists'];
      if (lists is List) {
        playlists
          ..clear()
          ..addAll([
            for (final e in lists)
              if (e is Map<String, dynamic>) MusicPlaylist.fromJson(e),
          ].whereType<MusicPlaylist>());
      }
      final roots = data['roots'];
      if (roots is List) {
        customRoots
          ..clear()
          ..addAll([for (final r in roots) if (r is String && r.trim().isNotEmpty) r]);
      }
      final pb = data['playback'];
      if (pb is Map<String, dynamic>) playback = MusicPlaybackState.fromJson(pb);
    } catch (_) {
      // A missing or corrupt store must not stop the music from playing:
      // the library rebuilds from the folders on the next scan.
      cache.clear();
      playlists.clear();
      customRoots.clear();
      lastPlayedMs.clear();
      playback = const MusicPlaybackState();
    }
  }

  Map<String, Object?> _snapshot() => {
        'tracks': [for (final t in cache.values) t.toCacheJson()],
        'playlists': [for (final p in playlists) p.toJson()],
        'roots': customRoots,
        'lastPlayed': lastPlayedMs,
        'playback': playback.toJson(),
      };

  Timer? _saveTimer;
 Completer<void>? _pendingSave;

  /// Writes the store, debounced: playback position and scan progress
  /// would otherwise rewrite a multi-thousand-entry JSON file constantly.
  /// [flush] forces the write now.
  Future<void> save({bool flush = false}) async {
    _saveTimer?.cancel();
    if (!flush) {
      _pendingSave ??= Completer<void>();
      final completer = _pendingSave!;
      _saveTimer = Timer(const Duration(milliseconds: 250), () {
        unawaited(_writeNow().then((_) {
          if (identical(_pendingSave, completer)) _pendingSave = null;
          if (!completer.isCompleted) completer.complete();
        }));
      });
      return completer.future;
    }
    await _writeNow();
  }

  Future<void> _writeNow() async {
    try {
      final base = await _baseDir();
      final file = _storeFile(base);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(_snapshot()), flush: true);
      await tmp.rename(file.path);
    } catch (_) {
      // Best-effort: a failed save loses restored state, never playback.
    }
  }

  /// Stores [bytes] as a track's embedded artwork and returns the file
  /// name to record in the cache. Keyed by the cache key, so retagging a
  /// file replaces its old cover instead of accumulating copies.
  Future<String?> writeCover(String cacheKey, Uint8List bytes) async {
    try {
      final dir = await coversDir();
      final digest = sha1.convert(utf8.encode(cacheKey));
      final name = '$digest.img';
      final file = File('${dir.path}${Platform.pathSeparator}$name');
      if (!file.existsSync()) await file.writeAsBytes(bytes, flush: false);
      return name;
    } catch (_) {
      return null;
    }
  }

  /// Removes cache entries (and their last-played notes) for files a scan
  /// no longer sees. Playlist and queue paths are kept by the caller.
  void retainPaths(Set<String> paths) {
    cache.removeWhere((path, _) => !paths.contains(path));
    lastPlayedMs.removeWhere((path, _) => !paths.contains(path));
  }

  void dispose() {
    _saveTimer?.cancel();
  }
}
