import 'dart:math' as math;
import 'dart:ui';

const _synodicMonth = 29.530588853;

/// How far the moon is through its month: 0 is new, 0.5 is full.
double moonPhase(DateTime time) {
  final knownNewMoon = DateTime.utc(2000, 1, 6, 18, 14);
  final days = time.toUtc().difference(knownNewMoon).inMinutes / 1440;
  return (days / _synodicMonth) % 1;
}

/// The part of the moon that is lit, 0 to 1.
double moonLight(double phase) => (1 - math.cos(phase * 2 * math.pi)) / 2;

const _skies = <(double, Color, Color, Color)>[
  (0, Color(0xFF070B1C), Color(0xFF0E1733), Color(0xFF1B2748)),
  (5, Color(0xFF121A3A), Color(0xFF35386A), Color(0xFF7A5C7E)),
  (6.5, Color(0xFF3E5C96), Color(0xFFB98BA0), Color(0xFFF7B787)),
  (8.5, Color(0xFF4F93D6), Color(0xFF8DBFEA), Color(0xFFDCEBF5)),
  (13, Color(0xFF2F80D8), Color(0xFF6DB0EE), Color(0xFFBFE0F8)),
  (17, Color(0xFF4A86C8), Color(0xFF9DB6D4), Color(0xFFF2D7B0)),
  (19, Color(0xFF55618F), Color(0xFFA98C9B), Color(0xFFE2B98F)),
  (20.5, Color(0xFF2B3468), Color(0xFF7B567E), Color(0xFFE08A6A)),
  (22, Color(0xFF0C1229), Color(0xFF1A2347), Color(0xFF332F55)),
  (24, Color(0xFF070B1C), Color(0xFF0E1733), Color(0xFF1B2748)),
];

/// The colours of the sky from top to bottom at the time of day of [time].
List<Color> skyColors(DateTime time) {
  final hour = time.hour + time.minute / 60;
  for (var i = 1; i < _skies.length; i++) {
    final to = _skies[i];
    if (hour > to.$1) continue;
    final from = _skies[i - 1];
    final t = (hour - from.$1) / (to.$1 - from.$1);
    return [
      Color.lerp(from.$2, to.$2, t)!,
      Color.lerp(from.$3, to.$3, t)!,
      Color.lerp(from.$4, to.$4, t)!,
    ];
  }
  return [_skies.first.$2, _skies.first.$3, _skies.first.$4];
}

/// The six weeks a month calendar shows.
List<DateTime> calendarDays(DateTime month, {required bool mondayFirst}) {
  final first = DateTime(month.year, month.month);
  final lead = mondayFirst ? first.weekday - 1 : first.weekday % 7;
  return [
    for (var i = 0; i < 42; i++)
      DateTime(month.year, month.month, 1 - lead + i),
  ];
}
