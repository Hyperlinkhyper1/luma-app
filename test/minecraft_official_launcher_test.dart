import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_prefs.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/official_launcher.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

McInstance _instance({
  String name = 'Pack',
  String version = '26.2',
  String loader = 'fabric',
  String? jvmArgs,
}) => McInstance(
  id: 'abc123',
  name: name,
  versionId: version,
  loader: loader,
  loaderVersion: loader == 'vanilla' ? null : '0.20.1',
  minMemoryMb: 1024,
  maxMemoryMb: 6144,
  jvmArgs: jvmArgs,
  resolutionWidth: 1280,
  resolutionHeight: 720,
  fullscreen: false,
  createdAt: DateTime(2026),
  totalPlayTimeSeconds: 0,
  pinned: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late Directory minecraft;
  late File profiles;
  var running = false;
  var opened = 0;
  var asked = 0;

  Map<String, dynamic> list() =>
      jsonDecode(profiles.readAsStringSync()) as Map<String, dynamic>;
  Map<String, dynamic> mine() =>
      (list()['profiles'] as Map)['luma-abc123'] as Map<String, dynamic>;
  Map<String, dynamic> version(String id) =>
      jsonDecode(
            File(
              '${minecraft.path}/versions/$id/$id.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;

  Future<bool> handOff(McInstance instance) => http.runWithClient(
    () => OfficialLauncher(
      folder: minecraft,
      isRunning: () async => running,
      open: () async {
        opened++;
        return true;
      },
    ).handOff(instance),
    () => MockClient((request) async {
      asked++;
      return http.Response(
        jsonEncode({
          'id': 'fabric-loader',
          'inheritsFrom': '26.2',
          'time': '$asked',
          'releaseTime': '$asked',
          'mainClass': 'Knot',
          'arguments': {
            'game': <String>[],
            'jvm': ['-DFabricMcEmu= x'],
          },
          'libraries': <Object>[],
        }),
        200,
      );
    }),
  );

  setUp(() async {
    // The space is there because user names have them.
    temp = Directory.systemTemp.createTempSync('luma official ');
    minecraft = Directory('${temp.path}/.minecraft')..createSync();
    profiles = File('${minecraft.path}/launcher_profiles.json')
      ..writeAsStringSync(
        jsonEncode({
          'profiles': {
            'theirs': {'name': 'Theirs', 'lastVersionId': '1.20'},
          },
          'settings': {'soundOn': true},
          'version': 6,
        }),
      );
    running = false;
    opened = 0;
    final before = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths('${temp.path}/support');
    addTearDown(() {
      PathProviderPlatform.instance = before;
      temp.deleteSync(recursive: true);
    });
    await LauncherPrefsStore.instance.save(const LauncherPrefs());
  });

  test('the options that save memory go along with the version', () async {
    final folder = await McPaths.versionDir('26.2');
    File('${folder.path}/26.2.json').writeAsStringSync(
      jsonEncode({
        'id': '26.2',
        'mainClass': 'Main',
        'assetIndex': {'id': '34', 'url': 'https://example.invalid/34.json'},
        'downloads': {
          'client': {'url': 'https://example.invalid/c.jar', 'sha1': '', 'size': 0},
        },
        'libraries': <Object>[],
        'arguments': {
          'default-user-jvm': [
            {
              'value': ['-Xmx4G', '-XX:+UseCompactObjectHeaders'],
            },
          ],
        },
      }),
    );
    await handOff(_instance(jvmArgs: '-Dmine=1'));
    expect(
      mine()['javaArgs'],
      '-Xms1024M -Xmx6144M -XX:+UseCompactObjectHeaders -Dmine=1',
    );
  });

  test('an instance becomes an installation next to the others', () async {
    expect(await handOff(_instance(jvmArgs: '-Dmine=1')), isTrue);
    expect(opened, 1);

    final saved = list();
    expect(saved['settings'], {'soundOn': true});
    expect((saved['profiles'] as Map)['theirs'], isNotNull);
    final profile = mine();
    expect(profile['name'], 'Pack (luma)');
    expect(profile['type'], 'custom');
    expect(profile['javaArgs'], '-Xms1024M -Xmx6144M -Dmine=1');
    expect(Directory(profile['gameDir'] as String).existsSync(), isTrue);

    final id = profile['lastVersionId'] as String;
    final json = version(id);
    expect(json['id'], id);
    expect(json['inheritsFrom'], '26.2');
    final jvm = ((json['arguments'] as Map)['jvm'] as List).cast<String>();
    expect(jvm.first, '-DFabricMcEmu= x');
    final jar = jvm
        .singleWhere((a) => a.startsWith('-Dfabric.addMods='))
        .split('=')
        .last;
    expect(jar, contains(id));
    expect(File(jar).existsSync(), isTrue);
    expect(jvm.where((a) => a.startsWith('-Dluma.client.info=')), hasLength(1));
  });

  test('without the Luma Client nothing of it goes along', () async {
    await LauncherPrefsStore.instance.save(
      const LauncherPrefs(lumaClient: false),
    );
    await handOff(_instance(jvmArgs: '-Dfabric.addMods=own.jar'));
    expect(mine()['javaArgs'], contains('-Dfabric.addMods=own.jar'));
    final json = version(mine()['lastVersionId'] as String);
    expect((json['arguments'] as Map)['jvm'], ['-DFabricMcEmu= x']);
  });

  test('a plain vanilla instance uses the version of the launcher', () async {
    await handOff(_instance(version: '1.21.4', loader: 'vanilla'));
    expect(mine()['lastVersionId'], '1.21.4');
    expect(Directory('${minecraft.path}/versions').existsSync(), isFalse);
  });

  test('an open launcher is only asked to close when it must', () async {
    final untouched = profiles.readAsStringSync();
    running = true;
    await expectLater(
      handOff(_instance()),
      throwsA(isA<OfficialLauncherException>()),
    );
    expect(profiles.readAsStringSync(), untouched);
    expect(Directory('${minecraft.path}/versions').existsSync(), isFalse);
    expect(opened, 0);

    running = false;
    await handOff(_instance());
    running = true;
    final ready = profiles.readAsStringSync();
    await handOff(_instance());
    expect(opened, 2);
    expect(profiles.readAsStringSync(), ready);

    await expectLater(
      handOff(_instance(name: 'Renamed')),
      throwsA(isA<OfficialLauncherException>()),
    );
  });

  test('an old version of the instance goes, everything else stays', () async {
    for (final name in ['fabric-loader-0.1-1.20', 'luma-other-fabric-26.2']) {
      Directory('${minecraft.path}/versions/$name').createSync(recursive: true);
    }
    await handOff(_instance());
    await handOff(_instance(version: '1.21.4'));
    final left = Directory('${minecraft.path}/versions')
        .listSync()
        .map((d) => d.uri.pathSegments.lastWhere((s) => s.isNotEmpty))
        .toSet();
    expect(left, {
      'fabric-loader-0.1-1.20',
      'luma-other-fabric-26.2',
      'luma-abc123-fabric-1.21.4',
    });
  });

  test('an unreadable or missing list is left alone', () async {
    profiles.writeAsStringSync('{"profiles": ');
    await expectLater(
      handOff(_instance()),
      throwsA(isA<OfficialLauncherException>()),
    );
    expect(profiles.readAsStringSync(), '{"profiles": ');
    profiles.deleteSync();
    await expectLater(
      handOff(_instance()),
      throwsA(isA<OfficialLauncherException>()),
    );
    expect(minecraft.listSync(), isEmpty);
  });

  test('a Forge installer says which version it adds', () async {
    Future<String?> idIn(Map<String, Object> profile) async {
      final bytes = utf8.encode(jsonEncode(profile));
      final file = File('${temp.path}/installer.jar')
        ..writeAsBytesSync(
          ZipEncoder().encode(
            Archive()
              ..addFile(
                ArchiveFile('install_profile.json', bytes.length, bytes),
              ),
          ),
        );
      return OfficialLauncher.installedVersionId(file);
    }

    expect(await idIn({'version': '1.20.1-forge-47.2.0'}), '1.20.1-forge-47.2.0');
    expect(
      await idIn({
        'versionInfo': {'id': '1.12.2-forge'},
      }),
      '1.12.2-forge',
    );
    expect(await idIn({'version': r'..\..\evil'}), isNull);
  });

  test('the choice is remembered', () {
    final saved = const LauncherPrefs(
      playWith: PlayWith.officialLauncher,
    ).toJson();
    expect(LauncherPrefs.fromJson(saved).playWith, PlayWith.officialLauncher);
    expect(LauncherPrefs.fromJson(const {}).playWith, PlayWith.luma);
  });
}
