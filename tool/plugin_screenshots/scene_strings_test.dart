// Dumps the English strings each web scene receives from the app, so
// web_shots.cjs can hand them over the way the WebView bridge does.
//
//   flutter test tool/plugin_screenshots/scene_strings_test.dart

import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/_shared/scene_localizations.dart';
import 'package:luma/l10n/app_localizations.dart';

void main() {
  test('dump scene strings', () {
    final t = lookupL(const Locale('en'));
    final out = <String, Object?>{};
    for (final scene in const [
      'airline_tycoon/scene',
      'city_planner',
      'space_colony',
      'subway_builder',
      'text_library/scene',
      'transport_tracker',
    ]) {
      out[scene] = {
        'type': 'luma-locale',
        'language': 'en',
        'strings': {
          ...sceneKeyStrings(t, scene),
          ...sceneDynamicStrings(t, scene),
        },
        'sourceStrings': sceneSourceStrings(t, scene),
      };
    }
    final file = File('${Directory.systemTemp.path}/luma_scene_strings.json');
    file.writeAsStringSync(jsonEncode(out));
    // ignore: avoid_print
    print('wrote ${file.path}');
  });
}
