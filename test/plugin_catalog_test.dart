import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:luma/features/plugins/plugin_catalog_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'stale remote metadata uses bundled translations and keeps remote updates',
    () async {
      final service = PluginCatalogService(
        get: (uri) async => http.Response(
          jsonEncode(
            uri.path.endsWith('registry.json')
                ? {
                    'plugins': [
                      {
                        'id': 'calculator',
                        'name': 'Calculator',
                        'description': 'Old English description',
                        'icon': 'calculate',
                        'category': 'Utility',
                        'i18n': {
                          'nl': {'name': 'Updated Dutch name'},
                        },
                      },
                    ],
                  }
                : {'name': 'Calculator', 'details': 'Old English details'},
          ),
          200,
        ),
      );
      final entry = (await service.fetchCatalog()).singleWhere(
        (entry) => entry.id == 'calculator',
      );
      expect(entry.nameIn('nl'), 'Updated Dutch name');
      for (final locale in ['nl', 'es', 'fr', 'zh']) {
        expect(entry.descriptionIn(locale), isNot('Old English description'));
        expect(entry.nameIn(locale), isNotEmpty);
      }
      final manifest = await service.fetchManifest('calculator');
      for (final locale in ['nl', 'es', 'fr', 'zh']) {
        expect(manifest.detailsIn(locale), isNot('Old English details'));
        expect(manifest.detailsIn(locale), isNotEmpty);
      }
    },
  );

  test(
    'Smart Home appears when the published catalog has not caught up',
    () async {
      final service = PluginCatalogService(
        get: (_) async => http.Response(
          jsonEncode({
            'plugins': [
              {
                'id': 'calculator',
                'name': 'Calculator',
                'icon': 'calculate',
                'category': 'Utility',
              },
            ],
          }),
          200,
        ),
      );

      final entries = await service.fetchCatalog();
      expect(entries.map((entry) => entry.id), [
        'smart-home',
        'small-games',
        'monitor-simulation',
        'model-viewer',
        'calculator',
      ]);
    },
  );

  test(
    'published Smart Home metadata does not create a duplicate tile',
    () async {
      final service = PluginCatalogService(
        get: (_) async => http.Response(
          jsonEncode({
            'plugins': [
              {
                'id': 'smart-home',
                'name': 'Older Smart Home',
                'icon': 'extension',
                'category': 'Utility',
              },
              {
                'id': 'monitor-simulation',
                'name': 'Older Monitor Simulation',
                'icon': 'extension',
                'category': 'Utility',
              },
              {
                'id': 'model-viewer',
                'name': 'Older Model Viewer',
                'icon': 'extension',
                'category': 'Utility',
              },
            ],
          }),
          200,
        ),
      );

      final entries = await service.fetchCatalog();
      expect(entries.map((entry) => entry.id), [
        'smart-home',
        'small-games',
        'monitor-simulation',
        'model-viewer',
      ]);
      expect(entries.first.name, 'Smart Home');
      expect(entries.last.name, 'Model Viewer');
    },
  );

  test(
    'Smart Home can be installed before its manifest is published',
    () async {
      final service = PluginCatalogService(
        get: (_) async => http.Response('Not Found', 404),
      );

      final manifest = await service.fetchManifest('smart-home');
      expect(manifest.name, 'Smart Home');
      final games = await service.fetchManifest('small-games');
      expect(games.name, 'Small Games');
      final monitor = await service.fetchManifest('monitor-simulation');
      expect(monitor.name, 'Monitor Simulation');
      final viewer = await service.fetchManifest('model-viewer');
      expect(viewer.name, 'Model Viewer');
    },
  );

  test('every plugin folder is listed in the registry', () {
    final registry =
        jsonDecode(File('plugins/registry.json').readAsStringSync())
            as Map<String, dynamic>;
    final listed = {
      for (final entry in registry['plugins'] as List)
        (entry as Map<String, dynamic>)['id'] as String,
    };
    final folders = Directory('plugins')
        .listSync()
        .whereType<Directory>()
        .where((dir) => File('${dir.path}/manifest.json').existsSync())
        .map((dir) => dir.uri.pathSegments.where((s) => s.isNotEmpty).last)
        .toSet();
    expect(folders.difference(listed), isEmpty);
  });

  test('Emergency info card is bundled and listed only on Android', () async {
    final service = PluginCatalogService(
      get: (_) async => http.Response(
        '{"plugins":[{"id":"emergency-info-card","name":"Old entry"}]}',
        200,
      ),
    );
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(
      (await service.fetchCatalog()).map((entry) => entry.id),
      isNot(contains('emergency-info-card')),
    );

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final entries = (await service.fetchCatalog())
        .where((entry) => entry.id == 'emergency-info-card');
    expect(entries.single.name, 'Emergency info card');
    expect(entries.single.requiresAccount, isFalse);

    final manifest = await service.fetchManifest('emergency-info-card');
    expect(manifest.details, contains('without unlocking'));
  });
}
