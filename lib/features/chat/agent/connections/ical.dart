import 'dart:math' as math;

import '../../../plugins/installed/calendar/calendar_repository.dart';

/// What an iCalendar file holds between two moments.
class ICalResult {
  const ICalResult({required this.name, required this.events});

  /// The calendar's own name (`X-WR-CALNAME`), when it gives one.
  final String? name;

  /// One event per occurrence, so none of them repeat.
  final List<EventRecord> events;
}

/// Reads the iCalendar [source] (RFC 5545) that Google, Outlook and others
/// publish. Repeats are worked out in the event's own time zone, taken from
/// the file's `VTIMEZONE`, and end up in this device's time.
///
/// Throws a [FormatException] when [source] isn't a calendar at all. A single
/// event that can't be read is left out.
ICalResult readICal(
  String source, {
  required DateTime from,
  required DateTime to,
  int color = 0xFF4285F4,
}) {
  final root = _Component.parse(source);
  final zones = {
    for (final zone in root.children.where((c) => c.name == 'VTIMEZONE'))
      ?zone.text('TZID'): _Zone(zone),
  };
  final events = root.children.where((c) => c.name == 'VEVENT').toList();

  // An occurrence that was moved or changed is an event of its own, naming
  // the start it replaces.
  final replaced = <String, Set<DateTime>>{};
  for (final event in events) {
    final id = event.property('RECURRENCE-ID');
    if (id == null) continue;
    try {
      (replaced[event.text('UID') ?? ''] ??= {}).add(_Time.of(id, zones).wall);
    } on FormatException {
      continue;
    }
  }

  final found = <EventRecord>[];
  for (final event in events) {
    if (event.text('STATUS')?.toUpperCase() == 'CANCELLED') continue;
    try {
      _read(event, zones, replaced, from, to, color, found);
    } on FormatException {
      continue;
    }
  }
  found.sort((a, b) => a.start.compareTo(b.start));
  return ICalResult(name: root.text('X-WR-CALNAME'), events: found);
}

void _read(
  _Component event,
  Map<String, _Zone> zones,
  Map<String, Set<DateTime>> replaced,
  DateTime from,
  DateTime to,
  int color,
  List<EventRecord> found,
) {
  final startProperty = event.property('DTSTART');
  if (startProperty == null) return;
  final start = _Time.of(startProperty, zones);
  final endProperty = event.property('DTEND');
  final length = endProperty != null
      ? _Time.of(endProperty, zones).wall.difference(start.wall)
      : _duration(event.text('DURATION')) ??
            (start.allDay ? const Duration(days: 1) : Duration.zero);

  final uid = event.text('UID') ?? '';
  final skipped = <DateTime>{
    if (event.property('RECURRENCE-ID') == null) ...?replaced[uid],
    for (final property in event.properties('EXDATE'))
      for (final value in property.value.split(','))
        _Time.of(property.withValue(value), zones).wall,
  };
  final rule = event.text('RRULE');
  // A day of slack on either side covers any time zone difference.
  final last = to.add(const Duration(days: 1));
  final walls = <DateTime>{
    if (rule == null)
      start.wall
    else
      ..._Rule(rule, start, zones).starts(
        until: DateTime.utc(last.year, last.month, last.day, 23, 59),
        from: DateTime.utc(
          from.year,
          from.month,
          from.day,
        ).subtract(length + const Duration(days: 1)),
      ),
    for (final property in event.properties('RDATE'))
      if (property.parameters['VALUE'] != 'PERIOD')
        for (final value in property.value.split(','))
          _Time.of(property.withValue(value), zones).wall,
  }..removeAll(skipped);

  final title = event.text('SUMMARY')?.trim() ?? '';
  for (final wall in walls) {
    final DateTime begins;
    final DateTime ends;
    if (start.allDay) {
      begins = DateTime(wall.year, wall.month, wall.day);
      // The file names the day after the last one; luma the last one.
      final days = math.max(1, (length.inHours / 24).round());
      ends = DateTime(wall.year, wall.month, wall.day + days - 1, 23, 59);
    } else {
      begins = start.at(wall);
      ends = start.at(wall.add(length));
    }
    if (!ends.isAfter(from) && !begins.isAfter(from)) continue;
    if (!begins.isBefore(to)) continue;
    found.add(
      EventRecord(
        id: Object.hash(uid, begins),
        title: title,
        description: _orNull(event.text('DESCRIPTION')),
        location: _orNull(event.text('LOCATION')),
        start: begins,
        end: ends,
        allDay: start.allDay,
        color: color,
        recurrence: Recurrence.none,
        recurrenceEnd: null,
        reminderMinutes: null,
        createdAt: begins,
      ),
    );
  }
}

String? _orNull(String? text) =>
    text == null || text.trim().isEmpty ? null : text.trim();

Duration? _duration(String? value) {
  final match = RegExp(
    r'^P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
  ).firstMatch(value ?? '');
  if (match == null) return null;
  int part(int group) => int.parse(match.group(group) ?? '0');
  return Duration(
    days: part(1) * 7 + part(2),
    hours: part(3),
    minutes: part(4),
    seconds: part(5),
  );
}

class _Property {
  const _Property(this.name, this.parameters, this.value);

  final String name;
  final Map<String, String> parameters;
  final String value;

  _Property withValue(String value) => _Property(name, parameters, value);

  String get text => value.replaceAllMapped(
    RegExp(r'\\([\\;,nN])'),
    (m) => m[1]!.toLowerCase() == 'n' ? '\n' : m[1]!,
  );
}

class _Component {
  _Component(this.name);

  final String name;
  final children = <_Component>[];
  final _properties = <_Property>[];

  _Property? property(String name) =>
      _properties.where((p) => p.name == name).firstOrNull;
  Iterable<_Property> properties(String name) =>
      _properties.where((p) => p.name == name);
  String? text(String name) => property(name)?.text;

  static final _line = RegExp(
    r'^([A-Za-z0-9-]+)((?:;[A-Za-z0-9-]+=(?:"[^"]*"|[^":;]*))*):(.*)$',
    dotAll: true,
  );
  static final _parameter = RegExp(r';([A-Za-z0-9-]+)=("[^"]*"|[^":;]*)');

  static _Component parse(String source) {
    final lines = source
        .replaceFirst('﻿', '')
        .replaceAll(RegExp(r'\r\n?'), '\n')
        .replaceAll(RegExp(r'\n[ \t]'), '')
        .split('\n');
    final open = <_Component>[];
    for (final line in lines) {
      final match = _line.firstMatch(line);
      if (match == null) continue;
      final name = match.group(1)!.toUpperCase();
      final value = match.group(3)!;
      if (name == 'BEGIN') {
        final child = _Component(value.trim().toUpperCase());
        if (open.isNotEmpty) open.last.children.add(child);
        open.add(child);
      } else if (name == 'END') {
        if (open.length == 1 && open.single.name == 'VCALENDAR') {
          return open.single;
        }
        if (open.isNotEmpty) open.removeLast();
      } else if (open.isNotEmpty) {
        open.last._properties.add(
          _Property(name, {
            for (final p in _parameter.allMatches(match.group(2)!))
              p.group(1)!.toUpperCase(): p.group(2)!.replaceAll('"', ''),
          }, value),
        );
      }
    }
    throw const FormatException('Not a calendar file.');
  }
}

/// A moment as the file writes it: what the clock on the wall says, kept in
/// a UTC [DateTime] so arithmetic never trips over this device's clock
/// changes, plus the zone that clock is in.
class _Time {
  const _Time(this.wall, {this.allDay = false, this.utc = false, this.zone});

  factory _Time.of(_Property property, Map<String, _Zone> zones) {
    final match = RegExp(
      r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z?))?$',
    ).firstMatch(property.value.trim());
    if (match == null) throw const FormatException('Not a date.');
    int part(int group) => int.parse(match.group(group) ?? '0');
    return _Time(
      DateTime.utc(part(1), part(2), part(3), part(4), part(5), part(6)),
      allDay: match.group(4) == null,
      utc: match.group(7) == 'Z',
      zone: zones[property.parameters['TZID']],
    );
  }

  final DateTime wall;
  final bool allDay;
  final bool utc;
  final _Zone? zone;

  /// [wall] in this time's zone, as a moment on this device. Without a known
  /// zone the clock is taken to be this device's own.
  DateTime at(DateTime wall) {
    if (utc) return wall.toLocal();
    final zone = this.zone;
    if (zone != null) return wall.subtract(zone.offsetAt(wall)).toLocal();
    return DateTime(
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
      wall.second,
    );
  }
}

/// A `VTIMEZONE`: when its clock changes, and to what.
class _Zone {
  _Zone(_Component zone)
    : _changes = [
        for (final part in zone.children)
          if (part.property('DTSTART') case final start?)
            (
              start: _Time.of(start, const {}).wall,
              offset: _offset(part.text('TZOFFSETTO')),
              rule: part.text('RRULE'),
              dates: [
                for (final p in part.properties('RDATE'))
                  for (final value in p.value.split(','))
                    _Time.of(p.withValue(value), const {}).wall,
              ],
            ),
      ];

  final List<
    ({DateTime start, Duration offset, String? rule, List<DateTime> dates})
  >
  _changes;
  final _years = <int, List<(DateTime, Duration)>>{};

  static Duration _offset(String? value) {
    final match = RegExp(
      r'^([+-])(\d{2})(\d{2})(\d{2})?$',
    ).firstMatch(value ?? '');
    if (match == null) return Duration.zero;
    final size = Duration(
      hours: int.parse(match.group(2)!),
      minutes: int.parse(match.group(3)!),
      seconds: int.parse(match.group(4) ?? '0'),
    );
    return match.group(1) == '-' ? -size : size;
  }

  Duration offsetAt(DateTime wall) {
    final changes = _years[wall.year] ??= _upTo(wall.year);
    var offset = changes.firstOrNull?.$2 ?? Duration.zero;
    for (final (at, to) in changes) {
      if (at.isAfter(wall)) break;
      offset = to;
    }
    return offset;
  }

  /// The clock changes that matter in [year], in order.
  List<(DateTime, Duration)> _upTo(int year) {
    final end = DateTime.utc(year, 12, 31, 23, 59);
    return [
      for (final change in _changes) ...[
        (change.start, change.offset),
        for (final date in change.dates) (date, change.offset),
        if (change.rule case final rule?)
          for (final at in _Rule(
            rule,
            _Time(change.start),
            const {},
          ).starts(until: end, from: DateTime.utc(year - 1)))
            (at, change.offset),
      ],
    ]..sort((a, b) => a.$1.compareTo(b.$1));
  }
}

/// A repeat rule (`RRULE`).
class _Rule {
  _Rule(String rule, this.start, Map<String, _Zone> zones)
    : _parts = {
        for (final part in rule.split(';'))
          if (part.contains('='))
            part.substring(0, part.indexOf('=')).trim().toUpperCase(): part
                .substring(part.indexOf('=') + 1)
                .trim()
                .toUpperCase(),
      } {
    if (_parts['UNTIL'] case final value?) {
      final until = _Time.of(_Property('UNTIL', const {}, value), zones);
      // UNTIL is written in UTC; compare it on the event's own clock.
      _until = until.allDay
          ? until.wall.add(const Duration(hours: 23, minutes: 59, seconds: 59))
          : until.utc && start.zone != null
          ? until.wall.add(start.zone!.offsetAt(until.wall))
          : until.utc && !start.utc && !start.allDay
          ? until.wall.add(until.wall.toLocal().timeZoneOffset)
          : until.wall;
    }
  }

  static const _maxPeriods = 40000;
  static const _weekdays = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  final _Time start;
  final Map<String, String> _parts;
  DateTime? _until;

  late final int _interval = math.max(
    1,
    int.tryParse(_parts['INTERVAL'] ?? '') ?? 1,
  );
  late final int? _count = int.tryParse(_parts['COUNT'] ?? '');
  late final List<int> _months = _numbers('BYMONTH');
  late final List<int> _monthDays = _numbers('BYMONTHDAY');
  late final List<int> _positions = _numbers('BYSETPOS');

  /// Weekdays with which one of the month or year is meant, 0 for all.
  late final List<({int which, int weekday})> _days = [
    for (final part in (_parts['BYDAY'] ?? '').split(','))
      if (RegExp(r'^([+-]?\d+)?([A-Z]{2})$').firstMatch(part.trim())
          case final match? when _weekdays.contains(match.group(2)))
        (
          which: int.parse(match.group(1) ?? '0'),
          weekday: _weekdays.indexOf(match.group(2)!) + 1,
        ),
  ];

  List<int> _numbers(String key) => [
    for (final part in (_parts[key] ?? '').split(','))
      ?int.tryParse(part.trim()),
  ];

  /// The starts in [from]–[until], on the event's own clock.
  Iterable<DateTime> starts({
    required DateTime from,
    required DateTime until,
  }) sync* {
    final first = start.wall;
    final last = _until != null && _until!.isBefore(until) ? _until! : until;
    var counted = 0;
    for (var i = 0; i < _maxPeriods; i++) {
      final (begins, days) = _period(i * _interval);
      if (begins.isAfter(last)) return;
      for (final day in days) {
        final at = DateTime.utc(
          day.year,
          day.month,
          day.day,
          first.hour,
          first.minute,
          first.second,
        );
        if (at.isBefore(first)) continue;
        if (at.isAfter(last)) return;
        if (_count != null && ++counted > _count) return;
        if (!at.isBefore(from)) yield at;
      }
    }
  }

  /// The days the rule picks in the period [step] days, weeks, months or
  /// years after the first, in order, and where that period begins.
  (DateTime, List<DateTime>) _period(int step) {
    final first = start.wall;
    switch (_parts['FREQ']) {
      case 'DAILY':
        final day = DateTime.utc(first.year, first.month, first.day + step);
        return (
          day,
          [
            if (_inMonths(day) &&
                _inMonthDays(day) &&
                (_days.isEmpty || _days.any((d) => d.weekday == day.weekday)))
              day,
          ],
        );
      case 'WEEKLY':
        final weekStart =
            _weekdays.indexOf(_parts['WKST'] ?? 'MO').clamp(0, 6) + 1;
        final back = (first.weekday - weekStart) % 7;
        final monday = DateTime.utc(
          first.year,
          first.month,
          first.day - back + step * 7,
        );
        final wanted = _days.isEmpty
            ? {first.weekday}
            : {for (final d in _days) d.weekday};
        return (
          monday,
          [
            for (var i = 0; i < 7; i++)
              if (DateTime.utc(monday.year, monday.month, monday.day + i)
                  case final day
                  when wanted.contains(day.weekday) && _inMonths(day))
                day,
          ],
        );
      case 'MONTHLY':
        final month = DateTime.utc(first.year, first.month + step);
        return (month, _inMonths(month) ? _pick(_monthly(month)) : const []);
      case 'YEARLY':
        final year = first.year + step;
        return (DateTime.utc(year), _pick(_yearly(year)));
      default:
        throw const FormatException('Unsupported repeat.');
    }
  }

  List<DateTime> _monthly(DateTime month) {
    final length = DateTime.utc(month.year, month.month + 1, 0).day;
    final all = [
      for (var day = 1; day <= length; day++)
        DateTime.utc(month.year, month.month, day),
    ];
    if (_days.isNotEmpty) {
      return _byWeekday(all).where(_inMonthDays).toList();
    }
    if (_monthDays.isNotEmpty) return all.where(_inMonthDays).toList();
    return [
      if (start.wall.day <= length)
        DateTime.utc(month.year, month.month, start.wall.day),
    ];
  }

  List<DateTime> _yearly(int year) {
    if (_months.isEmpty && _days.isNotEmpty && _monthDays.isEmpty) {
      final length = DateTime.utc(year + 1).difference(DateTime.utc(year));
      return _byWeekday([
        for (var day = 1; day <= length.inDays; day++)
          DateTime.utc(year, 1, day),
      ]);
    }
    final months = _months.isEmpty ? [start.wall.month] : _months;
    return [for (final month in months) ..._monthly(DateTime.utc(year, month))]
      ..sort();
  }

  /// The weekdays of BYDAY among [days], a whole month or year.
  List<DateTime> _byWeekday(List<DateTime> days) {
    final picked = <DateTime>{};
    for (final wanted in _days) {
      final matching = [
        for (final day in days)
          if (day.weekday == wanted.weekday) day,
      ];
      if (wanted.which == 0) {
        picked.addAll(matching);
      } else {
        final index = wanted.which > 0
            ? wanted.which - 1
            : matching.length + wanted.which;
        if (index >= 0 && index < matching.length) picked.add(matching[index]);
      }
    }
    return picked.toList()..sort();
  }

  List<DateTime> _pick(List<DateTime> days) {
    if (_positions.isEmpty) return days;
    final picked = {
      for (final position in _positions)
        if (position > 0 ? position - 1 : days.length + position
            case final index when index >= 0 && index < days.length)
          days[index],
    };
    return picked.toList()..sort();
  }

  bool _inMonths(DateTime day) =>
      _months.isEmpty || _months.contains(day.month);

  bool _inMonthDays(DateTime day) {
    if (_monthDays.isEmpty) return true;
    final length = DateTime.utc(day.year, day.month + 1, 0).day;
    return _monthDays.any((d) => (d > 0 ? d : length + d + 1) == day.day);
  }
}
