import 'dart:convert';

import 'package:http/http.dart' as http;

import '../homescreen_live.dart';

class WeatherPlace {
  const WeatherPlace({
    required this.name,
    required this.region,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final String region;
  final double latitude;
  final double longitude;
}

/// Weather from Open-Meteo, which needs no key. It is only asked about a
/// place the user picked by hand, and gets nothing but that place.
class WeatherService {
  WeatherService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 12);

  Future<List<WeatherPlace>> search(String name, String language) async {
    final json = await _get(
      Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
        'name': name,
        'count': '6',
        'language': language,
      }),
    );
    return [
      for (final place in (json['results'] as List? ?? const []).cast<Map>())
        WeatherPlace(
          name: place['name'] as String? ?? name,
          region: [
            place['admin1'],
            place['country'],
          ].whereType<String>().join(', '),
          latitude: (place['latitude'] as num).toDouble(),
          longitude: (place['longitude'] as num).toDouble(),
        ),
    ];
  }

  /// [key] is a `HomeWidgetData.weatherKey`.
  Future<WeatherNow> current(String key) async {
    final [latitude, longitude] = key.split(',');
    final json = await _get(
      Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': latitude,
        'longitude': longitude,
        'current': 'temperature_2m,weather_code,is_day',
        'daily':
            'temperature_2m_max,temperature_2m_min,'
            'precipitation_probability_max',
        'timezone': 'auto',
        'forecast_days': '1',
      }),
    );
    final now = json['current'] as Map;
    final day = json['daily'] as Map;
    num first(String field) => (day[field] as List).first as num? ?? 0;
    return WeatherNow(
      temperature: (now['temperature_2m'] as num).toDouble(),
      code: (now['weather_code'] as num).toInt(),
      day: now['is_day'] == 1,
      high: first('temperature_2m_max').toDouble(),
      low: first('temperature_2m_min').toDouble(),
      rainChance: first('precipitation_probability_max').toInt(),
    );
  }

  Future<Map<String, dynamic>> _get(Uri uri) async {
    final response = await _client.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw http.ClientException('Status ${response.statusCode}', uri);
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  void dispose() => _client.close();
}

enum WeatherKind { clear, partly, cloudy, fog, drizzle, rain, snow, thunder }

/// What a WMO weather code comes down to.
WeatherKind weatherKind(int code) => switch (code) {
  0 => WeatherKind.clear,
  1 || 2 => WeatherKind.partly,
  3 => WeatherKind.cloudy,
  45 || 48 => WeatherKind.fog,
  >= 51 && <= 57 => WeatherKind.drizzle,
  >= 61 && <= 67 || >= 80 && <= 82 => WeatherKind.rain,
  >= 71 && <= 77 || 85 || 86 => WeatherKind.snow,
  >= 95 => WeatherKind.thunder,
  _ => WeatherKind.cloudy,
};
