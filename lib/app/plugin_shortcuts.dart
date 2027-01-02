import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../profiles/luma_profiles.dart';
import 'home_widgets.dart';

/// Where a plugin's shortcut can be put.
enum ShortcutPlace { desktop, taskbar, homeScreen }

/// What came of adding a shortcut. [declined] is the user's own no to Windows.
enum ShortcutResult { done, declined, failed }

/// A plugin as its shortcut shows it.
typedef ShortcutPlugin = ({String id, String name, IconData icon});

/// Shortcuts that open luma on one plugin: on the Windows desktop and
/// taskbar, or as an icon on an Android home screen.
///
/// Nothing is stored here about which ones exist. [read] asks the system each
/// time, because the user can also delete, rename or unpin them there.
class PluginShortcuts {
  PluginShortcuts._() {
    if (_windows) _channel.setMethodCallHandler(_handleCall);
  }

  @visibleForTesting
  PluginShortcuts.forTesting();

  static final PluginShortcuts instance = PluginShortcuts._();

  static const _channel = MethodChannel('luma/shortcuts');
  static const _androidChannel = MethodChannel('luma/home_widgets');

  static bool get _windows => !kIsWeb && Platform.isWindows;

  /// The places this device has; empty where luma can't make shortcuts.
  List<ShortcutPlace> get places => _windows
      ? const [ShortcutPlace.desktop, ShortcutPlace.taskbar]
      : PluginHomeWidgets.supported
      ? const [ShortcutPlace.homeScreen]
      : const [];

  final _launches = StreamController<String>.broadcast();

  /// Plugin ids from shortcuts opened while luma is already running. On
  /// Android these arrive through [PluginHomeWidgets.launches].
  Stream<String> get launches => _launches.stream;

  Future<dynamic> _handleCall(MethodCall call) async {
    if (call.method == 'openPlugin' && call.arguments is String) {
      _launches.add(call.arguments as String);
    }
    return null;
  }

  /// The plugin whose shortcut started luma, if any. Returned once.
  Future<String?> takeLaunchPlugin() async {
    if (!_windows) return null;
    try {
      return await _channel.invokeMethod<String>('takeLaunchPlugin');
    } catch (_) {
      return null;
    }
  }

  /// The plugins that have a shortcut now, for each of [places].
  Future<Map<ShortcutPlace, Set<String>>> read() async {
    try {
      if (_windows) {
        final found = await _channel.invokeMapMethod<String, List<Object?>>(
          'list',
        );
        return {
          for (final place in places)
            place: {...?found?[place.name]?.whereType<String>()},
        };
      }
      final pinned = await _androidChannel.invokeListMethod<String>(
        'pinnedShortcuts',
      );
      return {
        ShortcutPlace.homeScreen: {...?pinned},
      };
    } catch (_) {
      return const {};
    }
  }

  /// On Android done means the launcher was asked, which then asks the user.
  /// For the taskbar this waits until the user has answered Windows.
  Future<ShortcutResult> add(ShortcutPlace place, ShortcutPlugin plugin) async {
    try {
      if (place == ShortcutPlace.homeScreen) {
        final asked = await _androidChannel.invokeMethod<bool>('pinShortcut', {
          'id': plugin.id,
          'name': plugin.name,
          'png': await PluginHomeWidgets.renderIcon(plugin.icon, size: 288),
        });
        return asked == true ? ShortcutResult.done : ShortcutResult.failed;
      }
      final folder = await _folderOf(plugin.id);
      await folder.create(recursive: true);
      final icon = File(p.join(folder.path, 'icon.ico'));
      await icon.writeAsBytes(await renderIco(plugin.icon), flush: true);
      final answer = await _channel.invokeMethod<Object>(
        place == ShortcutPlace.desktop ? 'addDesktop' : 'addTaskbar',
        {
          'id': plugin.id,
          'name': plugin.name,
          'icon': icon.path,
          'folder': folder.path,
        },
      );
      return switch (answer) {
        true || 'done' => ShortcutResult.done,
        'declined' => ShortcutResult.declined,
        _ => ShortcutResult.failed,
      };
    } catch (_) {
      return ShortcutResult.failed;
    }
  }

  /// Whether the shortcut is gone. Android only lets the user remove one.
  Future<bool> remove(ShortcutPlace place, String pluginId) async {
    if (place == ShortcutPlace.homeScreen) return false;
    try {
      return await _channel.invokeMethod<bool>(
            place == ShortcutPlace.desktop ? 'removeDesktop' : 'removeTaskbar',
            {'id': pluginId},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Shows the shortcut [add] made for the taskbar in Explorer, for the user
  /// to pin when Windows didn't let luma do it.
  Future<bool> showForTaskbar(ShortcutPlugin plugin) async {
    try {
      return await _channel.invokeMethod<bool>('showForTaskbar', {
            'id': plugin.id,
            'name': plugin.name,
            'folder': (await _folderOf(plugin.id)).path,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<Directory> _folderOf(String pluginId) async => Directory(
    p.join(
      (await getSharedSupportDirectory()).path,
      'plugin_shortcuts',
      pluginId.replaceAll(RegExp('[^a-z0-9_-]'), '_'),
    ),
  );

  static const _icoSizes = [16, 24, 32, 48, 64, 256];

  /// The plugin's icon as a Windows .ico, drawn anew for every size.
  @visibleForTesting
  static Future<Uint8List> renderIco(IconData icon) async {
    final pictures = [
      for (final size in _icoSizes)
        await PluginHomeWidgets.renderIcon(icon, size: size),
    ];
    final header = ByteData(6 + 16 * pictures.length)
      ..setUint16(2, 1, Endian.little)
      ..setUint16(4, pictures.length, Endian.little);
    var offset = header.lengthInBytes;
    for (var i = 0; i < pictures.length; i++) {
      final entry = 6 + 16 * i;
      final side = _icoSizes[i] % 256;
      header
        ..setUint8(entry, side)
        ..setUint8(entry + 1, side)
        ..setUint16(entry + 4, 1, Endian.little)
        ..setUint16(entry + 6, 32, Endian.little)
        ..setUint32(entry + 8, pictures[i].length, Endian.little)
        ..setUint32(entry + 12, offset, Endian.little);
      offset += pictures[i].length;
    }
    final ico = BytesBuilder(copy: false)..add(header.buffer.asUint8List());
    pictures.forEach(ico.add);
    return ico.takeBytes();
  }
}
