// Paints the launcher-preview PNG for every dedicated plugin widget.
//
//   flutter test tool/plugin_widgets/render_previews_test.dart
//
// Run after tool/plugin_widgets/generate.mjs. Lives outside test/ so the
// normal `flutter test` run never rewrites resources.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/home_widget_plugins.dart';
import 'package:luma/app/home_widgets.dart';
import 'package:luma/features/plugins/plugin_icons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render plugin widget previews', () async {
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    expect(flutterRoot, isNotNull, reason: 'run through `flutter test`');
    final font = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    final loader = FontLoader('MaterialIcons')
      ..addFont(font.readAsBytes().then((b) => ByteData.sublistView(b)));
    await loader.load();

    final dir = Directory('android/app/src/main/res/drawable-nodpi')
      ..createSync(recursive: true);
    for (final f in dir.listSync().whereType<File>()) {
      if (f.uri.pathSegments.last.startsWith('plugin_widget_preview_')) {
        f.deleteSync();
      }
    }
    for (final plugin in kHomeWidgetPlugins) {
      // ignore: invalid_use_of_visible_for_testing_member
      final png = await PluginHomeWidgets.renderIcon(
        pluginIconFor(plugin.icon),
        size: 192,
      );
      File(
        '${dir.path}/plugin_widget_preview_${plugin.id.replaceAll('-', '_')}.png',
      ).writeAsBytesSync(png);
    }
  });
}
