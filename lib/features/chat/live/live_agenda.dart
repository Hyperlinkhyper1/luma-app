import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../plugins/installed/calendar/calendar_repository.dart';
import '../../plugins/installed/calendar/recurrence.dart';

/// Today's calendar as the live assistant shows it: arcs on the moon's day
/// ring, rows in the sidebar, and one line under the greeting.
class LiveAgenda {
  const LiveAgenda(this.now, this.today);

  factory LiveAgenda.of(List<EventRecord> events, DateTime now) => LiveAgenda(
    now,
    expandOccurrences(
      events,
      DateTime(now.year, now.month, now.day),
      DateTime(now.year, now.month, now.day + 1),
    ),
  );

  final DateTime now;
  final List<EventOccurrence> today;

  /// What is still to start today, soonest first. All-day events have no
  /// start worth announcing, so they only show in the sidebar.
  List<EventOccurrence> get ahead => [
    for (final e in today)
      if (!e.allDay && e.start.isAfter(now)) e,
  ];

  String briefing(BuildContext context) {
    final t = L.of(context);
    final ahead = this.ahead;
    if (ahead.isNotEmpty) {
      final next = ahead.first;
      final time = timeOf(context, next.start);
      return ahead.length == 1
          ? t.liveBriefingNext(next.title, time)
          : t.liveBriefingNextMore(next.title, time, ahead.length - 1);
    }
    return today.isEmpty ? t.liveBriefingEmpty : t.liveBriefingDone;
  }

  static String timeOf(BuildContext context, DateTime time) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(time),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
}
