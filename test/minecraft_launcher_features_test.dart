import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/data/skin_model.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/content_folder.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/crash_diagnosis.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/game_log.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/instance_duplicator.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_prefs.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_storage.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/library_view.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/microsoft_auth_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/minecraft_session.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/session_stats.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/skin_library.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/skin_profile_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_page.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/crash_dialog.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/launcher_intro.dart';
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

class _FakeAuth extends MicrosoftAuthClient {
  _FakeAuth({this.isConfigured = true}) : super('client');
  @override
  final bool isConfigured;
  String? usedRefreshToken;

  @override
  Future<MicrosoftAuthResult> signInWithRefreshToken(
    String refreshToken,
  ) async {
    usedRefreshToken = refreshToken;
    return MicrosoftAuthResult(
      mcAccessToken: 'fresh-access',
      mcAccessTokenExpiresAt: DateTime.now().add(const Duration(days: 1)),
      msaRefreshToken: 'fresh-refresh',
      uuid: 'uuid-1',
      username: 'Steve',
    );
  }
}

Future<File> _zip(String path, Map<String, String> entries) async {
  final archive = Archive();
  for (final entry in entries.entries) {
    archive.addFile(ArchiveFile.string(entry.key, entry.value));
  }
  final file = File(path);
  await file.parent.create(recursive: true);
  return file.writeAsBytes(ZipEncoder().encodeBytes(archive));
}

PlaySession _session(DateTime start, Duration length, {String id = 'a'}) =>
    PlaySession(instanceId: id, start: start, end: start.add(length));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sep = Platform.pathSeparator;

  group('session stats', () {
    final now = DateTime(2026, 12, 12, 18);

    test('a session past midnight counts towards both days', () {
      final stats = SessionStats([
        _session(DateTime(2026, 12, 11, 23), const Duration(hours: 3)),
      ], now: now);
      expect(stats.lastDays(3).map((d) => d.played.inHours), [0, 1, 2]);
      expect(stats.playedInLastDays(7), const Duration(hours: 3));
      expect(stats.longest, const Duration(hours: 3));
    });

    test('the streak survives until a whole day is missed', () {
      final days = [9, 10, 11].map(
        (d) => _session(DateTime(2026, 12, d, 12), const Duration(hours: 1)),
      );
      expect(SessionStats([...days], now: now).streak, 3);
      expect(
        SessionStats([...days], now: DateTime(2026, 12, 13, 8)).streak,
        0,
      );
      expect(SessionStats(const [], now: now).streak, 0);
    });

    test('lists days across a clock change without gaps or repeats', () {
      final stats = SessionStats(const [], now: DateTime(2026, 11, 2, 1));
      final days = stats.lastDays(10).map((d) => d.day).toList();
      expect(days.first, DateTime(2026, 10, 24));
      expect(days.last, DateTime(2026, 11, 2));
      expect(days.toSet(), hasLength(10));
    });

    test('ranks instances by time', () {
      final stats = SessionStats([
        _session(now, const Duration(minutes: 5)),
        _session(now, const Duration(minutes: 9), id: 'b'),
        _session(now, const Duration(minutes: 5)),
      ], now: now);
      expect(stats.byInstance.map((e) => e.instanceId), ['a', 'b']);
      expect(stats.average.inSeconds, (19 * 60) ~/ 3);
    });
  });

  group('game log', () {
    const sample = [
      '[12:00:01] [main/INFO]: Loading Minecraft',
      '[12:00:02] [Render thread/WARN]: Missing sound',
      '[12:00:03] [Render thread/ERROR]: Could not tick',
      'java.lang.NullPointerException: oops',
      '\tat net.minecraft.Foo.bar(Foo.java:1)',
      '[12:00:04] [main/INFO]: Stopping!',
    ];

    test('a stack trace belongs to the error above it', () {
      expect(parseLog(sample).map((l) => l.level), [
        LogLevel.info,
        LogLevel.warning,
        LogLevel.error,
        LogLevel.error,
        LogLevel.error,
        LogLevel.info,
      ]);
    });

    test('filters by level and text', () {
      final lines = parseLog(sample);
      expect(filterLog(lines, minimum: LogLevel.error), hasLength(3));
      expect(filterLog(lines, query: 'SOUND').single.text, sample[1]);
      expect(filterLog(lines, query: 'sound', minimum: LogLevel.error), []);
    });

    test('a live log keeps what came in before anyone looked', () async {
      final source = StreamController<String>.broadcast();
      final log = LiveGameLog(source.stream);
      sample.forEach(source.add);
      await pumpEventQueue();
      expect(log.lines, hasLength(sample.length));
      log.dispose();
      await source.close();
    });
  });

  group('crash diagnosis', () {
    test('names a missing Fabric dependency', () {
      final d = diagnoseCrash('''
[12:00:00] [main/ERROR]: Incompatible mods found!
net.fabricmc.loader.impl.FormattedException: Some of your mods are incompatible with the game or each other!
A potential solution has been determined, this may resolve your problem:
	 - Install fabric-api, any version.
More details:
	 - Mod 'Sodium' (sodium) 0.5.3 requires any version of fabric-api, which is missing!
	 - Mod 'Create' (create) 1.0 requires version 2.0 or later of mod 'Porting Lib' (porting_lib), which is missing!
''');
      expect(d.cause, CrashCause.missingDependency);
      expect(d.subjects, ['fabric-api', 'Porting Lib']);
      expect(d.evidence, contains('Sodium'));
    });

    test('names a missing Forge dependency', () {
      final d = diagnoseCrash(
        "Missing or unsupported mandatory dependencies:\n"
        "\tMod ID: 'curios', Requested by: 'artifacts', Expected range: '[5,)', Actual version: '[MISSING]'\n",
      );
      expect(d.cause, CrashCause.missingDependency);
      expect(d.subjects, ['curios']);
    });

    test('recognises the common machine problems', () {
      const samples = {
        'java.lang.OutOfMemoryError: Java heap space': CrashCause.outOfMemory,
        'Error: Could not reserve enough space for 33554432KB object heap':
            CrashCause.outOfMemory,
        "Unrecognized VM option 'UseFoo'": CrashCause.badJvmArgs,
        'java.lang.UnsupportedClassVersionError: foo/Bar has been compiled by a more recent version of the Java Runtime':
            CrashCause.wrongJava,
        '[main/ERROR]: GLFW error 65542: WGL: The driver does not appear to support OpenGL':
            CrashCause.graphics,
        '# C  [nvoglv64.dll+0x12af]': CrashCause.graphics,
        'java.util.zip.ZipException: zip END header not found':
            CrashCause.corruptFile,
        'java.io.IOException: There is not enough space on the disk':
            CrashCause.diskFull,
      };
      for (final MapEntry(:key, :value) in samples.entries) {
        expect(diagnoseCrash('noise\n$key\nmore').cause, value, reason: key);
      }
    });

    test('names the mod behind a failed entrypoint or mixin', () {
      expect(
        diagnoseCrash(
          "java.lang.RuntimeException: Could not execute entrypoint stage 'main' due to errors, provided by 'examplemod'!",
        ).subjects,
        ['examplemod'],
      );
      final mixin = diagnoseCrash(
        'Mixin apply for mod lithium failed lithium.mixins.json:Foo',
      );
      expect(mixin.cause, CrashCause.modFailed);
      expect(mixin.subjects, ['lithium']);
    });

    test('an unknown crash still shows its root cause', () {
      final d = diagnoseCrash(
        'Description: Ticking entity\n'
        'java.lang.IllegalStateException: outer\n'
        '\tat a.b(C.java:1)\n'
        'Caused by: java.lang.NullPointerException: the real one\n',
      );
      expect(d.cause, CrashCause.unknown);
      expect(d.evidence, contains('the real one'));
      expect(diagnoseCrash('').evidence, isNull);
    });
  });

  group('launcher settings', () {
    test('survive a round trip and reject nonsense', () {
      const prefs = LauncherPrefs(
        maxMemoryMb: 8192,
        fullscreen: true,
        jvmArgs: '-XX:+UseZGC',
        afterLaunch: AfterLaunch.hide,
        reopenAfterGame: false,
        sort: LibrarySort.playtime,
        group: LibraryGroup.custom,
      );
      final back = LauncherPrefs.fromJson(
        jsonDecode(jsonEncode(prefs.toJson())) as Map<String, dynamic>,
      );
      expect(back.toJson(), prefs.toJson());

      final odd = LauncherPrefs.fromJson({
        'minMemoryMb': 9000,
        'maxMemoryMb': 2048,
        'resolutionWidth': -5,
        'afterLaunch': 'explode',
      });
      expect(odd.minMemoryMb, 2048);
      expect(odd.resolutionWidth, 854);
      expect(odd.afterLaunch, AfterLaunch.keep);
    });
  });

  group('with files and a database', () {
    late Directory temp;
    late MinecraftLauncherDatabase db;
    late MinecraftLauncherRepository repository;
    late PathProviderPlatform previousPaths;

    MinecraftLauncherRepository open(
      MinecraftLauncherDatabase db, {
      LauncherPrefs? defaults,
    }) => MinecraftLauncherRepository(
      db,
      secretStore: SecureSecretStore(
        storageDir: Directory('${temp.path}${sep}secrets')..createSync(),
      ),
      loadDefaults: defaults == null ? null : () async => defaults,
    );

    setUp(() async {
      StorageGuard.instance = StorageGuardService();
      FlutterSecureStorage.setMockInitialValues({});
      temp = await Directory.systemTemp.createTemp('luma-mc-features-');
      previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _SupportPaths(temp.path);
      db = MinecraftLauncherDatabase(NativeDatabase.memory());
      repository = open(db);
    });

    tearDown(() async {
      await db.close();
      PathProviderPlatform.instance = previousPaths;
      StorageGuard.instance.dispose();
      await temp.delete(recursive: true);
    });

    Future<McInstance> instance(String id) async =>
        (await repository.watchInstance(id).first)!;

    test('a finished session adds to the playtime', () async {
      final id = await repository.createInstance(name: 'A', versionId: '26.2');
      final launch = await repository.recordLaunchStart(id);
      await repository.finishSession(
        launch,
        startedAt: DateTime.now().subtract(const Duration(minutes: 30)),
        exitCode: 0,
        logFilePath: 'a.log',
      );
      expect(
        (await instance(id)).totalPlayTimeSeconds,
        inInclusiveRange(1799, 1805),
      );
      final failed = await repository.recordLaunchStart(id);
      await repository.recordLaunchEnd(failed, exitCode: -1);
      final sessions = await repository.watchSessions().first;
      expect(sessions.single.id, launch);
    });

    test('new instances start with the launcher defaults', () async {
      final own = open(
        db,
        defaults: const LauncherPrefs(
          maxMemoryMb: 8192,
          resolutionWidth: 1920,
          resolutionHeight: 1080,
          jvmArgs: ' -XX:+UseZGC ',
        ),
      );
      final id = await own.createInstance(name: 'A', versionId: '26.2');
      final created = await instance(id);
      expect(created.maxMemoryMb, 8192);
      expect(created.resolutionWidth, 1920);
      expect(created.jvmArgs, '-XX:+UseZGC');
    });

    test('empty text clears an optional setting, null leaves it', () async {
      final id = await repository.createInstance(name: 'A', versionId: '26.2');
      await repository.updateInstanceSettings(
        id,
        jvmArgs: '-Xfoo',
        javaPath: r'C:\java.exe',
        groupName: 'Friends',
      );
      await repository.updateInstanceSettings(id, jvmArgs: '');
      final after = await instance(id);
      expect(after.jvmArgs, isNull);
      expect(after.javaPath, r'C:\java.exe');
      expect(await repository.instanceGroups(), ['Friends']);
    });

    test('a copy has its own files, content list and playtime', () async {
      final id = await repository.createInstance(name: 'A', versionId: '26.2');
      final dir = (await McPaths.instanceDir(id)).path;
      for (final path in [
        'mods${sep}a.jar',
        'saves${sep}World${sep}level.dat',
        'logs${sep}old.log',
        'options.txt',
        'icon.png',
      ]) {
        final file = File('$dir$sep$path');
        await file.parent.create(recursive: true);
        await file.writeAsString(path);
      }
      await repository.recordInstalledContent(
        instanceId: id,
        fileName: 'a.jar',
        projectId: 'p',
      );
      await repository.updateInstanceSettings(
        id,
        iconPath: '$dir${sep}icon.png',
      );
      await repository.setPinned(id, true);
      final copyId = await InstanceDuplicator.duplicate(
        repository: repository,
        source: await instance(id),
        name: 'B',
        includeWorlds: false,
      );
      final copy = await instance(copyId);
      final copyDir = (await McPaths.instanceDir(copyId)).path;
      expect(copy.name, 'B');
      expect(copy.pinned, isFalse);
      expect(copy.iconPath, '$copyDir${sep}icon.png');
      expect(File(copy.iconPath!).existsSync(), isTrue);
      expect(File('$copyDir${sep}mods${sep}a.jar').existsSync(), isTrue);
      expect(Directory('$copyDir${sep}saves').existsSync(), isFalse);
      expect(Directory('$copyDir${sep}logs').existsSync(), isFalse);
      expect(
        (await repository.installedContent(copyId)).single.projectId,
        'p',
      );

      await repository.deleteInstance(id);
      expect(await repository.installedContent(id), isEmpty);
      expect(await repository.installedContent(copyId), hasLength(1));
    });

    test('an old database gains the columns and its lost playtime', () async {
      final path = '${temp.path}${sep}old.db';
      final old = sqlite.sqlite3.open(path);
      old.execute('''
        CREATE TABLE mc_accounts (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, type TEXT NOT NULL, username TEXT NOT NULL, uuid TEXT NOT NULL, access_token TEXT, refresh_token TEXT, access_token_expires_at INTEGER, avatar_url TEXT, is_active INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE mc_instances (id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL, version_id TEXT NOT NULL, loader TEXT NOT NULL DEFAULT 'vanilla', loader_version TEXT, icon_path TEXT, min_memory_mb INTEGER NOT NULL DEFAULT 1024, max_memory_mb INTEGER NOT NULL DEFAULT 4096, jvm_args TEXT, java_path TEXT, resolution_width INTEGER NOT NULL DEFAULT 854, resolution_height INTEGER NOT NULL DEFAULT 480, fullscreen INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL DEFAULT 0, last_played_at INTEGER, total_play_time_seconds INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE mc_launch_history (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, instance_id TEXT NOT NULL REFERENCES mc_instances (id), started_at INTEGER NOT NULL, ended_at INTEGER, exit_code INTEGER, log_file_path TEXT);
        CREATE TABLE mc_installed_mods (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, instance_id TEXT NOT NULL REFERENCES mc_instances (id), project_id TEXT, version_id TEXT, project_name TEXT, project_icon_url TEXT, file_name TEXT NOT NULL, sha1 TEXT, enabled INTEGER NOT NULL DEFAULT 1, kind TEXT NOT NULL DEFAULT 'mod', installed_at INTEGER NOT NULL DEFAULT 0);
        INSERT INTO mc_instances (id, name, version_id) VALUES ('played', 'Played', '26.2'), ('never', 'Never', '26.2');
        INSERT INTO mc_launch_history (instance_id, started_at, ended_at, log_file_path) VALUES
          ('played', 1000, 4600, 'a.log'), ('played', 9000, 9060, 'b.log'),
          ('played', 20000, 90000, NULL), ('played', 95000, NULL, NULL);
        INSERT INTO mc_installed_mods (instance_id, file_name) VALUES ('played', 'a.jar');
        PRAGMA user_version = 2;
      ''');
      old.close();
      final upgraded = MinecraftLauncherDatabase(NativeDatabase(File(path)));
      final rows = {
        for (final row in await upgraded.select(upgraded.mcInstances).get())
          row.id: row,
      };
      final imported = await upgraded.select(upgraded.mcImportedStats).get();
      final mods = await upgraded.select(upgraded.mcInstalledMods).get();
      await upgraded.close();
      expect(imported, isEmpty);
      expect(mods.single.category, isNull);
      expect(rows['played']!.totalPlayTimeSeconds, 3660);
      expect(rows['never']!.totalPlayTimeSeconds, 0);
      expect(rows['played']!.pinned, isFalse);
      expect(rows['played']!.groupName, isNull);
    });

    test('files are sorted into the right folder by what they hold', () async {
      final mod = await _zip('${temp.path}${sep}in${sep}cool-mod-1.jar', {
        'fabric.mod.json':
            '{"id":"cool","name":"Cool Mod","description":"two\nlines"}',
      });
      final forge = await _zip('${temp.path}${sep}in${sep}forge-mod.jar', {
        'META-INF/mods.toml': 'modLoader="javafml"\n[[mods]]\ndisplayName="Forge Thing"\n',
      });
      final pack = await _zip('${temp.path}${sep}in${sep}pack.zip', {
        'pack.mcmeta': '{}',
      });
      final shader = await _zip('${temp.path}${sep}in${sep}shader.zip', {
        'shaders/final.fsh': 'void main() {}',
      });
      final other = await _zip('${temp.path}${sep}in${sep}holiday.zip', {
        'photo.txt': 'x',
      });
      final id = await repository.createInstance(name: 'A', versionId: '26.2');
      final result = await ContentFolder.addFiles(
        repository: repository,
        instance: await instance(id),
        files: [mod, forge, pack, shader, other],
      );
      expect(result.added, 4);
      expect(result.rejected, ['holiday.zip']);
      final content = {
        for (final c in await repository.installedContent(id)) c.fileName: c,
      };
      expect(content['cool-mod-1.jar']!.projectName, 'Cool Mod');
      expect(content['forge-mod.jar']!.projectName, 'Forge Thing');
      expect(content['pack.zip']!.kind, 'resourcepack');
      expect(content['shader.zip']!.kind, 'shader');
      final dir = (await McPaths.instanceDir(id)).path;
      expect(
        File('$dir${sep}shaderpacks${sep}shader.zip').existsSync(),
        isTrue,
      );
    });

    test('hand-placed files are found once, disabled ones as off', () async {
      final id = await repository.createInstance(name: 'A', versionId: '26.2');
      final it = await instance(id);
      final mods = (await McPaths.instanceSubDir(id, 'mods')).path;
      await _zip('$mods${sep}on.jar', {'a': 'b'});
      await _zip('$mods${sep}off.jar.disabled', {'a': 'b'});
      await File('$mods${sep}notes.txt').writeAsString('not content');
      Future<int> scan() =>
          ContentFolder.pickUpNewFiles(repository: repository, instance: it);
      expect(await scan(), 2);
      expect(await scan(), 0);
      final content = {
        for (final c in await repository.installedContent(id))
          c.fileName: c.enabled,
      };
      expect(content, {'on.jar': true, 'off.jar': false});

      await File('$mods${sep}on.jar').delete();
      await scan();
      expect(await repository.installedContent(id), hasLength(2));
    });

    test('measures storage and only deletes real leftovers', () async {
      final id = await repository.createInstance(name: 'A', versionId: '26.2');
      Future<void> put(String path, int size) async {
        final file = File('${temp.path}${sep}minecraft$sep$path');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(Uint8List(size));
      }

      await put('versions${sep}26.2${sep}26.2.jar', 1000);
      await put('runtimes${sep}21${sep}bin${sep}javaw.exe', 300);
      await put('instances$sep$id${sep}mods${sep}a.jar', 50);
      await put('instances$sep$id${sep}logs${sep}a.log', 7);
      await put('instances${sep}gone${sep}saves${sep}W${sep}level.dat', 20);
      final storage = await LauncherStorage.measure({id});
      expect(storage.gameFiles, 1000);
      expect(storage.runtimes, {'21': 300});
      expect(storage.instances, 57);
      expect(storage.logs, 7);
      expect(storage.leftovers, {'gone': 20});
      expect(storage.leftoverWorlds, 1);

      await LauncherStorage.deleteLeftovers(['gone', id], {id});
      await LauncherStorage.clearLogs({id});
      final after = await LauncherStorage.measure({id});
      expect(after.leftovers, isEmpty);
      expect(after.logs, 0);
      expect(after.instances, 50);
    });

    test('a session about to run out is renewed and saved', () async {
      Future<McAccount> add(DateTime expires) async {
        await repository.addOrUpdateMicrosoftAccount(
          username: 'Steve',
          uuid: 'uuid-1',
          accessToken: 'old-access',
          refreshToken: 'old-refresh',
          accessTokenExpiresAt: expires,
          avatarUrl: 'https://example.invalid/a.png',
        );
        return (await repository.watchAccounts().first).single;
      }

      final good = await add(DateTime.now().add(const Duration(hours: 5)));
      final auth = _FakeAuth();
      expect(
        (await MinecraftSession.ensureFresh(
          repository,
          good,
          client: auth,
        )).accessToken,
        'old-access',
      );
      expect(auth.usedRefreshToken, isNull);

      final stale = await add(DateTime.now().add(const Duration(minutes: 5)));
      final unconfigured = _FakeAuth(isConfigured: false);
      expect(
        (await MinecraftSession.ensureFresh(
          repository,
          stale,
          client: unconfigured,
        )).accessToken,
        'old-access',
      );
      expect(unconfigured.usedRefreshToken, isNull);
      final fresh = await MinecraftSession.ensureFresh(
        repository,
        stale,
        client: auth,
      );
      expect(auth.usedRefreshToken, 'old-refresh');
      expect(fresh.accessToken, 'fresh-access');
      final saved = (await repository.watchAccounts().first).single;
      expect(saved.refreshToken, 'fresh-refresh');
      expect(saved.avatarUrl, 'https://example.invalid/a.png');
      expect(MinecraftSession.needsRenewal(saved), isFalse);
    });

    test('the skin library keeps one copy of each skin', () async {
      final library = await SkinLibrary.open();
      final png = mcDefaultSkin().toPng();
      final first = (await library.add(png, name: 'Default'))!;
      expect(first.slim, isFalse);
      expect((await library.add(png, name: 'Again'))!.id, first.id);
      expect(
        await library.add(Uint8List.fromList([1, 2, 3]), name: 'x'),
        isNull,
      );
      await library.update(first.copyWith(name: 'Renamed', slim: true));
      final reopened = await SkinLibrary.open();
      expect(reopened.skins.single.name, 'Renamed');
      expect(reopened.skins.single.slim, isTrue);
      expect(await reopened.bytesOf(reopened.skins.single), png);
      await reopened.remove(reopened.skins.single);
      expect((await SkinLibrary.open()).skins, isEmpty);
    });
  });

  group('skin profile', () {
    final profile = jsonEncode({
      'id': 'x',
      'name': 'Steve',
      'skins': [
        {
          'id': 's1',
          'state': 'ACTIVE',
          'url': 'http://textures.minecraft.net/texture/abc',
          'variant': 'SLIM',
        },
      ],
      'capes': [
        {
          'id': 'c1',
          'state': 'INACTIVE',
          'url': 'http://textures.minecraft.net/texture/cape',
          'alias': 'Migrator',
        },
      ],
    });

    test('uploads a skin with its arm width and reads the answer', () async {
      http.BaseRequest? sent;
      var body = '';
      final client = SkinProfileClient(
        client: MockClient.streaming((request, stream) async {
          sent = request;
          body = latin1.decode(await stream.toBytes());
          return http.StreamedResponse(
            Stream.value(utf8.encode(profile)),
            200,
          );
        }),
      );
      final result = await client.uploadSkin(
        'token',
        mcDefaultSkin().toPng(),
        slim: true,
      );
      expect(sent!.method, 'POST');
      expect(sent!.url.path, '/minecraft/profile/skins');
      expect(sent!.headers['Authorization'], 'Bearer token');
      expect(body, contains('name="variant"'));
      expect(body, contains('slim'));
      expect(result.activeSkin!.slim, isTrue);
      expect(result.activeCape, isNull);
      expect(result.capes.single.name, 'Migrator');
    });

    test('textures only come from the texture host, over https', () async {
      Uri? asked;
      final client = SkinProfileClient(
        client: MockClient((request) async {
          asked = request.url;
          return http.Response('x', 200);
        }),
      );
      await client.downloadTexture('http://textures.minecraft.net/texture/a');
      expect(asked!.scheme, 'https');
      await expectLater(
        client.downloadTexture('http://evil.example/texture/a'),
        throwsA(isA<SkinProfileException>()),
      );
    });

    test('an expired sign-in is explained', () async {
      final client = SkinProfileClient(
        client: MockClient((_) async => http.Response('', 401)),
      );
      await expectLater(
        client.fetch('token'),
        throwsA(
          isA<SkinProfileException>().having(
            (e) => e.message,
            'message',
            contains('Accounts'),
          ),
        ),
      );
    });
  });

  testWidgets('the Wardrobe and Settings pages open from the top bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final directory = Directory.systemTemp.createTempSync('luma-mc-rail-');
    final previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths(directory.path);
    addTearDown(() {
      PathProviderPlatform.instance = previousPaths;
      directory.deleteSync(recursive: true);
    });
    FlutterSecureStorage.setMockInitialValues({});
    final messenger = tester.binding.defaultBinaryMessenger;
    final sounds = <Object?>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemSound.play') sounds.add(call.arguments);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: MinecraftLauncherScope(
          repository: _MemoryRepository(),
          child: const Scaffold(body: MinecraftLauncherPage()),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
    }

    await settle();
    await tester.pump(LauncherIntro.duration);
    await settle();
    await tester.tap(find.text('Wardrobe'));
    await settle();
    expect(tester.takeException(), isNull);
    expect(find.text('Top Hat'), findsOneWidget);

    Rect tab(String label) => tester.getRect(
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first,
    );
    final gap = Rect.fromPoints(
      tab('Emotes').centerRight,
      tab('Skins').centerLeft,
    );
    expect(gap.width, greaterThan(0));
    await tester.tapAt(gap.center);
    await tester.pump();
    expect(sounds, isNot(contains('SystemSoundType.alert')));

    await tester.tap(find.text('Skins'));
    await settle();
    expect(tester.takeException(), isNull);
    expect(find.text('No saved skins yet'), findsOneWidget);
    await tester.tap(find.byTooltip('Settings'));
    await settle();
    expect(tester.takeException(), isNull);
    expect(find.text('While you play'), findsOneWidget);
    expect(find.text('Measuring…'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }, skip: !Platform.isWindows, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('the crash dialog explains and offers its one-click fix', (
    tester,
  ) async {
    final repository = _MemoryRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => CrashDialog(
                  repository: repository,
                  instance: _instance,
                  diagnosis: diagnoseCrash('java.lang.OutOfMemoryError: heap'),
                  exitCode: 1,
                  logTail: 'java.lang.OutOfMemoryError: heap',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Pack crashed'), findsOneWidget);
    expect(find.text('The game ran out of memory'), findsOneWidget);
    await tester.tap(find.text('Raise memory to 6144 MB'));
    await tester.pumpAndSettle();
    expect(repository.maxMemory, 6144);
    expect(find.text('Pack crashed'), findsNothing);
  });
}

final _instance = McInstance(
  id: 'a',
  name: 'Pack',
  versionId: '26.2',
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

class _MemoryRepository extends Fake implements MinecraftLauncherRepository {
  int? maxMemory;

  @override
  Stream<List<McInstance>> watchInstances() => Stream.value([_instance]);

  @override
  Stream<List<McAccount>> watchAccounts() => Stream.value(const []);

  @override
  Stream<McAccount?> watchActiveAccount() => Stream.value(null);

  @override
  Stream<List<McLaunchHistoryData>> watchSessions() => Stream.value(const []);

  @override
  Future<void> updateInstanceSettings(
    String id, {
    String? name,
    int? minMemoryMb,
    int? maxMemoryMb,
    String? jvmArgs,
    String? javaPath,
    int? resolutionWidth,
    int? resolutionHeight,
    bool? fullscreen,
    String? iconPath,
    String? groupName,
    String? notes,
  }) async {
    maxMemory = maxMemoryMb;
  }
}
