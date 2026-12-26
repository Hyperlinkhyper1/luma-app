import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/optimization_recommendations.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/content_section.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

List<int> _bytesOf(String fileName) => utf8.encode('jar:$fileName');

String _sha1Of(String fileName) => '${sha1.convert(_bytesOf(fileName))}';

/// Minimal in-memory Modrinth v2 fake supporting search, project, versions,
/// batch version lookup, and SHA-1 file lookup.
class _FakeModrinth {
  final _projects = <String, Map<String, dynamic>>{};
  final _hits = <Map<String, dynamic>>[];
  final _versions = <String, List<Map<String, dynamic>>>{};
  final _bySha1 = <String, Map<String, dynamic>>{};
  int requests = 0;

  void addMod(
    String id, {
    String? slug,
    String? title,
    String description = 'Optimizes Minecraft performance.',
    int downloads = 1000000,
    List<String> categories = const ['optimization'],
    String clientSide = 'required',
    bool searchable = true,
    String? versionId,
    String datePublished = '2026-12-01T00:00:00Z',
    List<String> loaders = const ['fabric'],
    List<String> games = const ['1.21.4'],
    List<String> requires = const [],
    List<String> incompatibleProjects = const [],
    List<String> incompatibleVersions = const [],
    bool downloadable = true,
  }) {
    final s = slug ?? id;
    final t = title ?? id;
    _projects[id] = {
      'id': id,
      'slug': s,
      'title': t,
      'description': description,
      'body': '',
      'project_type': 'mod',
      'downloads': downloads,
      'followers': 1000,
      'categories': categories,
      'game_versions': games,
      'loaders': loaders,
      'client_side': clientSide,
      'server_side': 'optional',
    };
    if (searchable && !_hits.any((h) => h['project_id'] == id)) {
      _hits.add({
        'project_id': id,
        'slug': s,
        'title': t,
        'description': description,
        'downloads': downloads,
        'follows': 1000,
        'project_type': 'mod',
        'categories': [...categories, ...loaders],
        'display_categories': categories,
        'client_side': clientSide,
        'server_side': 'optional',
        'versions': games,
      });
    }
    addVersion(
      id,
      versionId: versionId ?? '$id-1',
      datePublished: datePublished,
      loaders: loaders,
      games: games,
      requires: requires,
      incompatibleProjects: incompatibleProjects,
      incompatibleVersions: incompatibleVersions,
      downloadable: downloadable,
    );
  }

  String addVersion(
    String projectId, {
    required String versionId,
    String datePublished = '2026-12-01T00:00:00Z',
    List<String> loaders = const ['fabric'],
    List<String> games = const ['1.21.4'],
    List<String> requires = const [],
    List<String> incompatibleProjects = const [],
    List<String> incompatibleVersions = const [],
    bool downloadable = true,
  }) {
    final fileName = '$versionId.jar';
    final hash = _sha1Of(fileName);
    final json = {
      'id': versionId,
      'project_id': projectId,
      'version_number': versionId,
      'name': versionId,
      'version_type': 'release',
      'loaders': loaders,
      'game_versions': games,
      'date_published': datePublished,
      'downloads': 1000,
      'changelog': '',
      'dependencies': [
        for (final req in requires)
          {'project_id': req, 'dependency_type': 'required'},
        for (final inc in incompatibleProjects)
          {'project_id': inc, 'dependency_type': 'incompatible'},
        for (final incV in incompatibleVersions)
          {'version_id': incV, 'dependency_type': 'incompatible'},
      ],
      'files': [
        {
          'url': downloadable ? 'https://cdn.example/$fileName' : '',
          'filename': fileName,
          'primary': true,
          'size': _bytesOf(fileName).length,
          'hashes': {'sha1': hash},
        },
      ],
    };
    _versions.putIfAbsent(projectId, () => []).add(json);
    _bySha1[hash] = json;
    return hash;
  }

  Future<T> run<T>(Future<T> Function() body) =>
      http.runWithClient(body, () => MockClient(_handle));

  Future<http.Response> _handle(http.Request request) async {
    requests++;
    if (request.url.host == 'cdn.example') {
      return http.Response.bytes(
        _bytesOf(request.url.pathSegments.last),
        200,
      );
    }

    final seg = request.url.pathSegments;
    // /v2/search
    if (seg.length == 2 && seg[1] == 'search') {
      final rawFacets = request.url.queryParameters['facets'];
      final facets = rawFacets == null
          ? const <List<dynamic>>[]
          : (jsonDecode(rawFacets) as List).cast<List<dynamic>>();
      final matched = [
        for (final hit in _hits)
          if (_matchesFacets(hit, facets)) hit,
      ]..sort(
        (a, b) => (b['downloads'] as int).compareTo(a['downloads'] as int),
      );
      return http.Response(
        jsonEncode({'hits': matched, 'total_hits': matched.length}),
        200,
      );
    }

    // /v2/version_files (SHA-1 lookup)
    if (seg.length == 2 && seg[1] == 'version_files') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final hashes = (body['hashes'] as List).cast<String>();
      final out = <String, dynamic>{};
      for (final h in hashes) {
        final v = _bySha1[h];
        if (v != null) out[h] = v;
      }
      return http.Response(jsonEncode(out), 200);
    }

    // /v2/versions?ids=[...]
    if (seg.length == 2 && seg[1] == 'versions') {
      final ids = (jsonDecode(request.url.queryParameters['ids'] ?? '[]')
              as List)
          .cast<String>()
          .toSet();
      final out = [
        for (final list in _versions.values)
          for (final v in list)
            if (ids.contains(v['id'])) v,
      ];
      return http.Response(jsonEncode(out), 200);
    }

    // /v2/version/{id}
    if (seg.length == 3 && seg[1] == 'version') {
      final found = [
        for (final list in _versions.values) ...list,
      ].where((v) => v['id'] == seg[2]).firstOrNull;
      return http.Response(jsonEncode(found), found == null ? 404 : 200);
    }

    // /v2/project/{id}/version
    if (seg.length == 4 && seg[1] == 'project' && seg[3] == 'version') {
      bool asked(String key, Object? has) {
        final wanted = request.url.queryParameters[key];
        return wanted == null ||
            (jsonDecode(wanted) as List).any((has as List).contains);
      }

      final found = [
        for (final v in _versions[seg[2]] ?? const <Map<String, dynamic>>[])
          if (asked('loaders', v['loaders']) &&
              asked('game_versions', v['game_versions']))
            v,
      ];
      return http.Response(jsonEncode(found), 200);
    }

    // /v2/project/{id}
    if (seg.length == 3 && seg[1] == 'project') {
      final found = _projects[seg[2]];
      return http.Response(jsonEncode(found), found == null ? 404 : 200);
    }

    return http.Response('not found', 404);
  }

  static bool _matchesFacets(
    Map<String, dynamic> hit,
    List<List<dynamic>> facets,
  ) {
    for (final orGroup in facets) {
      var any = false;
      for (final raw in orGroup) {
        final clause = raw as String;
        final parts = clause.split(':');
        if (parts.length != 2) continue;
        final key = parts[0];
        final value = parts[1];
        if (key == 'project_type' && hit['project_type'] == value) any = true;
        if (key == 'versions' && (hit['versions'] as List).contains(value)) {
          any = true;
        }
        if (key == 'categories' &&
            (hit['categories'] as List).contains(value)) {
          any = true;
        }
        if (key == 'client_side' && hit['client_side'] == value) any = true;
      }
      if (!any) return false;
    }
    return true;
  }
}

McInstance _instance({
  String id = 'inst-1',
  String name = 'Survival',
  String versionId = '1.21.4',
  String loader = 'fabric',
}) => McInstance(
  id: id,
  name: name,
  versionId: versionId,
  loader: loader,
  minMemoryMb: 1024,
  maxMemoryMb: 4096,
  resolutionWidth: 854,
  resolutionHeight: 480,
  fullscreen: false,
  createdAt: DateTime(2026),
  totalPlayTimeSeconds: 0,
  pinned: false,
);

McInstalledMod _installed(
  int id, {
  String? projectId,
  String? versionId,
  String? projectName,
  required String fileName,
  String? sha1,
  bool enabled = true,
  String kind = 'mod',
}) => McInstalledMod(
  id: id,
  instanceId: 'inst-1',
  projectId: projectId,
  versionId: versionId,
  projectName: projectName,
  fileName: fileName,
  sha1: sha1,
  enabled: enabled,
  kind: kind,
  installedAt: DateTime(2026),
);

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('OptimizationModRecommender', () {
    late _FakeModrinth modrinth;
    late OptimizationModRecommender recommender;

    setUp(() {
      modrinth = _FakeModrinth();
      recommender = OptimizationModRecommender();
    });

    test('returns nothing for vanilla instances without hitting the network', () async {
      modrinth.addMod('sodium', title: 'Sodium');
      final result = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(loader: 'vanilla'),
          installed: const [],
        ),
      );
      expect(result, isEmpty);
      expect(modrinth.requests, 0);
    });

    test('ranks curated optimization mods and excludes libraries, shaders and server-only mods', () async {
      modrinth
        ..addMod('fabric-api', title: 'Fabric API', downloads: 90000000, categories: ['optimization', 'library'])
        ..addMod('iris', title: 'Iris Shaders', downloads: 80000000)
        ..addMod('some-lib', title: 'Some Lib', downloads: 70000000, categories: ['optimization', 'library'])
        ..addMod('server-boost', title: 'Server Boost', downloads: 60000000, clientSide: 'unsupported')
        ..addMod('extra-opt', title: 'Extra Opt', downloads: 50000000)
        ..addMod('ferrite-core', title: 'FerriteCore', downloads: 20000000)
        ..addMod('sodium', title: 'Sodium', downloads: 40000000)
        ..addMod('lithium', title: 'Lithium', downloads: 30000000);

      final result = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(versionId: '1.21.4', loader: 'fabric'),
          installed: const [],
        ),
      );

      expect(result.map((r) => r.project.slug).toList(), [
        'sodium',
        'lithium',
        'ferrite-core',
        'extra-opt',
      ]);
    });

    test('matches exact Minecraft version and mod loader', () async {
      modrinth
        ..addMod('sodium', title: 'Sodium', games: ['1.21.4'], loaders: ['fabric'])
        ..addMod('embeddium', title: 'Embeddium', games: ['1.20.1'], loaders: ['forge'])
        ..addMod('ferrite-core', title: 'FerriteCore', games: ['1.20.1', '1.21.4'], loaders: ['forge', 'fabric']);

      final forge120 = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(versionId: '1.20.1', loader: 'forge'),
          installed: const [],
        ),
      );
      expect(forge120.map((r) => r.project.slug).toList(), [
        'embeddium',
        'ferrite-core',
      ]);

      final fabric121 = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(versionId: '1.21.4', loader: 'fabric'),
          installed: const [],
        ),
      );
      expect(fabric121.map((r) => r.project.slug).toList(), [
        'sodium',
        'ferrite-core',
      ]);
    });

    test('skips mods already installed by projectId, SHA-1, or manual jar filename', () async {
      modrinth
        ..addMod('sodium', title: 'Sodium')
        ..addMod('lithium', title: 'Lithium')
        ..addMod('ferrite-core', title: 'FerriteCore')
        ..addMod('entityculling', title: 'Entity Culling');

      final lithiumHash = _sha1Of('lithium-1.jar');

      final result = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(),
          installed: [
            _installed(1, projectId: 'sodium', versionId: 'sodium-1', fileName: 'sodium.jar'),
            // Manually dropped jar recognized via SHA-1 lookup on Modrinth.
            _installed(2, fileName: 'custom-named-mod.jar', sha1: lithiumHash),
            // Manually dropped jar recognized via filename stem without hash.
            _installed(3, fileName: 'ferritecore-7.1.1-fabric.jar'),
          ],
        ),
      );

      expect(result.map((r) => r.project.slug).toList(), ['entityculling']);
    });

    test('respects Modrinth incompatible dependencies in both directions', () async {
      modrinth
        ..addMod(
          'existing-mod',
          title: 'Existing Mod',
          searchable: false,
          incompatibleProjects: ['lithium'],
        )
        ..addMod(
          'sodium',
          title: 'Sodium',
          incompatibleProjects: ['existing-mod'],
        )
        ..addMod('lithium', title: 'Lithium')
        ..addMod('ferrite-core', title: 'FerriteCore');

      final result = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(),
          installed: [
            _installed(
              1,
              projectId: 'existing-mod',
              versionId: 'existing-mod-1',
              projectName: 'Existing Mod',
              fileName: 'existing-mod.jar',
            ),
          ],
        ),
      );

      // Sodium conflicts forward -> existing-mod; Lithium conflicts reverse <- existing-mod.
      expect(result.map((r) => r.project.slug).toList(), ['ferrite-core']);
    });

    test('detects reverse incompatibility from manually dropped jar via SHA-1', () async {
      modrinth
        ..addMod(
          'shader-helper',
          title: 'Shader Helper',
          searchable: false,
          incompatibleProjects: ['immediatelyfast'],
        )
        ..addMod('immediatelyfast', title: 'ImmediatelyFast')
        ..addMod('ferrite-core', title: 'FerriteCore');

      final result = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(),
          installed: [
            _installed(
              1,
              fileName: 'dropped-manually.jar',
              sha1: _sha1Of('shader-helper-1.jar'),
            ),
          ],
        ),
      );

      expect(result.map((r) => r.project.slug).toList(), ['ferrite-core']);
    });

    test('falls back to older compatible version when newest version conflicts', () async {
      modrinth
        ..addMod('other', title: 'Other', searchable: false)
        ..addMod(
          'ferrite-core',
          title: 'FerriteCore',
          versionId: 'ferrite-old',
          datePublished: '2026-10-01T00:00:00Z',
        );
      modrinth.addVersion(
        'ferrite-core',
        versionId: 'ferrite-new',
        datePublished: '2026-12-15T00:00:00Z',
        incompatibleProjects: ['other'],
      );

      final result = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(),
          installed: [
            _installed(1, projectId: 'other', versionId: 'other-1', fileName: 'other.jar'),
          ],
        ),
      );

      expect(result, hasLength(1));
      expect(result.single.version.id, 'ferrite-old');
    });

    test('enforces ecosystem mutual-exclusion groups and OptiFine/VulkanMod safety', () async {
      modrinth
        ..addMod('sodium', title: 'Sodium', loaders: ['neoforge'])
        ..addMod('embeddium', title: 'Embeddium', loaders: ['neoforge'])
        ..addMod('immediatelyfast', title: 'ImmediatelyFast', loaders: ['neoforge'])
        ..addMod('lithium', title: 'Lithium', loaders: ['neoforge'])
        ..addMod('radium', title: 'Radium', loaders: ['neoforge'])
        ..addMod('dynamic-fps', title: 'Dynamic FPS', loaders: ['neoforge'])
        ..addMod('fpsreducer', title: 'FPS Reducer', loaders: ['neoforge'])
        ..addMod('ferrite-core', title: 'FerriteCore', loaders: ['neoforge']);

      // Without conflicting mods installed, mutually exclusive candidates never
      // appear together in the same recommendation list.
      final fresh = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(loader: 'neoforge'),
          installed: const [],
          limit: 10,
        ),
      );
      expect(fresh.map((r) => r.project.slug).toList(), [
        'sodium',
        'lithium',
        'ferrite-core',
        'immediatelyfast',
        'dynamic-fps',
      ]);

      // With OptiFine jar present, all GL renderer replacements/addons are skipped.
      final withOptiFine = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(loader: 'neoforge'),
          installed: [
            _installed(1, fileName: 'OptiFine_1.21.4_HD_U_J3.jar'),
          ],
          limit: 10,
        ),
      );
      expect(withOptiFine.map((r) => r.project.slug).toList(), [
        'lithium',
        'ferrite-core',
        'dynamic-fps',
      ]);
    });

    test('verifies required dependencies exist, are enabled, and do not conflict', () async {
      modrinth
        ..addMod('fabric-api', title: 'Fabric API', searchable: false)
        ..addMod('missing-lib', title: 'Missing Lib', searchable: false, games: ['1.19'])
        ..addMod('disabled-lib', title: 'Disabled Lib', searchable: false)
        ..addMod('conflict-lib', title: 'Conflict Lib', searchable: false, incompatibleProjects: ['user-mod'])
        ..addMod('user-mod', title: 'User Mod', searchable: false)
        ..addMod('good-opt', title: 'Good Opt', requires: ['fabric-api'])
        ..addMod('broken-opt', title: 'Broken Opt', requires: ['missing-lib'])
        ..addMod('disabled-dep-opt', title: 'Disabled Dep Opt', requires: ['disabled-lib'])
        ..addMod('conflict-dep-opt', title: 'Conflict Dep Opt', requires: ['conflict-lib']);

      final result = await modrinth.run(
        () => recommender.recommend(
          instance: _instance(),
          installed: [
            _installed(1, projectId: 'user-mod', versionId: 'user-mod-1', fileName: 'user-mod.jar'),
            _installed(
              2,
              projectId: 'disabled-lib',
              versionId: 'disabled-lib-1',
              fileName: 'disabled-lib.jar',
              enabled: false,
            ),
          ],
        ),
      );

      expect(result.map((r) => r.project.slug).toList(), ['good-opt']);
      expect(result.single.requiredDependencies.map((d) => d.project.id).toList(), ['fabric-api']);
    });

    test('signatureFor ignores categories but reacts to mod list and version changes', () {
      final inst = _instance();
      final modA = _installed(1, projectId: 'a', versionId: 'a-1', fileName: 'a.jar');
      final modACat = modA.copyWith(category: const Value('Performance'));
      final modADisabled = modA.copyWith(enabled: false);

      expect(
        OptimizationModRecommender.signatureFor(inst, [modA]),
        OptimizationModRecommender.signatureFor(inst, [modACat]),
      );
      expect(
        OptimizationModRecommender.signatureFor(inst, [modA]),
        isNot(OptimizationModRecommender.signatureFor(inst, [modADisabled])),
      );
      expect(
        OptimizationModRecommender.signatureFor(inst, [modA]),
        isNot(
          OptimizationModRecommender.signatureFor(
            _instance(versionId: '1.21.5'),
            [modA],
          ),
        ),
      );
    });
  });

  group('ContentSection optimization recommendations UI', () {
    late Directory temp;
    late MinecraftLauncherDatabase db;
    late MinecraftLauncherRepository repository;
    late PathProviderPlatform previousPaths;
    late _FakeModrinth modrinth;
    late OptimizationModRecommender recommender;

    Future<McInstance> setUpInstance(
      WidgetTester tester, {
      String loader = 'fabric',
    }) async {
      late McInstance created;
      await tester.runAsync(() async {
        StorageGuard.instance = StorageGuardService();
        FlutterSecureStorage.setMockInitialValues({});
        temp = await Directory.systemTemp.createTemp('luma-mc-opt-');
        previousPaths = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _SupportPaths(temp.path);
        db = MinecraftLauncherDatabase(NativeDatabase.memory());
        repository = MinecraftLauncherRepository(
          db,
          secretStore: SecureSecretStore(
            storageDir: Directory('${temp.path}/secrets')..createSync(),
          ),
        );
        final id = await repository.createInstance(
          name: 'Speedy',
          versionId: '1.21.4',
          loader: loader,
        );
        created = (await repository.watchInstance(id).first)!;
      });
      return created;
    }

    Future<void> tearDownInstance(WidgetTester tester) => tester.runAsync(() async {
      await db.close();
      PathProviderPlatform.instance = previousPaths;
      StorageGuard.instance.dispose();
      try {
        if (await temp.exists()) await temp.delete(recursive: true);
      } catch (_) {}
    });

    Future<void> mount(
      WidgetTester tester,
      McInstance instance, {
      String fixedKind = 'mod',
    }) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ContentSection(
                instance: instance,
                repository: repository,
                fixedKind: fixedKind,
                recommender: recommender,
              ),
            ),
          ),
        ),
      );
    }

    setUp(() {
      modrinth = _FakeModrinth()
        ..addMod('fabric-api', title: 'Fabric API', searchable: false)
        ..addMod('sodium', title: 'Sodium', description: 'Modern rendering engine.')
        ..addMod('lithium', title: 'Lithium', description: 'Game logic optimization.', requires: ['fabric-api'])
        ..addMod('ferrite-core', title: 'FerriteCore', description: 'Reduces memory usage.');
      recommender = OptimizationModRecommender();
    });

    testWidgets('shows compatible recommendations and quick-adds with dependencies', (
      tester,
    ) async {
      final instance = await setUpInstance(tester);

      await modrinth.run(() async {
        await mount(tester, instance);
        await tester.pumpAndSettle();

        expect(find.text('Recommended for optimization'), findsOneWidget);
        expect(find.text('Compatible with Fabric 1.21.4 and your mods'), findsOneWidget);
        expect(find.text('Sodium'), findsOneWidget);
        expect(find.text('Lithium'), findsOneWidget);
        expect(find.text('FerriteCore'), findsOneWidget);
        expect(find.text('+1 dependency'), findsOneWidget);
        expect(find.text('Add all (3)'), findsOneWidget);

        Future<void> waitForInstalled(int count) async {
          for (var i = 0; i < 100; i++) {
            final rows = await tester.runAsync(
              () => repository.installedContent(instance.id),
            );
            if (rows != null && rows.length >= count) break;
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump();
          }
          await tester.pumpAndSettle();
        }

        // Quick-add Lithium (which brings Fabric API automatically).
        final lithiumCard = find.byKey(const ValueKey('opt-rec:lithium'));
        final addLithium = find.descendant(
          of: lithiumCard,
          matching: find.text('Add'),
        );
        await tester.tap(addLithium);
        await waitForInstalled(2);

        // Lithium and its required dependency are now installed on disk and in DB.
        final installed = await tester.runAsync(
          () => repository.installedContent(instance.id),
        );
        expect(installed!.map((m) => m.projectId).toSet(), {'lithium', 'fabric-api'});
        final modsDir = await tester.runAsync(
          () => McPaths.instanceSubDir(instance.id, 'mods'),
        );
        expect(File('${modsDir!.path}/lithium-1.jar').existsSync(), isTrue);
        expect(File('${modsDir.path}/fabric-api-1.jar').existsSync(), isTrue);

        // Lithium disappears from recommendations; remaining compatible mods stay.
        expect(find.byKey(const ValueKey('opt-rec:lithium')), findsNothing);
        expect(find.byKey(const ValueKey('opt-rec:sodium')), findsOneWidget);
        expect(find.byKey(const ValueKey('opt-rec:ferrite-core')), findsOneWidget);
        expect(find.text('Add all (2)'), findsOneWidget);
      });

      await tearDownInstance(tester);
    });

    testWidgets('Add all installs every recommended mod cleanly', (tester) async {
      final instance = await setUpInstance(tester);

      await modrinth.run(() async {
        await mount(tester, instance);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Add all (3)'));
        for (var i = 0; i < 150; i++) {
          final rows = await tester.runAsync(
            () => repository.installedContent(instance.id),
          );
          if (rows != null && rows.length >= 4) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        final installed = await tester.runAsync(
          () => repository.installedContent(instance.id),
        );
        expect(
          installed!.map((m) => m.projectId).toSet(),
          {'sodium', 'lithium', 'fabric-api', 'ferrite-core'},
        );
        expect(find.text('Recommended for optimization'), findsNothing);
      });

      await tearDownInstance(tester);
    });

    testWidgets('hides on vanilla instances and non-mod tabs', (tester) async {
      final vanilla = await setUpInstance(tester, loader: 'vanilla');
      await modrinth.run(() async {
        await mount(tester, vanilla, fixedKind: 'mod');
        await tester.pumpAndSettle();
        expect(find.text('Recommended for optimization'), findsNothing);
      });
      await tearDownInstance(tester);

      final fabric = await setUpInstance(tester, loader: 'fabric');
      await modrinth.run(() async {
        await mount(tester, fabric, fixedKind: 'shader');
        await tester.pumpAndSettle();
        expect(find.text('Recommended for optimization'), findsNothing);
      });
      await tearDownInstance(tester);
    });

    testWidgets('updates automatically when a conflicting mod is added and collapses cleanly', (
      tester,
    ) async {
      final instance = await setUpInstance(tester);

      await modrinth.run(() async {
        await mount(tester, instance);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('opt-rec:sodium')), findsOneWidget);
        expect(find.byKey(const ValueKey('opt-rec:ferrite-core')), findsOneWidget);

        // Collapse and expand.
        await tester.tap(find.byTooltip('Hide'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('opt-rec:sodium')), findsNothing);

        await tester.tap(find.byTooltip('Show'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('opt-rec:sodium')), findsOneWidget);

        // Adding OptiFine to the instance immediately drops Sodium from recommendations.
        await tester.runAsync(
          () => repository.recordInstalledContent(
            instanceId: instance.id,
            projectName: 'OptiFine',
            fileName: 'OptiFine_1.21.4_HD_U_J3.jar',
            kind: 'mod',
          ),
        );
        for (var i = 0; i < 20; i++) {
          await tester.pump();
          if (find.text('OptiFine').evaluate().isNotEmpty &&
              find.byKey(const ValueKey('opt-rec:sodium')).evaluate().isEmpty) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
        await tester.pumpAndSettle();

        expect(find.text('OptiFine'), findsOneWidget);
        expect(find.byKey(const ValueKey('opt-rec:sodium')), findsNothing);
        expect(find.byKey(const ValueKey('opt-rec:ferrite-core')), findsOneWidget);

        // Searching installed mods hides the recommendations box while filtering.
        await tester.enterText(find.byType(TextField), 'opti');
        await tester.pumpAndSettle();
        expect(find.text('Recommended for optimization'), findsNothing);

        await tester.enterText(find.byType(TextField), '');
        await tester.pumpAndSettle();
        expect(find.text('Recommended for optimization'), findsOneWidget);
      });

      await tearDownInstance(tester);
    });
  });
}
