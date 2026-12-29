import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/app/update/update_service.dart';

/// Assets as CI now publishes them: one APK per ABI plus the Windows
/// installer. Picking the wrong one is not a cosmetic bug — an x86_64 APK on
/// an ARM phone installs and then fails to start.
const _splitRelease = [
  'luma-1.0.250-arm64-v8a.apk',
  'luma-1.0.250-armeabi-v7a.apk',
  'luma-1.0.250-x86_64.apk',
  'luma-setup.exe',
  'luma-1.0.250-linux-x64.tar.gz',
  'luma-1.0.250-unsigned.ipa',
];

/// Removes a test's temp folder once Windows lets go of it. The installer
/// the launcher starts runs on its own with the folder as its working
/// directory, and a killed process can hold it a moment longer too; on a
/// slow CI runner either can outlast the test. A folder still held after
/// a few seconds is left for the system's own temp cleanup.
Future<void> _deleteWhenReleased(Directory dir) async {
  for (var attempt = 0; attempt < 50; attempt++) {
    try {
      if (dir.existsSync()) await dir.delete(recursive: true);
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}

/// What every release up to 1.0.248 contained: a single universal APK.
const _universalRelease = [
  'luma-1.0.248.apk',
  'luma-setup.exe',
  'luma-1.0.248-linux-x64.tar.gz',
];

void main() {
  group('fetchLatest', () {
    UpdateService answering(int status, String body) => UpdateService(
      client: MockClient((_) async => http.Response(body, status)),
    );

    test('a server error is a failed check, not "up to date"', () async {
      final service = answering(504, '<html>Unicorn!</html>');
      expect(await service.fetchLatest('1.0.686'), isNull);
      expect(service.checkFailed, isTrue);
    });

    test('a lost connection is a failed check', () async {
      final service = UpdateService(
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      expect(await service.fetchLatest('1.0.686'), isNull);
      expect(service.checkFailed, isTrue);
    });

    test('the running version being the latest is not a failure', () async {
      final service = answering(200, '{"tag_name":"v1.0.692"}');
      expect(await service.fetchLatest('1.0.692'), isNull);
      expect(service.checkFailed, isFalse);
    });

    test('a newer release is found', () async {
      final service = answering(200, '{"tag_name":"v1.0.692"}');
      expect((await service.fetchLatest('1.0.686'))?.version, '1.0.692');
      expect(service.checkFailed, isFalse);
    });
  });

  group('pickAssetName', () {
    test('picks the ABI-matching APK out of a split release', () {
      expect(
        UpdateService.pickAssetName(_splitRelease, abi: Abi.androidArm64),
        'luma-1.0.250-arm64-v8a.apk',
      );
      expect(
        UpdateService.pickAssetName(_splitRelease, abi: Abi.androidArm),
        'luma-1.0.250-armeabi-v7a.apk',
      );
      expect(
        UpdateService.pickAssetName(_splitRelease, abi: Abi.androidX64),
        'luma-1.0.250-x86_64.apk',
      );
    });

    test(
      'a 64-bit ARM phone falls back to the 32-bit APK, not the reverse',
      () {
        const only32 = ['luma-1.0.250-armeabi-v7a.apk'];
        expect(
          UpdateService.pickAssetName(only32, abi: Abi.androidArm64),
          'luma-1.0.250-armeabi-v7a.apk',
        );

        const only64 = ['luma-1.0.250-arm64-v8a.apk'];
        expect(
          UpdateService.pickAssetName(only64, abi: Abi.androidArm),
          isNull,
        );
      },
    );

    test('still updates from an older release that has one universal APK', () {
      expect(
        UpdateService.pickAssetName(_universalRelease, abi: Abi.androidArm64),
        'luma-1.0.248.apk',
      );
      expect(
        UpdateService.pickAssetName(_universalRelease, abi: Abi.androidX64),
        'luma-1.0.248.apk',
      );
    });

    test('never mistakes another ABI\'s APK for a universal one', () {
      const wrongAbiOnly = ['luma-1.0.250-x86_64.apk', 'luma-setup.exe'];
      expect(
        UpdateService.pickAssetName(wrongAbiOnly, abi: Abi.androidArm64),
        isNull,
      );
    });

    test('takes the installer, never an APK, on Windows', () {
      expect(
        UpdateService.pickAssetName(_splitRelease, abi: Abi.windowsX64),
        'luma-setup.exe',
      );
      expect(
        UpdateService.pickAssetName(_universalRelease, abi: Abi.windowsX64),
        'luma-setup.exe',
      );
    });

    test('reports nothing installable when the build is still running', () {
      const notReady = ['luma-1.0.250-linux-x64.tar.gz'];
      expect(
        UpdateService.pickAssetName(notReady, abi: Abi.androidArm64),
        isNull,
      );
      expect(
        UpdateService.pickAssetName(notReady, abi: Abi.windowsX64),
        isNull,
      );
    });
  });

  group('deleteFinishedDownloads', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('luma cleanup test ');
    });
    tearDown(() => _deleteWhenReleased(temp));

    Future<Directory> download(String name) async {
      final dir = await Directory('${temp.path}/$name').create();
      await File('${dir.path}/luma-setup.exe').writeAsString('installer');
      return dir;
    }

    Future<void> clean({int attempts = 1}) =>
        UpdateService.deleteFinishedDownloads(
          temp,
          currentVersion: '1.0.250',
          attempts: attempts,
          retryDelay: const Duration(milliseconds: 100),
        );

    test('removes installed versions and keeps one about to install', () async {
      final older = await download('luma-update-1.0.249-a1b2c3');
      final installed = await download('luma-update-1.0.250-a1b2c3');
      final newer = await download('luma-update-1.0.251-a1b2c3');
      final unversioned = await download('luma-update-63176697');
      final unrelated = await download('other-1.0.249-a1b2c3');

      await clean();

      expect(older.existsSync(), isFalse);
      expect(installed.existsSync(), isFalse);
      expect(newer.existsSync(), isTrue);
      expect(unversioned.existsSync(), isTrue);
      expect(unrelated.existsSync(), isTrue);
    });

    test('removes abandoned folders whatever their version', () async {
      final newer = await download('luma-update-1.0.251-a1b2c3');
      final unversioned = await download('luma-update-63176697');
      for (final dir in [newer, unversioned]) {
        final result = await Process.run('powershell', [
          '-NoProfile',
          '-Command',
          "(Get-Item -LiteralPath '${dir.path}').LastWriteTime = "
              '(Get-Date).AddHours(-2)',
        ]);
        expect(result.exitCode, 0, reason: '${result.stderr}');
      }

      await clean();

      expect(newer.existsSync(), isFalse);
      expect(unversioned.existsSync(), isFalse);
    }, skip: !Platform.isWindows);

    test('retries a folder the installer still holds open', () async {
      final dir = await download('luma-update-1.0.250-a1b2c3');
      final held = await File('${dir.path}/luma-setup.exe').open();

      await clean();
      expect(dir.existsSync(), isTrue);

      final cleaning = clean(attempts: 50);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await held.close();
      await cleaning;
      expect(dir.existsSync(), isFalse);
    }, skip: !Platform.isWindows);
  });

  test('Windows installer handoff uses a windowless launcher', () async {
    if (!Platform.isWindows) return;

    final temp = await Directory.systemTemp.createTemp('luma update handoff ');
    addTearDown(() => _deleteWhenReleased(temp));
    final marker = File('${temp.path}\\installer-started.txt');
    final installer = File('${temp.path}\\fake-installer.cmd');
    await installer.writeAsString(
      '@echo off\r\n'
      '> "${marker.path}" echo started\r\n',
    );

    final launcher = await UpdateService.writeWindowsInstallerLauncher(
      installer.path,
      appPid: 0x7ffffffc,
      appExePath: '${temp.path}\\missing\\luma.exe',
    );
    final script = await File(launcher).readAsString();
    expect(script, contains('/FORCECLOSEAPPLICATIONS'));
    expect(script, contains('/LOG=install.log'));
    final result = await Process.run('wscript.exe', [launcher]);

    for (var attempt = 0; attempt < 50 && !marker.existsSync(); attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    expect(result.exitCode, 0, reason: result.stderr as String);
    expect(marker.existsSync(), isTrue);
  });

  test('Windows installer handoff kills an app that outlives exit', () async {
    if (!Platform.isWindows) return;

    final temp = await Directory.systemTemp.createTemp('luma update kill ');
    addTearDown(() => _deleteWhenReleased(temp));
    final marker = File('${temp.path}\\installer-started.txt');
    final installer = File('${temp.path}\\fake-installer.cmd');
    await installer.writeAsString(
      '@echo off\r\n'
      '> "${marker.path}" echo started\r\n',
    );
    final fakeApp = await File(
      '${Platform.environment['SystemRoot']}\\System32\\PING.EXE',
    ).copy('${temp.path}\\luma.exe');
    final app = await Process.start(fakeApp.path, ['-n', '120', '127.0.0.1']);
    addTearDown(() => app.kill(ProcessSignal.sigkill));

    final launcher = await UpdateService.writeWindowsInstallerLauncher(
      installer.path,
      appPid: app.pid,
      appExePath: fakeApp.path,
    );
    final result = await Process.run('wscript.exe', [launcher]);
    expect(result.exitCode, 0, reason: result.stderr as String);

    await app.exitCode.timeout(const Duration(seconds: 5));
    for (var attempt = 0; attempt < 50 && !marker.existsSync(); attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(marker.existsSync(), isTrue);
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('Windows installer relaunch does not route through cmd.exe', () {
    final installerScript = File(
      'windows${Platform.pathSeparator}installer${Platform.pathSeparator}luma.iss',
    ).readAsStringSync();

    expect(installerScript, contains('CloseApplications=force'));
    expect(installerScript, isNot(contains('Filename: "{cmd}"')));
    expect(installerScript, contains('Filename: "{app}\\{#MyAppExeName}"'));
  });
}
