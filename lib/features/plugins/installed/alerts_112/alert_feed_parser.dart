import 'package:xml/xml.dart';

import 'alert_112.dart';

/// Reads one of alarmeringen.nl's RSS feeds, newest alert first.
///
/// Alerts without a town are left out: they are pager chatter such as "spoed
/// ambu" or test calls, and there is nowhere to put them on the map.
List<Alert112> parseAlertFeed(String body, AlertService feed) {
  final alerts = <Alert112>[];
  for (final item in XmlDocument.parse(body).findAllElements('item')) {
    final alert = _parseItem(item, feed);
    if (alert != null) alerts.add(alert);
  }
  return alerts;
}

Alert112? _parseItem(XmlElement item, AlertService feed) {
  String text(String name) => item.getElement(name)?.innerText.trim() ?? '';

  final message = text('title');
  final headline = text('description');
  final time = parseFeedDate(text('pubDate'));
  final link = Uri.tryParse(text('link'));
  if (message.isEmpty || headline.isEmpty || time == null || link == null) {
    return null;
  }
  if (link.host != 'alarmeringen.nl' && link.host != 'www.alarmeringen.nl') {
    return null;
  }

  final path = link.pathSegments.where((s) => s.isNotEmpty).toList();
  final number = path.indexWhere((s) => RegExp(r'^\d+$').hasMatch(s));
  final area = number < 0 ? path : path.sublist(0, number);
  if (area.length < 2 || area.first == 'messages') return null;

  final (street, town) = splitLocation(
    headline,
    // Towns that share their name carry a province, as in `hengelo-ov`.
    area.last.replaceFirst(RegExp(r'-(dr|fr|gld|gr|lb|nb|nh|ov|ut|zh|zld)$'), ''),
  );
  final service = serviceFor(feed, message, headline);
  final guid = text('guid');
  return Alert112(
    // Several units sent to one incident are separate items with the same
    // incident number; they are one dot.
    id: number >= 0
        ? '${service.name}:${path[number]}'
        : guid.isEmpty
        ? '${service.name}:$message:${time.toIso8601String()}'
        : guid,
    service: service,
    priority: priorityOf(message),
    headline: headline,
    message: message,
    street: street,
    town: town,
    province: area.first,
    time: time,
    link: Uri.https('alarmeringen.nl', link.path),
  );
}

AlertService serviceFor(AlertService feed, String message, String headline) {
  final text = '$message $headline'.toLowerCase();
  if (RegExp(r'\b(lifeliner\s?\d?|mmt\s?\d?|traumaheli\w*)\b').hasMatch(text)) {
    return AlertService.helicopter;
  }
  if (RegExp(
    r'\b(te water|waterongeval|waterongeluk|watersp|schip|vaartuig|knrm|drenkeling)\b',
  ).hasMatch(text)) {
    return AlertService.water;
  }
  return feed;
}

AlertPriority priorityOf(String message) {
  final text = message.toLowerCase();
  final match =
      RegExp(r'^([ab])\s?([0-3])\b').firstMatch(text) ??
      RegExp(r'^()p\s?([1-5])\b').firstMatch(text) ??
      RegExp(r'\b()prio\s?([1-5])\b').firstMatch(text) ??
      RegExp(r'^()([1-5])\s').firstMatch(text);
  if (match == null) return AlertPriority.unknown;
  if (match.group(1) == 'b') return AlertPriority.low;
  return switch (match.group(2)) {
    '0' || '1' => AlertPriority.urgent,
    '2' => AlertPriority.soon,
    _ => AlertPriority.low,
  };
}

/// Takes the street and the town out of a headline such as "Ambulance met
/// spoed naar Laan van Meerdervoort in Den Haag". The link always carries the
/// town as a slug, which is what makes the split reliable.
(String?, String) splitLocation(String headline, String townSlug) {
  final words = headline.split(RegExp(r'\s+'));
  for (var start = words.length - 1; start > 0; start--) {
    for (var end = start + 1; end <= words.length; end++) {
      final town = words.sublist(start, end).join(' ');
      if (placeSlug(town) != townSlug) continue;
      final before = words.sublist(0, start).join(' ');
      final street = RegExp(
        r'\s(?:naar|op)\s(.+)\sin$',
      ).firstMatch(before)?.group(1);
      return (street, town);
    }
  }
  final town = townSlug
      .split('-')
      .where((word) => word.isNotEmpty)
      .map((word) => word[0].toUpperCase() + word.substring(1))
      .join(' ');
  return (null, town);
}

const _plainLetters = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ç': 'c', 'è': 'e', 'é': 'e', //
  'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'ú': 'u', 'û': 'u',
  'ü': 'u', 'ÿ': 'y',
};

String placeSlug(String name) => name
    .toLowerCase()
    .split('')
    .map((letter) => _plainLetters[letter] ?? letter)
    .join()
    .replaceAll(RegExp("['’.]"), '')
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

const _months = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

/// Parses an RSS date, e.g. `Fri, 18 Dec 2026 14:48:11 +0000`.
DateTime? parseFeedDate(String value) {
  final match = RegExp(
    r'(\d{1,2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) ([+-])(\d{2})(\d{2})',
  ).firstMatch(value);
  if (match == null) return null;
  final month = _months.indexOf(match.group(2)!.toLowerCase()) + 1;
  if (month == 0) return null;
  int part(int group) => int.parse(match.group(group)!);
  final offset = Duration(hours: part(8), minutes: part(9));
  final local = DateTime.utc(
    part(3),
    month,
    part(1),
    part(4),
    part(5),
    part(6),
  );
  return match.group(7) == '-' ? local.add(offset) : local.subtract(offset);
}
