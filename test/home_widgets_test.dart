import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/home_widget_plugins.dart';
import 'package:luma/app/home_widgets.dart';
import 'package:luma/features/plugins/plugin_icons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('widget icons are the logo, filled with its night sky', () async {
    final png = await PluginHomeWidgets.renderIcon(
      Icons.calculate_rounded,
      size: 64,
    );
    expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);

    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    expect(image.width, 64);
    expect(image.height, 64);
    final pixels = (await image.toByteData())!;
    int alphaAt(int x, int y) => pixels.getUint8((y * 64 + x) * 4 + 3);
    int redAt(int x, int y) => pixels.getUint8((y * 64 + x) * 4);
    expect(alphaAt(0, 0), lessThan(255), reason: 'corners are rounded off');
    expect(alphaAt(4, 32), 255);
    expect(redAt(32, 61), (PluginHomeWidgets.logoBackground.r * 255).round());
  });

  test('nothing is sent off Android', () async {
    expect(PluginHomeWidgets.supported, isFalse);
    expect(await PluginHomeWidgets.instance.canPin(), isFalse);
    expect(await PluginHomeWidgets.instance.pin('calculator'), isFalse);
    expect(await PluginHomeWidgets.instance.takeLaunchPlugin(), isNull);
  });

  group('dedicated plugin widgets', () {
    final ids = [for (final p in kHomeWidgetPlugins) p.id];
    String res(String id) => id.replaceAll('-', '_');

    test('53 plugins, the Assistant and the picker make 55 launcher widgets', () {
      expect(ids.toSet(), hasLength(54));
      expect(ids, contains('assistant'));
      expect(ids, contains('plant-care'));
      expect(ids, contains('emergency-info-card'));
      expect(ids, contains('lightning-maps'));
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      final receivers = RegExp(
        r'<receiver[^>]*?android:name="\.(\w+)"',
      )
          .allMatches(manifest)
          .map((m) => m.group(1)!)
          .where((name) =>
              name.endsWith('PluginWidget') || name == 'PluginWidgetProvider')
          .toSet();
      expect(receivers, hasLength(55));
      expect(receivers, contains('PluginWidgetProvider'));
    });

    test('every plugin has its provider, widget info and preview', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      final kotlin = File(
        'android/app/src/main/kotlin/com/example/luma/DedicatedPluginWidgets.kt',
      ).readAsStringSync();
      for (final id in ids) {
        final cls =
            '${id.split('-').map((w) => w[0].toUpperCase() + w.substring(1)).join()}PluginWidget';
        expect(manifest, contains('android:name=".$cls"'), reason: id);
        expect(kotlin, contains('class $cls : PluginWidgetProvider("$id")'));
        expect(
          File(
            'android/app/src/main/res/xml/plugin_widget_${res(id)}.xml',
          ).existsSync(),
          isTrue,
          reason: id,
        );
        expect(
          File(
            'android/app/src/main/res/drawable-nodpi/plugin_widget_preview_${res(id)}.png',
          ).existsSync(),
          isTrue,
          reason: 'run tool/plugin_widgets/render_previews_test.dart',
        );
      }
    });

    test('every widget icon is a real plugin icon, not the fallback', () {
      final fallback = pluginIconFor(null);
      for (final p in kHomeWidgetPlugins) {
        expect(pluginIconFor(p.icon), isNot(fallback), reason: p.id);
      }
    });
  });
}
