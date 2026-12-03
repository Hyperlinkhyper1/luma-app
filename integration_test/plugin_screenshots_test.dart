// Renders the marketplace screenshots for every plugin.
//
//   flutter test integration_test/plugin_screenshots_test.dart -d windows
//   flutter test integration_test/plugin_screenshots_test.dart -d windows --dart-define=SHOTS=calculator,mind-map
//
// Each shot pumps the plugin's real page over demo data in a throwaway
// app-support directory, then writes plugins/<id>/screenshots/<name>.jpg.
// The first shot listed in a manifest is the detail page's hero background.
// It runs as a Windows integration test because the plain test runner pins
// any text without a font family (chart labels, painters) to its box glyphs.
// Lives outside test/ so the normal `flutter test` run never rewrites them;
// the helpers and the shot list are in tool/plugin_screenshots/.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../tool/plugin_screenshots/harness.dart';
import '../tool/plugin_screenshots/shots.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  // --dart-define=SHOTS=calculator,mind-map renders only those plugins.
  const only = String.fromEnvironment('SHOTS');
  final wanted = only.isEmpty ? null : only.split(',').toSet();
  for (final shot in kShots) {
    if (wanted != null && !wanted.contains(shot.pluginId)) continue;
    testWidgets('${shot.pluginId} ${shot.name}', (tester) async {
      final dir = await prepareShotEnvironment();
      await binding.setSurfaceSize(shot.size);
      final capture = GlobalKey();
      final page = await shot.build(tester);
      await tester.pumpWidget(shotApp(capture, shot.size, page));
      if (shot.after != null) {
        await settle(tester, 900);
        await shot.after!(tester);
      }
      await Future<void>.delayed(shot.wait);
      await tester.pump();
      await writeShot(capture, shot.pluginId, shot.name);
      // A page that overflows at this size still gets its picture; the
      // overflow itself is the page's business, not this tool's.
      for (Object? e; (e = tester.takeException()) != null;) {
        // ignore: avoid_print
        print('shot ${shot.pluginId}/${shot.name} page error: $e');
      }
      await tester.pumpWidget(const SizedBox());
      await Future<void>.delayed(const Duration(milliseconds: 200));
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });
  }
}
