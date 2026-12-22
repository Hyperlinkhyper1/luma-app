import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/download_manager.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/instance_share.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/instance_share_importer.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/modrinth_api_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/instance_share_dialogs.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _NoRepository extends Fake implements MinecraftLauncherRepository {}

final sep = Platform.pathSeparator;

String _sha1(String text) => sha1.convert(utf8.encode(text)).toString();

ModrinthVersion _version(
  String id,
  String project,
  String file, {
  String? url,
  String? content,
}) => ModrinthVersion.fromJson({
  'id': id,
  'project_id': project,
  'version_number': '1.0',
  'files': [
    {
      'url': url ?? 'https://cdn.example/$file',
      'filename': file,
      'hashes': {'sha1': _sha1(content ?? file)},
      'size': (content ?? file).length,
      'primary': true,
    },
  ],
});

ModrinthProject _project(String id, String title) =>
    ModrinthProject.fromJson({'id': id, 'slug': id, 'title': title});

class _Catalogue extends ShareCatalogue {
  _Catalogue({
    this.versions = const [],
    this.projects = const [],
    this.key = true,
    this.offline = false,
  });

  final List<ModrinthVersion> versions;
  final List<ModrinthProject> projects;
  final bool key;
  final bool offline;
  int curseForgeCalls = 0;

  static bool _cf(String id) => id.startsWith('cf:');

  List<ModrinthVersion> _versionsOf(Iterable<String> ids) =>
      versions.where((v) => ids.contains(v.id)).toList();
  List<ModrinthProject> _projectsOf(Iterable<String> ids) =>
      projects.where((p) => ids.contains(p.id)).toList();

  @override
  Future<List<ModrinthVersion>> modrinthVersions(Iterable<String> ids) async =>
      _versionsOf(ids);
  @override
  Future<List<ModrinthProject>> modrinthProjects(Iterable<String> ids) async =>
      _projectsOf(ids);
  @override
  Future<Map<String, ModrinthVersion>> modrinthBySha1(
    Iterable<String> hashes,
  ) async {
    if (offline) throw ModrinthApiException('offline');
    return {
      for (final v in versions)
        if (!_cf(v.id) && hashes.contains(v.primaryFile.sha1))
          v.primaryFile.sha1: v,
    };
  }

  @override
  Future<bool> hasCurseForgeKey() async => key;
  @override
  Future<List<ModrinthVersion>> curseForgeVersions(Iterable<String> ids) async {
    curseForgeCalls++;
    return _versionsOf(ids);
  }

  @override
  Future<List<ModrinthProject>> curseForgeProjects(
    Iterable<String> ids,
  ) async => _projectsOf(ids);
}

SharedContent _shared(
  String project,
  String version,
  String file, {
  String kind = 'mod',
  bool enabled = true,
}) => SharedContent(
  kind: kind,
  projectId: project,
  versionId: version,
  name: file,
  fileName: file,
  sha1: _sha1(file),
  enabled: enabled,
);

String _file(Map<String, Object?> changes) => jsonEncode({
  'format': 'luma-minecraft-instance',
  'formatVersion': 1,
  'name': 'Pack',
  'minecraft': '26.3',
  'loader': 'fabric',
  'loaderVersion': '0.20.1',
  'content': const [],
  ...changes,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the file', () {
    test('comes back as it was written', () {
      final share = SharedInstance.decode(
        SharedInstance(
          name: 'My pack',
          minecraftVersion: '26.3',
          loader: 'fabric',
          loaderVersion: '0.20.1',
          content: [
            _shared('AAA', 'BBB', 'a.jar'),
            _shared('cf:12', 'cf:34', 'b.zip', kind: 'shader', enabled: false),
          ],
          leftOut: const ['own.jar'],
        ).encode(),
      );
      expect(share.name, 'My pack');
      expect(share.minecraftVersion, '26.3');
      expect(share.loader, 'fabric');
      expect(share.loaderVersion, '0.20.1');
      expect(share.leftOut, ['own.jar']);
      expect(share.content.first.versionId, 'BBB');
      expect(share.content.first.enabled, isTrue);
      expect(share.content.last.projectId, 'cf:12');
      expect(share.content.last.versionId, 'cf:34');
      expect(share.content.last.kind, 'shader');
      expect(share.content.last.enabled, isFalse);
      expect(share.content.last.sha1, _sha1('b.zip'));
    });

    test('holds no download addresses', () {
      final text = SharedInstance(
        name: 'Pack',
        minecraftVersion: '26.3',
        content: [_shared('AAA', 'BBB', 'a.jar')],
      ).encode();
      expect(text, isNot(contains('http')));
    });

    test('is refused when it is something else or too new', () {
      for (final bad in [
        'not json',
        '[]',
        '{}',
        _file({'format': 'other'}),
        _file({'formatVersion': 2}),
        _file({'minecraft': '../../26.3'}),
        _file({'minecraft': null}),
        _file({'loader': 'evil'}),
        _file({'loaderVersion': 'a/b'}),
        _file({'content': 'x'}),
      ]) {
        expect(
          () => SharedInstance.decode(bad),
          throwsA(isA<InstanceShareException>()),
          reason: bad,
        );
      }
    });

    test('entries it can not use are named, not requested', () {
      Map<String, Object?> entry(Map<String, Object?> changes) => {
        'kind': 'mod',
        'source': 'modrinth',
        'project': 'AAA',
        'version': 'BBB',
        'name': 'Fine',
        'file': 'a.jar',
        ...changes,
      };
      final share = SharedInstance.decode(
        _file({
          'content': [
            entry({}),
            entry({'name': 'Path', 'version': '../user'}),
            entry({'name': 'Site', 'source': 'elsewhere'}),
            entry({'name': 'Kind', 'kind': 'world'}),
            entry({'name': 'Mixed', 'source': 'curseforge'}),
          ],
        }),
      );
      expect(share.content.map((c) => c.name), ['Fine']);
      expect(share.leftOut, ['Path', 'Site', 'Kind', 'Mixed']);
    });
  });

  group('looking up a list', () {
    test('uses the catalogue, not what the file claims', () async {
      final resolved = await InstanceShareImporter.resolve(
        SharedInstance(
          name: 'Pack',
          minecraftVersion: '26.3',
          content: [_shared('SODIUM', 'v1', 'sodium.jar')],
        ),
        catalogue: _Catalogue(
          versions: [_version('v1', 'OTHER', 'other.jar')],
          projects: [_project('OTHER', 'Something else')],
        ),
      );
      expect(resolved.items.single.project.title, 'Something else');
      expect(resolved.items.single.file.filename, 'other.jar');
    });

    test('explains every file it can not get', () async {
      final share = SharedInstance(
        name: 'Pack',
        minecraftVersion: '26.3',
        content: [
          _shared('P1', 'gone', 'gone.jar'),
          _shared('cf:1', 'cf:10', 'closed.jar'),
          _shared('cf:2', 'cf:20', 'open.jar'),
        ],
      );
      final versions = [
        _version('cf:10', 'cf:1', 'closed.jar', url: ''),
        _version('cf:20', 'cf:2', 'open.jar'),
      ];
      final projects = [_project('cf:1', 'Closed'), _project('cf:2', 'Open')];

      final withKey = await InstanceShareImporter.resolve(
        share,
        catalogue: _Catalogue(versions: versions, projects: projects),
      );
      expect(withKey.items.single.project.title, 'Open');
      expect(withKey.unavailable.map((u) => u.problem), [
        ShareProblem.gone,
        ShareProblem.curseForgeOnly,
      ]);

      final noKey = _Catalogue(
        versions: versions,
        projects: projects,
        key: false,
      );
      final without = await InstanceShareImporter.resolve(
        share,
        catalogue: noKey,
      );
      expect(noKey.curseForgeCalls, 0);
      expect(without.items, isEmpty);
      expect(without.needingKey, 2);
    });

    test('takes the same file from Modrinth without a key', () async {
      final resolved = await InstanceShareImporter.resolve(
        SharedInstance(
          name: 'Pack',
          minecraftVersion: '26.3',
          content: [_shared('cf:2', 'cf:20', 'both.jar')],
        ),
        catalogue: _Catalogue(
          versions: [_version('m1', 'MOD', 'both.jar')],
          projects: [_project('MOD', 'Both')],
          key: false,
        ),
      );
      expect(resolved.unavailable, isEmpty);
      expect(resolved.items.single.version.id, 'm1');
    });
  });

  group('with a library', () {
    late Directory temp;
    late MinecraftLauncherDatabase db;
    late MinecraftLauncherRepository repository;
    late PathProviderPlatform previousPaths;

    setUp(() async {
      StorageGuard.instance = StorageGuardService();
      FlutterSecureStorage.setMockInitialValues({});
      temp = await Directory.systemTemp.createTemp('luma-mc-share-');
      final support = Directory('${temp.path}${sep}support')..createSync();
      previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _SupportPaths(support.path);
      db = MinecraftLauncherDatabase(NativeDatabase.memory());
      repository = MinecraftLauncherRepository(
        db,
        secretStore: SecureSecretStore(
          storageDir: Directory('${temp.path}${sep}secrets')..createSync(),
        ),
      );
    });

    tearDown(() async {
      await db.close();
      PathProviderPlatform.instance = previousPaths;
      StorageGuard.instance.dispose();
      await temp.delete(recursive: true);
    });

    Future<McInstance> instance() async {
      final id = await repository.createInstance(
        name: 'Pack',
        versionId: '26.3',
        loader: 'fabric',
        loaderVersion: '0.20.1',
      );
      return (await repository.watchInstance(id).first)!;
    }

    test('sharing finds files that came without ids', () async {
      final pack = await instance();
      await repository.recordInstalledContent(
        instanceId: pack.id,
        projectId: 'cf:1',
        versionId: 'cf:10',
        projectName: 'From CurseForge',
        fileName: 'cf.jar',
      );
      final mods = await McPaths.instanceSubDir(pack.id, 'mods');
      await File('${mods.path}${sep}known.jar').writeAsString('known.jar');
      await File('${mods.path}${sep}own.jar.disabled').writeAsString('own');
      final catalogue = _Catalogue(
        versions: [_version('m1', 'MOD', 'known.jar')],
        projects: [_project('MOD', 'Known mod')],
      );

      final draft = await InstanceSharer.prepare(
        repository: repository,
        instance: pack,
        catalogue: catalogue,
      );
      expect(draft.lookupFailed, isFalse);
      expect(draft.share.minecraftVersion, '26.3');
      expect(draft.share.loaderVersion, '0.20.1');
      expect(draft.share.content.map((c) => c.name), [
        'From CurseForge',
        'Known mod',
      ]);
      expect(draft.share.content.last.versionId, 'm1');
      expect(draft.share.leftOut, ['own.jar']);

      final offline = await InstanceSharer.prepare(
        repository: repository,
        instance: pack,
        catalogue: _Catalogue(offline: true),
      );
      expect(offline.lookupFailed, isTrue);
      expect(offline.share.content.single.name, 'From CurseForge');
      expect(offline.share.leftOut, ['known.jar', 'own.jar']);
    });

    ResolvedContent resolved(
      String id,
      String file, {
      String kind = 'mod',
      bool enabled = true,
    }) => ResolvedContent(
      shared: _shared(id, 'v$id', file, kind: kind, enabled: enabled),
      project: _project(id, 'Project $id'),
      version: _version('v$id', id, file),
      file: _version('v$id', id, file).primaryFile,
    );

    test('importing puts everything in its folder and lists it', () async {
      final result = await InstanceShareImporter.import(
        repository: repository,
        share: const SharedInstance(
          name: 'Pack',
          minecraftVersion: '26.3',
          loader: 'fabric',
          loaderVersion: '0.20.1',
        ),
        resolved: ResolvedShare(
          items: [
            resolved('A', 'a.jar'),
            resolved('B', 'b.jar', enabled: false),
            resolved('C', 'c.zip', kind: 'resourcepack'),
            resolved('D', 'd.zip', kind: 'shader'),
            resolved('E', '../escape.jar'),
          ],
          unavailable: const [],
        ),
        name: 'Friend pack',
        downloader: (items, {onProgress}) async {
          for (final item in items) {
            await File(item.destPath).writeAsString(item.label!);
          }
        },
      );
      expect(result.failed.single.project.id, 'E');
      final made = (await repository.watchInstance(result.instanceId).first)!;
      expect(made.name, 'Friend pack');
      expect(made.loaderVersion, '0.20.1');
      final root = await McPaths.instanceDir(made.id);
      for (final path in [
        'mods/a.jar',
        'mods/b.jar.disabled',
        'resourcepacks/c.zip',
        'shaderpacks/d.zip',
      ]) {
        expect(
          File('${root.path}$sep${path.replaceAll('/', sep)}').existsSync(),
          isTrue,
          reason: path,
        );
      }
      final rows = {
        for (final row in await repository.installedContent(made.id))
          row.fileName: row,
      };
      expect(rows.keys, unorderedEquals(['a.jar', 'b.jar', 'c.zip', 'd.zip']));
      expect(rows['a.jar']!.projectId, 'A');
      expect(rows['a.jar']!.versionId, 'vA');
      expect(rows['b.jar']!.enabled, isFalse);
    });

    test('a failed download is handed back and can be repeated', () async {
      final pack = await instance();
      final items = [resolved('A', 'a.jar'), resolved('B', 'b.jar')];
      final failed = await InstanceShareImporter.download(
        repository: repository,
        instanceId: pack.id,
        items: items,
        downloader: (items, {onProgress}) async {
          await File(items[0].destPath).writeAsString('a.jar');
          await File(items[1].destPath).writeAsString('half');
          throw DownloadManagerException('b.jar');
        },
      );
      expect(failed.single.project.id, 'B');
      final mods = await McPaths.instanceSubDir(pack.id, 'mods');
      expect(File('${mods.path}${sep}b.jar').existsSync(), isFalse);

      final again = await InstanceShareImporter.download(
        repository: repository,
        instanceId: pack.id,
        items: failed,
        downloader: (items, {onProgress}) async =>
            File(items.single.destPath).writeAsString('b.jar'),
      );
      expect(again, isEmpty);
      expect(await repository.installedContent(pack.id), hasLength(2));
    });

    test('an import that breaks leaves no instance behind', () async {
      await expectLater(
        InstanceShareImporter.import(
          repository: repository,
          share: const SharedInstance(name: 'Pack', minecraftVersion: '26.3'),
          resolved: ResolvedShare(
            items: [resolved('A', 'a.jar')],
            unavailable: const [],
          ),
          name: 'Pack',
          downloader: (items, {onProgress}) async => throw StateError('broken'),
        ),
        throwsStateError,
      );
      expect(await repository.watchInstances().first, isEmpty);
    });
  });

  group('the dialogs', () {
    Widget app(Widget home) => MaterialApp(
      theme: LumaTheme.light,
      localizationsDelegates: L.localizationsDelegates,
      supportedLocales: L.supportedLocales,
      home: Scaffold(body: home),
    );

    for (final size in const [Size(1200, 800), Size(420, 640)]) {
      testWidgets('import shows the list at ${size.width.toInt()}', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          app(
            ImportSharedInstanceDialog(
              share: const SharedInstance(
                name: 'Friend pack',
                minecraftVersion: '26.3',
                loader: 'fabric',
                loaderVersion: '0.20.1',
                leftOut: ['own.jar'],
              ),
              resolve: () async => ResolvedShare(
                items: [
                  for (var i = 0; i < 40; i++)
                    ResolvedContent(
                      shared: _shared('P$i', 'v$i', 'm$i.jar'),
                      project: _project('P$i', 'Mod number $i'),
                      version: _version('v$i', 'P$i', 'm$i.jar'),
                      file: _version('v$i', 'P$i', 'm$i.jar').primaryFile,
                    ),
                ],
                unavailable: [
                  UnavailableContent(
                    _shared('cf:1', 'cf:2', 'locked.jar'),
                    ShareProblem.needsKey,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Friend pack'), findsOneWidget);
        expect(find.text('Minecraft 26.3 · Fabric 0.20.1'), findsOneWidget);
        expect(find.text('Mods · 40'), findsOneWidget);
        expect(find.text('Mod number 0'), findsOneWidget);
        expect(find.text('Add key'), findsOneWidget);
        expect(find.text('Needs a CurseForge key'), findsOneWidget);
        expect(find.text('own.jar'), findsOneWidget);
      });
    }

    testWidgets('sharing fits a small window', (tester) async {
      tester.view.physicalSize = const Size(420, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        app(
          ShareInstanceDialog(
            repository: _NoRepository(),
            instance: McInstance(
              id: 'a',
              name: 'Pack',
              versionId: '26.3',
              loader: 'fabric',
              minMemoryMb: 1024,
              maxMemoryMb: 4096,
              resolutionWidth: 854,
              resolutionHeight: 480,
              fullscreen: false,
              createdAt: DateTime(2026),
              totalPlayTimeSeconds: 0,
              pinned: false,
            ),
            prepare: () async => ShareDraft(
              share: SharedInstance(
                name: 'Pack',
                minecraftVersion: '26.3',
                loader: 'fabric',
                content: [
                  _shared('cf:1', 'cf:2', 'a.jar'),
                  _shared('B', 'C', 'b.zip', kind: 'shader', enabled: false),
                ],
                leftOut: const ['own.jar'],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Mods · 1'), findsOneWidget);
      expect(find.text('Modrinth · Turned off'), findsOneWidget);
      expect(find.text('Not in the file · 1'), findsOneWidget);
    });

    testWidgets('a lookup that failed can be repeated', (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        app(
          ImportSharedInstanceDialog(
            share: const SharedInstance(name: 'P', minecraftVersion: '26.3'),
            resolve: () async {
              if (calls++ == 0) throw ModrinthApiException('No connection');
              return const ResolvedShare(items: [], unavailable: []);
            },
          ),
        ),
      );
      await tester.pump();
      expect(find.text('No connection'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump();
      expect(find.text('No connection'), findsNothing);
      expect(calls, 2);
    });
  });
}
