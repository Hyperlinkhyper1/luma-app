import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../homescreen_live.dart';
import '../homescreen_models.dart';
import '../homescreen_repository.dart';
import '../logic/weather_service.dart';
import '../native/homescreen_native.dart';

/// Keeps a [HomeLive] up to date, asking only for what the layout shows and
/// only while the desktop or the editor is there to show it.
class HomescreenFeed extends ValueNotifier<HomeLive> {
  HomescreenFeed(this.repository, {WeatherService? weather})
    : _weather = weather ?? WeatherService(),
      super(const HomeLive()) {
    repository.addListener(_check);
  }

  final HomescreenRepository repository;
  final WeatherService _weather;

  static const _weatherEvery = Duration(minutes: 20);
  static const _retryWeather = Duration(minutes: 2);

  final _users = <Object>{};
  Timer? _timer;
  bool _busy = false;
  bool _disposed = false;
  int _tick = 0;
  String? _coverKey;
  Uint8List? _cover;
  int? _tint;
  final _weatherAsked = <String, DateTime>{};

  /// True while a game or film hides everything there is to show.
  bool paused = false;

  void start(Object user) {
    _users.add(user);
    _check();
  }

  void stop(Object user) {
    _users.remove(user);
    _check();
  }

  void _check() {
    if (_users.isEmpty) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    unawaited(_poll());
  }

  Future<void> _poll() async {
    final native = repository.native;
    if (native == null || _busy || paused) return;
    _busy = true;
    final tick = _tick++;
    final layout = repository.layout;
    final bar = layout.taskbar;
    final player = bar.enabled && bar.design == TaskbarDesign.player;
    try {
      final old = value;
      var media = old.media;
      var volume = old.volume;
      var windows = old.windows;
      Map<dynamic, dynamic>? system;

      if (player || layout.has(HomeWidgetType.media)) {
        media = await _readMedia(native);
      }
      if (player && tick % 2 == 0) volume = await native.volume();
      if (bar.enabled && bar.showRunning && !player) {
        windows = await _readWindows(native);
      }
      final measures = layout.has(HomeWidgetType.system) || bar.enabled;
      if (measures && tick % 2 == 0) system = await native.system();
      if (_disposed) return;

      _askWeather(layout);
      value = HomeLive(
        media: media,
        volume: volume,
        windows: windows,
        cpu: system == null ? old.cpu : system['cpu'] as double?,
        memory: system == null ? old.memory : system['memory'] as double?,
        battery: system == null ? old.battery : system['battery'] as double?,
        charging: system == null ? old.charging : system['charging'] == true,
        weather: value.weather,
      );
    } catch (error) {
      debugPrint('The homescreen could not be refreshed: $error');
    } finally {
      _busy = false;
    }
  }

  Future<MediaNow?> _readMedia(HomescreenNative native) async {
    final map = await native.media(_coverKey);
    if (map == null || (map['title'] as String? ?? '').isEmpty) return null;
    final key = map['coverKey'] as String?;
    if (key != _coverKey) {
      final cover = map['cover'] as Uint8List?;
      _cover = cover == null || cover.isEmpty ? null : cover;
      _tint = _cover == null ? null : await compute(coverTint, _cover!);
      _coverKey = key;
    }
    return MediaNow.fromMap({
      ...map,
      'measuredAt': DateTime.now().millisecondsSinceEpoch,
      'cover': _cover,
      'tint': _tint,
    });
  }

  Future<List<RunningWindow>> _readWindows(HomescreenNative native) async => [
    for (final window in await native.windows())
      RunningWindow.fromMap({
        ...window,
        'icon': (window['program'] as String? ?? '').isEmpty
            ? null
            : await repository.iconOf(window['program'] as String),
      }),
  ];

  void _askWeather(HomeLayout layout) {
    final now = DateTime.now();
    for (final item in layout.items) {
      if (item.widget?.type != HomeWidgetType.weather) continue;
      final key = item.widget!.weatherKey;
      if (key == null) continue;
      final due = _weatherAsked[key];
      if (due != null && now.isBefore(due)) continue;
      _weatherAsked[key] = now.add(_weatherEvery);
      unawaited(
        _weather
            .current(key)
            .then((weather) {
              if (_disposed) return;
              value = HomeLive.fromMap({
                ...value.toMap(),
                'weather': {
                  for (final entry in value.weather.entries)
                    entry.key: entry.value.toMap(),
                  key: weather.toMap(),
                },
              });
            })
            .catchError((Object error) {
              _weatherAsked[key] = DateTime.now().add(_retryWeather);
            }),
      );
    }
  }

  /// Passes a button on a player or the volume slider on to Windows.
  Future<void> control(String action, double amount) async {
    final native = repository.native;
    if (native == null) return;
    if (action == 'volume') {
      await native.setVolume(amount);
    } else {
      await native.controlMedia(action, position: amount);
    }
    await _poll();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    repository.removeListener(_check);
    _weather.dispose();
    super.dispose();
  }
}

/// The colour that stands out in a cover, or null when it can't be read.
int? coverTint(Uint8List bytes) {
  final cover = img.decodeImage(bytes);
  if (cover == null) return null;
  final small = img.copyResize(cover, width: 24, height: 24);
  var red = 0.0, green = 0.0, blue = 0.0, total = 0.0;
  for (final pixel in small) {
    final high = [pixel.r, pixel.g, pixel.b].reduce((a, b) => a > b ? a : b);
    final low = [pixel.r, pixel.g, pixel.b].reduce((a, b) => a < b ? a : b);
    // Grey counts a little, so a black-and-white cover gets a colour too.
    final weight = (high - low) / 255 + 0.02;
    red += pixel.r * weight;
    green += pixel.g * weight;
    blue += pixel.b * weight;
    total += weight;
  }
  int channel(double sum) => (sum / total).round().clamp(0, 255);
  return 0xFF000000 | channel(red) << 16 | channel(green) << 8 | channel(blue);
}
