import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'spotify_models.dart';
import 'spotify_stats.dart';

part 'spotify_history_totals.dart';

/// Every song play luma knows about: the imported Spotify export, followed by
/// the plays a connected account reported after it ends.
///
/// Plays are kept in columns, oldest first, so years of listening stay small
/// in memory and cheap to hand to another isolate.
class SpotifyHistory {
  SpotifyHistory._(
    this._artists,
    this._albums,
    this._tracks,
    this._times,
    this._durations,
    this._trackOf,
    this._flags,
  );

  static const maxFileBytes = 128 * 1024 * 1024;
  static const _listLimit = 250;
  static const _skipped = 1;
  static const _shuffled = 2;
  static const _live = 4;

  /// The export recorded whether this play was skipped and shuffled.
  static const _detailed = 8;

  static final _historyName = RegExp(
    r'^(?:Streaming_History_Audio_.+|StreamingHistory(?:_music)?_?\d+)\.json$',
    caseSensitive: false,
  );

  final List<String> _artists;
  final List<_Album> _albums;
  final List<_Track> _tracks;

  /// When each play ended, in seconds since the epoch.
  final Int32List _times;
  final Int32List _durations;
  final Int32List _trackOf;
  final Uint8List _flags;

  int get length => _times.length;
  DateTime get first => _utc(_times.first);
  DateTime get last => _utc(_times.last);

  /// The newest play that came from the export.
  DateTime get lastImported {
    for (var i = length - 1; i >= 0; i--) {
      if (_flags[i] & _live == 0) return _utc(_times[i]);
    }
    return last;
  }

  bool get hasLivePlays => _flags.last & _live != 0;

  /// Calendar years with music in them, newest first.
  List<int> get years => [
    for (var y = last.toLocal().year; y >= first.toLocal().year; y--) y,
  ];

  // ---- building -------------------------------------------------------------

  static SpotifyHistory parse(Uint8List bytes, {required bool zip}) =>
      parseFiles([(bytes: bytes, zip: zip)]);

  static SpotifyHistory parseFiles(List<({Uint8List bytes, bool zip})> files) {
    final builder = _Builder();
    for (final file in files) {
      _parseInto(file.bytes, zip: file.zip, builder: builder);
    }
    return builder.build();
  }

  static void _parseInto(
    Uint8List bytes, {
    required bool zip,
    required _Builder builder,
  }) {
    if (bytes.length > maxFileBytes) {
      throw const FormatException('Spotify export is too large');
    }

    if (zip) {
      final archive = ZipDecoder().decodeBytes(bytes);
      var expandedBytes = 0;
      for (final entry in archive.files) {
        final name = entry.name.split(RegExp(r'[/\\]')).last;
        if (!entry.isFile || !_historyName.hasMatch(name)) continue;
        expandedBytes += entry.size;
        if (expandedBytes > maxFileBytes) {
          throw const FormatException('Spotify export is too large');
        }
        _readPlays(entry.content, builder);
        entry.clear();
      }
    } else {
      _readPlays(bytes, builder);
    }
  }

  static void _readPlays(List<int> bytes, _Builder builder) {
    final rows = jsonDecode(utf8.decode(bytes));
    if (rows is! List) throw const FormatException('Invalid Spotify history');
    for (final row in rows.whereType<Map<String, dynamic>>()) {
      final duration = row['ms_played'] ?? row['msPlayed'];
      final artist =
          row['master_metadata_album_artist_name'] ?? row['artistName'];
      final track = row['master_metadata_track_name'] ?? row['trackName'];
      final timestamp = row['ts'] ?? row['endTime'];
      if (duration is! int ||
          duration <= 0 ||
          artist is! String ||
          artist.isEmpty ||
          track is! String ||
          track.isEmpty ||
          timestamp is! String) {
        continue;
      }
      final at = DateTime.tryParse(
        row['ts'] == null ? '${timestamp}Z' : timestamp,
      )?.toUtc();
      if (at == null) continue;
      final album = row['master_metadata_album_album_name'];
      final uri = row['spotify_track_uri'];
      final skipped = row['skipped'];
      builder.add(
        at: at,
        ms: duration,
        artist: artist,
        track: track,
        album: album is String ? album : '',
        id: uri is String && uri.startsWith('spotify:track:')
            ? uri.substring(14)
            : null,
        flags: skipped is bool
            ? _detailed |
                  (skipped ? _skipped : 0) |
                  (row['shuffle'] == true ? _shuffled : 0)
            : 0,
      );
    }
  }

  /// This history with every one of [plays] that happened after it ends.
  /// Returns this very object when there is nothing to add.
  SpotifyHistory withLive(Iterable<SpotifyPlay> plays) {
    // The export and the API time the same play a moment apart.
    final from =
        _times.last + (hasLivePlays ? 0 : const Duration(minutes: 1).inSeconds);
    final fresh = plays
        .where(
          (play) =>
              play.playedAt.millisecondsSinceEpoch ~/ 1000 > from &&
              play.durationMs > 0 &&
              play.artist.isNotEmpty &&
              play.item.name.isNotEmpty,
        )
        .toList();
    if (fresh.isEmpty) return this;
    final builder = _Builder.from(this);
    for (final play in fresh) {
      builder.add(
        at: play.playedAt,
        ms: play.durationMs,
        artist: play.artist,
        track: play.item.name,
        album: play.album,
        id: play.item.trackId,
        flags: _live,
      );
    }
    return builder.build();
  }

  /// [other]'s live plays on top of this one, for when a newer export
  /// replaces an older one.
  SpotifyHistory withLiveFrom(SpotifyHistory other) => withLive([
    for (var i = 0; i < other.length; i++)
      if (other._flags[i] & _live != 0)
        SpotifyPlay(
          item: other._trackItem(other._trackOf[i]),
          artist: other._artists[other._tracks[other._trackOf[i]].artist],
          album: switch (other._tracks[other._trackOf[i]].album) {
            < 0 => '',
            final album => other._albums[album].name,
          },
          playedAt: _utc(other._times[i]),
          durationMs: other._durations[i],
        ),
  ]);

  /// This history combined with [other]'s imported plays, deduplicating
  /// overlapping plays and preserving live plays that come after both.
  SpotifyHistory merge(SpotifyHistory other) {
    final builder = _Builder()
      ..addHistory(this, includeLive: false)
      ..addHistory(other, includeLive: false);
    return builder.build().withLiveFrom(this).withLiveFrom(other);
  }

  // ---- storage --------------------------------------------------------------

  Uint8List encode() {
    String pack(TypedData data) => base64Encode(Uint8List.sublistView(data));
    return Uint8List.fromList(
      gzip.encode(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'artists': _artists,
            'albums': [
              for (final album in _albums) [album.name, album.artist],
            ],
            'tracks': [
              for (final track in _tracks)
                [track.name, track.artist, track.album, track.id],
            ],
            'times': pack(_times),
            'durations': pack(_durations),
            'plays': pack(_trackOf),
            'flags': pack(_flags),
          }),
        ),
      ),
    );
  }

  factory SpotifyHistory.decode(List<int> bytes) {
    final json =
        jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>;
    if (json['version'] != 1) {
      throw const FormatException('Unknown Spotify history version');
    }
    Uint8List unpack(String name) =>
        Uint8List.fromList(base64Decode(json[name] as String));
    final history = SpotifyHistory._(
      List<String>.from(json['artists'] as List),
      [
        for (final album in json['albums'] as List)
          _Album(album[0] as String, album[1] as int),
      ],
      [
        for (final track in json['tracks'] as List)
          _Track(track[0] as String, track[1] as int)
            ..album = track[2] as int
            ..id = track[3] as String?,
      ],
      unpack('times').buffer.asInt32List(),
      unpack('durations').buffer.asInt32List(),
      unpack('plays').buffer.asInt32List(),
      unpack('flags'),
    );
    if (history.length == 0 ||
        history._durations.length != history.length ||
        history._trackOf.length != history.length ||
        history._flags.length != history.length) {
      throw const FormatException('Damaged Spotify history');
    }
    return history;
  }

  // ---- stats ----------------------------------------------------------------

  SpotifyStats stats(String period, {SpotifySort sort = SpotifySort.time}) {
    final bounds = _bounds(period);
    final from = _indexAt(bounds.start);
    final to = bounds.end == null ? length : _indexAt(bounds.end!);
    final totals = _Totals(this, from, to);

    _Totals? before;
    if (bounds.previous case (
      final start,
      final end,
    ) when !first.isAfter(start)) {
      before = _Totals(this, _indexAt(start), _indexAt(end));
    }

    final clock = _LocalClock();
    final hourMs = List.filled(24, 0);
    final hourPlays = List.filled(24, 0);
    final weekdayMs = List.filled(7, 0);
    final weekdayPlays = List.filled(7, 0);
    final dayMs = <int, int>{};
    final dayPlays = <int, int>{};
    final repeats = <(int, int), int>{};
    (int, int)? onRepeat;
    var detailed = 0;
    var skipped = 0;
    var shuffled = 0;
    var sessionStart = 0;
    var sessionMs = 0;
    SpotifyRecord? longestSession;
    for (var i = from; i < to; i++) {
      final ms = _durations[i];
      final local = clock.local(_times[i]);
      final day = local ~/ 86400;
      final hour = local ~/ 3600 % 24;
      // 1 January 1970 was a Thursday.
      final weekday = (day + 3) % 7;
      hourMs[hour] += ms;
      hourPlays[hour]++;
      weekdayMs[weekday] += ms;
      weekdayPlays[weekday]++;
      dayMs[day] = (dayMs[day] ?? 0) + ms;
      dayPlays[day] = (dayPlays[day] ?? 0) + 1;

      final repeat = (day, _trackOf[i]);
      final count = repeats[repeat] = (repeats[repeat] ?? 0) + 1;
      if (onRepeat == null || count > repeats[onRepeat]!) onRepeat = repeat;

      final flags = _flags[i];
      if (flags & _detailed != 0) {
        detailed++;
        if (flags & _skipped != 0) skipped++;
        if (flags & _shuffled != 0) shuffled++;
      }

      // A pause of under half an hour still counts as the same sitting.
      final start = _times[i] - ms ~/ 1000;
      if (i == from || start - _times[i - 1] > 1800) {
        sessionStart = start;
        sessionMs = 0;
      }
      sessionMs += ms;
      if (sessionMs > (longestSession?.value ?? 0)) {
        longestSession = SpotifyRecord(
          start: _utc(sessionStart),
          end: _utc(_times[i]),
          value: sessionMs,
        );
      }
    }

    final days = dayMs.keys.toList()..sort();
    SpotifyRecord? biggestDay;
    SpotifyRecord? longestStreak;
    var run = 0;
    for (var i = 0; i < days.length; i++) {
      final day = days[i];
      final date = _date(day);
      if (dayMs[day]! > (biggestDay?.value ?? 0)) {
        biggestDay = SpotifyRecord(start: date, end: date, value: dayMs[day]!);
      }
      run = i > 0 && days[i - 1] == day - 1 ? run + 1 : 1;
      if (run > (longestStreak?.value ?? 0)) {
        longestStreak = SpotifyRecord(
          start: _date(day - run + 1),
          end: date,
          value: run,
        );
      }
    }

    final year = int.tryParse(period);
    final firstDay = clock.day(
      bounds.start.isAfter(first) ? bounds.start : first,
    );
    final lastDay = bounds.end == null || last.isBefore(bounds.end!)
        ? clock.day(last)
        : clock.day(DateTime(year!, 12, 31, 12));
    final size = switch (period) {
      _ when year != null => SpotifyBucketSize.month,
      _ when lastDay - firstDay < 45 => SpotifyBucketSize.day,
      _ when lastDay - firstDay < 200 => SpotifyBucketSize.week,
      _ => SpotifyBucketSize.month,
    };
    final empty = from == to;

    return SpotifyStats(
      first: empty ? bounds.start : _utc(_times[from]),
      last: empty ? bounds.start : _utc(_times[to - 1]),
      milliseconds: totals.ms,
      plays: totals.plays,
      artists: totals.rank(SpotifyKind.artist, sort: sort, before: before),
      tracks: totals.rank(SpotifyKind.track, sort: sort, before: before),
      albums: totals.rank(SpotifyKind.album, sort: sort, before: before),
      artistCount: totals.count(SpotifyKind.artist),
      trackCount: totals.count(SpotifyKind.track),
      albumCount: totals.count(SpotifyKind.album),
      newArtists: _newArtists(from, to),
      activeDays: days.length,
      totalDays: lastDay - firstDay + 1,
      previousMilliseconds: before?.ms,
      skipRate: detailed == 0 ? null : skipped / detailed,
      shuffleRate: detailed == 0 ? null : shuffled / detailed,
      bucketSize: size,
      timeline: year == null
          ? _timeline(size, dayMs, dayPlays, firstDay, lastDay)
          : _timeline(
              size,
              dayMs,
              dayPlays,
              clock.day(DateTime(year, 1, 1, 12)),
              clock.day(DateTime(year, 12, 31, 12)),
            ),
      hours: [
        for (var hour = 0; hour < 24; hour++)
          SpotifyBucket(
            DateTime(2024, 1, 1, hour),
            hourMs[hour],
            hourPlays[hour],
          ),
      ],
      weekdays: [
        // 1 January 2024 was a Monday.
        for (var day = 0; day < 7; day++)
          SpotifyBucket(
            DateTime(2024, 1, 1 + day),
            weekdayMs[day],
            weekdayPlays[day],
          ),
      ],
      biggestDay: biggestDay,
      longestStreak: longestStreak,
      longestSession: longestSession,
      onRepeat: onRepeat == null || repeats[onRepeat]! < 2
          ? null
          : _trackItem(
              onRepeat.$2,
              plays: repeats[onRepeat],
            ).at(_date(onRepeat.$1)),
    );
  }

  /// Everything about one artist, track or album, over the whole history.
  /// Null when it is not in there.
  SpotifyDetail? detail(SpotifyKind kind, SpotifyItem item) {
    final wanted = [
      for (final track in _tracks)
        switch (kind) {
          SpotifyKind.artist => _artists[track.artist] == item.name,
          SpotifyKind.track =>
            track.name == item.name && _artists[track.artist] == item.subtitle,
          SpotifyKind.album =>
            track.album >= 0 &&
                _albums[track.album].name == item.name &&
                _artists[track.artist] == item.subtitle,
        },
    ];
    final clock = _LocalClock();
    final dayMs = <int, int>{};
    final dayPlays = <int, int>{};
    int? firstIndex;
    var lastIndex = 0;
    for (var i = 0; i < length; i++) {
      if (!wanted[_trackOf[i]]) continue;
      firstIndex ??= i;
      lastIndex = i;
      final day = clock.local(_times[i]) ~/ 86400;
      dayMs[day] = (dayMs[day] ?? 0) + _durations[i];
      dayPlays[day] = (dayPlays[day] ?? 0) + 1;
    }
    if (firstIndex == null) return null;
    final totals = _Totals(this, 0, length, only: wanted);
    final start = _utc(_times[firstIndex]);
    return SpotifyDetail(
      milliseconds: totals.ms,
      plays: totals.plays,
      first: start,
      last: _utc(_times[lastIndex]),
      timeline: _timeline(
        SpotifyBucketSize.month,
        dayMs,
        dayPlays,
        clock.day(start),
        clock.day(last),
      ),
      tracks: kind == SpotifyKind.track
          ? const []
          : totals.rank(SpotifyKind.track, limit: 10),
    );
  }

  /// The most played track on [today]'s date in each earlier year.
  List<SpotifyMemory> onThisDay(DateTime today) {
    final memories = <SpotifyMemory>[];
    for (final year in years) {
      if (year >= today.year) continue;
      final start = DateTime(year, today.month, today.day);
      if (start.day != today.day) continue;
      final totals = _Totals(
        this,
        _indexAt(start),
        _indexAt(DateTime(year, today.month, today.day + 1)),
      );
      if (totals.plays == 0) continue;
      memories.add(
        SpotifyMemory(year, totals.rank(SpotifyKind.track, limit: 1).first),
      );
    }
    return memories;
  }

  /// The last plays, newest first.
  List<SpotifyItem> recent(int count) => [
    for (var i = length - 1; i >= max(0, length - count); i--)
      _trackItem(_trackOf[i]).at(_utc(_times[i])),
  ];

  // ---- helpers --------------------------------------------------------------

  ({DateTime start, DateTime? end, (DateTime, DateTime)? previous}) _bounds(
    String period,
  ) {
    final year = int.tryParse(period);
    if (year != null) {
      final start = DateTime(year).toUtc();
      final end = DateTime(year + 1).toUtc();
      final before = DateTime(year - 1).toUtc();
      // A year still in progress is compared with the same part of the last.
      return (
        start: start,
        end: end,
        previous: (
          before,
          last.isBefore(end) ? before.add(last.difference(start)) : start,
        ),
      );
    }
    final start = switch (period) {
      SpotifyPeriod.fourWeeks => last.subtract(const Duration(days: 28)),
      SpotifyPeriod.sixMonths => _monthsBefore(last, 6),
      SpotifyPeriod.twelveMonths => _monthsBefore(last, 12),
      _ => first,
    };
    return (
      start: start,
      end: null,
      previous: switch (period) {
        SpotifyPeriod.fourWeeks => (
          start.subtract(const Duration(days: 28)),
          start,
        ),
        SpotifyPeriod.sixMonths => (_monthsBefore(start, 6), start),
        SpotifyPeriod.twelveMonths => (_monthsBefore(start, 12), start),
        _ => null,
      },
    );
  }

  static DateTime _monthsBefore(DateTime date, int months) {
    final month = DateTime.utc(date.year, date.month - months);
    final days = DateTime.utc(month.year, month.month + 1, 0).day;
    return DateTime.utc(
      month.year,
      month.month,
      min(date.day, days),
      date.hour,
      date.minute,
      date.second,
    );
  }

  /// The first play at or after [date].
  int _indexAt(DateTime date) {
    final seconds = (date.millisecondsSinceEpoch / 1000).ceil();
    var low = 0;
    var high = length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (_times[middle] < seconds) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  int _newArtists(int from, int to) {
    final heard = List.filled(_artists.length, false);
    var count = 0;
    for (var i = 0; i < to; i++) {
      final artist = _tracks[_trackOf[i]].artist;
      if (heard[artist]) continue;
      heard[artist] = true;
      if (i >= from) count++;
    }
    return count;
  }

  static List<SpotifyBucket> _timeline(
    SpotifyBucketSize size,
    Map<int, int> dayMs,
    Map<int, int> dayPlays,
    int firstDay,
    int lastDay,
  ) {
    final buckets = <SpotifyBucket>[];
    var start = firstDay;
    while (start <= lastDay) {
      final date = _date(start);
      final end = switch (size) {
        SpotifyBucketSize.day => start + 1,
        SpotifyBucketSize.week => start + 7,
        SpotifyBucketSize.month =>
          DateTime.utc(date.year, date.month + 1).millisecondsSinceEpoch ~/
              86400000,
      };
      var ms = 0;
      var plays = 0;
      for (var day = start; day < end; day++) {
        ms += dayMs[day] ?? 0;
        plays += dayPlays[day] ?? 0;
      }
      buckets.add(SpotifyBucket(date, ms, plays));
      start = end;
    }
    return buckets;
  }

  SpotifyItem _trackItem(int index, {int? ms, int? plays, int? previousRank}) {
    final track = _tracks[index];
    return SpotifyItem(
      name: track.name,
      subtitle: _artists[track.artist],
      trackId: track.id,
      url: track.id == null
          ? null
          : 'https://open.spotify.com/track/${track.id}',
      milliseconds: ms,
      plays: plays,
      previousRank: previousRank,
    );
  }

  static DateTime _utc(int seconds) =>
      DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);

  /// A local calendar day, counted from the epoch, as a plain date.
  static DateTime _date(int day) {
    final utc = _utc(day * 86400);
    return DateTime(utc.year, utc.month, utc.day);
  }
}

/// An import saved before luma kept every play: a top ten and two totals for
/// three periods. Importing the export again replaces it.
class SpotifyLegacyHistory {
  SpotifyLegacyHistory.fromJson(this._json) {
    stats(SpotifyPeriod.all);
  }

  final Map<String, dynamic> _json;

  SpotifyStats stats(String period) {
    final summary =
        _json[switch (period) {
              SpotifyPeriod.fourWeeks => 'fourWeeks',
              SpotifyPeriod.sixMonths => 'sixMonths',
              _ => 'all',
            }]
            as Map<String, dynamic>;
    List<SpotifyItem> items(Object? json) => [
      for (final item in json as List)
        SpotifyItem(name: item[0] as String, subtitle: item[1] as String),
    ];
    return SpotifyStats(
      first: DateTime.parse(_json['first'] as String),
      last: DateTime.parse(_json['last'] as String),
      milliseconds: summary['ms'] as int,
      plays: summary['plays'] as int,
      artists: items(summary['artists']),
      tracks: items(summary['tracks']),
      recent: items(_json['recent']),
    );
  }
}
