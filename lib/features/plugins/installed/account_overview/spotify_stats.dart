import 'spotify_models.dart';

/// What a ranking puts first.
enum SpotifySort { time, plays }

/// The rolling periods, named after Spotify's own. A calendar year is a
/// period too, written as its number: `2026`.
abstract final class SpotifyPeriod {
  static const fourWeeks = 'short_term';
  static const sixMonths = 'medium_term';
  static const twelveMonths = 'twelve_months';
  static const all = 'long_term';
}

enum SpotifyBucketSize { day, week, month }

/// One bar of a chart: the listening inside a day, week or month.
class SpotifyBucket {
  const SpotifyBucket(this.start, this.milliseconds, this.plays);

  final DateTime start;
  final int milliseconds;
  final int plays;
}

/// A stretch of listening worth naming, such as the biggest day.
class SpotifyRecord {
  const SpotifyRecord({required this.start, required this.end, this.value = 0});

  final DateTime start;
  final DateTime end;

  /// Milliseconds for a day or a session, days for a streak.
  final int value;
}

/// Everything the stats page shows for one period.
class SpotifyStats {
  const SpotifyStats({
    required this.first,
    required this.last,
    required this.milliseconds,
    required this.plays,
    required this.artists,
    required this.tracks,
    this.albums = const [],
    this.recent = const [],
    this.artistCount = 0,
    this.trackCount = 0,
    this.albumCount = 0,
    this.newArtists = 0,
    this.activeDays = 0,
    this.totalDays = 0,
    this.previousMilliseconds,
    this.skipRate,
    this.shuffleRate,
    this.bucketSize = SpotifyBucketSize.month,
    this.timeline = const [],
    this.hours = const [],
    this.weekdays = const [],
    this.biggestDay,
    this.longestStreak,
    this.longestSession,
    this.onRepeat,
  });

  final DateTime first;
  final DateTime last;
  final int milliseconds;
  final int plays;

  final List<SpotifyItem> artists;
  final List<SpotifyItem> tracks;
  final List<SpotifyItem> albums;

  /// The last plays, when there is no full history to take them from.
  final List<SpotifyItem> recent;

  final int artistCount;
  final int trackCount;
  final int albumCount;

  /// Artists heard for the first time ever in this period.
  final int newArtists;

  /// Days with music, out of all the days in the period.
  final int activeDays;
  final int totalDays;

  /// Listening in the period before this one. Null when the history does not
  /// reach far enough back for a fair comparison.
  final int? previousMilliseconds;

  /// Between 0 and 1, or null when the history does not say.
  final double? skipRate;
  final double? shuffleRate;

  final SpotifyBucketSize bucketSize;
  final List<SpotifyBucket> timeline;

  /// 24 hours from midnight and 7 days from Monday, in local time.
  final List<SpotifyBucket> hours;
  final List<SpotifyBucket> weekdays;

  final SpotifyRecord? biggestDay;
  final SpotifyRecord? longestStreak;
  final SpotifyRecord? longestSession;

  /// The track played most often within a single day.
  final SpotifyItem? onRepeat;

  int get minutes => milliseconds ~/ 60000;
  bool get comparable => previousMilliseconds != null;
}

enum SpotifyKind { artist, track, album }

/// The whole story of one artist, track or album.
class SpotifyDetail {
  const SpotifyDetail({
    required this.milliseconds,
    required this.plays,
    required this.first,
    required this.last,
    required this.timeline,
    required this.tracks,
  });

  final int milliseconds;
  final int plays;
  final DateTime first;
  final DateTime last;
  final List<SpotifyBucket> timeline;
  final List<SpotifyItem> tracks;
}

/// What was playing on this date in an earlier year.
class SpotifyMemory {
  const SpotifyMemory(this.year, this.track);

  final int year;
  final SpotifyItem track;
}
