import 'dart:math' as math;

/// The kind of help an alert asks for. It decides the colour and the symbol
/// of the dot on the map.
enum AlertService { ambulance, fire, police, helicopter, water }

/// How fast the emergency services were asked to come.
enum AlertPriority { urgent, soon, low, unknown }

class AlertPlace {
  const AlertPlace(this.lat, this.lon, {required this.exact});

  final double lat;
  final double lon;

  /// Whether the street was found. Otherwise this is the middle of the town.
  final bool exact;
}

/// One P2000 alert as published by alarmeringen.nl.
class Alert112 {
  Alert112({
    required this.id,
    required this.service,
    required this.priority,
    required this.headline,
    required this.message,
    required this.town,
    required this.province,
    required this.time,
    required this.link,
    this.street,
    this.place,
    this.arrivedAt,
  });

  final String id;
  final AlertService service;
  final AlertPriority priority;
  final String headline;

  /// The pager text itself.
  final String message;
  final String? street;
  final String town;

  /// The province as it is written in the feed's links, e.g. `zuid-holland`.
  final String province;
  final DateTime time;
  final Uri link;

  AlertPlace? place;

  /// When this alert came in while the page was watching; null for alerts
  /// that were already there when it opened.
  DateTime? arrivedAt;

  String get location => street == null ? town : '$street, $town';

  /// Where the dot goes. Alerts that only name a town would all land on the
  /// same point, so those are spread a few hundred metres around it.
  (double, double)? get dot {
    final place = this.place;
    if (place == null) return null;
    if (place.exact) return (place.lat, place.lon);
    final hash = id.codeUnits.fold<int>(
      7,
      (value, unit) => (value * 31 + unit) & 0x3fffffff,
    );
    final angle = (hash % 360) * math.pi / 180;
    final km = 0.1 + (hash ~/ 360 % 100) / 100 * 0.4;
    return (
      place.lat + km / 111 * math.sin(angle),
      place.lon +
          km / (111 * math.cos(place.lat * math.pi / 180)) * math.cos(angle),
    );
  }
}
