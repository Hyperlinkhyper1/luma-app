import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/external_instance_import.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_prefs.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/luma_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/other_launchers/at_launcher.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/other_launchers/curseforge_launcher.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/memory_arguments.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/other_launchers/hand_over.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/other_launchers/installed_launchers.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/other_launchers/mmc_launcher.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/other_launchers/modrinth_launcher.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/other_launchers/other_launcher.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/quick_play.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/settings_tab.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

final _s = Platform.pathSeparator;

void _write(Directory base, String relative, String content) =>
    File('${base.path}$_s${relative.replaceAll('/', _s)}')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);

Map<String, String> _snapshot(Directory dir) => {
  for (final file in dir.listSync(recursive: true).whereType<File>())
    file.path.substring(dir.path.length + 1).replaceAll(_s, '/'): file
        .readAsStringSync(),
};

McInstance _instance({
  String name = 'Pack',
  String version = '1.20.1',
  String loader = 'fabric',
  String? jvmArgs,
  String? javaPath,
}) => McInstance(
  id: '0123456789abcdef0123456789abcdef',
  name: name,
  versionId: version,
  loader: loader,
  loaderVersion: loader == 'vanilla' ? null : '0.20.1',
  minMemoryMb: 1024,
  maxMemoryMb: 6144,
  jvmArgs: jvmArgs,
  javaPath: javaPath,
  resolutionWidth: 1280,
  resolutionHeight: 720,
  fullscreen: false,
  createdAt: DateTime(2026),
  totalPlayTimeSeconds: 0,
  pinned: false,
);

const _vanilla = {
  'id': '1.20.1',
  'type': 'release',
  'mainClass': 'net.minecraft.client.main.Main',
  'assetIndex': {'id': '5', 'url': 'https://example.com/5.json'},
  'downloads': {
    'client': {'url': 'https://example.com/client.jar'},
  },
  'libraries': [
    {'name': 'com.mojang:brigadier:1.1.8'},
  ],
  'arguments': {
    'game': ['--username', r'${auth_player_name}'],
    'jvm': ['-cp', r'${classpath}'],
  },
};

const _fabric = {
  'id': 'fabric-loader-0.20.1-1.20.1',
  'inheritsFrom': '1.20.1',
  'mainClass': 'Knot',
  'arguments': {
    'game': <String>[],
    'jvm': ['-DFabricMcEmu= net.minecraft.client.main.Main '],
  },
  'libraries': [
    {
      'name': 'net.fabricmc:fabric-loader:0.20.1',
      'url': 'https://maven.fabricmc.net/',
      'sha1': 'abc',
      'size': 3,
    },
    {'name': 'org.example:unhashed:1.0', 'url': 'https://example.com/maven'},
  ],
};

http.Client _internet() => MockClient((request) async {
  final path = request.url.path;
  if (path.contains('version_manifest')) {
    return http.Response(
      jsonEncode({
        'latest': {'release': '1.20.1', 'snapshot': '1.20.1'},
        'versions': [
          {
            'id': '1.20.1',
            'type': 'release',
            'url': 'https://example.com/1.20.1.json',
            'releaseTime': '2023-06-12T00:00:00Z',
            'sha1': 'vanilla-sha1',
          },
        ],
      }),
      200,
    );
  }
  if (path.endsWith('/1.20.1.json')) {
    return http.Response(jsonEncode(_vanilla), 200);
  }
  if (path.endsWith('/profile/json')) {
    return http.Response(jsonEncode(_fabric), 200);
  }
  if (path.endsWith('unhashed-1.0.jar')) return http.Response('jar', 200);
  return http.Response('', 404);
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late Directory root;
  late MinecraftLauncherDatabase db;
  late MinecraftLauncherRepository repository;
  late PathProviderPlatform previousPaths;
  late McInstance instance;
  late Map<String, String> original;
  var open = false;
  late List<List<String>> started;

  Future<void> start(String exe, List<String> args) async => started.add(args);
  Future<bool> isOpen() async => open;

  MmcLauncher prism([Directory? at]) => MmcLauncher(
    kind: ExternalLauncher.prism,
    root: at ?? root,
    exe: File('prismlauncher.exe'),
    running: isOpen,
    startProgram: start,
  );
  AtLauncher atLauncher() => AtLauncher(
    root: root,
    exe: File('ATLauncher.exe'),
    running: isOpen,
    startProgram: start,
  );
  LauncherHandOver handOver() => LauncherHandOver(
    repository,
    launcherFor: (kind, at) => switch (kind) {
      ExternalLauncher.prism => prism(at),
      ExternalLauncher.atLauncher => atLauncher(),
      _ => InstalledLaunchers.launcherFor(kind, at, null),
    },
  );
  Future<McInstance> fresh() async =>
      (await repository.watchInstance(instance.id).first)!;
  Future<Directory> own() => McPaths.ownDir(instance.id);
  Future<T> online<T>(Future<T> Function() body) =>
      http.runWithClient(body, _internet);

  setUp(() async {
    StorageGuard.instance = StorageGuardService();
    FlutterSecureStorage.setMockInitialValues({});
    // The space is there because user names have them.
    temp = Directory.systemTemp.createTempSync('luma other ');
    final support = Directory('${temp.path}${_s}support')..createSync();
    root = Directory('${temp.path}${_s}launcher')..createSync();
    previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths(support.path);
    db = MinecraftLauncherDatabase(NativeDatabase.memory());
    repository = MinecraftLauncherRepository(
      db,
      secretStore: SecureSecretStore(
        storageDir: Directory('${temp.path}${_s}secrets')..createSync(),
      ),
    );
    open = false;
    started = [];
    final id = await repository.createInstance(
      name: 'My Pack!',
      versionId: '1.20.1',
      loader: 'fabric',
      loaderVersion: '0.20.1',
    );
    instance = (await repository.watchInstance(id).first)!;
    final folder = await own();
    _write(folder, 'mods/sodium.jar', 'sodium');
    _write(folder, 'mods/off.jar.disabled', 'off');
    _write(folder, 'saves/World/level.dat', 'world');
    _write(folder, 'options.txt', 'fov:90');
    _write(folder, 'logs/latest.log', 'log');
    _write(folder, 'natives/lwjgl.dll', 'native');
    _write(folder, 'icon-1.png', 'icon');
    await repository.updateInstanceSettings(
      id,
      iconPath: '${folder.path}${_s}icon-1.png',
    );
    instance = await fresh();
    original = _snapshot(folder);
  });

  tearDown(() async {
    await db.close();
    PathProviderPlatform.instance = previousPaths;
    StorageGuard.instance.dispose();
    await temp.delete(recursive: true);
  });

  group('Prism Launcher', () {
    test('Voxy is kept from filling the memory of a small card', () async {
      String settings() => _snapshot(
        Directory('${root.path}${_s}instances${_s}My Pack_ (luma)'),
      )['instance.cfg']!;
      MemoryArguments.cards = const [
        GraphicsCard(memoryMb: 8144, isNvidia: false),
      ];
      addTearDown(() => MemoryArguments.cards = null);
      await handOver().play(instance, prism());
      expect(settings(), isNot(contains('voxy')));

      final mods = await McPaths.instanceSubDir(instance.id, 'mods');
      File('${mods.path}${_s}voxy-0.2.jar').writeAsStringSync('voxy');
      await repository.updateInstanceSettings(instance.id, jvmArgs: '-Dmine=1');
      await handOver().play(await fresh(), prism());
      expect(
        settings(),
        contains('JvmArgs=${MemoryArguments.voxyBuffer}1024 -Dmine=1'),
      );
      expect((await fresh()).jvmArgs, '-Dmine=1');
    });

    test('gets the files, starts the game, and gives them back', () async {
      await handOver().play(
        instance,
        prism(),
        quickPlay: const QuickPlayWorld('World'),
      );
      final folder = Directory(
        '${root.path}${_s}instances${_s}My Pack_ (luma)',
      );
      final there = _snapshot(folder);
      expect(there['.minecraft/saves/World/level.dat'], 'world');
      expect(there['.minecraft/mods/off.jar.disabled'], 'off');
      expect(there.keys, isNot(contains('.minecraft/icon-1.png')));
      expect(there.keys, isNot(contains('.minecraft/logs/latest.log')));
      expect(started, [
        ['--launch', 'My Pack_ (luma)', '--world', 'World'],
      ]);
      expect(
        (await fresh()).linkedDir,
        '${folder.path}$_s.minecraft',
        reason: 'luma goes on showing its worlds and mods',
      );
      final parsed = parseMmcInstance(
        pack: jsonDecode(there['mmc-pack.json']!) as Map<String, dynamic>,
        instanceCfg: there['instance.cfg']!,
        dir: folder,
        launcher: ExternalLauncher.prism,
      )!;
      expect(
        (parsed.name, parsed.mcVersion, parsed.loader, parsed.loaderVersion),
        ('My Pack! (luma)', '1.20.1', 'fabric', '0.20.1'),
      );

      // Played there: a new world and another mod.
      _write(folder, '.minecraft/saves/New/level.dat', 'new');
      _write(folder, '.minecraft/mods/lithium.jar', 'lithium');
      _write(folder, '.minecraft/logs/latest.log', 'their log');
      expect((await handOver().away()).map((i) => i.id), [instance.id]);
      await handOver().bringBack(instance);

      expect((await fresh()).linkedDir, isNull);
      expect(await handOver().away(), isEmpty);
      expect(folder.existsSync(), isFalse);
      expect(_snapshot(await own()), {
        ...original,
        'saves/New/level.dat': 'new',
        'mods/lithium.jar': 'lithium',
      });
      expect(
        (await repository.installedContent(
          instance.id,
        )).map((c) => (c.fileName, c.enabled)),
        unorderedEquals([
          ('sodium.jar', true),
          ('off.jar', false),
          ('lithium.jar', true),
        ]),
      );
    });

    test('a second Play leaves everything there as it is', () async {
      await handOver().play(instance, prism());
      final cfg = File(
        '${root.path}${_s}instances${_s}My Pack_ (luma)${_s}instance.cfg',
      )..writeAsStringSync('totalTimePlayed=60\nname=Theirs\n');
      open = true;
      await handOver().play(await fresh(), prism());
      expect(cfg.readAsStringSync(), contains('Theirs'));
      expect(started, hasLength(2));

      // A change has to go in, and only once the launcher is closed.
      await repository.updateInstanceSettings(instance.id, maxMemoryMb: 9000);
      await expectLater(
        handOver().play(await fresh(), prism()),
        throwsA(isA<OtherLauncherException>()),
      );
      open = false;
      await handOver().play(await fresh(), prism());
      final now = parseLauncherIni(cfg.readAsStringSync());
      expect(now['MaxMemAlloc'], '9000');
      expect(now['totalTimePlayed'], '60');
    });

    test('nothing moves while it is open', () async {
      open = true;
      await expectLater(
        handOver().play(instance, prism()),
        throwsA(isA<OtherLauncherException>()),
      );
      expect(_snapshot(await own()), original);
      expect(root.listSync(), isEmpty);
    });

    test('nothing moves back while the game runs', () async {
      await handOver().play(instance, prism());
      final linked = Directory((await fresh()).linkedDir!);
      _write(linked, 'logs/latest.log', 'busy');
      final before = _snapshot(linked);
      final log = File(
        '${linked.path}${_s}logs${_s}latest.log',
      ).openSync(mode: FileMode.append);
      try {
        await expectLater(
          handOver().bringBack(await fresh()),
          throwsA(isA<OtherLauncherException>()),
        );
      } finally {
        log.closeSync();
      }
      expect(_snapshot(linked), before);
      expect((await fresh()).linkedDir, linked.path);
    }, skip: !Platform.isWindows);

    test('a move that was cut off halfway is undone', () async {
      final folder = Directory('${root.path}${_s}instances${_s}Half');
      final game = Directory('${folder.path}$_s.minecraft')
        ..createSync(recursive: true);
      final here = await own();
      // The worlds were already there and the mods only copied in part.
      Directory('${here.path}${_s}saves').renameSync('${game.path}${_s}saves');
      _write(game, 'mods/sodium.jar', 'sod');
      File('${here.path}${_s}hand_over.json').writeAsStringSync(
        jsonEncode(
          HandOverRecord(
            launcher: ExternalLauncher.prism,
            root: root.path,
            entry: LauncherEntry(
              id: 'Half',
              folder: folder.path,
              gameDir: game.path,
            ),
          ).toJson(),
        ),
      );
      await handOver().bringBack(instance);
      expect(_snapshot(here), original);
    });

    test('leftovers in luma are set aside, not overwritten', () async {
      await handOver().play(instance, prism());
      final here = await own();
      _write(here, 'options.txt', 'left behind');
      Directory('${here.path}${_s}saves').createSync();
      await handOver().bringBack(await fresh());
      final back = _snapshot(here);
      expect(back['options.txt'], 'fov:90');
      expect(back['saves/World/level.dat'], 'world');
      expect(back.values, contains('left behind'));
    });

    test('the client goes along with its path in quotes', () {
      final cfg = MmcLauncher.instanceCfg(
        _instance(jvmArgs: '-XX:+UseZGC -Dfabric.addMods=x.jar'),
        client: LumaClientLaunch(
          loaderVersion: '0.20.1',
          jar: File('client.jar'),
          jvmArgs: const [r'-Dfabric.addMods=x.jar;C:\Us er\client.jar'],
        ),
      );
      expect(
        cfg,
        contains(
          'JvmArgs=-XX:+UseZGC '
          '-Dfabric.addMods="x.jar;C:/Us er/client.jar"\n',
        ),
      );
    });
  });

  group('an instance imported to play from its original folder', () {
    late McInstance linked;
    late Directory game;

    setUp(() async {
      game = Directory(
        '${root.path}${_s}instances${_s}Theirs$_s.minecraft',
      )..createSync(recursive: true);
      _write(game.parent, 'instance.cfg', 'name=Theirs\n');
      final id = await repository.createInstance(
        name: 'Theirs',
        versionId: '1.20.1',
        linkedDir: game.path,
      );
      linked = (await repository.watchInstance(id).first)!;
    });

    test('starts there as it is', () async {
      final before = _snapshot(root);
      open = true;
      await handOver().play(linked, prism());
      expect(started, [
        ['--launch', 'Theirs'],
      ]);
      expect(_snapshot(root), before);
      expect(await handOver().away(), isEmpty);
    });

    test('is not moved to another launcher', () async {
      final elsewhere = Directory('${temp.path}${_s}other')..createSync();
      await expectLater(
        handOver().play(linked, prism(elsewhere)),
        throwsA(isA<OtherLauncherException>()),
      );
      expect(game.existsSync(), isTrue);
      expect(started, isEmpty);
    });
  });

  group('ATLauncher', () {
    test('gets a complete version file and gives the mods back', () async {
      _write(
        root,
        'instances/Other/instance.json',
        '{"launcher":{"name":"My Pack luma"}}',
      );
      await online(() => handOver().play(instance, atLauncher()));
      final folder = Directory('${root.path}${_s}instances${_s}MyPackluma2');
      final json =
          jsonDecode(
                File('${folder.path}${_s}instance.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      expect(started.single.take(2), ['--launch', 'MyPackluma2']);
      expect(started.single, contains('--close-launcher'));

      final parsed = parseAtLauncherInstance(json, folder)!;
      expect(AtLauncher.safeName(parsed.name), 'MyPackluma2');
      expect((parsed.loader, parsed.loaderVersion), ('fabric', '0.20.1'));
      expect(json['mainClass'], 'Knot');
      expect(json['launcher']['minecraftVersionSha1'], 'vanilla-sha1');
      expect((json['arguments'] as Map)['jvm'], [
        '-cp',
        r'${classpath}',
        '-DFabricMcEmu= net.minecraft.client.main.Main ',
      ]);
      final libraries = json['libraries'] as List;
      expect(libraries, hasLength(3));
      // Fabric's own hash, and one worked out from the file.
      expect(libraries[0]['downloads']['artifact']['sha1'], 'abc');
      expect(libraries[1]['downloads']['artifact'], {
        'path': 'org/example/unhashed/1.0/unhashed-1.0.jar',
        'sha1': 'f92e777f4341930bad9b2422283c4680d00dbc06',
        'size': 3,
        'url': 'https://example.com/maven/org/example/unhashed/1.0/'
            'unhashed-1.0.jar',
      });
      expect(
        File(
          '${root.path}${_s}libraries${_s}org${_s}example${_s}unhashed'
          '${_s}1.0${_s}unhashed-1.0.jar',
        ).readAsStringSync(),
        'jar',
      );

      _write(folder, 'disabledmods/set-aside.jar', 'aside');
      await handOver().bringBack(await fresh());
      expect(_snapshot(await own()), {
        ...original,
        'mods/set-aside.jar.disabled': 'aside',
      });
    });

    test('merges old versions, which have one line of arguments', () {
      final json = AtLauncher.instanceJson(
        _instance(
          name: 'Oud',
          loader: 'forge',
          javaPath: '${_s}java${_s}bin${_s}javaw.exe',
        ),
        id: 'Oudluma',
        vanilla: const {
          'mainClass': 'Main',
          'minecraftArguments': '--username x',
          'libraries': <Object>[],
        },
        vanillaSha1: 's',
        loader: 'forge',
        loaderVersion: '14.23.5.2860',
        profile: const {
          'mainClass': 'Launch',
          'minecraftArguments': '--username x --tweakClass Forge',
        },
      );
      expect(json['arguments']['game'], [
        '--username',
        'x',
        '--tweakClass',
        'Forge',
      ]);
      expect(json['launcher']['javaPath'], '${_s}java');
      expect(json['launcher']['name'], 'Oud (luma)');
      expect(json['launcher']['loaderVersion']['type'], 'Forge');
    });

    test('knows where a library goes', () {
      expect(
        AtLauncher.mavenPath('a.b:c:1:natives@zip'),
        'a/b/c/1/c-1-natives.zip',
      );
    });
  });

  group('the Modrinth App', () {
    late sqlite.Database app;

    setUp(() {
      app = sqlite.sqlite3.open('${root.path}${_s}app.db')
        ..execute('PRAGMA journal_mode = WAL')
        ..execute('CREATE TABLE settings (custom_dir TEXT)')
        ..execute(
          'CREATE TABLE instances (id TEXT, path TEXT, install_stage TEXT)',
        )
        ..execute(
          'CREATE TABLE instance_links '
          '(instance_id TEXT, imported_version_number TEXT)',
        );
    });
    tearDown(() => app.close());

    /// Does what the app does with a modpack it is asked to open.
    ModrinthLauncher modrinth({bool installs = true}) => ModrinthLauncher(
      root: root,
      exe: File('Modrinth App.exe'),
      running: isOpen,
      pollEvery: const Duration(milliseconds: 5),
      startProgram: (exe, args) async {
        started.add(args);
        if (!installs || !args.single.endsWith('.mrpack')) return;
        final pack = ZipDecoder().decodeBytes(
          File(args.single).readAsBytesSync(),
        );
        final index =
            jsonDecode(
                  utf8.decode(
                    pack.findFile('modrinth.index.json')!.content as List<int>,
                  ),
                )
                as Map<String, dynamic>;
        expect((index['dependencies'] as Map)['fabric-loader'], '0.20.1');
        final path = 'New ${started.length}';
        final folder = Directory('${root.path}${_s}profiles$_s$path');
        // It writes the options it keeps in sync right away.
        _write(folder, 'options.txt', 'synced');
        app
          ..execute("INSERT INTO instances VALUES (?, ?, 'installed')", [
            'local:$path',
            path,
          ])
          ..execute('INSERT INTO instance_links VALUES (?, ?)', [
            'local:$path',
            index['versionId'],
          ]);
      },
    );

    test('adds it once and starts it through a link', () async {
      // It takes instances while it is open.
      open = true;
      await handOver().play(
        instance,
        modrinth(),
        quickPlay: const QuickPlayServer('play.example.com:25566'),
      );
      expect(started.last, [
        'modrinth://launch/instance/local%3ANew%201'
            '?server=play.example.com%3A25566',
      ]);
      final linked = Directory((await fresh()).linkedDir!);
      expect(linked.path, endsWith('New 1'));
      expect(_snapshot(linked)['options.txt'], 'fov:90');
      expect(_snapshot(linked)['saves/World/level.dat'], 'world');

      await handOver().bringBack(await fresh());
      expect(_snapshot(await own()), original);

      // The empty instance there is used again.
      await handOver().play(await fresh(), modrinth());
      expect(started.where((a) => a.single.endsWith('.mrpack')), hasLength(1));

      // Another loader version makes it another instance.
      await repository.changeVersion(
        instance.id,
        versionId: '1.20.4',
        loader: 'fabric',
        loaderVersion: '0.20.1',
      );
      await handOver().play(await fresh(), modrinth());
      final moved = Directory((await fresh()).linkedDir!);
      expect(moved.path, isNot(linked.path));
      expect(_snapshot(moved)['saves/World/level.dat'], 'world');
      expect(_snapshot(linked).values, isNot(contains('world')));
    });

    test('cancelling leaves the files where they are', () async {
      await expectLater(
        handOver().play(
          instance,
          modrinth(installs: false),
          isCancelled: () => true,
        ),
        throwsA(isA<HandOverCancelled>()),
      );
      expect(_snapshot(await own()), original);
      expect(await handOver().away(), isEmpty);
    });
  });

  test('CurseForge gets the instance as it writes them itself', () {
    final json = CurseForgeLauncher.instanceJson(
      _instance(),
      folder: 'C:${_s}Instances${_s}Pack (luma)',
      baseModLoader: CurseForgeLauncher.fabricLoader(
        '1.20.1',
        '0.20.1',
        _fabric,
      ),
      before: const {'playedCount': 4, 'name': 'Old'},
    );
    expect(json['guid'], '01234567-89ab-cdef-0123-456789abcdef');
    expect(json['playedCount'], 4);
    final parsed = parseCurseForgeInstance(json, Directory('x'))!;
    expect(
      (parsed.name, parsed.mcVersion, parsed.loader, parsed.loaderVersion),
      ('Pack (luma)', '1.20.1', 'fabric', '0.20.1'),
    );
  });

  test('only launchers that are installed and used are offered', () async {
    final roaming = Directory('${temp.path}${_s}Roaming')..createSync();
    final local = Directory('${temp.path}${_s}Local')..createSync();
    final moved = Directory('${temp.path}${_s}Games')..createSync();
    _write(roaming, 'ATLauncher/ATLauncher.exe', '');
    _write(roaming, 'ATLauncher/configs/ATLauncher.json', '{}');
    _write(roaming, 'ModrinthApp/app.db', '');
    _write(roaming, 'PrismLauncher/prismlauncher.cfg', '');
    _write(local, 'Programs/PrismLauncher/prismlauncher.exe', '');
    _write(local, 'Programs/CurseForge Windows/CurseForge.exe', '');
    _write(moved, 'Instances/x', '');
    _write(
      roaming,
      'CurseForge/storage.json',
      jsonEncode({
        'minecraft-settings': jsonEncode({'minecraftRoot': moved.path}),
      }),
    );
    final found = await InstalledLaunchers.all({
      'APPDATA': roaming.path,
      'LOCALAPPDATA': local.path,
      'USERPROFILE': temp.path,
    });
    expect(found.map((l) => l.kind), [
      ExternalLauncher.atLauncher,
      ExternalLauncher.prism,
      ExternalLauncher.curseForge,
    ]);
    expect(found.last.root.path, moved.path);
  }, skip: !Platform.isWindows);

  testWidgets('the settings say what each choice does', (tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final prefs = LauncherPrefsStore.instance;
    await tester.runAsync(() async {
      await prefs.load();
      await prefs.save(const LauncherPrefs(playWith: PlayWith.multiMc));
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Scaffold(
          body: MinecraftLauncherScope(
            repository: repository,
            child: const SettingsTab(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    // Shown because it is the choice, whether or not it is installed here.
    expect(find.text('MultiMC'), findsOneWidget);
    expect(find.textContaining('its own window stays closed'), findsOneWidget);

    await tester.tap(find.text('luma'));
    await tester.pump();
    expect(prefs.value.playWith, PlayWith.luma);
    expect(find.textContaining('starts the game itself'), findsOneWidget);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  test('the choice is remembered', () {
    for (final choice in PlayWith.values) {
      final saved = const LauncherPrefs().copyWith(playWith: choice).toJson();
      expect(LauncherPrefs.fromJson(saved).playWith, choice);
    }
    for (final launcher in ExternalLauncher.values) {
      expect(PlayWith.of(launcher).other, launcher);
    }
  });
}
