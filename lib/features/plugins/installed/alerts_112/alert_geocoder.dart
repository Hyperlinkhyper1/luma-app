import 'dart:convert';

import 'package:http/http.dart' as http;

import 'alert_112.dart';
import 'alert_feed_parser.dart';

/// Looks up where an alert is with PDOK's Locatieserver, the Dutch
/// government's free address search. Only the street and town go out.
class AlertGeocoder {
  AlertGeocoder(this._client);

  final http.Client _client;

  static final _endpoint = Uri.https(
    'api.pdok.nl',
    '/bzk/locatieserver/search/v3_1/free',
  );

  /// Names the feed uses that differ from the official ones.
  static const _officialNames = {
    'den-haag': "'s-Gravenhage",
    'den-bosch': "'s-Hertogenbosch",
    'friesland': 'Fryslân',
  };

  static String _key(String name) {
    final slug = placeSlug(name.replaceAll(RegExp(r'\(.*?\)'), ''));
    return placeSlug(_officialNames[slug] ?? slug).replaceAll('-', '');
  }

  /// Returns null when PDOK doesn't know the place, and throws when it can't
  /// be reached, so the caller knows which of the two to try again.
  Future<AlertPlace?> locate(Alert112 alert) async {
    final town = _officialNames[placeSlug(alert.town)] ?? alert.town;
    final street = alert.street;
    if (street != null) {
      final wanted = _key(street.split(' ').last);
      for (final doc in await _search('$street, $town', 'weg')) {
        final name = _key('${doc['straatnaam'] ?? ''}');
        if (!_inTown(doc, alert) || !name.contains(wanted)) continue;
        final place = _place(doc, exact: true);
        if (place != null) return place;
      }
    }
    for (final doc in await _search(town, 'woonplaats')) {
      if (!_inTown(doc, alert)) continue;
      final place = _place(doc, exact: false);
      if (place != null) return place;
    }
    return null;
  }

  bool _inTown(Map<String, dynamic> doc, Alert112 alert) =>
      _key('${doc['woonplaatsnaam'] ?? ''}') == _key(alert.town) &&
      _key('${doc['provincienaam'] ?? ''}') == _key(alert.province);

  Future<List<Map<String, dynamic>>> _search(String query, String type) async {
    final response = await _client
        .get(
          _endpoint.replace(
            queryParameters: {
              'q': query,
              'fq': 'type:$type',
              'fl': 'straatnaam woonplaatsnaam provincienaam centroide_ll',
              'rows': '10',
            },
          ),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw http.ClientException('PDOK answered ${response.statusCode}');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    final docs = (body['response'] as Map?)?['docs'] as List? ?? const [];
    return [for (final doc in docs) (doc as Map).cast<String, dynamic>()];
  }

  static AlertPlace? _place(Map<String, dynamic> doc, {required bool exact}) {
    final match = RegExp(
      r'^POINT\((-?[\d.]+) (-?[\d.]+)\)$',
    ).firstMatch('${doc['centroide_ll'] ?? ''}');
    final lon = double.tryParse(match?.group(1) ?? '');
    final lat = double.tryParse(match?.group(2) ?? '');
    if (lat == null || lon == null) return null;
    return AlertPlace(lat, lon, exact: exact);
  }
}
