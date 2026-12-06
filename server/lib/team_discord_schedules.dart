part of 'team_discord.dart';

/// The bot's scheduled messages: a lead writes a message, picks a channel,
/// the days and a time, and the bot posts it then, every week. Handy for
/// "playtest tonight at 8" or a weekly changelog reminder.
///
/// The time is the lead's own clock time: the app sends its UTC offset
/// with each schedule, so the server's time zone never matters.

const kDiscordMaxSchedules = 20;

/// How late a schedule may still post. Past this (the server was down at
/// the time, say), that week's post is skipped rather than sent late.
const kDiscordScheduleGrace = Duration(minutes: 15);

/// How often the bot looks for schedules that are due.
const kDiscordScheduleEvery = Duration(seconds: 30);

class DiscordSchedule {
  DiscordSchedule({
    required this.id,
    required this.channelId,
    this.channelName = '',
    required this.message,
    required this.days,
    required this.minuteOfDay,
    this.utcOffsetMinutes = 0,
    this.enabled = true,
  });

  final String id;
  final String channelId;
  final String channelName;
  final String message;

  /// ISO weekdays, Monday 1 to Sunday 7.
  final List<int> days;

  /// The time of day, in minutes after midnight on the lead's clock.
  final int minuteOfDay;

  /// The lead's clock: minutes ahead of UTC.
  final int utcOffsetMinutes;
  final bool enabled;

  /// The latest moment, at or before [now], this schedule falls on, in
  /// milliseconds since the epoch.
  int? lastOccurrence(DateTime now) {
    if (days.isEmpty) return null;
    final local = now.toUtc().add(Duration(minutes: utcOffsetMinutes));
    for (var back = 0; back <= 7; back++) {
      final day = DateTime.utc(local.year, local.month, local.day - back);
      if (!days.contains(day.weekday)) continue;
      final at = day.add(Duration(minutes: minuteOfDay));
      if (at.isAfter(local)) continue;
      return at
          .subtract(Duration(minutes: utcOffsetMinutes))
          .millisecondsSinceEpoch;
    }
    return null;
  }

  /// The occurrence to post for at [now], or null: not yet, already
  /// posted (at or after [lastSentMs]) or too long ago.
  int? due(DateTime now, int lastSentMs) {
    final at = lastOccurrence(now);
    if (at == null || at <= lastSentMs) return null;
    if (now.millisecondsSinceEpoch - at >
        kDiscordScheduleGrace.inMilliseconds) {
      return null;
    }
    return at;
  }

  /// Whether [other] posts at the same moments as this.
  bool sameTiming(DiscordSchedule other) =>
      other.minuteOfDay == minuteOfDay &&
      other.utcOffsetMinutes == utcOffsetMinutes &&
      other.days.length == days.length &&
      other.days.every(days.contains);

  Map<String, dynamic> toJson() => {
        'id': id,
        'channelId': channelId,
        'channelName': channelName,
        'message': message,
        'days': days,
        'minuteOfDay': minuteOfDay,
        'utcOffsetMinutes': utcOffsetMinutes,
        'enabled': enabled,
      };

  static DiscordSchedule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final channelId = raw['channelId'];
    final message = raw['message'];
    final rawDays = raw['days'];
    final minute = raw['minuteOfDay'];
    final offset = raw['utcOffsetMinutes'] ?? 0;
    if (channelId is! String ||
        !_snowflake.hasMatch(channelId) ||
        message is! String ||
        message.trim().isEmpty ||
        message.trim().length > kDiscordMaxReplyChars ||
        rawDays is! List ||
        minute is! int ||
        minute < 0 ||
        minute >= 24 * 60 ||
        offset is! int ||
        offset < -14 * 60 ||
        offset > 14 * 60) {
      return null;
    }
    final days = <int>[];
    for (final d in rawDays) {
      if (d is! int || d < 1 || d > 7) return null;
      if (!days.contains(d)) days.add(d);
    }
    if (days.isEmpty) return null;
    days.sort();
    return DiscordSchedule(
      id: _cleanId(raw['id']) ?? _newRuleId(),
      channelId: channelId,
      channelName: _cleanLabel(raw['channelName']),
      message: message.trim(),
      days: days,
      minuteOfDay: minute,
      utcOffsetMinutes: offset,
      enabled: raw['enabled'] != false,
    );
  }
}

extension DiscordSchedules on TeamDiscordBot {
  /// Posts every schedule that is due at [now]. A timer calls this every
  /// [kDiscordScheduleEvery] once the bot is started; tests call it with
  /// their own clock.
  Future<void> runSchedules({DateTime? now}) =>
      meter.run(() => _runSchedules(now ?? DateTime.now()));

  Future<void> _runSchedules(DateTime now) async {
    final token = _token;
    if (token == null || !enabled || !scheduleOn) return;
    final due = <DiscordSchedule>[];
    await _lock.synchronized(() async {
      for (final s in schedules) {
        if (!s.enabled) continue;
        final at = s.due(now, _scheduleSent[s.id] ?? 0);
        if (at == null) continue;
        _scheduleSent[s.id] = at;
        due.add(s);
      }
      if (due.isNotEmpty) await _save();
    });
    for (final s in due) {
      final channel = _textChannels[s.channelId];
      final where = (
        guild: channel == null ? '' : guildName(channel.guildId),
        channel: channel?.name ?? s.channelName,
      );
      try {
        final sent = await rest(
            token, 'POST', '/channels/${s.channelId}/messages',
            body: {
              'content': s.message,
              'allowed_mentions': {'parse': <String>[]},
            });
        if (!sent.ok) {
          _note(DiscordLogEntry(
              'error', 'Could not post a scheduled message: ${sent.describe()}',
              guild: where.guild, channel: where.channel));
          continue;
        }
        final preview = s.message.length > 80
            ? '${s.message.substring(0, 79)}…'
            : s.message;
        _note(DiscordLogEntry('schedule', preview,
            guild: where.guild, channel: where.channel));
      } catch (e) {
        _note(DiscordLogEntry('error', 'Could not post a scheduled message: $e',
            guild: where.guild, channel: where.channel));
      }
    }
  }
}
