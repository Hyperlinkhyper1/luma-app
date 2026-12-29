import 'dart:async';
import 'dart:convert';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:win32/win32.dart' show GetForegroundWindow, SetForegroundWindow;

import '../../../../../l10n/current_l.dart';
import '../homescreen_live.dart';
import '../homescreen_repository.dart';
import '../native/windows_desktop.dart';
import 'homescreen_feed.dart';
import 'homescreen_window.dart';

class _DesktopWindow {
  WindowController? controller;
  bool opening = false;
  bool ready = false;
  String? sentState;
  String? sentLive;
  Uint8List? sentCover;
}

/// The main window's side of the homescreen: opens its windows while it is
/// on, and keeps them and Windows' own icons and taskbar up to date.
class HomescreenController {
  HomescreenController(this.repository, this.feed);

  final HomescreenRepository repository;
  final HomescreenFeed feed;

  final _windows = {
    for (final role in HomescreenRole.values) role: _DesktopWindow(),
  };
  Timer? _syncTimer;
  Timer? _watch;
  bool _started = false;
  bool _disposed = false;
  bool? _iconsHidden;
  ({bool hide, bool remove})? _taskbar;

  /// Starts showing the homescreen when it was on. Windows only.
  Future<void> start() async {
    if (_started || repository.native == null) return;
    _started = true;
    await repository.load();
    if (_disposed) return;
    unawaited(homescreenMainChannel.setMethodCallHandler(_onCall));
    repository.addListener(_schedule);
    feed.addListener(_sendLive);
    _watch = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!repository.enabled) return;
      feed.paused = fullScreenInFront();
      // Explorer makes a new taskbar when it starts again.
      if (_taskbar?.remove ?? false) unawaited(_syncTaskbar(again: true));
    });
    _schedule();
  }

  /// The language changed.
  void refresh() {
    if (_started && repository.loaded) _schedule();
  }

  bool _wanted(HomescreenRole role) {
    if (!repository.enabled) return false;
    final bar = repository.layout.taskbar;
    return switch (role) {
      HomescreenRole.desktop =>
        repository.layout.items.isNotEmpty ||
            (bar.enabled && !bar.staysVisible),
      HomescreenRole.taskbar => bar.enabled && bar.staysVisible,
    };
  }

  /// Gathers changes that come close together, such as a drag.
  void _schedule() {
    if (_disposed) return;
    _syncTimer ??= Timer(const Duration(milliseconds: 60), () {
      _syncTimer = null;
      unawaited(_sync());
    });
  }

  Future<void> _sync() async {
    if (_disposed) return;
    if (repository.enabled) {
      feed.start(this);
    } else {
      feed
        ..stop(this)
        ..paused = false;
    }
    for (final role in HomescreenRole.values) {
      unawaited(_syncWindow(role));
    }
    await _syncWindows();
  }

  /// What the user let luma do to the desktop itself.
  Future<void> _syncWindows() async {
    final native = repository.native!;
    final icons = repository.enabled && repository.hideDesktopIcons;
    try {
      if (icons != (_iconsHidden ?? false)) {
        _iconsHidden = icons;
        await native.hideDesktopIcons(icons);
      }
    } catch (error) {
      debugPrint('The desktop could not be changed: $error');
    }
    await _syncTaskbar();
  }

  Future<void> _syncTaskbar({bool again = false}) async {
    final bar = repository.layout.taskbar;
    final remove = repository.enabled && bar.enabled && bar.replacesWindows;
    // Never without a taskbar: luma's own has to be there first.
    if (remove && !_windows[HomescreenRole.taskbar]!.ready) return;
    final wanted = (
      hide: remove || (repository.enabled && repository.hideTaskbar),
      remove: remove,
    );
    if (wanted == _taskbar && !again) return;
    _taskbar = wanted;
    try {
      repository.taskbarChanged = await repository.native!.hideTaskbar(
        wanted.hide,
        remove: wanted.remove,
        ours: repository.taskbarChanged,
      );
    } catch (error) {
      debugPrint('The Windows taskbar could not be changed: $error');
    }
  }

  Future<void> _syncWindow(HomescreenRole role) async {
    final window = _windows[role]!;
    final state = HomescreenState(
      visible: _wanted(role),
      locale: currentLocale.languageCode,
      layout: repository.layout,
    );
    if (window.controller == null) {
      if (state.visible && !window.opening) await _open(role, state);
      return;
    }
    if (!window.ready) return;
    final json = jsonEncode(state.toJson());
    if (json == window.sentState) return;
    window.sentState = json;
    try {
      await window.controller!.invokeMethod<void>(homescreenShow, json);
    } catch (_) {
      window.sentState = null;
    }
  }

  Future<void> _open(HomescreenRole role, HomescreenState state) async {
    final window = _windows[role]!..opening = true;
    try {
      // Windows makes every new window of ours the active one, even hidden.
      final before = GetForegroundWindow();
      window.controller = await WindowController.create(
        WindowConfiguration(
          hiddenAtLaunch: true,
          arguments: jsonEncode({
            'kind': homescreenWindowKind,
            'role': role.name,
            // The rest follows once it is ready: it can be long.
            'locale': state.locale,
          }),
        ),
      );
      if (before != 0 && GetForegroundWindow() != before) {
        SetForegroundWindow(before);
      }
    } catch (error) {
      debugPrint('The homescreen could not open: $error');
    } finally {
      window.opening = false;
    }
    // It may have been ready before its controller got back here.
    _schedule();
  }

  void _sendLive() {
    final live = feed.value;
    final map = live.toMap();
    final cover = live.media?.cover;
    if (live.media case final media?) {
      map['media'] = media.toMap()..remove('cover');
    }
    final summary = _summary(live);
    for (final role in HomescreenRole.values) {
      final window = _windows[role]!;
      if (!window.ready || window.controller == null || !_wanted(role)) {
        continue;
      }
      final newCover = !identical(cover, window.sentCover);
      if (summary == window.sentLive && !newCover) continue;
      window
        ..sentLive = summary
        ..sentCover = cover;
      unawaited(
        window.controller!
            .invokeMethod<void>(homescreenLive, {
              ...map,
              if (newCover) 'cover': cover,
            })
            .catchError((_) {
              window
                ..sentLive = null
                ..sentCover = null;
            }),
      );
    }
  }

  /// What can be seen of [live], so nothing is redrawn for less. A song that
  /// plays on is no change: the windows count along themselves.
  static String _summary(HomeLive live) {
    final media = live.media;
    int? percent(double? value) => value == null ? null : (value * 100).round();
    return jsonEncode([
      if (media != null) ...[
        media.title,
        media.artist,
        media.playing,
        media.length.inSeconds,
        media.shuffle,
        media.repeat,
        media.tint,
        (media.playing
                ? media.measuredAt - media.position.inMilliseconds
                : media.position.inMilliseconds) ~/
            1500,
      ],
      percent(live.volume),
      percent(live.cpu),
      percent(live.memory),
      percent(live.battery),
      live.charging,
      for (final entry in live.weather.entries)
        [entry.key, entry.value.toMap()],
      for (final window in live.windows) window.toMap(),
    ]);
  }

  Future<dynamic> _onCall(MethodCall call) async {
    switch (call.method) {
      case homescreenReady:
        final role = HomescreenRole.values.byName(call.arguments as String);
        _windows[role]!
          ..ready = true
          ..sentState = null
          ..sentLive = null
          ..sentCover = null;
        _schedule();
        _sendLive();
      case homescreenMedia:
        final arguments = call.arguments as Map;
        unawaited(
          feed.control(
            arguments['action'] as String,
            (arguments['amount'] as num).toDouble(),
          ),
        );
      default:
        throw MissingPluginException('Unknown homescreen call ${call.method}');
    }
    return null;
  }

  /// Takes everything off the desktop, for when the plugin is removed.
  Future<void> turnOff() async {
    if (repository.native == null) return;
    await repository.load();
    repository.enabled = false;
    await _sync();
    await repository.save();
  }

  void dispose() {
    _disposed = true;
    _syncTimer?.cancel();
    _watch?.cancel();
    repository.removeListener(_schedule);
    feed
      ..removeListener(_sendLive)
      ..stop(this);
  }
}
