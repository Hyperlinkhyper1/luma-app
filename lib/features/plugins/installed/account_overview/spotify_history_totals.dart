part of 'spotify_history.dart';

class _Album {
  _Album(this.name, this.artist);

  final String name;
  final int artist;
}

class _Track {
  _Track(this.name, this.artist);

  final String name;
  final int artist;

  /// Where the most recent play found it. -1 when unknown.
  int album = -1;
  String? id;
}

/// Listening per artist, track and album over a run of plays.
class _Totals {
  _Totals(this._history, int from, int to, {List<bool>? only}) {
    final tracks = _history._tracks;
    for (var i = from; i < to; i++) {
      final index = _history._trackOf[i];
      if (only != null && !only[index]) continue;
      _trackMs[index] += _history._durations[i];
      _trackPlays[index]++;
      ms += _history._durations[i];
      plays++;
    }
    for (var t = 0; t < tracks.length; t++) {
      if (_trackPlays[t] == 0) continue;
      final track = tracks[t];
      _artistMs[track.artist] += _trackMs[t];
      _artistPlays[track.artist] += _trackPlays[t];
      _artistTrack[track.artist] = _better(_artistTrack[track.artist], t);
      if (track.album < 0) continue;
      _albumMs[track.album] += _trackMs[t];
      _albumPlays[track.album] += _trackPlays[t];
      _albumTrack[track.album] = _better(_albumTrack[track.album], t);
    }
  }

  final SpotifyHistory _history;
  int ms = 0;
  int plays = 0;

  late final _trackMs = List.filled(_history._tracks.length, 0);
  late final _trackPlays = List.filled(_history._tracks.length, 0);
  late final _artistMs = List.filled(_history._artists.length, 0);
  late final _artistPlays = List.filled(_history._artists.length, 0);
  late final _artistTrack = List.filled(_history._artists.length, -1);
  late final _albumMs = List.filled(_history._albums.length, 0);
  late final _albumPlays = List.filled(_history._albums.length, 0);
  late final _albumTrack = List.filled(_history._albums.length, -1);

  /// The track whose cover should stand for an artist or album.
  int _better(int current, int candidate) {
    if (current < 0) return candidate;
    final currentHasCover = _history._tracks[current].id != null;
    final candidateHasCover = _history._tracks[candidate].id != null;
    if (currentHasCover != candidateHasCover) {
      return candidateHasCover ? candidate : current;
    }
    return _trackMs[candidate] > _trackMs[current] ? candidate : current;
  }

  (List<int>, List<int>) _of(SpotifyKind kind) => switch (kind) {
    SpotifyKind.artist => (_artistMs, _artistPlays),
    SpotifyKind.track => (_trackMs, _trackPlays),
    SpotifyKind.album => (_albumMs, _albumPlays),
  };

  int count(SpotifyKind kind) =>
      _of(kind).$2.where((plays) => plays > 0).length;

  String _name(SpotifyKind kind, int index) => switch (kind) {
    SpotifyKind.artist => _history._artists[index],
    SpotifyKind.track => _history._tracks[index].name,
    SpotifyKind.album => _history._albums[index].name,
  };

  List<int> _order(SpotifyKind kind, SpotifySort sort) {
    final (ms, plays) = _of(kind);
    final (main, tie) = sort == SpotifySort.time ? (ms, plays) : (plays, ms);
    return [
      for (var i = 0; i < plays.length; i++)
        if (plays[i] > 0) i,
    ]..sort((a, b) {
      var order = main[b].compareTo(main[a]);
      if (order == 0) order = tie[b].compareTo(tie[a]);
      if (order == 0) order = _name(kind, a).compareTo(_name(kind, b));
      return order != 0 ? order : a.compareTo(b);
    });
  }

  List<SpotifyItem> rank(
    SpotifyKind kind, {
    SpotifySort sort = SpotifySort.time,
    _Totals? before,
    int limit = SpotifyHistory._listLimit,
  }) {
    final (ms, plays) = _of(kind);
    final previous = before?._order(kind, sort);
    final previousRank = {
      if (previous != null)
        for (var i = 0; i < previous.length; i++) previous[i]: i + 1,
    };
    SpotifyItem item(int index) {
      if (kind == SpotifyKind.track) {
        return _history._trackItem(
          index,
          ms: ms[index],
          plays: plays[index],
          previousRank: previousRank[index],
        );
      }
      final cover = kind == SpotifyKind.artist
          ? _artistTrack[index]
          : _albumTrack[index];
      return SpotifyItem(
        name: _name(kind, index),
        subtitle: kind == SpotifyKind.artist
            ? ''
            : _history._artists[_history._albums[index].artist],
        trackId: cover < 0 ? null : _history._tracks[cover].id,
        milliseconds: ms[index],
        plays: plays[index],
        previousRank: previousRank[index],
      );
    }

    return _order(kind, sort).take(limit).map(item).toList();
  }
}

/// Turns UTC seconds into local ones. Asking the system for every play is
/// slow on Windows, so a day whose offset never changes is only asked once.
class _LocalClock {
  static const _changes = 1 << 30;
  final _offsets = <int, int>{};

  static int _ask(int seconds) => DateTime.fromMillisecondsSinceEpoch(
    seconds * 1000,
  ).timeZoneOffset.inSeconds;

  int local(int seconds) {
    final day = seconds ~/ 86400;
    final offset = _offsets.putIfAbsent(day, () {
      final start = _ask(day * 86400);
      return start == _ask((day + 1) * 86400) ? start : _changes;
    });
    return seconds + (offset == _changes ? _ask(seconds) : offset);
  }

  int day(DateTime date) => local(date.millisecondsSinceEpoch ~/ 1000) ~/ 86400;
}

class _Builder {
  _Builder();

  _Builder.from(SpotifyHistory history) {
    addHistory(history);
  }

  void addHistory(SpotifyHistory history, {bool includeLive = true}) {
    for (var i = 0; i < history.length; i++) {
      if (!includeLive && history._flags[i] & SpotifyHistory._live != 0) {
        continue;
      }
      final track = history._tracks[history._trackOf[i]];
      add(
        at: SpotifyHistory._utc(history._times[i]),
        ms: history._durations[i],
        artist: history._artists[track.artist],
        track: track.name,
        album: track.album < 0 ? '' : history._albums[track.album].name,
        id: track.id,
        flags: history._flags[i],
      );
    }
  }

  final _artistIndex = <String, int>{};
  final _albumIndex = <(int, String), int>{};
  final _trackIndex = <(int, String), int>{};
  final _albums = <_Album>[];
  final _tracks = <_Track>[];
  final _newest = <int>[];
  final _plays = <(int time, int ms, int track, int flags)>[];
  final _seen = <(int, int, int)>{};

  void add({
    required DateTime at,
    required int ms,
    required String artist,
    required String track,
    required String album,
    required String? id,
    required int flags,
  }) {
    final time = at.millisecondsSinceEpoch ~/ 1000;
    final artistIndex = _artistIndex.putIfAbsent(
      artist,
      () => _artistIndex.length,
    );
    final index = _trackIndex.putIfAbsent((artistIndex, track), () {
      _tracks.add(_Track(track, artistIndex));
      _newest.add(0);
      return _tracks.length - 1;
    });
    // Spotify lists some plays twice, most of them from offline listening.
    if (!_seen.add((time, ms, index))) {
      if (_tracks[index].id == null && id != null && id.isNotEmpty) {
        _tracks[index].id = id;
      }
      if (_tracks[index].album < 0 && album.isNotEmpty) {
        _tracks[index].album = _albumIndex.putIfAbsent(
          (artistIndex, album),
          () {
            _albums.add(_Album(album, artistIndex));
            return _albums.length - 1;
          },
        );
      }
      return;
    }
    if (time >= _newest[index]) {
      _newest[index] = time;
      if (id != null && id.isNotEmpty) _tracks[index].id = id;
      if (album.isNotEmpty) {
        _tracks[index].album = _albumIndex.putIfAbsent(
          (artistIndex, album),
          () {
            _albums.add(_Album(album, artistIndex));
            return _albums.length - 1;
          },
        );
      }
    }
    _plays.add((time, ms, index, flags));
  }

  SpotifyHistory build() {
    if (_plays.isEmpty) {
      throw const FormatException('No Spotify music history');
    }
    _plays.sort((a, b) => a.$1.compareTo(b.$1));
    final count = _plays.length;
    final times = Int32List(count);
    final durations = Int32List(count);
    final trackOf = Int32List(count);
    final flags = Uint8List(count);
    for (var i = 0; i < count; i++) {
      final (time, ms, track, flag) = _plays[i];
      times[i] = time;
      durations[i] = ms;
      trackOf[i] = track;
      flags[i] = flag;
    }
    return SpotifyHistory._(
      _artistIndex.keys.toList(),
      _albums,
      _tracks,
      times,
      durations,
      trackOf,
      flags,
    );
  }
}
