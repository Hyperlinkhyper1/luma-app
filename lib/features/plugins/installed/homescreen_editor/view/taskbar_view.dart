import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../l10n/app_localizations.dart';
import '../homescreen_live.dart';
import '../homescreen_models.dart';
import 'clock_builder.dart';
import 'home_widget_view.dart';
import 'icon_view.dart';
import 'player_parts.dart';

const kNothingCovered = (top: 0.0, bottom: 0.0);

/// The room a taskbar design takes on a screen: one part, or a few loose ones.
/// Desktop windows are cut to these, so they have to match what is drawn.
class TaskbarMetrics {
  const TaskbarMetrics._(this.parts, this.radius, this.reserved);

  /// [covered] is what the Windows taskbar takes; bars stay clear of it.
  factory TaskbarMetrics(
    TaskbarConfig bar,
    HomeLive live,
    Size screen, {
    ({double top, double bottom}) covered = kNothingCovered,
  }) {
    final height = bar.size;
    final full =
        bar.design == TaskbarDesign.classic ||
        bar.design == TaskbarDesign.retro ||
        bar.design == TaskbarDesign.minimal;
    final margin = full ? 0.0 : 12.0;
    final top = bar.atTop
        ? covered.top + margin
        : screen.height - covered.bottom - margin - height;
    final reserved = height + margin * 2;

    Rect centered(double width) {
      final fitting = math.min(width, screen.width - margin * 2);
      return Rect.fromLTWH((screen.width - fitting) / 2, top, fitting, height);
    }

    final buttons = barButtons(bar, live).length + (bar.showStart ? 1 : 0);
    final step = buttonSize(bar) + buttonGap(bar);
    switch (bar.design) {
      case TaskbarDesign.classic || TaskbarDesign.retro:
        return TaskbarMetrics._(
          [Rect.fromLTWH(0, top, screen.width, height)],
          0,
          reserved,
        );
      case TaskbarDesign.minimal:
        return TaskbarMetrics._(
          [Rect.fromLTWH(0, top, screen.width, height)],
          0,
          reserved,
        );
      case TaskbarDesign.dock:
        return TaskbarMetrics._(
          [centered(math.max(1, buttons) * step + buttonGap(bar) * 2)],
          bar.radius,
          reserved,
        );
      case TaskbarDesign.player:
        return TaskbarMetrics._([centered(960)], bar.radius, reserved);
      case TaskbarDesign.islands:
        final side = height * 3.4;
        final start = height;
        final room = screen.width - margin * 2 - side * 2 - 40;
        final apps = math.min(
          math.max(1, barButtons(bar, live).length) * step + buttonGap(bar) * 2,
          room,
        );
        return TaskbarMetrics._(
          [
            if (bar.showStart) Rect.fromLTWH(margin, top, start, height),
            Rect.fromLTWH((screen.width - apps) / 2, top, apps, height),
            Rect.fromLTWH(screen.width - margin - side, top, side, height),
          ],
          bar.radius,
          reserved,
        );
    }
  }

  final List<Rect> parts;
  final double radius;

  /// How much of the screen it needs along its edge.
  final double reserved;
}

double buttonSize(TaskbarConfig bar) =>
    bar.design == TaskbarDesign.minimal ? bar.size * 0.6 : bar.size * 0.68;

double buttonGap(TaskbarConfig bar) => bar.size * 0.14;

/// A pinned shortcut, a program that is open, or both.
class BarButton {
  const BarButton({this.pin, this.windows = const []});

  final HomeShortcut? pin;
  final List<RunningWindow> windows;

  String get name => pin?.name ?? windows.first.title;
  bool get active => windows.any((window) => window.active);
}

/// Pins first, each with its open windows, then what else is open.
List<BarButton> barButtons(TaskbarConfig bar, HomeLive live) {
  final programs = <String, List<RunningWindow>>{};
  if (bar.showRunning) {
    for (final window in live.windows) {
      programs.putIfAbsent(programKey(window.program), () => []).add(window);
    }
  }
  return [
    for (final pin in bar.pins)
      BarButton(
        pin: pin,
        windows:
            programs.remove(programKey(pin.target)) ??
            programs.remove(pin.name.toLowerCase()) ??
            const [],
      ),
    for (final windows in programs.values) BarButton(windows: windows),
  ];
}

/// A program's bare file name. The apps list names most programs by an id
/// that ends in it, or else by a name that is the same.
String programKey(String program) {
  final name = program.toLowerCase().split(RegExp(r'[\\/]')).last;
  return name.endsWith('.exe') ? name.substring(0, name.length - 4) : name;
}

/// Draws a taskbar over a whole screen of [screen]; what isn't bar is empty.
class TaskbarView extends StatelessWidget {
  const TaskbarView({
    super.key,
    required this.bar,
    required this.live,
    required this.screen,
    this.covered = kNothingCovered,
    this.actions,
  });

  final TaskbarConfig bar;
  final HomeLive live;
  final Size screen;
  final ({double top, double bottom}) covered;
  final HomeActions? actions;

  Color get _color => Color(bar.foreground);

  @override
  Widget build(BuildContext context) {
    final metrics = TaskbarMetrics(bar, live, screen, covered: covered);
    final contents = switch (bar.design) {
      TaskbarDesign.dock => [_buttons(context, start: bar.showStart)],
      TaskbarDesign.classic => [_classic(context)],
      TaskbarDesign.retro => [_retro(context)],
      TaskbarDesign.minimal => [_minimal(context)],
      TaskbarDesign.player => [_Player(bar, live, actions)],
      TaskbarDesign.islands => [
        if (bar.showStart) Center(child: _start(context)),
        _buttons(context),
        _status(),
      ],
    };
    return MediaQuery.withNoTextScaling(
      child: DefaultTextStyle.merge(
        style: TextStyle(color: _color, decoration: TextDecoration.none),
        child: Stack(
          children: [
            for (final (i, part) in metrics.parts.indexed)
              Positioned.fromRect(
                rect: part,
                child: _panel(metrics.radius, contents[i]),
              ),
          ],
        ),
      ),
    );
  }

  Widget _panel(double radius, Widget child) {
    final background = Color(bar.background).withValues(alpha: bar.opacity);
    final light = Color.lerp(Color(bar.background), Colors.white, 0.55)!;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
        border: switch (bar.design) {
          TaskbarDesign.retro => Border(
            top: BorderSide(color: light, width: 2),
          ),
          TaskbarDesign.classic || TaskbarDesign.minimal => null,
          _ => Border.all(color: _color.withValues(alpha: 0.08)),
        },
      ),
      child: child,
    );
  }

  Widget _start(BuildContext context) => _BarIcon(
    size: buttonSize(bar),
    name: L.of(context).homescreenStart,
    accent: Color(bar.accent),
    onTap: actions?.startMenu,
    child: _StartMark(size: buttonSize(bar) * 0.62, color: _color),
  );

  Widget _button(BarButton button) {
    final size = buttonSize(bar);
    final icon = button.pin?.icon;
    return _BarIcon(
      size: size,
      name: button.name,
      accent: Color(bar.accent),
      open: button.windows.isNotEmpty,
      active: button.active,
      onTap: actions == null ? null : () => _press(button),
      child: icon != null
          ? IconView(design: icon, size: size * 0.86)
          : IconView(
              design: button.windows.first.icon == null
                  ? IconDesign.symbol('apps')
                  : IconDesign.picture(button.windows.first.icon!),
              size: size * 0.8,
            ),
    );
  }

  /// Opens a pin, shows its window, or goes round when it has a few.
  void _press(BarButton button) {
    final windows = button.windows;
    if (windows.isEmpty) {
      actions!.open(button.pin!.target);
      return;
    }
    final front = windows.indexWhere((window) => window.active);
    actions!.toggleWindow(
      front < 0 || windows.length == 1
          ? windows.first
          : windows[(front + 1) % windows.length],
    );
  }

  Widget _buttons(
    BuildContext context, {
    bool start = false,
    Alignment alignment = Alignment.center,
  }) => Align(
    alignment: alignment,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          SizedBox(width: buttonGap(bar) / 2),
          for (final child in [
            if (start) _start(context),
            for (final button in barButtons(bar, live)) _button(button),
          ])
            Padding(
              padding: EdgeInsets.symmetric(horizontal: buttonGap(bar) / 2),
              child: child,
            ),
          SizedBox(width: buttonGap(bar) / 2),
        ],
      ),
    ),
  );

  Widget _battery() {
    final battery = live.battery;
    if (battery == null) return const SizedBox.shrink();
    return _tappable(
      actions?.quickSettings,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            live.charging
                ? Icons.battery_charging_full_rounded
                : battery < 0.2
                ? Icons.battery_alert_rounded
                : Icons.battery_full_rounded,
            size: math.min(18, bar.size * 0.4),
            color: _color,
          ),
          Text(
            '${(battery * 100).round()}%',
            style: TextStyle(fontSize: math.min(12, bar.size * 0.3)),
          ),
        ],
      ),
    );
  }

  static Widget _tappable(VoidCallback? onTap, Widget child) =>
      onTap == null ? child : Pressable(onTap: onTap, grow: 1, child: child);

  Widget _time({bool oneLine = false, TextAlign align = TextAlign.right}) =>
      _tappable(
        actions?.notifications,
        ClockBuilder(
          builder: (context, now) {
            final locale = L.of(context).localeName;
            final time = DateFormat.Hm(locale).format(now);
            final size = math.min(13.0, bar.size * 0.34);
            return Text(
              oneLine
                  ? '${DateFormat.MMMEd(locale).format(now)}   $time'
                  : '$time\n${DateFormat.yMd(locale).format(now)}',
              textAlign: align,
              maxLines: oneLine ? 1 : 2,
              style: TextStyle(
                fontSize: size,
                height: 1.3,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            );
          },
        ),
      );

  Widget _status() => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            _battery(),
            const SizedBox(width: 12),
            _time(oneLine: bar.size < 44),
          ],
        ),
      ),
    ),
  );

  Widget _classic(BuildContext context) => Row(
    children: [
      if (bar.showStart)
        Padding(
          padding: EdgeInsets.only(left: buttonGap(bar)),
          child: _start(context),
        ),
      Expanded(child: _buttons(context, alignment: Alignment.centerLeft)),
      _status(),
    ],
  );

  Widget _minimal(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Stack(
      children: [
        _buttons(
          context,
          start: bar.showStart,
          alignment: Alignment.centerLeft,
        ),
        Center(child: _time(oneLine: true)),
        Align(alignment: Alignment.centerRight, child: _battery()),
      ],
    ),
  );

  Widget _retro(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
    child: Row(
      children: [
        if (bar.showStart)
          _Bevel(
            base: Color(bar.background),
            onTap: actions?.startMenu,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              child: Row(
                children: [
                  _StartMark(size: bar.size * 0.36, color: Color(bar.accent)),
                  const SizedBox(width: 7),
                  Text(
                    L.of(context).homescreenStart,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(width: 6),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final button in barButtons(bar, live))
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: _Bevel(
                      base: Color(bar.background),
                      sunken: button.active,
                      onTap: actions == null ? null : () => _press(button),
                      child: SizedBox(
                        width: 150,
                        child: Row(
                          children: [
                            const SizedBox(width: 6),
                            IconView(
                              design:
                                  button.pin?.icon ??
                                  (button.windows.first.icon == null
                                      ? IconDesign.symbol('apps')
                                      : IconDesign.picture(
                                          button.windows.first.icon!,
                                        )),
                              size: bar.size * 0.42,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                button.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: button.active
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        _Bevel(base: Color(bar.background), sunken: true, child: _status()),
      ],
    ),
  );
}

/// Four soft tiles; the Windows logo is Microsoft's.
class _StartMark extends StatelessWidget {
  const _StartMark({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.grid_view_rounded, size: size, color: color);
}

class _BarIcon extends StatelessWidget {
  const _BarIcon({
    required this.size,
    required this.name,
    required this.accent,
    required this.child,
    this.onTap,
    this.open = false,
    this.active = false,
  });

  final double size;
  final String name;
  final Color accent;
  final Widget child;
  final VoidCallback? onTap;
  final bool open;
  final bool active;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    tooltip: name,
    grow: 1.12,
    child: SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          child,
          if (open)
            Positioned(
              bottom: -size * 0.13,
              child: Container(
                width: active ? size * 0.36 : size * 0.11,
                height: size * 0.08,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(size),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Bevel extends StatelessWidget {
  const _Bevel({
    required this.base,
    required this.child,
    this.sunken = false,
    this.onTap,
  });

  final Color base;
  final Widget child;
  final bool sunken;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final light = Color.lerp(base, Colors.white, 0.6)!;
    final dark = Color.lerp(base, Colors.black, 0.5)!;
    final upper = BorderSide(color: sunken ? dark : light, width: 2);
    final lower = BorderSide(color: sunken ? light : dark, width: 2);
    return Pressable(
      onTap: onTap,
      grow: 1,
      child: Container(
        height: double.infinity,
        decoration: BoxDecoration(
          color: base,
          border: Border(top: upper, left: upper, bottom: lower, right: lower),
        ),
        child: child,
      ),
    );
  }
}

class _Player extends StatelessWidget {
  const _Player(this.bar, this.live, this.actions);

  final TaskbarConfig bar;
  final HomeLive live;
  final HomeActions? actions;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final media = live.media;
    final color = Color(bar.foreground);
    final accent = Color(bar.accent);
    final unit = bar.size / 94;
    VoidCallback? press(String action) =>
        actions == null || media == null ? null : () => actions!.media(action);
    Widget small(
      IconData icon,
      String name,
      String action, {
      bool on = false,
    }) => Padding(
      padding: EdgeInsets.symmetric(horizontal: 4 * unit),
      child: Pressable(
        onTap: press(action),
        tooltip: name,
        child: Icon(icon, size: 22 * unit, color: on ? accent : color),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        CoverGlow(tint: media?.tint),
        Row(
          children: [
            CoverArt(media: media, size: bar.size),
            SizedBox(width: 20 * unit),
            Pressable(
              onTap: press('toggle'),
              tooltip: t.homescreenPlayPause,
              child: Container(
                width: 40 * unit,
                height: 40 * unit,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.14),
                ),
                child: Icon(
                  media?.playing == true
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 24 * unit,
                  color: color,
                ),
              ),
            ),
            SizedBox(width: 12 * unit),
            small(
              Icons.skip_previous_rounded,
              t.homescreenPreviousSong,
              'previous',
            ),
            small(Icons.skip_next_rounded, t.homescreenNextSong, 'next'),
            small(
              Icons.repeat_rounded,
              t.homescreenRepeat,
              'repeat',
              on: media?.repeat == true,
            ),
            small(
              Icons.shuffle_rounded,
              t.homescreenShuffle,
              'shuffle',
              on: media?.shuffle == true,
            ),
            SizedBox(width: 24 * unit),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: media?.title ?? t.homescreenNothingPlaying,
                      children: [
                        if ((media?.artist ?? '').isNotEmpty)
                          TextSpan(
                            text: '  –  ${media!.artist}',
                            style: TextStyle(
                              color: color.withValues(alpha: 0.6),
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: math.max(11, 14 * unit),
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SongProgress(
                    showTimes: bar.size >= 56,
                    media: media,
                    accent: accent,
                    color: color,
                    onSeek: actions == null
                        ? null
                        : (position) => actions!.media('seek', position),
                  ),
                ],
              ),
            ),
            SizedBox(width: 32 * unit),
            Icon(
              live.volume == 0
                  ? Icons.volume_off_rounded
                  : Icons.volume_up_rounded,
              size: 19 * unit,
              color: color,
            ),
            SizedBox(width: 10 * unit),
            SizedBox(
              width: 94 * unit,
              child: SlimBar(
                value: live.volume ?? 0,
                color: color,
                track: color.withValues(alpha: 0.24),
                onChanged: actions == null
                    ? null
                    : (value) => actions!.media('volume', value),
              ),
            ),
            SizedBox(width: 26 * unit),
          ],
        ),
      ],
    );
  }
}
