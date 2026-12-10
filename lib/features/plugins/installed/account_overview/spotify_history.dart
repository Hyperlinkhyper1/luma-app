import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'spotify_models.dart';

class SpotifyHistorySummary {
  const SpotifyHistorySummary({
    required this.milliseconds,
    required this.plays,
    required this.artists,
    required this.tracks,
  });

  final int milliseconds;
  final int plays;
  final List<SpotifyItem> artists;
  final List<SpotifyItem> tracks;

  int get minutes => milliseconds ~/ 60000;

  Map<String, dynamic> toJson() => {
    'ms': milliseconds,
    'plays': plays,
    'artists': _encodeItems(artists),
    'tracks': _encodeItems(tracks),
  };

  factory SpotifyHistorySummary.fromJson(Map<String, dynamic> json) =>
      SpotifyHistorySummary(
        milliseconds: json['ms'] as int,
        plays: json['plays'] as int,
        artists: _decodeItems(json['artists']),
        tracks: _decodeItems(json['tracks']),
      );
}

class SpotifyHistory {
  const SpotifyHistory({
    required this.first,
    required this.last,
    required this.all,
    required this.sixMonths,
    required this.fourWeeks,
    required this.recent,
  });

  static const maxFileBytes = 128 * 1024 * 1024;
  static final _historyName = RegExp(
    r'^(?:Streaming_History_Audio_.+|StreamingHistory(?:_music)?_?\d+)\.json$',
    caseSensitive: false,
  );

  final DateTime first;
  final DateTime last;
  final SpotifyHistorySummary all;
  final SpotifyHistorySummary sixMonths;
  final SpotifyHistorySummary fourWeeks;
  final List<SpotifyItem> recent;

  static SpotifyHistory parse(Uint8List bytes, {required bool zip}) {
    if (bytes.length > maxFileBytes) {
      throw const FormatException('Spotify export is too large');
    }

    final events = <_MusicEvent>[];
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
        _readEvents(entry.content, events);
        entry.clear();
      }
    } else {
      _readEvents(bytes, events);
    }

    if (events.isEmpty) {
      throw const FormatException('No Spotify music history');
    }
    events.sort((a, b) => b.at.compareTo(a.at));
    final last = events.first.at;
    final sixMonth = DateTime.utc(last.year, last.month - 6);
    final daysInMonth = DateTime.utc(sixMonth.year, sixMonth.month + 1, 0).day;
    final sixMonthStart = sixMonth.add(
      Duration(
        days: last.day.clamp(1, daysInMonth) - 1,
        milliseconds:
            last.millisecondsSinceEpoch -
            DateTime.utc(
              last.year,
              last.month,
              last.day,
            ).millisecondsSinceEpoch,
      ),
    );
    final fourWeekStart = last.subtract(const Duration(days: 28));
    return SpotifyHistory(
      first: events.last.at,
      last: last,
      all: _summarize(events),
      sixMonths: _summarize(
        events.takeWhile((event) => !event.at.isBefore(sixMonthStart)),
      ),
      fourWeeks: _summarize(
        events.takeWhile((event) => !event.at.isBefore(fourWeekStart)),
      ),
      recent: events.take(10).map((event) => event.item).toList(),
    );
  }

  static void _readEvents(List<int> bytes, List<_MusicEvent> events) {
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
      events.add(_MusicEvent(at, duration, artist, track));
    }
  }

  static SpotifyHistorySummary _summarize(Iterable<_MusicEvent> events) {
    final artists = <String, int>{};
    final tracks = <(String, String), int>{};
    var ms = 0;
    var plays = 0;
    for (final event in events) {
      ms += event.ms;
      plays++;
      artists.update(
        event.artist,
        (total) => total + event.ms,
        ifAbsent: () => event.ms,
      );
      tracks.update(
        (event.artist, event.track),
        (total) => total + event.ms,
        ifAbsent: () => event.ms,
      );
    }
    return SpotifyHistorySummary(
      milliseconds: ms,
      plays: plays,
      artists: _rank(
        artists,
        (artist) => SpotifyItem(name: artist, subtitle: ''),
      ),
      tracks: _rank(
        tracks,
        (track) => SpotifyItem(name: track.$2, subtitle: track.$1),
      ),
    );
  }

  static List<SpotifyItem> _rank<T>(
    Map<T, int> totals,
    SpotifyItem Function(T) item,
  ) {
    final entries = totals.entries.toList()
      ..sort((a, b) {
        final duration = b.value.compareTo(a.value);
        if (duration != 0) return duration;
        final first = item(a.key);
        final second = item(b.key);
        final name = first.name.compareTo(second.name);
        return name != 0 ? name : first.subtitle.compareTo(second.subtitle);
      });
    return entries.take(10).map((entry) => item(entry.key)).toList();
  }

  Map<String, dynamic> toJson() => {
    'first': first.toIso8601String(),
    'last': last.toIso8601String(),
    'all': all.toJson(),
    'sixMonths': sixMonths.toJson(),
    'fourWeeks': fourWeeks.toJson(),
    'recent': _encodeItems(recent),
  };

  factory SpotifyHistory.fromJson(Map<String, dynamic> json) => SpotifyHistory(
    first: DateTime.parse(json['first'] as String),
    last: DateTime.parse(json['last'] as String),
    all: SpotifyHistorySummary.fromJson(json['all'] as Map<String, dynamic>),
    sixMonths: SpotifyHistorySummary.fromJson(
      json['sixMonths'] as Map<String, dynamic>,
    ),
    fourWeeks: SpotifyHistorySummary.fromJson(
      json['fourWeeks'] as Map<String, dynamic>,
    ),
    recent: _decodeItems(json['recent']),
  );
}

class _MusicEvent {
  const _MusicEvent(this.at, this.ms, this.artist, this.track);

  final DateTime at;
  final int ms;
  final String artist;
  final String track;

  SpotifyItem get item => SpotifyItem(name: track, subtitle: artist);
}

List<List<String>> _encodeItems(List<SpotifyItem> items) => [
  for (final item in items) [item.name, item.subtitle],
];

List<SpotifyItem> _decodeItems(dynamic json) => [
  for (final item in json as List)
    SpotifyItem(name: item[0] as String, subtitle: item[1] as String),
];
