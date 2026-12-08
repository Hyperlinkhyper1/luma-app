import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/settings/settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory supportDir;

  void useDevice(Directory dir) {
    supportDir = dir;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => supportDir.path);
  }

  late Directory deviceA;
  late Directory deviceB;

  setUp(() {
    deviceA = Directory.systemTemp.createTempSync('luma_pfp_a');
    deviceB = Directory.systemTemp.createTempSync('luma_pfp_b');
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    deviceA.deleteSync(recursive: true);
    deviceB.deleteSync(recursive: true);
  });

  test('the profile picture itself syncs, not a device-local path', () async {
    final png = Uint8List.fromList(List.generate(512, (i) => i % 251));

    useDevice(deviceA);
    final a = await SettingsController.load();
    addTearDown(a.dispose);
    await a.setAvatarImage(png);
    final snapshot = a.exportData();
    expect(snapshot.containsKey('avatarPath'), isFalse);
    expect(snapshot['avatarPng'], isA<String>());

    useDevice(deviceB);
    final b = await SettingsController.load();
    addTearDown(b.dispose);
    await b.importData(snapshot);
    final path = b.avatarPath;
    expect(path, isNotNull);
    expect(path!.startsWith(deviceB.path), isTrue);
    expect(File(path).readAsBytesSync(), png);

    await b.importData(b.exportData());
    expect(b.avatarPath, path);

    await b.importData({'themeMode': 'dark'});
    expect(b.avatarPath, path);

    await b.importData({'avatarPng': null});
    expect(b.avatarPath, isNull);
  });
}
