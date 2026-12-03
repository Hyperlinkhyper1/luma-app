// Shared plumbing for render_test.dart: a throwaway app-support directory,
// the app's own theme, and a JPEG capture of whatever page is pumped.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/l10n/current_l.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class ShotPaths extends PathProviderPlatform {
  ShotPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
  @override
  Future<String?> getTemporaryPath() async => path;
  @override
  Future<String?> getApplicationCachePath() async => path;
  @override
  Future<String?> getDownloadsPath() async => path;
  @override
  Future<String?> getLibraryPath() async => path;
}

/// The checkout this run belongs to: the working directory when the tool is
/// started from it, otherwise found by walking up from the built runner.
final Directory projectRoot = () {
  bool isRoot(Directory d) =>
      File('${d.path}/plugins/registry.json').existsSync();
  if (isRoot(Directory.current)) return Directory.current;
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    if (isRoot(dir)) return dir;
    dir = dir.parent;
  }
  throw StateError('Could not find the luma checkout');
}();

/// Wraps [child] the way the app shell would host a plugin page.
Widget shotApp(GlobalKey capture, Size size, Widget child) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    localizationsDelegates: L.localizationsDelegates,
    supportedLocales: L.supportedLocales,
    locale: const Locale('en'),
    theme: LumaTheme.dark,
    home: MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.noScaling),
      child: RepaintBoundary(
        key: capture,
        child: Material(color: LumaPalette.dark.background, child: child),
      ),
    ),
  );
}

/// Captures [capture] to `plugins/<id>/screenshots/<name>.jpg`.
Future<void> writeShot(GlobalKey capture, String pluginId, String name) async {
  final boundary =
      capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 1.25);
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final decoded = img.Image.fromBytes(
    width: image.width,
    height: image.height,
    bytes: bytes.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  final dir = Directory('${projectRoot.path}/plugins/$pluginId/screenshots')
    ..createSync(recursive: true);
  File(
    '${dir.path}/$name.jpg',
  ).writeAsBytesSync(img.encodeJpg(decoded, quality: 84));
  image.dispose();
}

Future<Directory> prepareShotEnvironment() async {
  final dir = await Directory.systemTemp.createTemp('luma_plugin_shots_');
  PathProviderPlatform.instance = ShotPaths(dir.path);
  setCurrentLocale(const Locale('en'));
  StorageGuardService.instance = StorageGuardService();
  return dir;
}

/// Lets a tester-driven step finish its animations in real time.
Future<void> settle(WidgetTester tester, [int ms = 500]) async {
  await Future<void>.delayed(Duration(milliseconds: ms));
  await tester.pump();
}
