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
  static DateTime _hourAfter(DateTime t) =>
      DateTime(t.year, t.month, t.day, t.hour + 1);

  Duration get total =>
      sessions.fold(Duration.zero, (sum, s) => sum + s.length);

  int get sessionCount => sessions.length;

  int get daysPlayed => byDay.length;

  DateTime? get firstDay {
    if (byDay.isEmpty) return null;
    DateTime? earliest;
    for (final day in byDay.keys) {
      if (earliest == null || day.isBefore(earliest)) earliest = day;
    }
    return earliest;
  }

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

  /// Every calendar day from [start] through [end] inclusive, oldest first.
  List<({DateTime day, Duration played})> daysInRange(
    DateTime start,
    DateTime end,
  ) {
    final first = _day(start);
    final last = _day(end);
    if (last.isBefore(first)) return const [];
    final result = <({DateTime day, Duration played})>[];
    for (var day = first; !day.isAfter(last); day = _dayAfter(day)) {
      result.add((day: day, played: byDay[day] ?? Duration.zero));
    }
    return result;
  }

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
      : total ~/ sessions.length;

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

  /// Longest consecutive run of calendar days with any play across all time.
  int get bestStreak {
    if (byDay.isEmpty) return 0;
    final days = byDay.keys.toList()..sort();
    var best = 1;
    var current = 1;
    for (var i = 1; i < days.length; i++) {
      if (_dayAfter(days[i - 1]) == days[i]) {
        current++;
        if (current > best) best = current;
      } else {
        current = 1;
      }
    }
    return best;
  }

  /// Play time totalled for each clock hour (index 0 = 00:00–01:00 .. 23).
  late final List<Duration> byHour = () {
    final totals = List<Duration>.filled(24, Duration.zero);
    for (final session in sessions) {
      var from = session.start;
      while (from.isBefore(session.end)) {
        final next = _hourAfter(from);
        final to = next.isBefore(session.end) ? next : session.end;
        totals[from.hour] += to.difference(from);
        from = to;
      }
    }
    return totals;
  }();

  /// Play time totalled for each day of the week (index 0 = Monday .. 6 = Sunday).
  late final List<Duration> byWeekday = () {
    final totals = List<Duration>.filled(7, Duration.zero);
    for (final entry in byDay.entries) {
      totals[entry.key.weekday - 1] += entry.value;
    }
    return totals;
  }();

  /// Play time totalled for each month of the year (index 0 = January .. 11 = December).
  late final List<Duration> byMonth = () {
    final totals = List<Duration>.filled(12, Duration.zero);
    for (final entry in byDay.entries) {
      totals[entry.key.month - 1] += entry.value;
    }
    return totals;
  }();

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

/// Playtime told as Minecraft experience: a minute is one point, and a level
/// costs what it costs in the game.
class PlaytimeLevel {
  const PlaytimeLevel._(this.level, this.progress, this.toNext);

  factory PlaytimeLevel.of(Duration played) {
    var level = 0;
    var left = played.isNegative ? 0 : played.inSeconds;
    while (left >= _cost(level)) {
      left -= _cost(level);
      level++;
    }
    final cost = _cost(level);
    return PlaytimeLevel._(level, left / cost, Duration(seconds: cost - left));
  }

  /// Seconds from [level] to the one after it.
  static int _cost(int level) =>
      60 *
      (level >= 31
          ? 9 * level - 158
          : level >= 16
          ? 5 * level - 38
          : 2 * level + 7);

  final int level;

  /// How far along the bar is, from 0 to 1.
  final double progress;
  final Duration toNext;
}
