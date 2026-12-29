import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/bedrock_edition.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/bedrock_section.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/home_page.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

const _release = BedrockInstall(
  channel: BedrockChannel.release,
  version: '26.71',
  appId: 'Microsoft.MinecraftUWP_8wekyb3d8bbwe!Game',
);
const _preview = BedrockInstall(
  channel: BedrockChannel.preview,
  version: '26.80',
  appId: 'Microsoft.MinecraftWindowsBeta_8wekyb3d8bbwe!Game',
);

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

class _Repository extends Fake implements MinecraftLauncherRepository {
  _Repository(this.instances);
  final List<McInstance> instances;

  @override
  Stream<List<McInstance>> watchInstances() => Stream.value(instances);
}

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

/// A PC on which [installed] is there and [open] is running.
class _Pc {
  _Pc(this.installed);
  List<BedrockInstall> installed;
  final open = <BedrockChannel>{};
  final started = <String>[];
  bool starts = true;

  late final bedrock = BedrockEdition(
    find: () async => installed,
    running: () => {...open},
    start: (appId) async {
      started.add(appId);
      if (starts) open.add(BedrockChannel.release);
    },
    pollEvery: const Duration(milliseconds: 5),
    giveUpAfter: const Duration(milliseconds: 30),
  );
}

void main() {
  group('reading a package', () {
    test('finds the version and what Windows starts it by', () {
      final install = BedrockInstall.parse(
        'Microsoft.MinecraftUWP_1.26.7101.0_x64__8wekyb3d8bbwe',
        manifest:
            '<Applications>\n<Application Id="Game" Executable="x.exe">'
            '</Application></Applications>',
      )!;
      expect(install.channel, BedrockChannel.release);
      expect(install.version, '26.71');
      expect(install.appId, 'Microsoft.MinecraftUWP_8wekyb3d8bbwe!Game');
    });

    test('takes the id an older one has in its manifest', () {
      final install = BedrockInstall.parse(
        'Microsoft.MinecraftWindowsBeta_1.21.12025.0_x64__8wekyb3d8bbwe',
        manifest: '<Application Executable="Minecraft.exe" Id="App">',
      )!;
      expect(install.channel, BedrockChannel.preview);
      expect(install.version, '1.21.120');
      expect(install.appId, endsWith('!App'));
    });

    test('leaves other packages alone', () {
      for (final name in const [
        'Microsoft.MinecraftJavaEdition_1.0.5.0_x64__8wekyb3d8bbwe',
        'Microsoft.MinecraftUWP',
        '',
      ]) {
        expect(BedrockInstall.parse(name), isNull, reason: name);
      }
    });
  });

  test('tells the game from the Preview by its folder', () {
    BedrockChannel? of(String path) => BedrockEdition.channelOf(path);
    const store = r'C:\Program Files\WindowsApps\Microsoft.Minecraft';
    expect(
      of('${store}UWP_1.26.7101.0_x64__8wekyb3d8bbwe\\Minecraft.Windows.exe'),
      BedrockChannel.release,
    );
    expect(
      of('${store}WindowsBeta_1.26.1_x64__8wek\\Minecraft.Windows.exe'),
      BedrockChannel.preview,
    );
    expect(
      of(
        r'C:\XboxGames\Minecraft Preview for Windows\Content'
        r'\Minecraft.Windows.exe',
      ),
      BedrockChannel.preview,
    );
    expect(of(r'C:\Java\bin\javaw.exe'), isNull);
  });

  group('playing', () {
    test('follows the game until it is closed', () async {
      final pc = _Pc([_release]);
      expect(await pc.bedrock.launch(_release), isTrue);
      expect(pc.started, [_release.appId]);
      expect(pc.bedrock.isRunning, isTrue);

      await pc.bedrock.launch(_release);
      expect(pc.started, hasLength(1));

      final closed = pc.bedrock.closed(BedrockChannel.release);
      pc.open.clear();
      await closed;
      expect(pc.bedrock.stateOf(BedrockChannel.release), BedrockState.closed);
    });

    test('says so when the game never comes', () async {
      final pc = _Pc([_release])..starts = false;
      expect(await pc.bedrock.launch(_release), isFalse);
      expect(pc.bedrock.stateOf(BedrockChannel.release), BedrockState.closed);
    });

    test('notices one that was already open', () async {
      final pc = _Pc([_release])..open.add(BedrockChannel.release);
      await pc.bedrock.refresh();
      expect(pc.bedrock.isRunning, isTrue);
      final closed = pc.bedrock.closed(BedrockChannel.release);
      pc.open.clear();
      await closed;
      expect(pc.bedrock.isRunning, isFalse);
    });
  });

  test('looking on this PC gives an answer', () async {
    final bedrock = BedrockEdition();
    await bedrock.refresh();
    expect(bedrock.installed, isNotNull);
  });

  group('screens', () {
    late Directory directory;
    late PathProviderPlatform paths;
    final real = BedrockEdition.instance;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('luma-bedrock-');
      paths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _Paths(directory.path);
    });
    tearDown(() {
      BedrockEdition.instance = real;
      PathProviderPlatform.instance = paths;
      directory.deleteSync(recursive: true);
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
    }

    Future<void> show(
      WidgetTester tester,
      _Pc pc,
      Widget page, {
      List<McInstance> instances = const [],
      Size size = const Size(1280, 800),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      BedrockEdition.instance = pc.bedrock;
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: MinecraftLauncherScope(
            repository: _Repository(instances),
            child: Scaffold(body: page),
          ),
        ),
      );
      await settle(tester);
    }

    testWidgets('Home has a card that puts it forward to play', (tester) async {
      final pc = _Pc([_release]);
      await show(tester, pc, const LauncherHomePage(), instances: [_instance]);
      expect(find.textContaining('Fabric 26.2'), findsOneWidget);
      expect(find.text('Bedrock Edition'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('minecraft-home-card bedrock-release')),
      );
      await settle(tester);
      expect(find.textContaining('Bedrock 26.71'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('minecraft-home-play')));
      await settle(tester);
      expect(pc.started, [_release.appId]);
      expect(find.text('Running'), findsOneWidget);

      pc.open.clear();
      await settle(tester);
      expect(find.text('Play'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Home puts it forward by itself without instances', (
      tester,
    ) async {
      await show(tester, _Pc([_release]), const LauncherHomePage());
      expect(find.textContaining('Bedrock 26.71'), findsOneWidget);
      expect(find.text('Play'), findsOneWidget);
    });

    testWidgets('Home on a narrow window keeps the instance', (tester) async {
      await show(
        tester,
        _Pc([_release, _preview]),
        const LauncherHomePage(),
        instances: [_instance],
        size: const Size(420, 700),
      );
      expect(
        find.byKey(const ValueKey('minecraft-home-card a')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Versions lists each one, or the way to the Store', (
      tester,
    ) async {
      final pc = _Pc([_release, _preview]);
      await show(tester, pc, const BedrockSection());
      expect(find.text('Play'), findsNWidgets(2));
      expect(find.text('Minecraft Preview'), findsOneWidget);

      pc.installed = [];
      await pc.bedrock.refresh();
      await settle(tester);
      expect(find.text('Play'), findsNothing);
      expect(find.text('Get it'), findsOneWidget);
    });

    testWidgets('a game that does not start is explained', (tester) async {
      final pc = _Pc([_release])..starts = false;
      await show(tester, pc, const BedrockSection());
      await tester.tap(find.text('Play'));
      await settle(tester);
      await settle(tester);
      expect(find.textContaining('didn’t start'), findsOneWidget);
      expect(find.text('Play'), findsOneWidget);
    });
  });
}
