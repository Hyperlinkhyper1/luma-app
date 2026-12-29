import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launch_command_builder.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/loader_profile_merger.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/memory_arguments.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/piston_meta_client.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

/// The list as it is in Mojang's file for 26.3.
VersionDetail _version({bool suggests = true}) => VersionDetail.fromJson({
  'id': '26.3',
  'mainClass': 'Main',
  'assetIndex': {'id': '34', 'url': 'https://example.invalid/34.json'},
  'downloads': {
    'client': {'url': 'https://example.invalid/c.jar', 'sha1': '', 'size': 0},
  },
  'libraries': <dynamic>[],
  'javaVersion': {'majorVersion': 25},
  'arguments': {
    'game': <dynamic>['--demo'],
    'jvm': <dynamic>['-Dx=1'],
    if (suggests)
      'default-user-jvm': <dynamic>[
        {
          'value': [
            '-Xms2G',
            '-Xmx4G',
            '-XX:+UseCompactObjectHeaders',
            '-XX:+AlwaysPreTouch',
            '-XX:+UseStringDeduplication',
          ],
        },
        {
          'rules': [
            {
              'action': 'allow',
              'os': {'name': 'windows'},
            },
          ],
          'value': ['-XX:+UseZGC'],
        },
      ],
  },
});

McInstance _instance({String? jvmArgs, String? javaPath}) => McInstance(
  id: 'a',
  name: 'Winter',
  versionId: '26.3',
  loader: 'fabric',
  minMemoryMb: 1024,
  maxMemoryMb: 6144,
  jvmArgs: jvmArgs,
  javaPath: javaPath,
  resolutionWidth: 854,
  resolutionHeight: 480,
  fullscreen: false,
  createdAt: DateTime(2026),
  totalPlayTimeSeconds: 0,
  pinned: false,
);

void main() {
  const saving = ['-XX:+UseCompactObjectHeaders', '-XX:+UseStringDeduplication'];

  test("takes from Mojang's list only what saves memory", () {
    expect(MemoryArguments.ofVersion(_version(), ownJava: false), saving);
    expect(
      MemoryArguments.ofVersion(_version(suggests: false), ownJava: false),
      isEmpty,
    );
  });

  test('a Java the player chose may not know the options', () {
    expect(MemoryArguments.ofVersion(_version(), ownJava: true), isEmpty);
  });

  test('the list survives a loader being added', () {
    final fabric = mergeLoaderProfile(_version(), {
      'id': 'fabric-loader-0.20.1-26.3',
      'mainClass': 'Knot',
    });
    expect(MemoryArguments.ofVersion(fabric, ownJava: false), saving);
  });

  test('Voxy is held back only where 4 GB does not fit', () {
    GraphicsCard card(int memory, {bool nvidia = false}) =>
        GraphicsCard(memoryMb: memory, isNvidia: nvidia);
    int? size(List<GraphicsCard> cards) => MemoryArguments.voxyBufferMb(cards);
    expect(size([card(512), card(8144)]), 1024);
    expect(size([card(10240)]), 1280);
    expect(size([card(512)]), 1024);
    expect(size([card(16368)]), isNull);
    expect(size([card(512), card(8192, nvidia: true)]), isNull);
    expect(size(const []), isNull);
  });

  test('knows Voxy by its file', () {
    expect(MemoryArguments.isVoxy(r'C:\mods\voxy-0.2.21-beta.jar'), isTrue);
    expect(MemoryArguments.isVoxy('mods/Voxy_1.0.jar'), isTrue);
    expect(MemoryArguments.isVoxy('mods/voxy-0.2.21.jar.disabled'), isFalse);
    expect(MemoryArguments.isVoxy('mods/voxyworldgen-1.0.jar'), isFalse);
  });

  test('an instance without Voxy gets no argument for it', () async {
    final support = Directory.systemTemp.createTempSync('luma-memory-');
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths(support.path);
    addTearDown(() {
      PathProviderPlatform.instance = previous;
      support.deleteSync(recursive: true);
    });
    expect(await MemoryArguments.forLaunch(_version(), _instance()), saving);
    expect(
      await MemoryArguments.forLaunch(
        _version(),
        _instance(javaPath: 'java.exe'),
      ),
      isEmpty,
    );
  });

  test('graphics without memory of their own use the computer\'s', () {
    const inProcessor = GraphicsCard(memoryMb: 0, isNvidia: false);
    const nvidia = GraphicsCard(memoryMb: 0, isNvidia: true);
    expect(MemoryArguments.voxyBufferMb(const [inProcessor]), 1024);
    expect(MemoryArguments.voxyBufferMb(const [inProcessor, nvidia]), isNull);
    expect(MemoryArguments.voxyBufferMb(const [nvidia, inProcessor]), isNull);
  });

  test('cards on Linux come from the drivers', () {
    final drm = Directory.systemTemp.createTempSync('luma drm ');
    addTearDown(() => drm.deleteSync(recursive: true));
    void card(String name, String vendor, [int? memory]) {
      final device = Directory('${drm.path}/$name/device')
        ..createSync(recursive: true);
      File('${device.path}/vendor').writeAsStringSync('$vendor\n');
      if (memory == null) return;
      File(
        '${device.path}/mem_info_vram_total',
      ).writeAsStringSync('${memory * 1024 * 1024}\n');
    }

    card('card0', '0x8086');
    expect(
      MemoryArguments.voxyBufferMb(MemoryArguments.linuxCards(drm)),
      1024,
    );
    card('card1', '0x1002', 16384);
    card('card1-DP-1', '0x1002');
    expect(MemoryArguments.linuxCards(drm), hasLength(2));
    expect(
      MemoryArguments.voxyBufferMb(MemoryArguments.linuxCards(drm)),
      isNull,
    );
    expect(
      MemoryArguments.linuxCards(Directory('${drm.path}/gone')),
      isEmpty,
    );
  });

  test("the player's own arguments come later, so they win", () {
    const own = '${MemoryArguments.voxyBuffer}3000';
    final args = buildLaunchCommand(
      _version(),
      _instance(jvmArgs: own),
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
        defaultJvmArgs: const ['${MemoryArguments.voxyBuffer}1024'],
      ),
    );
    final suggested = args.indexOf('${MemoryArguments.voxyBuffer}1024');
    expect(suggested, greaterThanOrEqualTo(0));
    expect(args.indexOf(own), greaterThan(suggested));
    expect(args.indexOf('Main'), greaterThan(args.indexOf(own)));
  });
}
