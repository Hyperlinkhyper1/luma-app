import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/forge_installer.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/neoforge_installer.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/piston_meta_client.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

final _vanilla = VersionDetail(
  id: '1.20.1',
  mainClass: 'vanilla.Main',
  assetIndexId: '5',
  assetIndexUrl: '',
  clientDownload: DownloadRef(url: '', sha1: '', size: 0),
  libraries: const [],
  javaMajorVersion: 17,
  gameArguments: const [],
  jvmArguments: const [],
  legacyMinecraftArguments: null,
);

const _patched = 'net/minecraftforge/forge/1.20.1-47.4.0/forge-1.20.1-47.4.0-client.jar';
const _extra = 'net/minecraft/client/1.20.1/client-1.20.1-extra.jar';

void main() {
  late PathProviderPlatform before;
  late Directory temp;
  late String root;
  var runs = 0;
  var exitCode = 0;

  setUp(() {
    before = PathProviderPlatform.instance;
    temp = Directory.systemTemp.createTempSync('luma_forge');
    PathProviderPlatform.instance = _SupportPaths(temp.path);
    root = '${temp.path}/minecraft';
    runs = 0;
    exitCode = 0;
  });
  tearDown(() {
    PathProviderPlatform.instance = before;
    temp.deleteSync(recursive: true);
  });

  void write(String path, String content) => File('$root/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(content);

  /// Puts an installer where luma keeps a downloaded one.
  void putInstaller(String folder, String version) {
    final bytes = utf8.encode(jsonEncode({
      'version': version,
      'data': {
        'MC_EXTRA': {'client': '[net.minecraft:client:1.20.1:extra]', 'server': ''},
        'NEVER_MADE': {'client': '[net.minecraft:client:1.20.1:slim@txt]', 'server': ''},
        'MC_EXTRA_SHA': {'client': "'abc'", 'server': ''},
        'BINPATCH': {'client': '/data/client.lzma', 'server': ''},
      },
    }));
    File('$root/versions/$folder/installer.jar')
      ..createSync(recursive: true)
      ..writeAsBytesSync(ZipEncoder().encode(
        Archive()..addFile(ArchiveFile('install_profile.json', bytes.length, bytes)),
      ));
  }

  /// Like the real one: it refuses a folder without a launcher in it, and
  /// writes the version before the files that go with it.
  Future<ProcessResult> Function(String, List<String>, String) installerOf(String version) =>
      (java, arguments, _) async {
        runs++;
        expect(java, endsWith('java.exe'));
        expect(arguments, contains('--installClient'));
        if (!File('${arguments.last}/launcher_profiles.json').existsSync()) {
          return ProcessResult(1, 1, 'no launcher', '');
        }
        write('versions/$version/$version.json', jsonEncode({
          'id': version,
          'mainClass': 'main of $version',
          'libraries': [
            {
              'name': 'net.minecraftforge:forge:1.20.1-47.4.0:client',
              'downloads': {
                'artifact': {'path': _patched, 'url': '', 'sha1': '', 'size': 7},
              },
            },
          ],
        }));
        if (exitCode != 0) return ProcessResult(1, exitCode, '', 'stopped');
        write('libraries/$_patched', 'patched');
        write('libraries/$_extra', 'extra');
        return ProcessResult(1, 0, '', '');
      };

  Future<VersionDetail> forge([String build = '47.4.0']) => ForgeInstaller.installAndMerge(
        mcVersion: '1.20.1',
        forgeVersion: build,
        vanilla: _vanilla,
        javawPath: r'C:\java\bin\javaw.exe',
        run: installerOf('1.20.1-forge-$build'),
      );

  test('the installer only runs the first time', () async {
    putInstaller('forge-1.20.1-47.4.0', '1.20.1-forge-47.4.0');
    expect((await forge()).mainClass, 'main of 1.20.1-forge-47.4.0');
    File('$root/versions/forge-1.20.1-47.4.0/installer.jar').deleteSync();
    expect((await forge()).mainClass, 'main of 1.20.1-forge-47.4.0');
    expect(runs, 1);
  });

  test('every version keeps its own profile', () async {
    putInstaller('forge-1.20.1-47.4.0', '1.20.1-forge-47.4.0');
    putInstaller('forge-1.20.1-47.2.0', '1.20.1-forge-47.2.0');
    await forge();
    await forge('47.2.0');
    expect((await forge()).mainClass, 'main of 1.20.1-forge-47.4.0');
    expect((await forge('47.2.0')).mainClass, 'main of 1.20.1-forge-47.2.0');
    expect(runs, 2);
  });

  test('NeoForge is installed once as well', () async {
    putInstaller('neoforge-21.1.63', 'neoforge-21.1.63');
    for (var i = 0; i < 2; i++) {
      final detail = await NeoForgeInstaller.installAndMerge(
        neoForgeVersion: '21.1.63',
        vanilla: _vanilla,
        javawPath: r'C:\java\bin\javaw.exe',
        run: installerOf('neoforge-21.1.63'),
      );
      expect(detail.mainClass, 'main of neoforge-21.1.63');
    }
    expect(runs, 1);
  });

  test('an install that failed halfway is done again', () async {
    putInstaller('forge-1.20.1-47.4.0', '1.20.1-forge-47.4.0');
    exitCode = 1;
    await expectLater(forge(), throwsA(isA<ForgeInstallerException>()));
    expect(File('$root/versions/1.20.1-forge-47.4.0/1.20.1-forge-47.4.0.json').existsSync(), isTrue);
    exitCode = 0;
    await forge();
    expect(runs, 2);
  });

  for (final (what, path) in [
    ('the patched game', 'libraries/$_patched'),
    ('a file of its own steps', 'libraries/$_extra'),
    ('the version', 'versions/1.20.1-forge-47.4.0/1.20.1-forge-47.4.0.json'),
  ]) {
    test('it is installed again when $what is gone or cut off', () async {
      putInstaller('forge-1.20.1-47.4.0', '1.20.1-forge-47.4.0');
      await forge();
      File('$root/$path').deleteSync();
      await forge();
      expect(runs, 2);
      write(path, '{');
      await forge();
      expect(runs, 3);
      await forge();
      expect(runs, 3);
    });
  }

  test('a broken record only means installing again', () async {
    putInstaller('forge-1.20.1-47.4.0', '1.20.1-forge-47.4.0');
    await forge();
    final record = File('$root/versions/forge-1.20.1-47.4.0/installed.json');
    for (final content in ['{"id": ', '[]', '{}', r'{"id": "..\\..\\x", "files": {}}']) {
      record.writeAsStringSync(content);
      await forge();
    }
    expect(runs, 5);
  });

  test('a launcher list that is there is left alone', () async {
    write('launcher_profiles.json', '{"profiles":{"a":{}}}');
    putInstaller('forge-1.20.1-47.4.0', '1.20.1-forge-47.4.0');
    await forge();
    expect(File('$root/launcher_profiles.json').readAsStringSync(), '{"profiles":{"a":{}}}');
  });
}
