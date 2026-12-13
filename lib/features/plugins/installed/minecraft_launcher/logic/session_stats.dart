import '../data/minecraft_launcher_database.dart';

/// One stretch of play: from the game starting to it closing.
class PlaySession {
  const PlaySession({
    required this.instanceId,
    required this.start,
    required this.end,
    this.exitCode,
  });

  static PlaySession? fromHistory(McLaunchHistoryData row) {
    final end = row.endedAt;
    if (end == null || !end.isAfter(row.startedAt)) return null;
    return PlaySession(
      instanceId: row.instanceId,
      start: row.startedAt,
      end: end,
      exitCode: row.exitCode,
    );
  }

  final String instanceId;
  final DateTime start;
  final DateTime end;
  final int? exitCode;

  Duration get length => end.difference(start);
}

/// Playtime figures for the home panel and the Activity page.
class SessionStats {
  SessionStats(this.sessions, {DateTime? now}) : now = now ?? DateTime.now();

  factory SessionStats.fromHistory(
    Iterable<McLaunchHistoryData> rows, {
    DateTime? now,
  }) => SessionStats([
    for (final row in rows) ?PlaySession.fromHistory(row),
  ], now: now);

  final List<PlaySession> sessions;
  final DateTime now;

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
  static DateTime _dayAfter(DateTime day) =>
      DateTime(day.year, day.month, day.day + 1);

  /// Play time per calendar day; a session past midnight counts towards
  /// both days.
  late final Map<DateTime, Duration> byDay = () {
    final result = <DateTime, Duration>{};
    for (final session in sessions) {
      var from = session.start;
      while (from.isBefore(session.end)) {
        final day = _day(from);
        final next = _dayAfter(day);
        final to = next.isBefore(session.end) ? next : session.end;
        result[day] = (result[day] ?? Duration.zero) + to.difference(from);
        from = to;
      }
    }
    return result;
  }();

  /// The last [count] days up to and including today, oldest first, empty
  /// days included.
  List<({DateTime day, Duration played})> lastDays(int count) {
    final today = _day(now);
    return [
      for (var i = count - 1; i >= 0; i--)
        if (DateTime(today.year, today.month, today.day - i) case final day)
          (day: day, played: byDay[day] ?? Duration.zero),
    ];
  }

  Duration playedInLastDays(int count) =>
      lastDays(count).fold(Duration.zero, (sum, d) => sum + d.played);

  Duration get longest => sessions.fold(
    Duration.zero,
    (best, s) => s.length > best ? s.length : best,
  );

  Duration get average => sessions.isEmpty
      ? Duration.zero
      : sessions.fold(Duration.zero, (sum, s) => sum + s.length) ~/
            sessions.length;

  /// Days in a row with any play, ending today, or yesterday when today has
  /// none yet.
  int get streak {
    var day = _day(now);
    if (!byDay.containsKey(day)) {
      day = DateTime(day.year, day.month, day.day - 1);
    }
    var count = 0;
    while (byDay.containsKey(day)) {
      count++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return count;
  }

  /// Play time per instance, most played first.
  List<({String instanceId, Duration played})> get byInstance {
    final totals = <String, Duration>{};
    for (final session in sessions) {
      totals[session.instanceId] =
          (totals[session.instanceId] ?? Duration.zero) + session.length;
    }
    return [
      for (final entry in totals.entries)
        (instanceId: entry.key, played: entry.value),
    ]..sort((a, b) => b.played.compareTo(a.played));
  }
}
