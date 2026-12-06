import 'dart:convert';
import 'dart:io';

import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'util.dart';

final _timeZones = (() {
  tz_data.initializeTimeZones();
  return tz.timeZoneDatabase.locations;
})();

final assistantRoutineTimeZones = _timeZones.keys.toList()..sort();

class RoutineSettings {
  RoutineSettings.fromJson(Map<String, dynamic> json)
      : title = _text(json['title'], 'title', 100),
        prompt = _text(json['prompt'], 'prompt', 4000),
        hour = _number(json['hour'], 'hour', 0, 23),
        minute = _number(json['minute'], 'minute', 0, 59),
        weekday = json['weekday'] == null
            ? null
            : _number(json['weekday'], 'weekday', 1, 7),
        timeZone = _text(json['timeZone'], 'timeZone', 100),
        enabled = _boolean(json['enabled'], 'enabled'),
        searchQuery = json['searchQuery'] == null
            ? null
            : _text(json['searchQuery'], 'searchQuery', 200),
        searchPastDay =
            _boolean(json['searchPastDay'] ?? false, 'searchPastDay') {
    if (!_timeZones.containsKey(timeZone)) {
      throw const FormatException('Unknown time zone.');
    }
  }

  final String title;
  final String prompt;
  final int hour;
  final int minute;
  final int? weekday;
  final String timeZone;
  final bool enabled;
  final String? searchQuery;
  final bool searchPastDay;

  Map<String, dynamic> toJson() => {
        'title': title,
        'prompt': prompt,
        'hour': hour,
        'minute': minute,
        'weekday': weekday,
        'timeZone': timeZone,
        'enabled': enabled,
        'searchQuery': searchQuery,
        'searchPastDay': searchPastDay,
      };

  bool sameSchedule(RoutineSettings other) =>
      enabled == other.enabled &&
      hour == other.hour &&
      minute == other.minute &&
      weekday == other.weekday &&
      timeZone == other.timeZone;

  int? nextAfter(DateTime now) {
    if (!enabled) return null;
    final location = _timeZones[timeZone]!;
    final local = tz.TZDateTime.from(now, location);
    // Enumerate calendar dates. Adding 24 hours would move the wall-clock
    // appointment on the days when the clocks change.
    for (var offset = 0; offset <= 7; offset++) {
      final date = DateTime.utc(local.year, local.month, local.day + offset);
      if (weekday != null && date.weekday != weekday) continue;
      final next = tz.TZDateTime(
          location, date.year, date.month, date.day, hour, minute);
      if (next.isAfter(now)) return next.millisecondsSinceEpoch;
    }
    throw StateError('Could not resolve the next routine run.');
  }

  static String _text(Object? value, String name, int maximum) {
    if (value is String && value.length <= maximum && value.trim().isNotEmpty) {
      return value.trim();
    }
    throw FormatException('$name must contain 1–$maximum characters.');
  }

  static int _number(Object? value, String name, int minimum, int maximum) {
    if (value is int && value >= minimum && value <= maximum) return value;
    throw FormatException('$name must be between $minimum and $maximum.');
  }

  static bool _boolean(Object? value, String name) {
    if (value is bool) return value;
    throw FormatException('$name must be a boolean.');
  }
}

class AssistantRoutine {
  AssistantRoutine({
    required this.id,
    required this.userId,
    required this.settings,
    this.nextRunAtMs,
    this.runningAtMs,
    this.runs = const [],
  });

  factory AssistantRoutine._fromDisk(Map<String, dynamic> json) =>
      AssistantRoutine(
        id: json['id'] as String,
        userId: json['userId'] as String,
        settings: RoutineSettings.fromJson(json),
        nextRunAtMs: json['nextRunAtMs'] as int?,
        runningAtMs: json['runningAtMs'] as int?,
        runs: (json['runs'] as List).cast<Map<String, dynamic>>(),
      );

  final String id;
  final String userId;
  final RoutineSettings settings;
  final int? nextRunAtMs;
  final int? runningAtMs;
  final List<Map<String, dynamic>> runs;

  Map<String, dynamic> toJson() => {
        'id': id,
        ...settings.toJson(),
        'nextRunAtMs': nextRunAtMs,
        'runs': runs,
      };

  Map<String, dynamic> _toDisk() => {
        ...toJson(),
        'userId': userId,
        'runningAtMs': runningAtMs,
      };

  AssistantRoutine _finish(DateTime now, {String? text, String? error}) =>
      AssistantRoutine(
        id: id,
        userId: userId,
        settings: settings,
        nextRunAtMs: nextRunAtMs,
        runs: [
          {
            'scheduledAtMs': runningAtMs,
            'completedAtMs': now.millisecondsSinceEpoch,
            'text': text,
            'error': error,
          },
          ...runs.take(9),
        ],
      );
}

class AssistantRoutineStore {
  AssistantRoutineStore._(this._file, this._routines);

  final File _file;
  Map<String, AssistantRoutine> _routines;
  final _lock = AsyncLock();

  static const maxPerAccount = 10;

  static Future<AssistantRoutineStore> open(String dataDir) async {
    final file = File('$dataDir/assistant_routines.json');
    final saved = await file.exists()
        ? jsonDecode(await file.readAsString()) as List
        : const [];
    final routines = {
      for (final json in saved.cast<Map<String, dynamic>>())
        json['id'] as String: AssistantRoutine._fromDisk(json),
    };
    final store = AssistantRoutineStore._(file, routines);
    final now = DateTime.now();
    final interrupted = {
      for (final routine in routines.values)
        if (routine.runningAtMs != null)
          routine.id: routine._finish(now, error: 'interrupted'),
    };
    // A previous process may have reached the upstream before it stopped.
    // The following occurrence is already scheduled, so avoid a second call.
    if (interrupted.isNotEmpty) {
      await store._save({...routines, ...interrupted});
    }
    return store;
  }

  List<AssistantRoutine> forUser(String userId) =>
      _routines.values.where((routine) => routine.userId == userId).toList();

  Future<AssistantRoutine?> create(
          String userId, RoutineSettings settings, DateTime now) =>
      _lock.synchronized(() async {
        if (forUser(userId).length >= maxPerAccount) return null;
        final routine = AssistantRoutine(
          id: base64UrlEncode(randomBytes(18)),
          userId: userId,
          settings: settings,
          nextRunAtMs: settings.nextAfter(now),
        );
        await _save({..._routines, routine.id: routine});
        return routine;
      });

  Future<AssistantRoutine?> update(
          String userId, String id, RoutineSettings settings, DateTime now) =>
      _lock.synchronized(() async {
        final previous = _routines[id];
        if (previous == null || previous.userId != userId) return null;
        final routine = AssistantRoutine(
          id: id,
          userId: userId,
          settings: settings,
          nextRunAtMs: settings.sameSchedule(previous.settings)
              ? previous.nextRunAtMs
              : settings.nextAfter(now),
          runningAtMs: previous.runningAtMs,
          runs: previous.runs,
        );
        await _save({..._routines, id: routine});
        return routine;
      });

  Future<bool> delete(String userId, String id) => _lock.synchronized(() async {
        if (_routines[id]?.userId != userId) return false;
        await _save({..._routines}..remove(id));
        return true;
      });

  Future<void> deleteUser(String userId) => _lock.synchronized(() async {
        final remaining = {..._routines}
          ..removeWhere((_, routine) => routine.userId == userId);
        if (remaining.length != _routines.length) await _save(remaining);
      });

  Future<AssistantRoutine?> claimDue(
          DateTime now, bool Function(String userId) allowed) =>
      _lock.synchronized(() async {
        final nowMs = now.millisecondsSinceEpoch;
        final runningUsers = {
          for (final routine in _routines.values)
            if (routine.runningAtMs != null) routine.userId,
        };
        AssistantRoutine? candidate;
        for (final routine in _routines.values) {
          final due = routine.nextRunAtMs;
          if (due == null ||
              due > nowMs ||
              runningUsers.contains(routine.userId) ||
              !allowed(routine.userId)) {
            continue;
          }
          if (candidate == null || due < candidate.nextRunAtMs!) {
            candidate = routine;
          }
        }
        if (candidate == null) return null;
        final claimed = AssistantRoutine(
          id: candidate.id,
          userId: candidate.userId,
          settings: candidate.settings,
          nextRunAtMs: candidate.settings.nextAfter(now),
          runningAtMs: candidate.nextRunAtMs,
          runs: candidate.runs,
        );
        await _save({..._routines, claimed.id: claimed});
        return claimed;
      });

  Future<void> finish(
    AssistantRoutine claimed,
    DateTime now, {
    String? text,
    String? error,
  }) =>
      _lock.synchronized(() async {
        final current = _routines[claimed.id];
        if (current == null || current.runningAtMs != claimed.runningAtMs) {
          return;
        }
        await _save({
          ..._routines,
          current.id: current._finish(now, text: text, error: error),
        });
      });

  Future<void> _save(Map<String, AssistantRoutine> routines) async {
    await atomicWriteString(
      _file.path,
      jsonEncode([for (final routine in routines.values) routine._toDisk()]),
    );
    _routines = routines;
  }
}
