import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'lightning_models.dart';
import 'storm_weather_service.dart';

/// Holds Lightning Maps preferences, saved places, alert radius, live
/// Open-Meteo convective storm potential, and flash-to-bang measurements.
///
/// Nothing hits the network until [attach] is called while the plugin is open.
class LightningMapsRepository extends ChangeNotifier {
  LightningMapsRepository({
    StormWeatherService? weather,
    Future<Directory> Function()? directory,
    DateTime Function()? now,
  }) : _weather = weather ?? StormWeatherService(),
       _directory = directory ?? getApplicationSupportDirectory,
       _now = now ?? DateTime.now;

  static const _fileName = 'luma_lightning_maps.json';
  static const _conditionsInterval = Duration(minutes: 15);
  static const _maxMeasurements = 120;

  final StormWeatherService _weather;
  final Future<Directory> Function() _directory;
  final DateTime Function() _now;

  late final Future<void> _loading = _load();

  LightningMapSource _source = LightningMapSource.blitzortung;
  LightningMapStyle _style = LightningMapStyle.auto;
  LightningMapOptions _options = const LightningMapOptions();
  String? _selectedRegionId = LightningRegion.europe.id;
  double _viewportLat = LightningRegion.europe.latitude;
  double _viewportLon = LightningRegion.europe.longitude;
  int _viewportZoom = LightningRegion.europe.zoom;

  final List<SavedLightningPlace> _places = [];
  String? _activePlaceId;
  double _defaultAlertRadiusKm = 25;

  final Map<String, StormConditions> _conditionsByPlace = {};
  bool _loadingConditions = false;
  bool _conditionsError = false;

  final List<ThunderMeasurement> _measurements = [];
  DateTime? _flashStartedAt;
  int _nextId = 1;

  Timer? _pollTimer;
  bool _saving = false;
  String? _queuedPayload;
  int _watchers = 0;
  bool _loaded = false;
  bool _disposed = false;

  Future<void> get ready => _loading;

  LightningMapSource get source => _source;
  LightningMapStyle get style => _style;
  LightningMapOptions get options => _options;
  String? get selectedRegionId => _selectedRegionId;
  double get viewportLatitude => _viewportLat;
  double get viewportLongitude => _viewportLon;
  int get viewportZoom => _viewportZoom;

  List<SavedLightningPlace> get places => List.unmodifiable(_places);
  String? get activePlaceId => _activePlaceId;

  SavedLightningPlace? get activePlace {
    final id = _activePlaceId;
    if (id != null) {
      for (final place in _places) {
        if (place.id == id) return place;
      }
    }
    for (final place in _places) {
      if (place.isHome) return place;
    }
    return _places.isEmpty ? null : _places.first;
  }

  SavedLightningPlace? get homePlace {
    for (final place in _places) {
      if (place.isHome) return place;
    }
    return null;
  }

  double get alertRadiusKm => activePlace?.alertRadiusKm ?? _defaultAlertRadiusKm;

  StormConditions? get activeConditions {
    final place = activePlace;
    return place == null ? null : _conditionsByPlace[place.id];
  }

  bool get loadingConditions => _loadingConditions;
  bool get conditionsError => _conditionsError;

  double get soundSpeedMs =>
      speedOfSoundAt(activeConditions?.temperatureC ?? 20.0);

  DateTime? get flashStartedAt => _flashStartedAt;
  bool get isTimingFlash => _flashStartedAt != null;

  double get liveFlashDelaySeconds {
    final started = _flashStartedAt;
    if (started == null) return 0;
    final ms = _now().difference(started).inMilliseconds;
    return ms <= 0 ? 0 : ms / 1000.0;
  }

  double get liveFlashDistanceKm => thunderDistanceKm(
    liveFlashDelaySeconds,
    temperatureC: activeConditions?.temperatureC ?? 20.0,
  );

  List<ThunderMeasurement> get measurements => List.unmodifiable(_measurements);

  StormStats get stats => computeStormStats(
    _measurements,
    alertRadiusKm: alertRadiusKm,
    now: _now(),
  );

  ThunderMeasurement? get latestInsideAlertRadius {
    for (final m in _measurements) {
      if (m.hasDistance && m.distanceKm! <= alertRadiusKm) return m;
    }
    return null;
  }

  void attach() {
    if (_watchers++ > 0) return;
    _pollTimer = Timer.periodic(
      _conditionsInterval,
      (_) => unawaited(refreshConditions(force: true)),
    );
    unawaited(_initAttached());
  }

  Future<void> _initAttached() async {
    await _loading;
    if (_disposed || _watchers == 0) return;
    await refreshConditions();
  }

  void detach() {
    if (_watchers == 0 || --_watchers > 0) return;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<List<PlaceSearchResult>> searchPlaces(
    String query, {
    String language = 'en',
  }) => _weather.searchPlaces(query, language: language);

  Future<void> setSource(LightningMapSource value) async {
    if (!_loaded) await _loading;
    if (_source == value) return;
    _source = value;
    notifyListeners();
    await _save();
  }

  Future<void> setStyle(LightningMapStyle value) async {
    if (!_loaded) await _loading;
    if (_style == value) return;
    _style = value;
    notifyListeners();
    await _save();
  }

  Future<void> setOptions(LightningMapOptions value) async {
    if (!_loaded) await _loading;
    if (_options == value) return;
    _options = value;
    notifyListeners();
    await _save();
  }

  Future<void> selectRegion(LightningRegion region) async {
    if (!_loaded) await _loading;
    _selectedRegionId = region.id;
    _viewportLat = region.latitude;
    _viewportLon = region.longitude;
    _viewportZoom = region.zoom;
    notifyListeners();
    await _save();
  }

  Future<void> selectPlace(String placeId) async {
    if (!_loaded) await _loading;
    final place = _places.where((p) => p.id == placeId).firstOrNull;
    if (place == null) return;
    _activePlaceId = place.id;
    _selectedRegionId = null;
    _viewportLat = place.latitude;
    _viewportLon = place.longitude;
    _viewportZoom = place.zoom;
    notifyListeners();
    await _save();
    await refreshConditions();
  }

  Future<SavedLightningPlace> addPlace(
    PlaceSearchResult result, {
    bool focus = true,
  }) async {
    if (!_loaded) await _loading;
    final existing = _places
        .where(
          (p) =>
              (p.latitude - result.latitude).abs() < 0.02 &&
              (p.longitude - result.longitude).abs() < 0.02,
        )
        .firstOrNull;
    if (existing != null) {
      if (focus) await selectPlace(existing.id);
      return existing;
    }

    final makeHome = _places.isEmpty;
    final place = SavedLightningPlace(
      id: 'place_${_now().microsecondsSinceEpoch}_${_nextId++}',
      name: result.name,
      region: result.region,
      latitude: result.latitude,
      longitude: result.longitude,
      zoom: 9,
      alertRadiusKm: _defaultAlertRadiusKm,
      isHome: makeHome,
    );
    _places.add(place);
    if (focus || _activePlaceId == null) {
      _activePlaceId = place.id;
      _selectedRegionId = null;
      _viewportLat = place.latitude;
      _viewportLon = place.longitude;
      _viewportZoom = place.zoom;
    }
    notifyListeners();
    await _save();
    await refreshConditions(force: true);
    return place;
  }

  Future<void> setHomePlace(String placeId) async {
    if (!_loaded) await _loading;
    if (!_places.any((p) => p.id == placeId)) return;
    for (var i = 0; i < _places.length; i++) {
      _places[i] = _places[i].copyWith(isHome: _places[i].id == placeId);
    }
    notifyListeners();
    await _save();
  }

  Future<void> removePlace(String placeId) async {
    if (!_loaded) await _loading;
    final index = _places.indexWhere((p) => p.id == placeId);
    if (index < 0) return;
    final wasHome = _places[index].isHome;
    _places.removeAt(index);
    _conditionsByPlace.remove(placeId);
    if (wasHome && _places.isNotEmpty) {
      _places[0] = _places[0].copyWith(isHome: true);
    }
    if (_activePlaceId == placeId) {
      _activePlaceId = homePlace?.id ?? (_places.isEmpty ? null : _places.first.id);
    }
    notifyListeners();
    await _save();
    if (activePlace != null) {
      await refreshConditions();
    }
  }

  Future<void> setAlertRadiusKm(double radiusKm) async {
    if (!_loaded) await _loading;
    final clamped = radiusKm.clamp(1.0, 250.0);
    _defaultAlertRadiusKm = clamped;
    final current = activePlace;
    if (current != null) {
      final index = _places.indexWhere((p) => p.id == current.id);
      if (index >= 0) {
        _places[index] = _places[index].copyWith(alertRadiusKm: clamped);
      }
    }
    notifyListeners();
    await _save();
  }

  Future<void> refreshConditions({bool force = false}) async {
    if (!_loaded) await _loading;
    if (_disposed) return;
    final place = activePlace;
    if (place == null) {
      _loadingConditions = false;
      _conditionsError = false;
      notifyListeners();
      return;
    }
    final existing = _conditionsByPlace[place.id];
    if (!force &&
        existing != null &&
        _now().difference(existing.fetchedAt) < _conditionsInterval) {
      return;
    }
    _loadingConditions = true;
    _conditionsError = false;
    notifyListeners();
    try {
      final conditions = await _weather.fetchConditions(
        place.latitude,
        place.longitude,
      );
      if (_disposed) return;
      _conditionsByPlace[place.id] = conditions;
      _conditionsError = false;
    } catch (_) {
      if (_disposed) return;
      _conditionsError = true;
    } finally {
      if (!_disposed) {
        _loadingConditions = false;
        notifyListeners();
      }
    }
  }

  void startFlashTimer() {
    _flashStartedAt = _now();
    notifyListeners();
  }

  void cancelFlashTimer() {
    if (_flashStartedAt == null) return;
    _flashStartedAt = null;
    notifyListeners();
  }

  ThunderMeasurement? completeFlashTimer() {
    final started = _flashStartedAt;
    if (started == null) return null;
    final end = _now();
    _flashStartedAt = null;
    final delaySec = (end.difference(started).inMilliseconds / 1000.0).clamp(
      0.05,
      120.0,
    );
    final distance = thunderDistanceKm(
      delaySec,
      temperatureC: activeConditions?.temperatureC ?? 20.0,
    );
    final measurement = ThunderMeasurement(
      id: 'strike_${end.microsecondsSinceEpoch}_${_nextId++}',
      timestamp: end,
      delaySeconds: delaySec,
      distanceKm: distance,
      inAlertRadius: distance <= alertRadiusKm,
      placeId: activePlace?.id,
    );
    _recordMeasurement(measurement);
    return measurement;
  }

  ThunderMeasurement logQuickStrike() {
    final time = _now();
    final measurement = ThunderMeasurement(
      id: 'strike_${time.microsecondsSinceEpoch}_${_nextId++}',
      timestamp: time,
      inAlertRadius: false,
      placeId: activePlace?.id,
    );
    _recordMeasurement(measurement);
    return measurement;
  }

  void clearMeasurements() {
    if (_measurements.isEmpty && _flashStartedAt == null) return;
    _measurements.clear();
    _flashStartedAt = null;
    notifyListeners();
  }

  void _recordMeasurement(ThunderMeasurement measurement) {
    _measurements.insert(0, measurement);
    if (_measurements.length > _maxMeasurements) {
      _measurements.removeRange(_maxMeasurements, _measurements.length);
    }
    notifyListeners();
  }

  Future<File> _file() async =>
      File('${(await _directory()).path}${Platform.pathSeparator}$_fileName');

  Future<void> _load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return;
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) return;

      final sourceName = raw['source'] as String?;
      _source = LightningMapSource.values.firstWhere(
        (s) => s.name == sourceName,
        orElse: () => LightningMapSource.blitzortung,
      );

      final styleName = raw['style'] as String?;
      _style = LightningMapStyle.values.firstWhere(
        (s) => s.name == styleName,
        orElse: () => LightningMapStyle.auto,
      );

      final optMap = raw['options'];
      _options = LightningMapOptions.fromJson(
        optMap is Map ? Map<String, dynamic>.from(optMap) : null,
      );

      _defaultAlertRadiusKm =
          ((raw['defaultAlertRadiusKm'] as num?)?.toDouble() ?? 25)
              .clamp(1.0, 250.0);

      final placesList = raw['places'] as List? ?? const [];
      _places
        ..clear()
        ..addAll(
          placesList
              .whereType<Map>()
              .map((m) => SavedLightningPlace.fromJson(Map<String, dynamic>.from(m)))
              .where((p) => p.id.isNotEmpty && p.name.isNotEmpty),
        );

      _activePlaceId = raw['activePlaceId'] as String?;
      if (_activePlaceId != null &&
          !_places.any((p) => p.id == _activePlaceId)) {
        _activePlaceId = null;
      }

      _selectedRegionId = raw['selectedRegionId'] as String?;
      final lat = (raw['viewportLat'] as num?)?.toDouble();
      final lon = (raw['viewportLon'] as num?)?.toDouble();
      final zoom = (raw['viewportZoom'] as num?)?.toInt();
      if (lat != null && lon != null && zoom != null) {
        _viewportLat = lat.clamp(-85.0, 85.0);
        _viewportLon = lon.clamp(-180.0, 180.0);
        _viewportZoom = zoom.clamp(2, 14);
      } else if (homePlace case final home?) {
        _activePlaceId = home.id;
        _selectedRegionId = null;
        _viewportLat = home.latitude;
        _viewportLon = home.longitude;
        _viewportZoom = home.zoom;
      }
      if (!_disposed) notifyListeners();
    } catch (_) {
      // Corrupt or missing preferences fall back cleanly to defaults.
    } finally {
      _loaded = true;
    }
  }

  Future<void> _save() async {
    _queuedPayload = jsonEncode({
      'source': _source.name,
      'style': _style.name,
      'options': _options.toJson(),
      'defaultAlertRadiusKm': _defaultAlertRadiusKm,
      'selectedRegionId': _selectedRegionId,
      'activePlaceId': _activePlaceId,
      'viewportLat': _viewportLat,
      'viewportLon': _viewportLon,
      'viewportZoom': _viewportZoom,
      'places': [for (final place in _places) place.toJson()],
    });
    if (_saving) return;
    _saving = true;
    try {
      while (_queuedPayload != null) {
        final payload = _queuedPayload!;
        _queuedPayload = null;
        try {
          await (await _file()).writeAsString(payload, flush: true);
        } catch (_) {
          // Persistence failure should never break interactive map viewing.
        }
      }
    } finally {
      _saving = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    _weather.dispose();
    super.dispose();
  }
}
