import 'dart:typed_data';

/// Audio extensions the library scanner takes in and the player attempts.
/// Every one of these is supported by Android's media player; on Windows
/// some (notably Ogg Vorbis and Opus) depend on codecs that may not be
/// installed, so a track that fails to open is marked "cannot play" at
/// runtime rather than filtered out here.
const Set<String> kMusicExtensions = {
  'mp3',
  'm4a',
  'aac',
  'flac',
  'wav',
  'ogg',
  'opus',
};

bool isMusicFileName(String name) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return false;
  return kMusicExtensions.contains(name.substring(dot + 1).toLowerCase());
}

/// The file name without its extension.
String musicFileBaseName(String path) {
  var base = path;
  for (var i = path.length - 1; i >= 0; i--) {
    final unit = path.codeUnitAt(i);
    if (unit == 0x2F || unit == 0x5C) {
      base = path.substring(i + 1);
      break;
    }
  }
  final dot = base.lastIndexOf('.');
  return dot > 0 ? base.substring(0, dot) : base;
}

/// The directory part of [path], with `/` separators.
String musicDirName(String path) {
  for (var i = path.length - 1; i >= 0; i--) {
    final unit = path.codeUnitAt(i);
    if (unit == 0x2F || unit == 0x5C) return path.substring(0, i);
  }
  return '';
}

/// What a file name yields when it carries no usable tags: an artist and a
/// title split on the first ` - `, after an optional leading track number.
class MusicNameGuess {
  const MusicNameGuess({required this.title, this.artist, this.trackNumber});

  final String title;
  final String? artist;
  final int? trackNumber;
}

/// Parses "Artist - Title" (and "01 - Artist - Title" / "01. Artist - Title")
/// out of a file name. A name with no separator is just a title; underscores
/// are read as spaces, as download sites so often write them.
MusicNameGuess guessFromFileName(String fileName) {
  var base = musicFileBaseName(fileName).replaceAll('_', ' ').trim();
  base = base.replaceAll(RegExp(r'\s+'), ' ');
  if (base.isEmpty) base = fileName.trim();

  int? trackNumber;
  final trackPrefix = RegExp(r'^(\d{1,3})(?:\s*[-.–—]\s*|\.\s+)');
  final match = trackPrefix.firstMatch(base);
  if (match != null) {
    final rest = base.substring(match.end).trim();
    // Only treat leading digits as a track number when what follows still
    // looks like a name with content, never for a bare number.
    if (rest.isNotEmpty && RegExp(r'[^\d\s]').hasMatch(rest)) {
      trackNumber = int.tryParse(match.group(1)!);
      base = rest;
    }
  }

  final parts = base.split(RegExp(r'\s+[-–—]\s+'));
  if (parts.length >= 2) {
    final artist = parts.first.trim();
    final title = parts.skip(1).join(' - ').trim();
    if (artist.isNotEmpty && title.isNotEmpty) {
      return MusicNameGuess(
        title: title,
        artist: artist,
        trackNumber: trackNumber,
      );
    }
  }
  return MusicNameGuess(title: base.trim(), trackNumber: trackNumber);
}

/// One song in the library. [path] is its identity everywhere: the cache,
/// playlists and the playback queue all key on it.
class MusicTrack {
  const MusicTrack({
    required this.path,
    required this.title,
    required this.artist,
    required this.album,
    required this.folder,
    this.trackNumber,
    this.duration,
    this.sizeBytes = 0,
    this.modifiedMs = 0,
    this.firstSeenMs = 0,
    this.lastPlayedMs = 0,
    this.coverFile,
  });

  final String path;
  final String title;
  final String artist;
  final String album;

  /// Library-relative folder (scanner root included), `/`-separated.
  final String folder;
  final int? trackNumber;
  final Duration? duration;
  final int sizeBytes;
  final int modifiedMs;

  /// When the scan first saw this file. Drives the date-added sort.
  final int firstSeenMs;

  /// When playback of this track last started. Drives recently-played.
  final int lastPlayedMs;

  /// File name (inside the covers directory) of the embedded artwork, if
  /// the tag reader found any.
  final String? coverFile;

  /// The cache key: a changed size or modified time invalidates the entry.
  String get cacheKey => '$path|$sizeBytes|$modifiedMs';

  bool get hasCover => coverFile != null && coverFile!.isNotEmpty;

  MusicTrack copyWith({
    String? title,
    String? artist,
    String? album,
    String? folder,
    int? trackNumber,
    Duration? duration,
    int? sizeBytes,
    int? modifiedMs,
    int? firstSeenMs,
    int? lastPlayedMs,
    String? coverFile,
  }) {
    return MusicTrack(
      path: path,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      folder: folder ?? this.folder,
      trackNumber: trackNumber ?? this.trackNumber,
      duration: duration ?? this.duration,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      modifiedMs: modifiedMs ?? this.modifiedMs,
      firstSeenMs: firstSeenMs ?? this.firstSeenMs,
      lastPlayedMs: lastPlayedMs ?? this.lastPlayedMs,
      coverFile: coverFile ?? this.coverFile,
    );
  }

  Map<String, Object?> toCacheJson() => {
        'p': path,
        't': title,
        'a': artist,
        'al': album,
        'f': folder,
        if (trackNumber != null) 'n': trackNumber,
        if (duration != null) 'd': duration!.inMilliseconds,
        's': sizeBytes,
        'm': modifiedMs,
        'fs': firstSeenMs,
        if (coverFile != null) 'c': coverFile,
      };

  static MusicTrack? fromCacheJson(Map<String, dynamic> json, int lastPlayedMs) {
    final path = json['p'] as String?;
    if (path == null || path.isEmpty) return null;
    final durationMs = (json['d'] as num?)?.toInt();
    return MusicTrack(
      path: path,
      title: (json['t'] as String?)?.trim().isNotEmpty == true
          ? (json['t'] as String).trim()
          : musicFileBaseName(path),
      artist: (json['a'] as String?) ?? '',
      album: (json['al'] as String?) ?? '',
      folder: (json['f'] as String?) ?? '',
      trackNumber: (json['n'] as num?)?.toInt(),
      duration: durationMs == null ? null : Duration(milliseconds: durationMs),
      sizeBytes: (json['s'] as num?)?.toInt() ?? 0,
      modifiedMs: (json['m'] as num?)?.toInt() ?? 0,
      firstSeenMs: (json['fs'] as num?)?.toInt() ?? 0,
      lastPlayedMs: lastPlayedMs,
      coverFile: json['c'] as String?,
    );
  }

  @override
  bool operator ==(Object other) => other is MusicTrack && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

/// A named, ordered list of track paths.
class MusicPlaylist {
  MusicPlaylist({
    required this.id,
    required this.name,
    List<String>? trackPaths,
    this.createdMs = 0,
    this.updatedMs = 0,
  }) : trackPaths = trackPaths ?? <String>[];

  final String id;
  String name;
  final List<String> trackPaths;
  final int createdMs;
  int updatedMs;

  MusicPlaylist copyWith({String? name, List<String>? trackPaths}) {
    return MusicPlaylist(
      id: id,
      name: name ?? this.name,
      trackPaths: trackPaths ?? List<String>.from(this.trackPaths),
      createdMs: createdMs,
      updatedMs: updatedMs,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'tracks': trackPaths,
        'created': createdMs,
        'updated': updatedMs,
      };

  static MusicPlaylist? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final name = json['name'] as String?;
    if (id == null || name == null) return null;
    final tracks = json['tracks'];
    return MusicPlaylist(
      id: id,
      name: name,
      trackPaths: tracks is List
          ? [for (final t in tracks) if (t is String) t]
          : <String>[],
      createdMs: (json['created'] as num?)?.toInt() ?? 0,
      updatedMs: (json['updated'] as num?)?.toInt() ?? 0,
    );
  }
}

/// How the library lists are ordered.
enum MusicSort { title, artist, album, dateAdded, recentlyPlayed }

/// Sorts [tracks] in place-copy per [sort]. Album view additionally orders
/// by track number within an album (handled by the page grouping).
List<MusicTrack> sortMusicTracks(List<MusicTrack> tracks, MusicSort sort) {
  final out = List<MusicTrack>.from(tracks);
  int byTitle(MusicTrack a, MusicTrack b) =>
      a.title.toLowerCase().compareTo(b.title.toLowerCase());
  switch (sort) {
    case MusicSort.title:
      out.sort((a, b) {
        final c = byTitle(a, b);
        return c != 0 ? c : a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
      });
    case MusicSort.artist:
      out.sort((a, b) {
        var c = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
        if (c == 0) c = a.album.toLowerCase().compareTo(b.album.toLowerCase());
        if (c == 0) {
          c = (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0);
        }
        return c != 0 ? c : byTitle(a, b);
      });
    case MusicSort.album:
      out.sort((a, b) {
        var c = a.album.toLowerCase().compareTo(b.album.toLowerCase());
        if (c == 0) c = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
        if (c == 0) c = (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0);
        return c != 0 ? c : byTitle(a, b);
      });
    case MusicSort.dateAdded:
      out.sort((a, b) {
        final c = b.firstSeenMs.compareTo(a.firstSeenMs);
        return c != 0 ? c : byTitle(a, b);
      });
    case MusicSort.recentlyPlayed:
      out.sort((a, b) {
        final c = b.lastPlayedMs.compareTo(a.lastPlayedMs);
        return c != 0 ? c : byTitle(a, b);
      });
  }
  return out;
}

/// Formats a duration as `m:ss` (or `h:mm:ss` past an hour).
String formatMusicDuration(Duration? duration) {
  if (duration == null || duration <= Duration.zero) return '';
  var totalSeconds = duration.inSeconds;
  final hours = totalSeconds ~/ 3600;
  totalSeconds %= 3600;
  final minutes = totalSeconds ~/ 60;
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
  }
  return '$minutes:$seconds';
}

/// Bytes of embedded cover art, capped so one huge scan cannot fill the
/// covers directory with multi-megabyte images nobody sees at full size.
const int kMaxCoverBytes = 2 * 1024 * 1024;

Uint8List? cappedCoverBytes(Uint8List? bytes) {
  if (bytes == null || bytes.isEmpty || bytes.length > kMaxCoverBytes) {
    return null;
  }
  return bytes;
}
