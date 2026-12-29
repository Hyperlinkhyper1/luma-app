import 'dart:io';

import 'package:flutter/services.dart';

import 'windows_desktop.dart';

/// What the plugin asks of Windows. Answers are null when it has none.
abstract class HomescreenNative {
  static HomescreenNative? forThisDevice() =>
      Platform.isWindows ? const WindowsHomescreenNative() : null;

  Future<Map<dynamic, dynamic>?> media(String? coverKey);
  Future<void> controlMedia(String action, {double position = 0});
  Future<double?> volume();
  Future<void> setVolume(double level);
  Future<List<Map<dynamic, dynamic>>> apps();

  /// `width`, `height` and premultiplied BGRA `pixels`.
  Future<Map<dynamic, dynamic>?> icon(String target);
  Future<List<Map<dynamic, dynamic>>> windows();
  Future<Map<dynamic, dynamic>?> system();
  Future<void> hideDesktopIcons(bool hide);

  /// Whether the taskbar hides itself because of luma afterwards. [ours] says
  /// it already did. With [remove] the mouse can't bring it back either.
  Future<bool> hideTaskbar(
    bool hide, {
    required bool remove,
    required bool ours,
  });

  /// The main screen in logical pixels, and the picture behind it.
  Size screenSize();
  String? wallpaper();

  /// What the Windows taskbar covers of the main screen.
  ({double top, double bottom}) taskbar();
  void open(String target);
}

class WindowsHomescreenNative implements HomescreenNative {
  const WindowsHomescreenNative();

  static const _channel = MethodChannel('luma/homescreen');

  Future<List<Map<dynamic, dynamic>>> _list(String method) async =>
      (await _channel.invokeListMethod<Map<dynamic, dynamic>>(method)) ??
      const [];

  @override
  Future<Map<dynamic, dynamic>?> media(String? coverKey) => _channel
      .invokeMapMethod<dynamic, dynamic>('media', {'coverKey': coverKey ?? ''});

  @override
  Future<void> controlMedia(String action, {double position = 0}) => _channel
      .invokeMethod('controlMedia', {'action': action, 'position': position});

  @override
  Future<double?> volume() => _channel.invokeMethod<double>('volume');

  @override
  Future<void> setVolume(double level) =>
      _channel.invokeMethod('setVolume', {'level': level});

  @override
  Future<List<Map<dynamic, dynamic>>> apps() => _list('apps');

  @override
  Future<Map<dynamic, dynamic>?> icon(String target) =>
      _channel.invokeMapMethod<dynamic, dynamic>('icon', {'target': target});

  @override
  Future<List<Map<dynamic, dynamic>>> windows() => _list('windows');

  @override
  Future<Map<dynamic, dynamic>?> system() =>
      _channel.invokeMapMethod<dynamic, dynamic>('system');

  @override
  Future<void> hideDesktopIcons(bool hide) =>
      _channel.invokeMethod('hideDesktopIcons', {'hide': hide});

  @override
  Future<bool> hideTaskbar(
    bool hide, {
    required bool remove,
    required bool ours,
  }) async {
    windowsTaskbarRemoved = remove;
    return await _channel.invokeMethod<bool>('hideTaskbar', {
          'hide': hide,
          'remove': remove,
          'ours': ours,
        }) ??
        false;
  }

  @override
  Size screenSize() => mainScreen().logicalSize;

  @override
  String? wallpaper() => wallpaperPath();

  @override
  ({double top, double bottom}) taskbar() => windowsTaskbar();

  @override
  void open(String target) => openTarget(target);
}
