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
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/modrinth_api_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/version_change.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/version_plan.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_reader.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/version_review.dart';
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

final _s = Platform.pathSeparator;

String _contentOf(String fileName) => 'content of $fileName';
String _hashOf(String text) => '${sha1.convert(utf8.encode(text))}';

/// A small Modrinth.
class _Catalogue {
  final _projects = <String, Map<String, dynamic>>{};
  final _versions = <Map<String, dynamic>>[];

  /// Paths that answer with an error.
  final broken = <String>{};

  /// Files whose download is not what the catalogue promised.
  final damaged = <String>{};

  void add(
    String version, {
    required String game,
    String type = 'mod',
    String loader = 'fabric',
    List<String> requires = const [],
    String? file,
    bool downloadable = true,
  }) {
    final id = version.split('-').first;
    final name = file ?? '$version${type == 'mod' ? '.jar' : '.zip'}';
    _projects[id] ??= {
      'id': id,
      'slug': id,
      'title': id.toUpperCase(),
      'project_type': type,
      'game_versions': <String>[],
    };
    (_projects[id]!['game_versions'] as List).add(game);
    _versions.insert(0, {
      'id': version,
      'project_id': id,
      'version_number': version,
      'loaders': [type == 'mod' ? loader : 'minecraft'],
      'game_versions': [game],
      'date_published': '2026-12-01T00:00:00Z',
      'dependencies': [
        for (final other in requires)
          {'project_id': other, 'dependency_type': 'required'},
      ],
      'files': [
        {
          'url': downloadable ? 'https://cdn.example/$name' : '',
          'filename': name,
          'primary': true,
          'size': utf8.encode(_contentOf(name)).length,
          'hashes': {'sha1': _hashOf(_contentOf(name))},
        },
      ],
    });
  }

  Future<T> online<T>(Future<T> Function() body) =>
      http.runWithClient(body, () => MockClient(_answer));

  Future<http.Response> _answer(http.Request request) async {
    final url = request.url;
    if (broken.contains(url.path)) return http.Response('', 500);
    if (url.host == 'cdn.example') {
      final name = url.pathSegments.last;
      return http.Response(damaged.contains(name) ? 'x' : _contentOf(name), 200);
    }
    List<dynamic> asked(String key) =>
        jsonDecode(url.queryParameters[key] ?? '[]') as List;
    final parts = url.pathSegments.skip(1).toList();
    final Object? found;
    switch (parts) {
      case ['versions']:
        found = [
          for (final v in _versions)
            if (asked('ids').contains(v['id'])) v,
        ];
      case ['projects']:
        found = [
          for (final id in asked('ids')) ?_projects[id],
        ];
      case ['version_files']:
        final hashes = (jsonDecode(request.body) as Map)['hashes'] as List;
        found = {
          for (final v in _versions)
            if (hashes.contains(v['files'][0]['hashes']['sha1']))
              v['files'][0]['hashes']['sha1']: v,
        };
      case ['project', final id, 'version']:
        found = [
          for (final v in _versions)
            if (v['project_id'] == id &&
                asked('game_versions').every(v['game_versions'].contains) &&
                asked('loaders').every(v['loaders'].contains))
              v,
        ];
      case ['project', final id]:
        found = _projects[id];
      default:
        found = null;
    }
    return http.Response(jsonEncode(found), found == null ? 404 : 200);
  }
}

class _FailingRepository extends MinecraftLauncherRepository {
  _FailingRepository(super.db, {super.secretStore});

  @override
  Future<void> finishVersionChange(
    String id, {
    required String versionId,
    required String loader,
    required String? loaderVersion,
    required Map<int, McInstalledModsCompanion> changed,
    required List<int> removed,
    required List<McInstalledModsCompanion> added,
  }) => throw StateError('disk full');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const old = '1.21';
  const next = '26.4';
  const target = VersionTarget(
    versionId: next,
    loader: 'fabric',
    loaderVersion: '0.20.0',
  );
  final releases = {old: DateTime(2024), next: DateTime(2026)};

  late Directory temp;
  late MinecraftLauncherDatabase db;
  late MinecraftLauncherRepository repository;
  late PathProviderPlatform previousPaths;
  late _Catalogue catalogue;
  late String id;
  late Directory game;

  Future<void> open() async {
    StorageGuard.instance = StorageGuardService();
    FlutterSecureStorage.setMockInitialValues({});
    temp = await Directory.systemTemp.createTemp('luma-mc-version-');
    previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths(temp.path);
    db = MinecraftLauncherDatabase(NativeDatabase.memory());
    repository = MinecraftLauncherRepository(
      db,
      secretStore: SecureSecretStore(
        storageDir: Directory('${temp.path}/secrets')..createSync(),
      ),
    );
    catalogue = _Catalogue();
    id = await repository.createInstance(
      name: 'Cozy',
      versionId: old,
      loader: 'fabric',
      loaderVersion: '0.16.0',
    );
    game = await McPaths.instanceDir(id);
  }

  Future<void> close() async {
    await db.close();
    PathProviderPlatform.instance = previousPaths;
    StorageGuard.instance.dispose();
    await temp.delete(recursive: true);
  }

  File at(String path) => File('${game.path}$_s${path.replaceAll('/', _s)}');

  void write(String path, String text) => at(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  /// Every file of the instance with its content, without the world backups.
  Map<String, String> files() => {
    for (final file in game.listSync(recursive: true).whereType<File>())
      if (!file.path.contains('-backup-'))
        file.path.substring(game.path.length + 1).replaceAll(_s, '/'): latin1
            .decode(file.readAsBytesSync()),
  };

  Future<McInstance> instance() async =>
      (await repository.watchInstance(id).first)!;

  Future<Map<String, McInstalledMod>> rows() async => {
    for (final row in await repository.installedContent(id)) row.fileName: row,
  };

  Future<void> install(
    String version, {
    String kind = 'mod',
    bool enabled = true,
    String? category,
    bool known = true,
  }) async {
    final name = '$version${kind == 'mod' ? '.jar' : '.zip'}';
    final folder = kind == 'mod' ? 'mods' : 'resourcepacks';
    write('$folder/$name${enabled ? '' : '.disabled'}', _contentOf(name));
    if (!known) return;
    final row = await repository.recordInstalledContent(
      instanceId: id,
      projectId: version.split('-').first,
      versionId: version,
      projectName: version.split('-').first,
      fileName: name,
      kind: kind,
      category: category,
    );
    if (!enabled) await repository.setContentEnabled(row, false);
  }

  void world(String name) {
    at('saves/$name/level.dat')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(
        gzip.encode([10, 0, 0, 10, 0, 4, ...utf8.encode('Data'), 0, 0]),
      );
  }

  Future<VersionPlan> plan({VersionTarget to = target}) async =>
      catalogue.online(
        () async => VersionPlanner(
          repository: repository,
          retryAfter: const [],
        ).make(instance: await instance(), target: to, releases: releases),
      );

  Future<void> apply(
    VersionPlan plan, {
    Map<int, LeftOutChoice> choices = const {},
    bool backUpWorlds = false,
    MinecraftLauncherRepository? using,
  }) => catalogue.online(
    () => VersionChange.apply(
      repository: using ?? repository,
      plan: plan,
      choices: choices,
      backUpWorlds: backUpWorlds,
    ),
  );

  /// The state of everything that must survive a failed change.
  Future<Object> state() async => (
    (await instance()).toJsonString(),
    [for (final row in await repository.installedContent(id)) '$row'].join(),
    jsonEncode(files()),
  );

  Set<String> names(Iterable<McInstalledMod> items) => {
    for (final item in items) item.fileName,
  };

  /// One of each: updates, stays, can't come along, needs something new.
  Future<void> cozy() async {
    catalogue
      ..add('sodium-1', game: old)
      ..add('sodium-2', game: next, requires: ['lib'])
      ..add('lib-1', game: next)
      ..add('off-1', game: old)
      ..add('off-2', game: next)
      ..add('both-1', game: old)
      ..add('stuck-1', game: old)
      ..add('gone-1', game: old)
      ..add('pack-1', game: old, type: 'resourcepack')
      ..add('pack-2', game: next, type: 'resourcepack')
      ..add('look-1', game: old, type: 'resourcepack');
    (catalogue._versions.firstWhere((v) => v['id'] == 'both-1')['game_versions']
            as List)
        .add(next);
    await install('sodium-1', category: 'Speed');
    await install('off-1', enabled: false);
    await install('both-1');
    await install('stuck-1');
    await install('gone-1');
    await install('pack-1', kind: 'resourcepack');
    await install('look-1', kind: 'resourcepack');
    write('mods/mine.jar', 'made by hand');
    write('config/sodium.json', '{}');
    write('options.txt', 'fov:0.5\nresourcePacks:["vanilla","file/pack-1.zip"]\n');
    world('Home');
  }

  group('an instance', () {
    setUp(open);
    tearDown(close);

    test('goes to a newer version with everything it can take', () async {
      await cozy();
      final made = await plan();
      expect(names(made.updates.map((u) => u.item)), {
        'sodium-1.jar',
        'off-1.jar',
        'pack-1.zip',
      });
      expect(names(made.kept), {'both-1.jar', 'look-1.zip'});
      expect(
        {for (final out in made.leftOut) out.item.fileName: out.reason},
        {
          'stuck-1.jar': LeftOutReason.noVersion,
          'gone-1.jar': LeftOutReason.noVersion,
          'mine.jar': LeftOutReason.unknown,
        },
      );
      expect(made.added.single.version.id, 'lib-1');
      expect(made.missing, isEmpty);
      expect(made.worldsAtRisk, isEmpty);

      final before = await rows();
      final level = files()['saves/Home/level.dat'];
      await apply(
        made,
        choices: {
          before['gone-1.jar']!.id: LeftOutChoice.remove,
          before['mine.jar']!.id: LeftOutChoice.keep,
        },
        backUpWorlds: true,
      );

      expect(files(), {
        'mods/sodium-2.jar': _contentOf('sodium-2.jar'),
        'mods/lib-1.jar': _contentOf('lib-1.jar'),
        'mods/off-2.jar.disabled': _contentOf('off-2.jar'),
        'mods/both-1.jar': _contentOf('both-1.jar'),
        'mods/stuck-1.jar.disabled': _contentOf('stuck-1.jar'),
        'mods/mine.jar': 'made by hand',
        'resourcepacks/pack-2.zip': _contentOf('pack-2.zip'),
        'resourcepacks/look-1.zip': _contentOf('look-1.zip'),
        'config/sodium.json': '{}',
        'options.txt':
            'fov:0.5\nresourcePacks:["vanilla","file/pack-2.zip"]\n',
        'saves/Home/level.dat': level,
      });
      final after = await rows();
      expect(after.keys, isNot(contains('gone-1.jar')));
      expect(after['sodium-2.jar']!.id, before['sodium-1.jar']!.id);
      expect(after['sodium-2.jar']!.category, 'Speed');
      expect(after['off-2.jar']!.enabled, isFalse);
      expect(after['stuck-1.jar']!.enabled, isFalse);
      expect(after['mine.jar']!.enabled, isTrue);
      expect(after['lib-1.jar']!.projectId, 'lib');
      final now = await instance();
      expect((now.versionId, now.loaderVersion), (next, '0.20.0'));
      final backup = at('saves').parent.listSync(recursive: true).where(
        (f) => f.path.contains('Home-backup-'),
      );
      expect(backup, hasLength(1));
    });

    test('goes back to an older version, and says which worlds suffer', () async {
      catalogue
        ..add('sodium-1', game: old)
        ..add('sodium-2', game: next);
      await install('sodium-2');
      world('Home');
      await repository.changeVersion(
        id,
        versionId: next,
        loader: 'fabric',
        loaderVersion: '0.20.0',
      );
      final made = await plan(
        to: const VersionTarget(
          versionId: old,
          loader: 'fabric',
          loaderVersion: '0.16.0',
        ),
      );
      expect(made.worldsAtRisk.single.name, 'Home');
      await apply(made);
      expect(files().keys, contains('mods/sodium-1.jar'));
      expect(files().keys, isNot(contains('mods/sodium-2.jar')));
    });

    test('a hand-placed mod is recognised by its content', () async {
      catalogue
        ..add('sodium-1', game: old)
        ..add('sodium-2', game: next);
      await install('sodium-1', known: false);
      expect((await plan()).updates.single.version.id, 'sodium-2');
    });

    test('a mod can not come along without what it needs', () async {
      catalogue
        ..add('lib-1', game: old)
        ..add('mid-1', game: old, requires: ['lib'])
        ..add('mid-2', game: next, requires: ['lib'])
        ..add('top-1', game: old, requires: ['mid'])
        ..add('top-2', game: next, requires: ['mid']);
      await install('lib-1');
      await install('mid-1');
      await install('top-1');
      final made = await plan();
      expect(made.updates, isEmpty);
      expect(
        {for (final m in made.leftOut) m.item.fileName: m.needs},
        {'lib-1.jar': null, 'mid-1.jar': 'lib', 'top-1.jar': 'mid'},
      );
    });

    test('two copies of a mod do not end up in one file', () async {
      catalogue
        ..add('sodium-0', game: '1.20')
        ..add('sodium-1', game: old)
        ..add('sodium-2', game: next);
      await install('sodium-0', enabled: false);
      await install('sodium-1');
      final made = await plan();
      expect(made.updates.single.item.fileName, 'sodium-1.jar');
      expect(made.leftOut.single.reason, LeftOutReason.duplicate);
      await apply(made);
      expect(files().keys, {'mods/sodium-0.jar.disabled', 'mods/sodium-2.jar'});
    });

    test('a new version under the same file name replaces it', () async {
      catalogue
        ..add('sodium-1', game: old)
        ..add('sodium-2', game: next, file: 'sodium-1.jar');
      await install('sodium-1');
      write('mods/sodium-1.jar', 'the old one');
      await apply(await plan());
      expect(files(), {'mods/sodium-1.jar': _contentOf('sodium-1.jar')});
      expect((await rows()).values.single.versionId, 'sodium-2');
    });

    test('without a loader every mod is left out, without asking', () async {
      await install('sodium-1');
      final made = await plan(
        to: const VersionTarget(versionId: next, loader: 'vanilla'),
      );
      expect(made.leftOut.single.reason, LeftOutReason.noLoader);
      await apply(made);
      expect(files().keys, {'mods/sodium-1.jar.disabled'});
      expect((await instance()).loaderVersion, isNull);
    });

    test('a catalogue that fails is no reason to leave a mod out', () async {
      await cozy();
      catalogue.broken.add('/v2/project/sodium/version');
      final before = files();
      await expectLater(plan(), throwsA(isA<ModrinthApiException>()));
      expect(files(), before);
    });
  });

  group('nothing changes when', () {
    late VersionPlan made;
    late Object before;

    setUp(() async {
      await open();
      await cozy();
      made = await plan();
      before = await state();
    });
    tearDown(close);

    test('a download is not what it should be', () async {
      catalogue.damaged.add('off-2.jar');
      await expectLater(apply(made), throwsA(anything));
      expect(await state(), before);
    });

    test('a file is in the way halfway', () async {
      write('mods/lib-1.jar', 'someone else');
      final now = await state();
      await expectLater(apply(made), throwsA(isA<FileSystemException>()));
      expect(await state(), now);
    });

    test('the database refuses', () async {
      final failing = _FailingRepository(
        db,
        secretStore: SecureSecretStore(
          storageDir: Directory('${temp.path}/secrets'),
        ),
      );
      await expectLater(
        apply(made, using: failing),
        throwsA(isA<StateError>()),
      );
      expect(await state(), before);
    });

    test('the game has a world open', () async {
      write('saves/Home/session.lock', '☃');
      final now = await state();
      final lock = await at('saves/Home/session.lock').open(
        mode: FileMode.append,
      );
      await lock.lock(FileLock.exclusive);
      await expectLater(apply(made), throwsA(isA<WorldReaderException>()));
      await lock.unlock();
      await lock.close();
      expect(await state(), now);
    });

    test('the instance is no longer what was checked', () async {
      final mod = (await rows())['both-1.jar']!;
      await repository.setContentEnabled(mod.id, false);
      final now = await state();
      await expectLater(
        apply(made),
        throwsA(isA<VersionChangeException>()),
      );
      expect(await state(), now);
    });
  });

  group('luma closed halfway:', () {
    const moves = [
      ['mods/a.jar', '.luma-version-change/old/0'],
      ['mods/b.jar', 'mods/b.jar.disabled'],
      ['.luma-version-change/new/0', 'mods/a.jar'],
      ['.luma-version-change/new/1', 'mods/c.jar'],
    ];

    void cutOff(int after) {
      write('mods/a.jar', 'old a');
      write('mods/b.jar', 'b');
      write('.luma-version-change/new/0', 'new a');
      write('.luma-version-change/new/1', 'c');
      Directory(at('.luma-version-change/old/x').parent.path).createSync();
      write(
        '.luma-version-change/journal.json',
        jsonEncode({
          'version': next,
          'loader': 'fabric',
          'loaderVersion': '0.20.0',
          'moves': moves,
        }),
      );
      for (final [from, to] in moves.take(after)) {
        at(from).renameSync(at(to).path);
      }
    }

    setUp(open);
    tearDown(close);

    for (var i = 0; i <= moves.length; i++) {
      test('$i files in, all of them go back', () async {
        cutOff(i);
        await VersionChange.recover(repository, id);
        expect(files(), {'mods/a.jar': 'old a', 'mods/b.jar': 'b'});
        await VersionChange.recover(repository, id);
        expect(files(), {'mods/a.jar': 'old a', 'mods/b.jar': 'b'});
      });
    }

    test('after the turning point the change stays', () async {
      cutOff(moves.length);
      await repository.changeVersion(
        id,
        versionId: next,
        loader: 'fabric',
        loaderVersion: '0.20.0',
      );
      await VersionChange.recover(repository, id);
      expect(files(), {
        'mods/a.jar': 'new a',
        'mods/b.jar.disabled': 'b',
        'mods/c.jar': 'c',
      });
    });

    test('a file put back by hand is kept next to the old one', () async {
      cutOff(1);
      write('mods/a.jar', 'by hand');
      await VersionChange.recover(repository, id);
      expect(files()['mods/a.jar'], 'by hand');
      expect(files().values, contains('old a'));
    });

    test('a journal never reaches outside the instance', () async {
      final outside = File('${game.parent.path}${_s}secret.txt')
        ..writeAsStringSync('mine');
      write(
        '.luma-version-change/journal.json',
        jsonEncode({
          'version': next,
          'loader': 'fabric',
          'loaderVersion': null,
          'moves': [
            ['mods/stolen.jar', '../secret.txt'],
          ],
        }),
      );
      await expectLater(
        VersionChange.recover(repository, id),
        throwsA(isA<VersionChangeException>()),
      );
      expect(outside.readAsStringSync(), 'mine');
    });
  });

  testWidgets('the dialog shows the plan and carries it out', (tester) async {
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late McInstance current;
    await tester.runAsync(() async {
      await open();
      await cozy();
      current = await instance();
    });
    String? result;

    /// Lets the real files and database do their work between frames.
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 300 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(done(), isTrue);
    }

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.light,
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showDialog<String>(
                context: context,
                builder: (_) => VersionReview(
                  repository: repository,
                  instance: current,
                  target: target,
                  releases: releases,
                  onBack: () {},
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await until(() => find.text('Can’t be updated (3)').evaluate().isNotEmpty);
      expect(tester.takeException(), isNull);
      expect(find.text('Will be updated (3)'), findsOneWidget);
      expect(find.text('Also needed (1)'), findsOneWidget);
      expect(find.text('Back up all worlds first (1)'), findsOneWidget);

      await tester.tap(find.text('Remove all'));
      await tester.pump();
      await tester.tap(find.text('Change version'));
      await tester.pump();
      await until(() => result != null);
    }, () => MockClient(catalogue._answer));
    expect(result, next);
    expect(files().keys, isNot(contains('mods/stuck-1.jar')));
    expect(files().keys, isNot(contains('mods/mine.jar')));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(close);
  });
}
