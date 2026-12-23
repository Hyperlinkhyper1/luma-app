import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mod_dependency_resolver.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mod_install_flow.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/modrinth_api_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

List<int> _bytesOf(String fileName) => utf8.encode('content of $fileName');

/// A small Modrinth. The key is the project's id.
class _Catalogue {
  final _projects = <String, Map<String, dynamic>>{};
  final _versions = <String, List<Map<String, dynamic>>>{};

  void add(
    String id, {
    String? title,
    String type = 'mod',
    String? version,
    List<String> loaders = const ['fabric'],
    List<String> games = const ['1.21'],
    List<String> requires = const [],
    List<String> pins = const [],
    bool downloadable = true,
  }) {
    _projects[id] = {
      'id': id,
      'slug': id,
      'title': title ?? id,
      'project_type': type,
    };
    final name = version ?? '$id-1';
    _versions.putIfAbsent(id, () => []).add({
      'id': name,
      'project_id': id,
      'loaders': loaders,
      'game_versions': games,
      'date_published': '2026-12-01T00:00:00Z',
      'dependencies': [
        for (final other in requires)
          {'project_id': other, 'dependency_type': 'required'},
        for (final other in pins)
          {'version_id': other, 'dependency_type': 'required'},
        {'project_id': 'extra', 'dependency_type': 'optional'},
      ],
      'files': [
        {
          'url': downloadable ? 'https://cdn.example/$name.jar' : '',
          'filename': '$name.jar',
          'primary': true,
          'size': _bytesOf('$name.jar').length,
          'hashes': {'sha1': '${sha1.convert(_bytesOf('$name.jar'))}'},
        },
      ],
    });
  }

  ModrinthVersion version(String project) =>
      ModrinthVersion.fromJson(_versions[project]!.first);

  ModrinthProject project(String id) =>
      ModrinthProject.fromJson(_projects[id]!);

  Future<T> online<T>(Future<T> Function() body) =>
      http.runWithClient(body, () => MockClient(_answer));

  Future<http.Response> _answer(http.Request request) async {
    if (request.url.host == 'cdn.example') {
      return http.Response.bytes(
        _bytesOf(request.url.pathSegments.last),
        200,
      );
    }
    final parts = request.url.pathSegments;
    Object? found;
    if (parts[1] == 'version') {
      found = [
        for (final list in _versions.values) ...list,
      ].where((v) => v['id'] == parts[2]).firstOrNull;
    } else if (parts.last == 'version') {
      bool asked(String key, Object? has) {
        final wanted = request.url.queryParameters[key];
        return wanted == null ||
            (jsonDecode(wanted) as List).any((has as List).contains);
      }

      found = [
        for (final v in _versions[parts[2]] ?? const <Map<String, dynamic>>[])
          if (asked('loaders', v['loaders']) &&
              asked('game_versions', v['game_versions']))
            v,
      ];
    } else {
      found = _projects[parts[2]];
    }
    return http.Response(jsonEncode(found), found == null ? 404 : 200);
  }
}

McInstalledMod _row(
  String file, {
  String? project,
  String? name,
  String kind = 'mod',
}) => McInstalledMod(
  id: 1,
  instanceId: 'i',
  projectId: project,
  projectName: name,
  fileName: file,
  enabled: true,
  kind: kind,
  installedAt: DateTime(2026),
);

void main() {
  late _Catalogue catalogue;
  setUp(() => catalogue = _Catalogue());

  Future<(List<String>, List<String>)> resolve(
    String root, {
    String loader = 'fabric',
    List<McInstalledMod> installed = const [],
  }) async {
    final result = await catalogue.online(
      () => ModDependencyResolver.resolveRequired(
        rootVersion: catalogue.version(root),
        gameVersion: '1.21',
        loader: loader,
        installed: installed,
      ),
    );
    return ([for (final d in result.found) d.version.id], result.missing);
  }

  group('resolving', () {
    test('follows dependencies of dependencies, once each', () async {
      catalogue
        ..add('root', requires: ['a', 'b'])
        ..add('a', requires: ['lib', 'root'])
        ..add('b', requires: ['lib'])
        ..add('lib');
      final (found, missing) = await resolve('root');
      expect(found, ['a-1', 'lib-1', 'b-1']);
      expect(missing, isEmpty);
    });

    test('says what has no build, no download or no page', () async {
      catalogue
        ..add('root', requires: ['old', 'closed', 'gone', 'ok'])
        ..add('old', title: 'Old', games: ['1.8'])
        ..add('closed', title: 'Closed', downloadable: false)
        ..add('ok');
      final (found, missing) = await resolve('root');
      expect(found, ['ok-1']);
      expect(missing, ['Old', 'Closed', 'gone']);
    });

    test('a pinned version is only taken when it fits', () async {
      catalogue
        ..add('root', pins: ['good-old', 'wrong-game', 'wrong-loader'])
        ..add('good', version: 'good-new')
        ..add('good', version: 'good-old')
        ..add('game', version: 'game-new')
        ..add('game', version: 'wrong-game', games: ['1.20'])
        ..add('loader', version: 'loader-new')
        ..add('loader', version: 'wrong-loader', loaders: ['forge']);
      final (found, _) = await resolve('root');
      expect(found, ['good-old', 'game-new', 'loader-new']);
    });

    test('Quilt takes a Fabric build when there is no other', () async {
      catalogue
        ..add('root', requires: ['lib'])
        ..add('lib');
      expect((await resolve('root', loader: 'quilt')).$1, ['lib-1']);
      expect((await resolve('root', loader: 'neoforge')).$2, ['lib']);
      expect((await resolve('root', loader: 'vanilla')).$2, ['lib']);
    });

    test('never adds a second copy of what is there', () async {
      catalogue
        ..add('root', requires: ['api', 'cloth', 'hand', 'pack'])
        ..add('api')
        ..add('cloth', title: 'Cloth Config API')
        ..add('hand')
        ..add('pack', title: 'Same', type: 'resourcepack');
      final (found, missing) = await resolve(
        'root',
        installed: [
          _row('x.jar', project: 'api'),
          _row(
            'y.jar',
            project: 'cf:1',
            name: 'Cloth Config API (Fabric/Forge/NeoForge)',
          ),
          _row('Hand-1.jar'),
          _row('z.jar', name: 'Same'),
        ],
      );
      expect(found, ['pack-1']);
      expect(missing, isEmpty);
    });
  });

  group('installing', () {
    late Directory temp;
    late MinecraftLauncherDatabase db;
    late MinecraftLauncherRepository repository;
    late PathProviderPlatform previousPaths;
    late BuildContext context;
    late McInstance instance;

    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (inner) {
                context = inner;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        StorageGuard.instance = StorageGuardService();
        FlutterSecureStorage.setMockInitialValues({});
        temp = await Directory.systemTemp.createTemp('luma-mc-deps-');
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
          name: 'Cozy',
          versionId: '1.21',
          loader: 'fabric',
        );
        instance = (await repository.watchInstance(id).first)!;
      });
    }

    Future<void> close(WidgetTester tester) => tester.runAsync(() async {
      await db.close();
      PathProviderPlatform.instance = previousPaths;
      StorageGuard.instance.dispose();
      await temp.delete(recursive: true);
    });

    Future<bool> install(String project, {String kind = 'mod'}) =>
        ModInstallFlow.install(
          context: context,
          repository: repository,
          instance: instance,
          project: catalogue.project(project),
          version: catalogue.version(project),
          kind: kind,
        );

    Future<List<(String, String)>> content() async {
      final rows = await repository.installedContent(instance.id);
      for (final row in rows) {
        final folder = row.kind == 'mod' ? 'mods' : 'resourcepacks';
        final dir = await McPaths.instanceSubDir(instance.id, folder);
        expect(File('${dir.path}/${row.fileName}').existsSync(), isTrue);
      }
      return [for (final row in rows) (row.kind, row.projectId!)]
        ..sort((a, b) => a.$2.compareTo(b.$2));
    }

    testWidgets('one click brings the dependency, without asking', (
      tester,
    ) async {
      catalogue
        ..add('sodium', title: 'Sodium', requires: ['api', 'nope'])
        ..add('api')
        ..add('nope', title: 'Nope', games: ['1.8']);
      await open(tester);
      await tester.runAsync(() async {
        expect(await catalogue.online(() => install('sodium')), isTrue);
        expect(await content(), [('mod', 'api'), ('mod', 'sodium')]);
      });
      await tester.pump();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.text(
          'Installed Sodium + 1 dependency into Cozy. '
          'It also needs: Nope. Add that to the instance yourself.',
        ),
        findsOneWidget,
      );
      await close(tester);
    });

    testWidgets('a mod that a resource pack needs goes in mods', (
      tester,
    ) async {
      catalogue
        ..add(
          'fresh',
          type: 'resourcepack',
          loaders: ['minecraft'],
          requires: ['etf'],
        )
        ..add('etf');
      await open(tester);
      await tester.runAsync(() async {
        await catalogue.online(() => install('fresh', kind: 'resourcepack'));
        expect(await content(), [('mod', 'etf'), ('resourcepack', 'fresh')]);
      });
      await close(tester);
    });

    testWidgets('installs at the same time share what they need', (
      tester,
    ) async {
      catalogue
        ..add('one', requires: ['api'])
        ..add('two', requires: ['api'])
        ..add('api');
      await open(tester);
      await tester.runAsync(() async {
        await catalogue.online(
          () => Future.wait([install('one'), install('two'), install('api')]),
        );
        expect(await content(), [
          ('mod', 'api'),
          ('mod', 'one'),
          ('mod', 'two'),
        ]);
      });
      await close(tester);
    });

    testWidgets('an update brings what the new version needs', (tester) async {
      catalogue
        ..add('mod', version: 'mod-1')
        ..add('api');
      await open(tester);
      await tester.runAsync(() async {
        await catalogue.online(() async {
          await install('mod');
          final newer = _Catalogue()
            ..add('mod', version: 'mod-2', requires: ['api']);
          await ModInstallFlow.update(
            repository: repository,
            instance: instance,
            current: (await repository.installedContent(instance.id)).single,
            project: catalogue.project('mod'),
            newVersion: newer.version('mod'),
          );
        });
        expect(await content(), [('mod', 'api'), ('mod', 'mod')]);
      });
      await close(tester);
    });
  });
}
