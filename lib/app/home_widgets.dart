import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/plugins/plugin_icons.dart';
import '../features/plugins/plugin_l10n.dart';
import '../features/plugins/plugin_repository.dart';
import '../l10n/current_l.dart';

/// Android home-screen widgets: a 1x1 tile per plugin that opens luma
/// straight onto that plugin.
///
/// The widget itself is native (`PluginWidgetProvider.kt`) and cannot draw
/// Flutter icons, so this side paints every installed plugin's icon into
/// luma's logo, the plugin's glyph standing where the moon is, and hands the
/// PNGs over. Native code keeps the images and redraws placed widgets
/// whenever the set changes.
/// Taps come back through [launches] (or [takeLaunchPlugin] on a cold start).
class PluginHomeWidgets {
  PluginHomeWidgets._() {
    if (supported) _channel.setMethodCallHandler(_handleCall);
  }

  static final PluginHomeWidgets instance = PluginHomeWidgets._();

  static const _channel = MethodChannel('luma/home_widgets');

  static const _iconPixels = 192;

  /// Only Android has home-screen widgets luma can place.
  static bool get supported => !kIsWeb && Platform.isAndroid;

  final _launches = StreamController<String>.broadcast();
  String? _lastSignature;
  bool? _canPin;

  /// Plugin ids from widget taps while luma is already running.
  Stream<String> get launches => _launches.stream;

  Future<dynamic> _handleCall(MethodCall call) async {
    if (call.method == 'openPlugin' && call.arguments is String) {
      _launches.add(call.arguments as String);
    }
    return null;
  }

  /// The plugin a widget tap started luma with, if any. Returned once.
  Future<String?> takeLaunchPlugin() async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<String>('takeLaunchPlugin');
    } catch (_) {
      return null;
    }
  }

  /// Whether the launcher accepts "add this widget" requests from the app.
  Future<bool> canPin() async {
    if (!supported) return false;
    if (_canPin != null) return _canPin!;
    try {
      _canPin = await _channel.invokeMethod<bool>('canPin') ?? false;
    } catch (_) {
      _canPin = false;
    }
    return _canPin!;
  }

  /// Asks the launcher to place a widget for [pluginId]. The launcher shows
  /// its own confirmation; false means the request could not be made.
  Future<bool> pin(String pluginId) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('pin', pluginId) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Redraws every plugin's widget icon. Cheap to call on every build:
  /// nothing happens unless the plugin list changed since the last call.
  Future<void> sync(List<InstalledPluginRecord> plugins) async {
    if (!supported) return;
    final t = currentL;
    String nameOf(InstalledPluginRecord p) =>
        pluginDisplayName(t, p.pluginId, p.name);
    final signature = [
      for (final p in plugins) '${p.pluginId}|${nameOf(p)}|${p.icon}',
    ].join(';');
    if (signature == _lastSignature) return;
    _lastSignature = signature;
    try {
      final entries = <Map<String, Object>>[];
      for (final p in plugins) {
        entries.add({
          'id': p.pluginId,
          'name': nameOf(p),
          'png': await renderIcon(pluginIconFor(p.icon)),
        });
      }
      if (signature != _lastSignature) return;
      await _channel.invokeMethod<void>('sync', entries);
    } catch (_) {
      if (_lastSignature == signature) _lastSignature = null;
    }
  }

  /// The logo's night sky, behind everything.
  static const logoBackground = Color(0xFF37304A);

  /// The logo's moon, and the colour each plugin's glyph takes in its place.
  static const logoMoon = Color(0xFFE9E1FD);

  static const _logoStar = Color(0xFFF1E9F8);

  /// The logo's stars (assets/images/icon.png), on a 200-unit square.
  static const _logoStars = [
    Offset(14.3, 14.5),
    Offset(101.5, 15.0),
    Offset(183.8, 27.4),
    Offset(31.1, 44.8),
    Offset(137.2, 46.2),
    Offset(23.8, 91.8),
    Offset(166.8, 98.2),
    Offset(171.8, 146.9),
    Offset(28.6, 158.1),
    Offset(124.1, 173.0),
    Offset(89.2, 183.8),
    Offset(155.3, 193.3),
  ];

  /// luma's logo with [icon] in place of the moon, as PNG bytes.
  @visibleForTesting
  static Future<Uint8List> renderIcon(
    IconData icon, {
    int size = _iconPixels,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final extent = size.toDouble();
    final unit = extent / 200;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, extent, extent),
        Radius.circular(extent * 0.2),
      ),
      Paint()..color = logoBackground,
    );
    final star = Paint()
      ..color = _logoStar
      ..isAntiAlias = true;
    for (final p in _logoStars) {
      canvas.drawCircle(p * unit, 2.6 * unit, star);
    }
    final glyph = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: extent * 0.6,
          color: logoMoon,
          height: 1,
        ),
      ),
    )..layout();
    glyph.paint(
      canvas,
      Offset((extent - glyph.width) / 2, (extent - glyph.height) / 2),
    );
    final image = await recorder.endRecording().toImage(size, size);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      return bytes!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}
