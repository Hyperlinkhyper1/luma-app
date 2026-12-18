import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'alert_112.dart';
import 'alert_feed_parser.dart';
import 'alert_geocoder.dart';

enum AlertFeedStatus { connecting, live, offline }

/// Follows the Dutch P2000 alerts while a page is watching.
///
/// The alerts come from alarmeringen.nl's public RSS feeds, one per service,
/// and PDOK supplies their positions. Neither goes through a luma server, and
/// nothing is requested until [attach] is called.
class Alerts112Repository extends ChangeNotifier {
  Alerts112Repository({
    http.Client? client,
    Future<Directory> Function()? directory,
    DateTime Function()? now,
  }) : _client = client ?? http.Client(),
       _directory = directory ?? getApplicationSupportDirectory,
       _now = now ?? DateTime.now;

  static const pollInterval = Duration(seconds: 45);
  static const _keepFor = Duration(hours: 24);
  static const _maxAlerts = 400;
  static const _maxPlaces = 4000;
  static const _fileName = 'luma_alerts_112.json';

  static final _feeds = {
    for (final (service, name) in [
      (AlertService.ambulance, 'ambulance'),
      (AlertService.fire, 'brandweer'),
      (AlertService.police, 'politie'),
    ])
      service: Uri.https('alarmeringen.nl', '/feeds/discipline/$name.rss'),
  };

  final http.Client _client;
  final Future<Directory> Function() _directory;
  final DateTime Function() _now;
  late final AlertGeocoder _geocoder = AlertGeocoder(_client);

  final _alerts = <String, Alert112>{};
  final _arrivals = StreamController<Alert112>.broadcast();
  final _modified = <AlertService, String>{};
  final _loadedFeeds = <AlertService>{};
  final _places = <String, AlertPlace>{};
  final _unknownPlaces = <String>{};
  final _hidden = <AlertService>{};

  List<Alert112> _sorted = const [];
  AlertFeedStatus _status = AlertFeedStatus.connecting;
  Timer? _timer;
  late final Future<void> _loading = _load();
  bool _followNew = false;
  bool _refreshing = false;
  bool _locating = false;
  bool _disposed = false;
  int _watchers = 0;

  /// Every alert of the last day that was seen, newest first.
  List<Alert112> get alerts => _sorted;
  List<Alert112> get visibleAlerts => [
    for (final alert in _sorted)
      if (!_hidden.contains(alert.service)) alert,
  ];

  /// Alerts that came in while watching, sent once they have a position.
  Stream<Alert112> get arrivals => _arrivals.stream;
  AlertFeedStatus get status => _status;
  bool get followNew => _followNew;
  bool isHidden(AlertService service) => _hidden.contains(service);

  void attach() {
    if (_watchers++ > 0) return;
    // What piled up while nobody was watching is a backlog, not news.
    _loadedFeeds.clear();
    _modified.clear();
    _timer = Timer.periodic(pollInterval, (_) => unawaited(refresh()));
    unawaited(refresh());
  }

  void detach() {
    if (_watchers == 0 || --_watchers > 0) return;
    _timer?.cancel();
    _timer = null;
  }

  Future<void> toggleService(AlertService service) async {
    await _loading;
    if (!_hidden.remove(service)) _hidden.add(service);
    notifyListeners();
    await _save();
  }

  Future<void> setFollowNew(bool value) async {
    await _loading;
    if (value == _followNew) return;
    _followNew = value;
    notifyListeners();
    await _save();
  }

  Future<void> refresh() async {
    if (_refreshing || _disposed) return;
    _refreshing = true;
    try {
      await _loading;
      final reached = await Future.wait(_feeds.keys.map(_fetch));
      if (_disposed) return;
      _status = reached.contains(true)
          ? AlertFeedStatus.live
          : AlertFeedStatus.offline;
      _trim();
      notifyListeners();
    } finally {
      _refreshing = false;
    }
    await _locateAll();
  }

  Future<bool> _fetch(AlertService feed) async {
    try {
      final response = await _client
          .get(_feeds[feed]!, headers: {'If-Modified-Since': ?_modified[feed]})
          .timeout(const Duration(seconds: 15));
      if (_disposed) return false;
      if (response.statusCode == 304) return true;
      if (response.statusCode != 200) return false;
      final parsed = parseAlertFeed(utf8.decode(response.bodyBytes), feed);
      final modified = response.headers['last-modified'];
      if (modified != null) _modified[feed] = modified;
      final watching = !_loadedFeeds.add(feed);
      final now = _now();
      for (final alert in parsed) {
        if (now.difference(alert.time) > _keepFor) continue;
        if (_alerts.containsKey(alert.id)) continue;
        if (watching) alert.arrivedAt = now;
        _alerts[alert.id] = alert;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  void _trim() {
    final now = _now();
    _alerts.removeWhere((_, alert) => now.difference(alert.time) > _keepFor);
    final sorted = _alerts.values.toList()
      ..sort((a, b) => b.time.compareTo(a.time));
    for (final alert in sorted.skip(_maxAlerts)) {
      _alerts.remove(alert.id);
    }
    _sorted = List.unmodifiable(sorted.take(_maxAlerts));
  }

  static String _placeKey(Alert112 alert) =>
      '${placeSlug(alert.street ?? '')}|${placeSlug(alert.town)}|${alert.province}';

  /// Gives every alert its position, newest first and four at a time.
  Future<void> _locateAll() async {
    if (_locating || _disposed) return;
    _locating = true;
    var learned = false;
    try {
      while (!_disposed) {
        final batch = [
          for (final alert in _sorted)
            if (alert.place == null &&
                !_unknownPlaces.contains(_placeKey(alert)))
              alert,
        ].take(4).toList();
        if (batch.isEmpty) break;
        final found = await Future.wait(batch.map(_locate));
        learned |= found.contains(true);
        if (_disposed) return;
        notifyListeners();
        for (final alert in batch) {
          if (alert.arrivedAt != null && alert.place != null) {
            _arrivals.add(alert);
          }
        }
        if (found.contains(null)) break;
      }
    } finally {
      _locating = false;
    }
    if (learned) await _save();
  }

  /// True when a new place was learned, null when PDOK can't be reached; the
  /// next refresh tries those alerts again.
  Future<bool?> _locate(Alert112 alert) async {
    final key = _placeKey(alert);
    final known = _places[key];
    if (known != null) {
      alert.place = known;
      return false;
    }
    try {
      final place = await _geocoder.locate(alert);
      if (place == null) {
        _unknownPlaces.add(key);
        return false;
      }
      alert.place = place;
      _places[key] = place;
      return true;
    } catch (_) {
      return null;
    }
  }

  Future<File> _file() async =>
      File('${(await _directory()).path}${Platform.pathSeparator}$_fileName');

  Future<void> _load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return;
      final json = jsonDecode(await file.readAsString()) as Map;
      _followNew = json['follow'] == true;
      final hidden = json['hidden'] as List? ?? const [];
      _hidden.addAll(AlertService.values.where((s) => hidden.contains(s.name)));
      for (final MapEntry(:key, :value)
          in (json['places'] as Map? ?? const {}).entries) {
        final [lat as num, lon as num, exact as bool] = value as List;
        _places['$key'] = AlertPlace(
          lat.toDouble(),
          lon.toDouble(),
          exact: exact,
        );
      }
    } catch (_) {
      // Everything in here can be looked up or chosen again.
    }
  }

  Future<void> _save() async {
    while (_places.length > _maxPlaces) {
      _places.remove(_places.keys.first);
    }
    final json = jsonEncode({
      'follow': _followNew,
      'hidden': [for (final service in _hidden) service.name],
      'places': {
        for (final MapEntry(:key, :value) in _places.entries)
          key: [value.lat, value.lon, value.exact],
      },
    });
    try {
      await (await _file()).writeAsString(json, flush: true);
    } catch (_) {
      // A lost cache only costs a few lookups.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_arrivals.close());
    _client.close();
    super.dispose();
  }
}
