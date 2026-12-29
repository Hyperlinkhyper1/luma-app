import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../l10n/app_localizations.dart';
import '../homescreen_live.dart';
import '../homescreen_models.dart';
import '../logic/sky.dart';
import '../logic/weather_service.dart';
import 'clock_builder.dart';
import 'player_parts.dart';

/// Draws one widget. Each is designed at the size in [HomeWidgetType] and
/// scaled so its short side fits.
class HomeWidgetView extends StatelessWidget {
  const HomeWidgetView({
    super.key,
    required this.data,
    required this.live,
    this.actions,
  });

  final HomeWidgetData data;
  final HomeLive live;
  final HomeActions? actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = math.min(
        box.maxWidth / data.type.width,
        box.maxHeight / data.type.height,
      );
      return ClipRRect(
        borderRadius: BorderRadius.circular(data.radius),
        child: ColoredBox(
          color: Color(data.background).withValues(alpha: data.opacity),
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(
              width: box.maxWidth / scale,
              height: box.maxHeight / scale,
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: Color(data.foreground),
                  decoration: TextDecoration.none,
                ),
                child: MediaQuery.withNoTextScaling(child: _content(context)),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _content(BuildContext context) => switch (data.type) {
    HomeWidgetType.sky => const _Sky(),
    HomeWidgetType.moon => _Moon(data),
    HomeWidgetType.calendar => _Calendar(data),
    HomeWidgetType.weather => _Weather(data, live.weather[data.weatherKey]),
    HomeWidgetType.media => _Media(data, live.media, actions),
    HomeWidgetType.clock => _Clock(data),
    HomeWidgetType.analogClock => _AnalogClock(data),
    HomeWidgetType.system => _System(data, live),
    HomeWidgetType.note => _Note(data),
    HomeWidgetType.photo => _Photo(data),
  };
}

Color _soft(HomeWidgetData data, [double alpha = 0.62]) =>
    Color(data.foreground).withValues(alpha: alpha);

class _Sky extends StatelessWidget {
  const _Sky();

  @override
  Widget build(BuildContext context) => ClockBuilder(
    builder: (context, now) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: skyColors(now),
        ),
      ),
      child: CustomPaint(painter: _SkyPainter(now)),
    ),
  );
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.now);

  final DateTime now;

  @override
  void paint(Canvas canvas, Size size) {
    final hour = now.hour + now.minute / 60;
    final through = (hour - 6) / 15;
    if (through >= 0 && through <= 1) {
      final center = Offset(
        size.width * (0.1 + 0.8 * through),
        size.height * (0.9 - 0.7 * math.sin(through * math.pi)),
      );
      final radius = size.shortestSide * 0.42;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0xB0FFF1D0), Color(0x30FFE2B0), Color(0x00FFE2B0)],
            stops: [0.12, 0.45, 1],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
      return;
    }
    final random = math.Random(7);
    for (var i = 0; i < 26; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height * 0.75,
        ),
        0.3 + random.nextDouble() * 0.7,
        Paint()
          ..color = Colors.white.withValues(
            alpha: 0.35 + random.nextDouble() * 0.5,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.now != now;
}

class _Moon extends StatelessWidget {
  const _Moon(this.data);

  final HomeWidgetData data;

  @override
  Widget build(BuildContext context) => ClockBuilder(
    builder: (context, now) => Center(
      child: CustomPaint(
        size: const Size.square(58),
        painter: _MoonPainter(moonPhase(now)),
      ),
    ),
  );
}

class _MoonPainter extends CustomPainter {
  const _MoonPainter(this.phase);

  final double phase;

  /// Where the seas and craters are: x, y, radius and how dark.
  static const _marks = [
    (-0.32, -0.38, 0.30, 0.26),
    (0.16, -0.36, 0.22, 0.24),
    (0.36, -0.10, 0.22, 0.22),
    (-0.50, 0.04, 0.27, 0.24),
    (-0.18, -0.08, 0.20, 0.16),
    (0.62, -0.28, 0.11, 0.26),
    (-0.24, 0.36, 0.20, 0.17),
    (0.44, 0.26, 0.14, 0.16),
    (0.10, 0.64, 0.10, 0.12),
    (0.30, 0.52, 0.07, 0.14),
    (-0.02, 0.24, 0.06, 0.12),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final disc = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF2A2A2F));

    final waxing = phase < 0.5;
    final edge = math.cos(phase * 2 * math.pi);
    final lit = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..arcTo(disc, -math.pi / 2, waxing ? math.pi : -math.pi, false);
    // The edge of the shadow is half an ellipse back up to the top.
    final bulge = Rect.fromCenter(
      center: center,
      width: radius * 2 * edge.abs(),
      height: radius * 2,
    );
    final towardsLight = waxing == (edge > 0);
    lit
      ..arcTo(bulge, math.pi / 2, towardsLight ? -math.pi : math.pi, false)
      ..close();

    canvas
      ..save()
      ..clipPath(Path()..addOval(disc))
      ..saveLayer(disc, Paint());
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.15, -0.2),
          colors: [Color(0xFFF1F0EC), Color(0xFFD2D0CA), Color(0xFF9C9A95)],
          stops: [0, 0.65, 1],
        ).createShader(disc),
    );
    for (final (x, y, r, dark) in _marks) {
      canvas.drawCircle(
        center + Offset(x, y) * radius,
        r * radius,
        Paint()
          ..color = const Color(0xFF45454C).withValues(alpha: dark * 1.7)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * radius * 0.32),
      );
    }
    // A layer of its own, because only that also clears what is outside.
    canvas
      ..saveLayer(disc, Paint()..blendMode = BlendMode.dstIn)
      ..drawPath(
        lit,
        Paint()..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.035),
      )
      ..restore()
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_MoonPainter old) => old.phase != phase;
}

class _Calendar extends StatelessWidget {
  const _Calendar(this.data);

  final HomeWidgetData data;

  static const _weekend = Color(0xFFE86A6A);

  @override
  Widget build(BuildContext context) => ClockBuilder(
    builder: (context, now) {
      final days = calendarDays(now, mondayFirst: data.mondayFirst);
      final letters = DateFormat.EEEEE(L.of(context).localeName);
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  for (final day in days.take(7))
                    _cell(letters.format(day), _colorOf(day, soft: true)),
                ],
              ),
            ),
            for (var week = 0; week < 6; week++)
              Expanded(
                child: Row(
                  children: [
                    for (final day in days.skip(week * 7).take(7))
                      _cell(
                        '${day.day}',
                        _colorOf(day, soft: day.month != now.month),
                        today: DateUtils.isSameDay(day, now),
                      ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );

  Color _colorOf(DateTime day, {required bool soft}) =>
      day.weekday >= DateTime.saturday
      ? _weekend.withValues(alpha: soft ? 0.55 : 1)
      : _soft(data, soft ? 0.45 : 0.95);

  Widget _cell(String text, Color color, {bool today = false}) => Expanded(
    child: Center(
      child: Container(
        width: 13,
        alignment: Alignment.center,
        decoration: today
            ? BoxDecoration(
                color: Color(data.foreground),
                borderRadius: BorderRadius.circular(3),
              )
            : null,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          style: TextStyle(
            fontSize: 8.2,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: today ? Color(data.background).withValues(alpha: 1) : color,
          ),
        ),
      ),
    ),
  );
}

String weatherName(L t, WeatherKind kind) => switch (kind) {
  WeatherKind.clear => t.homescreenWeatherClear,
  WeatherKind.partly => t.homescreenWeatherPartly,
  WeatherKind.cloudy => t.homescreenWeatherCloudy,
  WeatherKind.fog => t.homescreenWeatherFog,
  WeatherKind.drizzle => t.homescreenWeatherDrizzle,
  WeatherKind.rain => t.homescreenWeatherRain,
  WeatherKind.snow => t.homescreenWeatherSnow,
  WeatherKind.thunder => t.homescreenWeatherThunder,
};

IconData _weatherIcon(WeatherKind kind, {required bool day}) => switch (kind) {
  WeatherKind.clear => day ? Icons.wb_sunny_rounded : Icons.nightlight_round,
  WeatherKind.partly =>
    day ? Icons.wb_cloudy_rounded : Icons.nights_stay_rounded,
  WeatherKind.cloudy => Icons.cloud_rounded,
  WeatherKind.fog => Icons.foggy,
  WeatherKind.drizzle => Icons.grain_rounded,
  WeatherKind.rain => Icons.water_drop_rounded,
  WeatherKind.snow => Icons.ac_unit_rounded,
  WeatherKind.thunder => Icons.thunderstorm_rounded,
};

class _Weather extends StatelessWidget {
  const _Weather(this.data, this.weather);

  final HomeWidgetData data;
  final WeatherNow? weather;

  String _degrees(double celsius) =>
      '${(data.fahrenheit ? celsius * 9 / 5 + 32 : celsius).round()}°';

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final weather = this.weather;
    final kind = weather == null ? null : weatherKind(weather.code);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _line(
                  data.place.isEmpty ? t.homescreenWidgetWeather : data.place,
                  11,
                  FontWeight.w600,
                  _soft(data),
                ),
              ),
              Icon(
                kind == null
                    ? Icons.cloud_queue_rounded
                    : _weatherIcon(kind, day: weather!.day),
                size: 14,
                color: Color(data.foreground),
              ),
            ],
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                weather == null ? '–°' : _degrees(weather.temperature),
                style: const TextStyle(
                  fontSize: 27,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          _line(
            kind != null
                ? weatherName(t, kind)
                : data.weatherKey == null
                ? t.homescreenPickPlace
                : t.homescreenWeatherLoading,
            11,
            FontWeight.w700,
            Color(data.foreground),
          ),
          if (weather != null)
            _line(
              '↑ ${_degrees(weather.high)}  ↓ ${_degrees(weather.low)}  '
              '${weather.rainChance}%',
              10,
              FontWeight.w500,
              _soft(data),
            ),
        ],
      ),
    );
  }
}

Widget _line(String text, double size, FontWeight weight, Color color) => Text(
  text,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(
    fontSize: size,
    height: 1.35,
    fontWeight: weight,
    color: color,
  ),
);

class _Media extends StatelessWidget {
  const _Media(this.data, this.media, this.actions);

  final HomeWidgetData data;
  final MediaNow? media;
  final HomeActions? actions;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final media = this.media;
    final color = Color(data.foreground);
    VoidCallback? press(String action) =>
        actions == null || media == null ? null : () => actions!.media(action);
    return Stack(
      fit: StackFit.expand,
      children: [
        CoverGlow(tint: media?.tint),
        Padding(
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CoverArt(media: media, size: 64),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _line(
                                media?.title ?? t.homescreenNothingPlaying,
                                14,
                                FontWeight.w700,
                                color,
                              ),
                              _line(
                                media?.artist ?? '',
                                11,
                                FontWeight.w500,
                                _soft(data),
                              ),
                            ],
                          ),
                        ),
                        Pressable(
                          onTap: press('previous'),
                          tooltip: t.homescreenPreviousSong,
                          child: Icon(
                            Icons.skip_previous_rounded,
                            size: 20,
                            color: color,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Pressable(
                          onTap: press('toggle'),
                          tooltip: t.homescreenPlayPause,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color.withValues(alpha: 0.14),
                            ),
                            child: Icon(
                              media?.playing == true
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 17,
                              color: color,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Pressable(
                          onTap: press('next'),
                          tooltip: t.homescreenNextSong,
                          child: Icon(
                            Icons.skip_next_rounded,
                            size: 20,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                    SongProgress(
                      media: media,
                      accent: Color(data.accent),
                      color: color,
                      onSeek: actions == null
                          ? null
                          : (position) => actions!.media('seek', position),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The bar with the time played and the length of a song under it.
class SongProgress extends StatelessWidget {
  const SongProgress({
    super.key,
    required this.media,
    required this.accent,
    required this.color,
    this.onSeek,
    this.showTimes = true,
  });

  final MediaNow? media;
  final Color accent;
  final Color color;

  /// In milliseconds.
  final ValueChanged<double>? onSeek;
  final bool showTimes;

  @override
  Widget build(BuildContext context) => ClockBuilder(
    seconds: media?.playing == true,
    builder: (context, now) {
      final length = media?.length ?? Duration.zero;
      final position = media?.at(now) ?? Duration.zero;
      final known = length > Duration.zero;
      final style = TextStyle(
        fontSize: 9.5,
        height: 1.1,
        color: color.withValues(alpha: 0.7),
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SlimBar(
            value: known ? position.inMilliseconds / length.inMilliseconds : 0,
            color: accent,
            track: color.withValues(alpha: 0.24),
            onChanged: onSeek == null || !known
                ? null
                : (value) => onSeek!(value * length.inMilliseconds),
          ),
          if (showTimes)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(media == null ? '' : formatLength(position), style: style),
                Text(known ? formatLength(length) : '', style: style),
              ],
            ),
        ],
      );
    },
  );
}

class _Clock extends StatelessWidget {
  const _Clock(this.data);

  final HomeWidgetData data;

  @override
  Widget build(BuildContext context) => ClockBuilder(
    seconds: data.seconds,
    builder: (context, now) {
      final locale = L.of(context).localeName;
      final time = data.seconds
          ? DateFormat.Hms(locale)
          : DateFormat.Hm(locale);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              child: Text(
                time.format(now),
                style: const TextStyle(
                  fontSize: 50,
                  height: 1.05,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 2),
            _line(
              DateFormat.MMMMEEEEd(locale).format(now),
              13,
              FontWeight.w500,
              _soft(data),
            ),
          ],
        ),
      );
    },
  );
}

class _AnalogClock extends StatelessWidget {
  const _AnalogClock(this.data);

  final HomeWidgetData data;

  @override
  Widget build(BuildContext context) => ClockBuilder(
    seconds: data.seconds,
    builder: (context, now) => CustomPaint(
      painter: _HandsPainter(
        now,
        Color(data.foreground),
        Color(data.accent),
        seconds: data.seconds,
      ),
    ),
  );
}

class _HandsPainter extends CustomPainter {
  const _HandsPainter(
    this.now,
    this.color,
    this.accent, {
    required this.seconds,
  });

  final DateTime now;
  final Color color;
  final Color accent;
  final bool seconds;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 10;
    void hand(double turn, double from, double to, double width, Color color) {
      final direction = Offset.fromDirection(turn * 2 * math.pi - math.pi / 2);
      canvas.drawLine(
        center + direction * radius * from,
        center + direction * radius * to,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
    }

    for (var i = 0; i < 12; i++) {
      final quarter = i % 3 == 0;
      hand(
        i / 12,
        quarter ? 0.86 : 0.93,
        1,
        quarter ? 2.2 : 1.4,
        color.withValues(alpha: quarter ? 0.9 : 0.45),
      );
    }
    final minute = now.minute + now.second / 60;
    hand((now.hour % 12 + minute / 60) / 12, 0, 0.52, 4, color);
    hand(minute / 60, 0, 0.78, 2.8, color);
    if (seconds) hand(now.second / 60, -0.14, 0.84, 1.2, accent);
    canvas.drawCircle(center, 3.2, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_HandsPainter old) => true;
}

class _System extends StatelessWidget {
  const _System(this.data, this.live);

  final HomeWidgetData data;
  final HomeLive live;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          _dial(Icons.memory_rounded, t.homescreenCpu, live.cpu),
          _dial(Icons.storage_rounded, t.homescreenMemory, live.memory),
          if (live.battery != null)
            _dial(
              live.charging
                  ? Icons.battery_charging_full_rounded
                  : Icons.battery_full_rounded,
              t.homescreenBattery,
              live.battery,
            ),
        ],
      ),
    );
  }

  Widget _dial(IconData icon, String name, double? value) => Expanded(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox.square(
          dimension: 52,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: value ?? 0,
                strokeWidth: 4.5,
                strokeCap: StrokeCap.round,
                color: Color(data.accent),
                backgroundColor: _soft(data, 0.16),
              ),
              Icon(icon, size: 19, color: Color(data.foreground)),
            ],
          ),
        ),
        const SizedBox(height: 7),
        _line(
          value == null ? '–' : '${(value * 100).round()}%',
          12,
          FontWeight.w700,
          Color(data.foreground),
        ),
        _line(name, 9.5, FontWeight.w500, _soft(data)),
      ],
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.data);

  final HomeWidgetData data;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(14),
    child: Text(
      data.text.isEmpty ? L.of(context).homescreenNoteEmpty : data.text,
      overflow: TextOverflow.fade,
      style: TextStyle(
        fontSize: 14,
        height: 1.35,
        fontWeight: FontWeight.w500,
        color: data.text.isEmpty ? _soft(data, 0.5) : null,
      ),
    ),
  );
}

class _Photo extends StatelessWidget {
  const _Photo(this.data);

  final HomeWidgetData data;

  @override
  Widget build(BuildContext context) {
    final empty = Center(
      child: Icon(Icons.image_rounded, size: 56, color: _soft(data, 0.4)),
    );
    if (data.path.isEmpty) return empty;
    return Image.file(
      File(data.path),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => empty,
    );
  }
}
