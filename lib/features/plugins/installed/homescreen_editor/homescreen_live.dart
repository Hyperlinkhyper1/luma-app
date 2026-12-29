import 'dart:typed_data';

/// The song Windows says is playing.
class MediaNow {
  const MediaNow({
    required this.title,
    this.artist = '',
    this.playing = false,
    this.position = Duration.zero,
    this.length = Duration.zero,
    this.measuredAt = 0,
    this.shuffle = false,
    this.repeat = false,
    this.cover,
    this.tint,
  });

  factory MediaNow.fromMap(Map<dynamic, dynamic> map) => MediaNow(
    title: map['title'] as String? ?? '',
    artist: map['artist'] as String? ?? '',
    playing: map['playing'] == true,
    position: Duration(milliseconds: map['position'] as int? ?? 0),
    length: Duration(milliseconds: map['length'] as int? ?? 0),
    measuredAt: map['measuredAt'] as int? ?? 0,
    shuffle: map['shuffle'] == true,
    repeat: map['repeat'] == true,
    cover: map['cover'] as Uint8List?,
    tint: map['tint'] as int?,
  );

  final String title;
  final String artist;
  final bool playing;
  final Duration position;
  final Duration length;

  /// When [position] was read, in milliseconds since the epoch.
  final int measuredAt;
  final bool shuffle;
  final bool repeat;
  final Uint8List? cover;

  /// The colour that stands out in [cover].
  final int? tint;

  /// Where the song is at [now].
  Duration at(DateTime now) {
    if (!playing) return position;
    final since = now.millisecondsSinceEpoch - measuredAt;
    final value = position + Duration(milliseconds: since < 0 ? 0 : since);
    return length > Duration.zero && value > length ? length : value;
  }

  Map<String, Object?> toMap() => {
    'title': title,
    'artist': artist,
    'playing': playing,
    'position': position.inMilliseconds,
    'length': length.inMilliseconds,
    'measuredAt': measuredAt,
    'shuffle': shuffle,
    'repeat': repeat,
    'cover': cover,
    'tint': tint,
  };
}

/// The weather at one place, always in Celsius.
class WeatherNow {
  const WeatherNow({
    required this.temperature,
    required this.code,
    required this.day,
    required this.high,
    required this.low,
    this.rainChance = 0,
  });

  factory WeatherNow.fromMap(Map<dynamic, dynamic> map) => WeatherNow(
    temperature: (map['temperature'] as num).toDouble(),
    code: map['code'] as int,
    day: map['day'] == true,
    high: (map['high'] as num).toDouble(),
    low: (map['low'] as num).toDouble(),
    rainChance: map['rainChance'] as int? ?? 0,
  );

  final double temperature;

  /// The WMO weather code.
  final int code;
  final bool day;
  final double high;
  final double low;
  final int rainChance;

  Map<String, Object?> toMap() => {
    'temperature': temperature,
    'code': code,
    'day': day,
    'high': high,
    'low': low,
    'rainChance': rainChance,
  };
}

/// A window of another program, for the taskbar.
class RunningWindow {
  const RunningWindow({
    required this.handle,
    required this.title,
    required this.program,
    this.icon,
    this.active = false,
  });

  factory RunningWindow.fromMap(Map<dynamic, dynamic> map) => RunningWindow(
    handle: map['handle'] as int,
    title: map['title'] as String? ?? '',
    program: map['program'] as String? ?? '',
    icon: map['icon'] as String?,
    active: map['active'] == true,
  );

  final int handle;
  final String title;

  /// Its executable, or its place in the Store apps folder.
  final String program;
  final String? icon;
  final bool active;

  Map<String, Object?> toMap() => {
    'handle': handle,
    'title': title,
    'program': program,
    'icon': icon,
    'active': active,
  };
}

/// Everything on the homescreen that changes by itself.
class HomeLive {
  const HomeLive({
    this.media,
    this.volume,
    this.cpu,
    this.memory,
    this.battery,
    this.charging = false,
    this.weather = const {},
    this.windows = const [],
  });

  factory HomeLive.fromMap(Map<dynamic, dynamic> map) => HomeLive(
    media: map['media'] is Map ? MediaNow.fromMap(map['media'] as Map) : null,
    volume: map['volume'] as double?,
    cpu: map['cpu'] as double?,
    memory: map['memory'] as double?,
    battery: map['battery'] as double?,
    charging: map['charging'] == true,
    weather: {
      for (final entry in (map['weather'] as Map? ?? const {}).entries)
        entry.key as String: WeatherNow.fromMap(entry.value as Map),
    },
    windows: [
      for (final window in map['windows'] as List? ?? const [])
        RunningWindow.fromMap(window as Map),
    ],
  );

  final MediaNow? media;

  /// These run from 0 to 1, and are null while unknown.
  final double? volume;
  final double? cpu;
  final double? memory;
  final double? battery;
  final bool charging;

  /// By [HomeWidgetData.weatherKey].
  final Map<String, WeatherNow> weather;
  final List<RunningWindow> windows;

  Map<String, Object?> toMap() => {
    'media': media?.toMap(),
    'volume': volume,
    'cpu': cpu,
    'memory': memory,
    'battery': battery,
    'charging': charging,
    'weather': {
      for (final entry in weather.entries) entry.key: entry.value.toMap(),
    },
    'windows': [for (final window in windows) window.toMap()],
  };
}
