import 'dart:math' as math;

enum LightningMapSource { blitzortung, lightningMaps }

enum LightningMapStyle { auto, dark, light, satellite }

enum StormRiskLevel { calm, marginal, moderate, high, extreme }

enum StormTrend { unknown, approaching, receding, steady }

class LightningRegion {
  const LightningRegion({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.zoom,
  });

  final String id;
  final double latitude;
  final double longitude;
  final int zoom;

  static const world = LightningRegion(
    id: 'world',
    latitude: 20.0,
    longitude: 10.0,
    zoom: 2,
  );
  static const europe = LightningRegion(
    id: 'europe',
    latitude: 50.5,
    longitude: 10.0,
    zoom: 4,
  );
  static const netherlands = LightningRegion(
    id: 'netherlands',
    latitude: 52.13,
    longitude: 5.29,
    zoom: 7,
  );
  static const americas = LightningRegion(
    id: 'americas',
    latitude: 38.0,
    longitude: -96.0,
    zoom: 4,
  );
  static const asia = LightningRegion(
    id: 'asia',
    latitude: 30.0,
    longitude: 105.0,
    zoom: 4,
  );
  static const oceania = LightningRegion(
    id: 'oceania',
    latitude: -25.0,
    longitude: 134.0,
    zoom: 4,
  );

  static const all = [world, europe, netherlands, americas, asia, oceania];

  static LightningRegion? byId(String? id) {
    for (final region in all) {
      if (region.id == id) return region;
    }
    return null;
  }
}

class LightningMapOptions {
  const LightningMapOptions({
    this.thunderRings = true,
    this.strikeCounters = true,
    this.detectorLinks = false,
    this.detectors = false,
    this.dayNight = false,
    this.sound = false,
    this.historyMinutes = 60,
  });

  final bool thunderRings;
  final bool strikeCounters;
  final bool detectorLinks;
  final bool detectors;
  final bool dayNight;
  final bool sound;
  final int historyMinutes;

  static const historyChoices = [20, 60, 120];

  LightningMapOptions copyWith({
    bool? thunderRings,
    bool? strikeCounters,
    bool? detectorLinks,
    bool? detectors,
    bool? dayNight,
    bool? sound,
    int? historyMinutes,
  }) => LightningMapOptions(
    thunderRings: thunderRings ?? this.thunderRings,
    strikeCounters: strikeCounters ?? this.strikeCounters,
    detectorLinks: detectorLinks ?? this.detectorLinks,
    detectors: detectors ?? this.detectors,
    dayNight: dayNight ?? this.dayNight,
    sound: sound ?? this.sound,
    historyMinutes: historyMinutes ?? this.historyMinutes,
  );

  Map<String, dynamic> toJson() => {
    'thunderRings': thunderRings,
    'strikeCounters': strikeCounters,
    'detectorLinks': detectorLinks,
    'detectors': detectors,
    'dayNight': dayNight,
    'sound': sound,
    'historyMinutes': historyMinutes,
  };

  factory LightningMapOptions.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const LightningMapOptions();
    final history = (json['historyMinutes'] as num?)?.toInt() ?? 60;
    return LightningMapOptions(
      thunderRings: json['thunderRings'] as bool? ?? true,
      strikeCounters: json['strikeCounters'] as bool? ?? true,
      detectorLinks: json['detectorLinks'] as bool? ?? false,
      detectors: json['detectors'] as bool? ?? false,
      dayNight: json['dayNight'] as bool? ?? false,
      sound: json['sound'] as bool? ?? false,
      historyMinutes: historyChoices.contains(history) ? history : 60,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LightningMapOptions &&
      other.thunderRings == thunderRings &&
      other.strikeCounters == strikeCounters &&
      other.detectorLinks == detectorLinks &&
      other.detectors == detectors &&
      other.dayNight == dayNight &&
      other.sound == sound &&
      other.historyMinutes == historyMinutes;

  @override
  int get hashCode => Object.hash(
    thunderRings,
    strikeCounters,
    detectorLinks,
    detectors,
    dayNight,
    sound,
    historyMinutes,
  );
}

class SavedLightningPlace {
  const SavedLightningPlace({
    required this.id,
    required this.name,
    required this.region,
    required this.latitude,
    required this.longitude,
    this.zoom = 9,
    this.alertRadiusKm = 25,
    this.isHome = false,
  });

  final String id;
  final String name;
  final String region;
  final double latitude;
  final double longitude;
  final int zoom;
  final double alertRadiusKm;
  final bool isHome;

  static const radiusChoicesKm = <double>[5, 10, 25, 50, 100];

  SavedLightningPlace copyWith({
    String? id,
    String? name,
    String? region,
    double? latitude,
    double? longitude,
    int? zoom,
    double? alertRadiusKm,
    bool? isHome,
  }) => SavedLightningPlace(
    id: id ?? this.id,
    name: name ?? this.name,
    region: region ?? this.region,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    zoom: zoom ?? this.zoom,
    alertRadiusKm: alertRadiusKm ?? this.alertRadiusKm,
    isHome: isHome ?? this.isHome,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'region': region,
    'latitude': latitude,
    'longitude': longitude,
    'zoom': zoom,
    'alertRadiusKm': alertRadiusKm,
    'isHome': isHome,
  };

  factory SavedLightningPlace.fromJson(Map<String, dynamic> json) =>
      SavedLightningPlace(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        region: json['region'] as String? ?? '',
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        zoom: ((json['zoom'] as num?)?.toInt() ?? 9).clamp(2, 14),
        alertRadiusKm: ((json['alertRadiusKm'] as num?)?.toDouble() ?? 25)
            .clamp(1, 250),
        isHome: json['isHome'] == true,
      );
}

class PlaceSearchResult {
  const PlaceSearchResult({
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

class HourlyStormRisk {
  const HourlyStormRisk({
    required this.time,
    required this.cape,
    required this.weatherCode,
    required this.precipitationProbability,
  });

  final DateTime time;
  final double cape;
  final int weatherCode;
  final int precipitationProbability;

  bool get hasThunder => weatherCode >= 95;
}

class StormConditions {
  const StormConditions({
    required this.temperatureC,
    required this.weatherCode,
    required this.cape,
    required this.windGustsKmh,
    required this.precipitationMm,
    required this.hourly,
    required this.fetchedAt,
  });

  final double temperatureC;
  final int weatherCode;
  final double cape;
  final double windGustsKmh;
  final double precipitationMm;
  final List<HourlyStormRisk> hourly;
  final DateTime fetchedAt;

  bool get activeThunderstorm => weatherCode >= 95;

  StormRiskLevel get riskLevel =>
      classifyStormRisk(cape: cape, weatherCode: weatherCode);

  double get speedOfSoundMs => speedOfSoundAt(temperatureC);
}

class ThunderMeasurement {
  const ThunderMeasurement({
    required this.id,
    required this.timestamp,
    this.delaySeconds,
    this.distanceKm,
    required this.inAlertRadius,
    this.placeId,
  });

  final String id;
  final DateTime timestamp;
  final double? delaySeconds;
  final double? distanceKm;
  final bool inAlertRadius;
  final String? placeId;

  bool get hasDistance => distanceKm != null && delaySeconds != null;
}

class StormStats {
  const StormStats({
    required this.totalStrikes,
    required this.strikesPerMinute,
    required this.closestKm,
    required this.latestKm,
    required this.inRadiusCount,
    required this.trend,
    required this.approachSpeedKmh,
    required this.etaMinutes,
  });

  static const empty = StormStats(
    totalStrikes: 0,
    strikesPerMinute: 0,
    closestKm: null,
    latestKm: null,
    inRadiusCount: 0,
    trend: StormTrend.unknown,
    approachSpeedKmh: null,
    etaMinutes: null,
  );

  final int totalStrikes;
  final double strikesPerMinute;
  final double? closestKm;
  final double? latestKm;
  final int inRadiusCount;
  final StormTrend trend;
  final double? approachSpeedKmh;
  final int? etaMinutes;
}

double speedOfSoundAt([double temperatureC = 20.0]) =>
    331.3 + 0.606 * temperatureC.clamp(-50.0, 55.0);

double thunderDistanceKm(double delaySeconds, {double temperatureC = 20.0}) {
  if (delaySeconds <= 0) return 0;
  return delaySeconds * speedOfSoundAt(temperatureC) / 1000.0;
}

StormRiskLevel classifyStormRisk({
  required double cape,
  required int weatherCode,
}) {
  if (weatherCode >= 96 || cape >= 2500) return StormRiskLevel.extreme;
  if (weatherCode >= 95 || cape >= 1500) return StormRiskLevel.high;
  if (cape >= 500) return StormRiskLevel.moderate;
  if (cape >= 100) return StormRiskLevel.marginal;
  return StormRiskLevel.calm;
}

StormStats computeStormStats(
  List<ThunderMeasurement> measurements, {
  required double alertRadiusKm,
  required DateTime now,
}) {
  if (measurements.isEmpty) return StormStats.empty;

  final recentWindowStart = now.subtract(const Duration(minutes: 5));
  final recent5m = measurements
      .where((m) => !m.timestamp.isBefore(recentWindowStart))
      .toList();
  double rate = 0;
  if (recent5m.isNotEmpty) {
    final earliest = recent5m
        .map((m) => m.timestamp)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final elapsedMinutes = math.max(
      1.0,
      now.difference(earliest).inMilliseconds / 60000.0,
    );
    rate = recent5m.length / math.min(5.0, elapsedMinutes);
  }

  final timed = measurements
      .where((m) => m.hasDistance)
      .toList()
    ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

  double? closestKm;
  double? latestKm;
  var inRadiusCount = 0;
  for (final m in timed) {
    final d = m.distanceKm!;
    if (closestKm == null || d < closestKm) closestKm = d;
    latestKm = d;
    if (d <= alertRadiusKm) inRadiusCount++;
  }

  var trend = StormTrend.unknown;
  double? approachSpeedKmh;
  int? etaMinutes;

  final trendCutoff = now.subtract(const Duration(minutes: 30));
  final trendPoints = timed
      .where((m) => !m.timestamp.isBefore(trendCutoff))
      .toList();
  final sample = trendPoints.length > 10
      ? trendPoints.sublist(trendPoints.length - 10)
      : trendPoints;

  if (sample.length >= 2) {
    final t0 = sample.first.timestamp;
    final spanSeconds = sample.last.timestamp.difference(t0).inMilliseconds / 1000.0;
    if (spanSeconds >= 10) {
      var sumX = 0.0;
      var sumY = 0.0;
      var sumXX = 0.0;
      var sumXY = 0.0;
      for (final p in sample) {
        final x = p.timestamp.difference(t0).inMilliseconds / 60000.0;
        final y = p.distanceKm!;
        sumX += x;
        sumY += y;
        sumXX += x * x;
        sumXY += x * y;
      }
      final n = sample.length.toDouble();
      final denom = n * sumXX - sumX * sumX;
      if (denom.abs() > 1e-9) {
        final slopeKmPerMin = (n * sumXY - sumX * sumY) / denom;
        if (slopeKmPerMin <= -0.15) {
          trend = StormTrend.approaching;
          approachSpeedKmh = -slopeKmPerMin * 60.0;
          if (latestKm != null && latestKm > alertRadiusKm) {
            final remainingKm = latestKm - alertRadiusKm;
            etaMinutes = (remainingKm / -slopeKmPerMin).round().clamp(1, 180);
          }
        } else if (slopeKmPerMin >= 0.15) {
          trend = StormTrend.receding;
          approachSpeedKmh = slopeKmPerMin * 60.0;
        } else {
          trend = StormTrend.steady;
        }
      }
    }
  }

  return StormStats(
    totalStrikes: measurements.length,
    strikesPerMinute: rate,
    closestKm: closestKm,
    latestKm: latestKm,
    inRadiusCount: inRadiusCount,
    trend: trend,
    approachSpeedKmh: approachSpeedKmh,
    etaMinutes: etaMinutes,
  );
}
