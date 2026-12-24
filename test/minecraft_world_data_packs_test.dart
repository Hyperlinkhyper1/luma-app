import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/curseforge_api_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mod_dependency_resolver.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mod_install_flow.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/modrinth_api_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_data_packs.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_reader.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/browse_content_tab.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/modrinth_ui.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/world_data_packs_section.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/world_settings_page.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _Repository extends Fake implements MinecraftLauncherRepository {
  @override
  Stream<List<McInstalledMod>> watchInstalledContent(
    String instanceId, {
    String? kind,
  }) => Stream.value(const []);
}

final _instance = McInstance(
  id: 'cozy',
  name: 'Cozy',
  versionId: '26.4.1',
  loader: 'fabric',
  minMemoryMb: 1024,
  maxMemoryMb: 4096,
  resolutionWidth: 854,
  resolutionHeight: 480,
  fullscreen: false,
  createdAt: DateTime(2026),
  totalPlayTimeSeconds: 0,
  pinned: false,
);

final _world = McWorldInfo(
  folderName: 'Home',
  name: 'Home sweet home',
  gameType: 0,
  sizeBytes: 0,
);

List<int> _zip(List<String> names) {
  final archive = Archive();
  for (final name in names) {
    archive.addFile(ArchiveFile.string(name, '{}'));
  }
  return ZipEncoder().encodeBytes(archive);
}

/// A level.dat that only says which data packs are off.
List<int> _level(List<String> disabled) {
  final out = BytesBuilder();
  void text(String s) {
    final bytes = utf8.encode(s);
    out.add([bytes.length >> 8, bytes.length & 255, ...bytes]);
  }

  void open(int type, String name) {
    out.addByte(type);
    text(name);
  }

  open(10, '');
  open(10, 'Data');
  open(8, 'LevelName');
  text('Home sweet home');
  open(10, 'DataPacks');
  open(9, 'Disabled');
  out.add([8, 0, 0, 0, disabled.length]);
  disabled.forEach(text);
  out.add([0, 0, 0]);
  return GZipEncoder().encodeBytes(out.takeBytes());
}

ModrinthProject _project(String id, String title, {String type = 'mod'}) =>
    ModrinthProject.fromJson({
      'id': id,
      'slug': id,
      'title': title,
      'project_type': type,
    });

Map<String, dynamic> _versionJson(
  String project,
  String id,
  List<String> files, {
  List<String> loaders = const ['datapack'],
  List<int>? bytes,
  List<String> requires = const [],
}) => {
  'id': id,
  'project_id': project,
  'loaders': loaders,
  'date_published': '2026-12-01T00:00:00Z',
  'dependencies': [
    for (final other in requires)
      {'project_id': other, 'dependency_type': 'required'},
  ],
  'files': [
    for (final (i, name) in files.indexed)
      {
        'url': 'https://cdn.example/$name',
        'filename': name,
        'primary': i == 0,
        'size': bytes?.length ?? 0,
        'hashes': {if (bytes != null) 'sha1': '${sha1.convert(bytes)}'},
      },
  ],
};

ModrinthVersion _version(
  String project,
  String id,
  List<String> files, {
  List<String> loaders = const ['datapack'],
  List<int>? bytes,
}) => ModrinthVersion.fromJson(
  _versionJson(project, id, files, loaders: loaders, bytes: bytes),
);

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}

Widget _app(Widget home) => MaterialApp(
  theme: LumaTheme.dark,
  locale: const Locale('en'),
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: home,
);

void main() {
  late Directory support;
  late Directory world;
  final sep = Platform.pathSeparator;
  const packs = WorldDataPacks('cozy', 'Home');
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  File inPacks(String name) => File('${world.path}${sep}datapacks$sep$name');

  setUp(() {
    support = Directory.systemTemp.createTempSync('luma-data-packs-');
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (_) async => support.path);
    world = Directory(
      [support.path, 'minecraft', 'instances', 'cozy', 'saves', 'Home'].join(
        sep,
      ),
    )..createSync(recursive: true);
    File('${world.path}${sep}level.dat').writeAsBytesSync(_level(const []));
  });

  tearDown(() {
    McPaths.setLinkedFolder('cozy', null);
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    support.deleteSync(recursive: true);
  });

  group('the folder of a world', () {
    test('lists what the game would read, and what is switched off', () async {
      Directory('${world.path}${sep}datapacks').createSync();
      final zip = _zip(['pack.mcmeta', 'data/a.json']);
      inPacks('on.zip').writeAsBytesSync(zip);
      inPacks('off.zip.disabled').writeAsBytesSync(zip);
      inPacks('in-game.zip').writeAsBytesSync(zip);
      inPacks('notes.txt').writeAsStringSync('hi');
      Directory(inPacks('empty').path).createSync();
      File('${inPacks('unpacked').path}${sep}pack.mcmeta')
        ..createSync(recursive: true)
        ..writeAsStringSync('{}');
      File(
        '${world.path}${sep}level.dat',
      ).writeAsBytesSync(_level(['file/in-game.zip']));

      final list = await packs.list();
      expect(
        [for (final p in list) (p.fileName, p.enabled, p.isFolder)],
        [
          ('in-game.zip', true, false),
          ('off.zip', false, false),
          ('on.zip', true, false),
          ('unpacked', true, true),
        ],
      );
      expect([for (final p in list) p.offInGame], [true, false, false, false]);
    });

    test('a world that is gone is not made again', () async {
      const gone = WorldDataPacks('cozy', 'Gone');
      await expectLater(gone.folder(), throwsA(isA<WorldReaderException>()));
      const outside = WorldDataPacks('cozy', '../Home');
      await expectLater(outside.folder(), throwsA(isA<WorldReaderException>()));
      expect(Directory('${world.parent.path}${sep}Gone').existsSync(), isFalse);
    });

    test('switching off and on renames, removing deletes', () async {
      final zip = File('${support.path}${sep}mine.zip')
        ..writeAsBytesSync(_zip(['pack.mcmeta', 'overlay/data/a.json']));
      final art = File('${support.path}${sep}art.zip')
        ..writeAsBytesSync(_zip(['pack.mcmeta', 'assets/a.png']));
      final result = await packs.addFiles([zip, art]);
      expect(result.added, 1);
      expect(result.rejected, ['art.zip']);

      await packs.setEnabled((await packs.list()).single, false);
      expect(inPacks('mine.zip.disabled').existsSync(), isTrue);
      expect(inPacks('mine.zip').existsSync(), isFalse);
      await packs.setEnabled((await packs.list()).single, true);
      expect(inPacks('mine.zip').existsSync(), isTrue);
      await packs.delete((await packs.list()).single);
      expect(await packs.list(), isEmpty);
      expect(zip.existsSync(), isTrue);
    });
  });

  group('installing', () {
    final bytes = _zip(['pack.mcmeta', 'data/a.json']);

    Future<T> online<T>(Future<T> Function() body) => http.runWithClient(
      body,
      () => MockClient((request) async => http.Response.bytes(bytes, 200)),
    );

    test('a newer version takes the place of the older one', () async {
      final project = _project('terra', 'Terralith');
      await online(() async {
        await packs.install(
          project,
          _version('terra', 'v1', ['t1.zip'], bytes: bytes),
        );
        await packs.setEnabled((await packs.list()).single, false);
        await packs.install(
          project,
          _version('terra', 'v2', ['t2.jar', 't2.zip'], bytes: bytes),
        );
      });
      final pack = (await packs.list()).single;
      expect((pack.fileName, pack.enabled), ('t2.zip', true));
      expect((pack.projectId, pack.versionId), ('terra', 'v2'));
      expect(pack.name, 'Terralith');
      expect(
        world.listSync(recursive: true).whereType<File>().map(
          (f) => f.path.split(sep).last,
        ),
        unorderedEquals(['level.dat', 't2.zip']),
      );
    });

    test('overlapping installs all remember their project', () async {
      await online(
        () => Future.wait([
          for (var i = 0; i < 6; i++)
            packs.install(
              _project('p$i', 'Pack $i'),
              _version('p$i', 'v$i', ['p$i.zip'], bytes: bytes),
            ),
        ]),
      );
      expect(
        [for (final p in await packs.list()) p.projectId],
        [for (var i = 0; i < 6; i++) 'p$i'],
      );
    });

    test('a file name can not leave the world', () async {
      await expectLater(
        online(
          () => packs.install(
            _project('evil', 'Evil'),
            _version('evil', 'v', ['../../evil.zip'], bytes: bytes),
          ),
        ),
        throwsA(isA<WorldReaderException>()),
      );
      expect(await packs.list(), isEmpty);
    });

    test('a mod-only version is refused', () async {
      await expectLater(
        packs.install(_project('m', 'Mod'), _version('m', 'v', ['m.jar'])),
        throwsA(isA<ModrinthApiException>()),
      );
    });
  });

  group('the catalogues', () {
    test('Modrinth is asked for data packs that fit the instance', () async {
      final urls = <Uri>[];
      final client = MockClient((request) async {
        urls.add(request.url);
        return http.Response(
          jsonEncode(
            request.url.path.endsWith('/search')
                ? {
                    'total_hits': 1,
                    'hits': [
                      {
                        'project_id': 'terra',
                        'title': 'Terralith',
                        'project_type': 'mod',
                        'categories': ['datapack', 'fabric', 'worldgen'],
                        'display_categories': ['fabric', 'worldgen'],
                      },
                    ],
                  }
                : [
                    _versionJson('terra', 'zip', ['t.zip']),
                    _versionJson('terra', 'jar', ['t.jar']),
                  ],
          ),
          200,
        );
      });
      await http.runWithClient(() async {
        final result = await ModrinthApiClient.instance.search(
          projectType: 'datapack',
          gameVersion: '26.4.1',
          loader: 'fabric',
        );
        expect(jsonDecode(urls.single.queryParameters['facets']!), [
          ['project_type:datapack'],
          ['versions:26.4.1'],
        ]);
        expect(result.hits.single.projectType, 'datapack');
        expect(result.hits.single.displayCategories, ['worldgen']);

        final versions = await ModInstallFlow.compatibleVersions(
          projectId: 'terra',
          instance: _instance,
          kind: 'datapack',
        );
        expect(urls.last.queryParameters['loaders'], '["datapack"]');
        expect([for (final v in versions) v.id], ['zip']);
      }, () => client);
    });

    test('CurseForge data packs are told apart from mods', () {
      final hit = CurseForgeApiClient.hitFromJson({
        'id': 1,
        'name': 'Pack',
        'classId': 6945,
      });
      expect(hit.projectType, 'datapack');
    });

    test('a pack brings its packs along, but not its mods', () async {
      final versions = {
        'lib': _versionJson('lib', 'lib1', ['lib.zip']),
        'art': _versionJson(
          'art',
          'art1',
          ['art.zip'],
          loaders: ['minecraft'],
        ),
        'mod': _versionJson('mod', 'mod1', ['mod.jar'], loaders: ['fabric']),
      };
      final deps = await http.runWithClient(
        () => ModDependencyResolver.resolveRequired(
          rootVersion: ModrinthVersion.fromJson(
            _versionJson(
              'root',
              'r',
              ['r.zip'],
              requires: ['lib', 'art', 'mod'],
            ),
          ),
          gameVersion: '26.4.1',
          loader: null,
          accepts: (p, v) => WorldDataPacks.kindOfDependency(p, v) != null,
        ),
        () => MockClient((request) async {
          final parts = request.url.pathSegments;
          final id = parts[2];
          return http.Response(
            jsonEncode(
              parts.last == 'version'
                  ? [versions[id]]
                  : {'id': id, 'slug': id, 'title': id},
            ),
            200,
          );
        }),
      );
      expect(
        {
          for (final d in deps.found)
            d.project.id: WorldDataPacks.kindOfDependency(d.project, d.version),
        },
        {'lib': 'datapack', 'art': 'resourcepack'},
      );
    });
  });

  testWidgets('from a world to browsing and one-click installing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bytes = _zip(['pack.mcmeta', 'data/a.json']);
    final client = MockClient((request) async {
      final path = request.url.path;
      if (request.url.host == 'cdn.example') {
        return http.Response.bytes(bytes, 200);
      }
      if (path.endsWith('/search')) {
        return http.Response(
          jsonEncode({
            'total_hits': 1,
            'hits': [
              {
                'project_id': 'terra',
                'title': 'Terralith',
                'project_type': 'mod',
              },
            ],
          }),
          200,
        );
      }
      if (path.endsWith('/version')) {
        return http.Response(
          jsonEncode([
            _versionJson('terra', 'v1', ['t.zip'], bytes: bytes),
          ]),
          200,
        );
      }
      return http.Response(
        jsonEncode({'id': 'terra', 'slug': 'terra', 'title': 'Terralith'}),
        200,
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(
        _app(
          WorldSettingsPage(
            instance: _instance,
            repository: _Repository(),
            world: _world,
          ),
        ),
      );
      await tester.tap(find.text('Data packs'));
      await _pumpUntil(tester, find.text('No data packs yet'));
      await tester.tap(find.text('Browse data packs'));
      await _pumpUntil(tester, find.text('Data packs for Home sweet home'));
      await _pumpUntil(tester, find.text('Terralith'));
      expect(find.text('Mods'), findsNothing);
      expect(find.byType(BrowseContentPage), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byType(ModrinthInstallButton));
      await _pumpUntil(
        tester,
        find.text('Installed Terralith into Home sweet home.'),
      );
      await _pumpUntil(tester, find.byIcon(Icons.check_rounded));
      expect(inPacks('t.zip').existsSync(), isTrue);

      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await _pumpUntil(tester, find.byType(Switch));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Terralith'), findsOneWidget);
      expect(find.text('No data packs yet'), findsNothing);

      await tester.tap(find.byType(Switch));
      for (var i = 0; i < 100 && !inPacks('t.zip.disabled').existsSync(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(inPacks('t.zip.disabled').existsSync(), isTrue);
    }, () => client);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the Data packs tab shows the packs of a world', (tester) async {
    Directory('${world.path}${sep}datapacks').createSync();
    inPacks(
      'mine.zip',
    ).writeAsBytesSync(_zip(['pack.mcmeta', 'data/a.json']));
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SingleChildScrollView(
            child: DataPacksSection(
              instance: _instance,
              repository: _Repository(),
            ),
          ),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('mine.zip'));
    expect(find.text('Home sweet home'), findsOneWidget);
  });
}
