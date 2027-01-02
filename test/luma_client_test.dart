import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launch_command_builder.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_prefs.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_totals.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/luma_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/piston_meta_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics_pass.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/game_shop.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/wardrobe_store.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/instance_settings_section.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _Bundle extends CachingAssetBundle {
  _Bundle(String content) : _bytes = utf8.encode(content);
  final Uint8List _bytes;

  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(_bytes);
}

/// The settings screen only talks to it when something is changed.
class _NoRepository extends Fake implements MinecraftLauncherRepository {}

McInstance _instance({
  String version = '26.4.1',
  String loader = 'fabric',
  String? loaderVersion = '0.20.1',
  String? jvmArgs,
}) => McInstance(
  id: 'a',
  name: 'Winter',
  versionId: version,
  loader: loader,
  loaderVersion: loaderVersion,
  minMemoryMb: 1024,
  maxMemoryMb: 4096,
  jvmArgs: jvmArgs,
  resolutionWidth: 854,
  resolutionHeight: 480,
  fullscreen: false,
  createdAt: DateTime(2026),
  totalPlayTimeSeconds: 60,
  pinned: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sep = Platform.pathSeparator;
  final separator = Platform.isWindows ? ';' : ':';

  late Directory support;
  setUp(() {
    support = Directory.systemTemp.createTempSync('luma-client-');
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths(support.path);
    addTearDown(() {
      PathProviderPlatform.instance = previous;
      support.deleteSync(recursive: true);
    });
  });

  test('fits Fabric and vanilla on the versions it is made for', () {
    LumaClientFit fit(String version, String loader, [String? loaderVersion]) =>
        LumaClient.fit(
          versionId: version,
          loader: loader,
          loaderVersion: loaderVersion,
        );
    expect(fit('26.4', 'vanilla'), LumaClientFit.ready);
    expect(fit('26.4.1', 'fabric', '0.20.0'), LumaClientFit.ready);
    expect(fit('26.4.1', 'fabric', '1.0.0'), LumaClientFit.ready);
    expect(fit('26.4.1', 'fabric', '0.19.9'), LumaClientFit.oldLoader);
    expect(fit('26.4.1', 'fabric'), LumaClientFit.oldLoader);
    expect(fit('26.4.1', 'neoforge', '26.4.1'), LumaClientFit.otherLoader);
    expect(fit('26.2', 'fabric', '0.19.3'), LumaClientFit.ready);
    expect(fit('26.2', 'fabric', '0.18.9'), LumaClientFit.oldLoader);
    expect(fit('26.3.2', 'vanilla'), LumaClientFit.ready);
    expect(fit('26.1', 'fabric', '0.20.1'), LumaClientFit.otherVersion);
    expect(fit('1.21.4', 'fabric', '0.20.1'), LumaClientFit.otherVersion);
    expect(fit('26.41', 'fabric', '0.20.1'), LumaClientFit.otherVersion);
    expect(fit('26.4-pre1', 'vanilla'), LumaClientFit.otherVersion);
  });

  test('every bundled jar is the mod the launcher thinks it is', () {
    for (final MapEntry(key: release, value: loader)
        in LumaClient.oldestLoaders.entries) {
      final jar = ZipDecoder().decodeBytes(
        File(LumaClient.asset(release)).readAsBytesSync(),
      );
      final json = jsonDecode(
        utf8.decode(jar.findFile('fabric.mod.json')!.content as List<int>),
      );
      expect(json['id'], 'luma_client');
      expect(json['depends']['minecraft'], '~$release');
      expect(json['depends']['fabricloader'], '>=$loader');
    }
  });

  test("keeps the user's own added mods", () {
    expect(
      LumaClient.addModsArgument('-Xss2m', 'c.jar'),
      '-Dfabric.addMods=c.jar',
    );
    expect(
      LumaClient.addModsArgument('-Dfabric.addMods=mine.jar -Xss2m', 'c.jar'),
      '-Dfabric.addMods=mine.jar${separator}c.jar',
    );
  });

  test('unpacks once and clears out older versions', () async {
    final folder = Directory('${support.path}${sep}out')..createSync();
    final other = File('${folder.path}${sep}notes.txt')..writeAsStringSync('x');
    final first = await LumaClient.unpack(
      '26.4',
      bundle: _Bundle('1'),
      into: folder,
    );
    expect(await first.readAsString(), '1');

    final written = first.lastModifiedSync();
    final again = await LumaClient.unpack(
      '26.4',
      bundle: _Bundle('1'),
      into: folder,
    );
    expect(again.path, first.path);
    expect(again.lastModifiedSync(), written);

    first.writeAsStringSync('damaged');
    await LumaClient.unpack('26.4', bundle: _Bundle('1'), into: folder);
    expect(await first.readAsString(), '1');

    final second = await LumaClient.unpack(
      '26.4',
      bundle: _Bundle('2'),
      into: folder,
    );
    expect(first.existsSync(), isFalse);
    expect(second.existsSync(), isTrue);
    expect(other.existsSync(), isTrue);

    final unversioned = File('${folder.path}${sep}luma-client-0123456789ab.jar')
      ..writeAsStringSync('x');
    await LumaClient.unpack('26.2', bundle: _Bundle('3'), into: folder);
    expect(unversioned.existsSync(), isFalse);
    expect(second.existsSync(), isTrue);
  });

  test('a launch gets the client unless it is switched off', () async {
    final store = LauncherPrefsStore.instance;
    addTearDown(() => store.save(const LauncherPrefs()));
    await store.save(const LauncherPrefs());

    final launch = await LumaClient.prepare(_instance(), launches: 4);
    expect(launch!.loaderVersion, '0.20.1');
    final jar = launch.jvmArgs.first.split('=').last;
    expect(File(jar).existsSync(), isTrue);
    final info = File(launch.jvmArgs.last.split('=').last);
    expect(jsonDecode(info.readAsStringSync()), {
      'instanceName': 'Winter',
      'playTimeSeconds': 60,
      'launches': 4,
      'wardrobe': (await WardrobeStore.file()).path,
      'wardrobeOwned': (await WardrobeStore.ownedFile()).path,
      'cosmeticsPass': (await CosmeticsPass.file()).path,
      'luminaShop': (await GameShop.folder()).path,
    });
    expect(
      File('${support.path}${sep}minecraft${sep}wardrobe.json').existsSync(),
      isTrue,
    );

    const totals = LauncherTotals(
      playTimeSeconds: 90,
      launches: 7,
      instances: 2,
      saves: ['a/saves', 'b/saves'],
      players: ['id'],
    );
    await LumaClient.prepare(_instance(), launches: 4, totals: totals);
    expect(
      (jsonDecode(info.readAsStringSync()) as Map)['launcher'],
      totals.toJson(),
    );

    expect(
      await LumaClient.prepare(_instance(version: '26.1'), launches: 0),
      isNull,
    );
    await store.save(const LauncherPrefs(lumaClientOff: {'a'}));
    expect(await LumaClient.prepare(_instance(), launches: 0), isNull);
    await store.save(const LauncherPrefs(lumaClient: false));
    expect(await LumaClient.prepare(_instance(), launches: 0), isNull);
  });

  test('a vanilla instance with leftover mods stays vanilla', () async {
    await LauncherPrefsStore.instance.save(const LauncherPrefs());
    File(
      [
        support.path,
        'minecraft',
        'instances',
        'a',
        'mods',
        'old.jar',
      ].join(sep),
    ).createSync(recursive: true);
    final instance = _instance(loader: 'vanilla', loaderVersion: null);
    expect(await LumaClient.prepare(instance, launches: 0), isNull);
  });

  test('the settings survive being saved, and default to on', () {
    expect(LauncherPrefs.fromJson(const {}).usesLumaClient('a'), isTrue);
    final read = LauncherPrefs.fromJson(
      jsonDecode(jsonEncode(const LauncherPrefs(lumaClientOff: {'a'}).toJson()))
          as Map<String, dynamic>,
    );
    expect(read.usesLumaClient('a'), isFalse);
    expect(read.usesLumaClient('b'), isTrue);
    expect(read.copyWith(lumaClient: false).usesLumaClient('b'), isFalse);
  });

  test("its arguments come after the user's and before the main class", () {
    final args = buildLaunchCommand(
      VersionDetail(
        id: '26.4.1',
        mainClass: 'Main',
        assetIndexId: '1',
        assetIndexUrl: 'https://example.invalid/1.json',
        clientDownload: DownloadRef(
          url: 'https://example.invalid/c.jar',
          sha1: '',
          size: 0,
        ),
        libraries: const [],
        javaMajorVersion: 25,
        gameArguments: const ['--demo'],
        jvmArguments: const ['-Dx=1'],
        legacyMinecraftArguments: null,
      ),
      _instance(jvmArgs: '-Dfabric.addMods=mine.jar'),
      LaunchContext(
        javaPath: 'javaw.exe',
        instanceDir: Directory('instance'),
        nativesDir: Directory('natives'),
        assetsRoot: Directory('assets'),
        librariesDir: Directory('libraries'),
        clientJarPath: 'client.jar',
        libraries: const [],
        accountUsername: 'Steve',
        accountUuid: 'uuid',
        accountAccessToken: 'token',
        accountIsMicrosoft: true,
        extraJvmArgs: const ['-Dfabric.addMods=mine.jar;c.jar'],
      ),
    );
    final own = args.indexOf('-Dfabric.addMods=mine.jar');
    final ours = args.indexOf('-Dfabric.addMods=mine.jar;c.jar');
    expect(own, greaterThanOrEqualTo(0));
    expect(ours, greaterThan(own));
    expect(args.indexOf('Main'), greaterThan(ours));
  });

  testWidgets('an instance has its own switch, or says why not', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = LauncherPrefsStore.instance;
    await tester.runAsync(() => store.save(const LauncherPrefs()));

    // A save made by a tap finishes in both the test's clock and real time.
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
    }

    Future<SwitchListTile> show(McInstance instance) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: InstanceSettingsSection(
                key: ValueKey(instance.versionId),
                instance: instance,
                repository: _NoRepository(),
              ),
            ),
          ),
        ),
      );
      await settle();
      return tester.widget(
        find.ancestor(
          of: find.text('Luma Client'),
          matching: find.byType(SwitchListTile),
        ),
      );
    }

    expect((await show(_instance())).value, isTrue);
    await tester.tap(find.text('Luma Client'));
    await settle();
    expect(store.value.usesLumaClient('a'), isFalse);
    expect(store.value.usesLumaClient('b'), isTrue);

    final old = await show(_instance(version: '26.1'));
    expect(old.value, isFalse);
    expect(old.onChanged, isNull);
    expect(find.text('Only for Minecraft 26.2–26.4.'), findsOneWidget);
    store.save(const LauncherPrefs()).ignore();
    await tester.pumpWidget(const SizedBox());
    await settle();
  });
}
