import 'dart:convert';

import 'package:http/http.dart' as http;

import 'lightning_models.dart';

/// Fetches place search results and local convective thunderstorm potential
/// from Open-Meteo (no API key required; never touches a luma server).
class StormWeatherService {
  StormWeatherService({http.Client? client, DateTime Function()? now})
    : _client = client ?? http.Client(),
      _now = now ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _now;
  static const _timeout = Duration(seconds: 12);

  Future<List<PlaceSearchResult>> searchPlaces(
    String query, {
    String language = 'en',
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final json = await _getJson(
      Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
        'name': trimmed,
        'count': '8',
        'language': language,
      }),
    );
    final raw = json['results'] as List? ?? const [];
    return [
      for (final item in raw.whereType<Map>())
        PlaceSearchResult(
          name: item['name'] as String? ?? trimmed,
          region: [
            item['admin1'],
            item['country'],
          ].whereType<String>().where((s) => s.isNotEmpty).join(', '),
          latitude: (item['latitude'] as num).toDouble(),
          longitude: (item['longitude'] as num).toDouble(),
        ),
    ];
  }

  Future<StormConditions> fetchConditions(
    double latitude,
    double longitude,
  ) async {
    final json = await _getJson(
      Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': latitude.toStringAsFixed(4),
        'longitude': longitude.toStringAsFixed(4),
        'current':
            'temperature_2m,weather_code,cape,wind_gusts_10m,precipitation',
        'hourly': 'cape,weather_code,precipitation_probability',
        'forecast_hours': '12',
        'timezone': 'auto',
      }),
    );

    final current = (json['current'] as Map?) ?? const {};
    final hourlyMap = (json['hourly'] as Map?) ?? const {};
    final times = (hourlyMap['time'] as List?) ?? const [];
    final capes = (hourlyMap['cape'] as List?) ?? const [];
    final codes = (hourlyMap['weather_code'] as List?) ?? const [];
    final probs = (hourlyMap['precipitation_probability'] as List?) ?? const [];

    final hourly = <HourlyStormRisk>[];
    for (var i = 0; i < times.length && i < 12; i++) {
      final parsedTime = DateTime.tryParse('${times[i]}');
      if (parsedTime == null) continue;
      hourly.add(
        HourlyStormRisk(
          time: parsedTime,
          cape: i < capes.length && capes[i] is num
              ? (capes[i] as num).toDouble()
              : 0,
          weatherCode: i < codes.length && codes[i] is num
              ? (codes[i] as num).toInt()
              : 0,
          precipitationProbability: i < probs.length && probs[i] is num
              ? (probs[i] as num).toInt()
              : 0,
        ),
      );
    }

    return StormConditions(
      temperatureC: (current['temperature_2m'] as num?)?.toDouble() ?? 20.0,
      weatherCode: (current['weather_code'] as num?)?.toInt() ?? 0,
      cape: (current['cape'] as num?)?.toDouble() ?? 0.0,
      windGustsKmh: (current['wind_gusts_10m'] as num?)?.toDouble() ?? 0.0,
      precipitationMm: (current['precipitation'] as num?)?.toDouble() ?? 0.0,
      hourly: List.unmodifiable(hourly),
      fetchedAt: _now(),
    );
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await _client.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw http.ClientException('Status ${response.statusCode}', uri);
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  void dispose() => _client.close();
}
