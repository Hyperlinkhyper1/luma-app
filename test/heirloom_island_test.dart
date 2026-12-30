import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat;

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/heirloom_island/heirloom_island_page.dart';
import 'package:luma/features/plugins/installed/heirloom_island/heirloom_island_scope.dart';
import 'package:luma/features/plugins/installed/heirloom_island/logic/heirloom_game.dart';
import 'package:luma/features/plugins/installed/heirloom_island/logic/heirloom_release.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

/// Set to a folder to look at what the page draws.
final _pictures = Platform.environment['HEIRLOOM_PICTURES'];

Uint8List _zip(Map<String, String> files) {
  final archive = Archive();
  files.forEach(
    (name, text) => archive.addFile(ArchiveFile.string(name, text)),
  );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

HeirloomRelease _release(Uint8List zip, {String version = '1.0.0'}) =>
    HeirloomRelease(
      version: version,
      url: 'https://example.test/game.zip',
      bytes: zip.length,
      sha256: sha256.convert(zip).toString(),
    );

class _Playing implements Process {
  final done = Completer<int>();

  @override
  Future<int> get exitCode => done.future;
  @override
  Stream<List<int>> get stdout => const Stream.empty();
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory root;
  final good = _zip({
    'HeirloomIsland.exe': 'exe',
    'HeirloomIsland_Data/data.unity3d': 'data',
  });

  setUp(() => root = Directory.systemTemp.createTempSync('heirloom_test'));
  tearDown(() => root.deleteSync(recursive: true));

  String at(String path) => '${root.path}/$path';

  HeirloomGame game(
    Uint8List sent, {
    HeirloomRelease? release,
    int status = 200,
    Future<Process> Function(String, List<String>)? starter,
  }) => HeirloomGame(
    release: release ?? _release(sent),
    root: root,
    supported: true,
    client: () => MockClient((_) async => http.Response.bytes(sent, status)),
    starter: starter,
  );

  test('downloads, unpacks and leaves nothing else behind', () async {
    final g = game(good);
    final port = ReceivePort();
    addTearDown(port.close);
    g.addListener(() => port.hashCode);
    await g.load();
    expect(g.status, HeirloomStatus.missing);
    await g.install();
    expect(g.problem, isNull);
    expect(g.status, HeirloomStatus.ready);
    expect(g.installedVersion, '1.0.0');
    expect(
      File(
        at('game-1.0.0/HeirloomIsland_Data/data.unity3d'),
      ).readAsStringSync(),
      'data',
    );
    expect(root.listSync(), hasLength(1));
  });

  test('refuses a download that is not this exact game', () async {
    final other = _zip({'HeirloomIsland.exe': 'evil'});
    final g = game(
      other,
      release: HeirloomRelease(
        version: '1.0.0',
        url: 'https://example.test/game.zip',
        bytes: other.length + 100,
        sha256: _release(good).sha256,
      ),
    );
    await g.install();
    expect(g.problem, HeirloomProblem.damaged);
    expect(g.status, HeirloomStatus.missing);
    expect(root.listSync(), isEmpty);
  });

  test('refuses a zip that writes outside its folder', () async {
    final g = game(_zip({'HeirloomIsland.exe': 'exe', '../outside.txt': 'x'}));
    await g.install();
    expect(g.problem, HeirloomProblem.damaged);
    expect(File('${root.parent.path}/outside.txt').existsSync(), isFalse);
    expect(File(at('outside.txt')).existsSync(), isFalse);
  });

  test('says when the game is not on the server', () async {
    final g = game(good, status: 404);
    await g.install();
    expect(g.problem, HeirloomProblem.unavailable);
    expect(g.status, HeirloomStatus.missing);
  });

  test('a failed update keeps the version that is there', () async {
    await game(good).install();
    final next = _zip({'HeirloomIsland.exe': 'new'});
    final broken = game(good, release: _release(next, version: '1.1.0'));
    await broken.install();
    expect(broken.problem, isNotNull);
    expect(broken.status, HeirloomStatus.ready);
    expect(broken.installedVersion, '1.0.0');
    expect(broken.outdated, isTrue);

    final fine = game(next, release: _release(next, version: '1.1.0'));
    await fine.install();
    expect(fine.installedVersion, '1.1.0');
    expect(fine.outdated, isFalse);
    expect(Directory(at('game-1.0.0')).existsSync(), isFalse);
  });

  test('plays in luma\'s language with the saves next to the game', () async {
    final process = _Playing();
    late String exe;
    late List<String> arguments;
    final g = game(
      good,
      starter: (e, a) async {
        exe = e;
        arguments = a;
        return process;
      },
    );
    await g.install();
    final playing = g.play('nl');
    expect(g.status, HeirloomStatus.running);
    await pumpEventQueue();
    expect(exe, contains('game-1.0.0'));
    expect(arguments, ['-saves', contains('saves'), '-lang', 'nl']);
    await g.remove();
    expect(Directory(at('game-1.0.0')).existsSync(), isTrue);
    process.done.complete(0);
    await playing;
    expect(g.status, HeirloomStatus.missing);
  });

  test('removing the game keeps the saved game', () async {
    Directory(at('saves')).createSync();
    File(at('saves/island.json')).writeAsStringSync(
      jsonEncode({'name': 'Robin', 'islandName': 'Moon Bay'}),
    );
    final g = game(good);
    await g.install();
    expect(g.save?.player, 'Robin');
    await g.remove();
    expect(g.status, HeirloomStatus.missing);
    expect(File(at('saves/island.json')).existsSync(), isTrue);
    expect(g.save?.island, 'Moon Bay');
  });

  test('a saved game that can\'t be read is left alone', () async {
    Directory(at('saves')).createSync();
    File(at('saves/island.json')).writeAsStringSync('{broken');
    final g = game(good);
    await g.load();
    expect(g.save, isNull);
    expect(File(at('saves/island.json')).readAsStringSync(), '{broken');
  });

  final packed = File(
    'island_game/Build/heirloom-island-${heirloomRelease.version}-windows-x64.zip',
  );
  test(
    'the packed game is the one luma expects',
    () async {
      final g = game(packed.readAsBytesSync(), release: heirloomRelease);
      await g.install();
      expect(g.problem, isNull);
      expect(g.status, HeirloomStatus.ready);
      final home = at('game-${heirloomRelease.version}');
      expect(File('$home/UnityPlayer.dll').existsSync(), isTrue);
      expect(File('$home/Licences.txt').existsSync(), isTrue);
    },
    skip: packed.existsSync() ? false : 'not packed on this computer',
  );

  test('the game is in the marketplace with its pictures', () {
    final registry =
        jsonDecode(File('plugins/registry.json').readAsStringSync())
            as Map<String, dynamic>;
    final ids = [for (final p in registry['plugins'] as List) (p as Map)['id']];
    expect(ids.where((id) => id == 'heirloom-island'), hasLength(1));
    const folder = 'plugins/heirloom-island';
    final manifest =
        jsonDecode(File('$folder/manifest.json').readAsStringSync()) as Map;
    for (final name in manifest['screenshots'] as List) {
      expect(File('$folder/screenshots/$name').existsSync(), isTrue);
    }
    expect(File(HeirloomIslandPage.cover).existsSync(), isTrue);
  });

  for (final locale in L.supportedLocales) {
    for (final width in const [420.0, 1100.0]) {
      testWidgets('the page fits in $locale at $width', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final g = game(good, release: heirloomRelease);
        final boundary = GlobalKey();

        Future<void> show(String name, void Function() change) async {
          change();
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundary,
              child: MaterialApp(
                key: ValueKey(name),
                theme: LumaTheme.dark,
                locale: locale,
                localizationsDelegates: L.localizationsDelegates,
                supportedLocales: L.supportedLocales,
                home: Scaffold(
                  body: HeirloomIslandScope(
                    game: g,
                    child: const HeirloomIslandPage(),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          if (_pictures == null) return;
          await tester.runAsync(() async {
            await precacheImage(
              const AssetImage(HeirloomIslandPage.cover),
              boundary.currentContext!,
            );
          });
          await tester.pump();
          await tester.runAsync(() async {
            final image =
                await (boundary.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage();
            final data = await image.toByteData(format: ImageByteFormat.png);
            File(
              '$_pictures/${locale.languageCode}_${width.round()}_$name.png',
            ).writeAsBytesSync(data!.buffer.asUint8List());
          });
        }

        await show('download', () => g.status = HeirloomStatus.missing);
        final t = await L.delegate.load(locale);
        final size = t.heirloomMegabytes(
          (heirloomRelease.bytes / 1000000).ceil(),
        );
        expect(find.text(t.heirloomDownload(size)), findsOneWidget);

        await show('loading', () {
          g.status = HeirloomStatus.downloading;
          g.progress = .42;
        });
        expect(find.text(t.heirloomDownloading(42)), findsOneWidget);

        await show('ready', () {
          g.status = HeirloomStatus.ready;
          g.installedVersion = '0.9.0';
          g.save = const HeirloomSave(player: 'Robin', island: 'Moon Bay');
          g.problem = HeirloomProblem.disk;
        });
        expect(find.text(t.heirloomPlay), findsOneWidget);
        expect(find.text(t.heirloomUpdate(size)), findsOneWidget);
        expect(find.text(t.heirloomSaved('Robin', 'Moon Bay')), findsOneWidget);

        await show('phone', () => g.status = HeirloomStatus.unsupported);
        expect(find.text(t.heirloomWindowsOnlyTitle), findsOneWidget);
        g.dispose();
      });
    }
  }
}
