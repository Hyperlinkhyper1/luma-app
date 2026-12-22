import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/key_art.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_prefs.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

Uint8List _zip(Map<String, List<int>> files) {
  final archive = Archive();
  files.forEach(
    (name, bytes) => archive.addFile(ArchiveFile.bytes(name, bytes)),
  );
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  group('keyArtFor', () {
    test('follows the update a version belongs to', () {
      expect(keyArtFor('26.4.1').updateName, 'Deep Freeze');
      expect(keyArtFor('26.3').updateName, 'Wilderness Bound');
      expect(keyArtFor('26.3-snapshot-4').updateName, 'Wilderness Bound');
      expect(keyArtFor('26.1.2').updateName, 'Tiny Takeover');
      expect(keyArtFor('1.21.10').updateName, 'The Copper Age');
      expect(keyArtFor('1.21.1').updateName, 'Tricky Trials');
      expect(keyArtFor('1.20.4').updateName, 'Trails & Tales');
      expect(keyArtFor('1.16.5').updateName, 'Nether Update');
    });

    test('versions without art of their own get the classic picture', () {
      expect(keyArtFor('1.8.9'), kClassicKeyArt);
      expect(keyArtFor('b1.7.3'), kClassicKeyArt);
      expect(keyArtFor('24w14a'), kClassicKeyArt);
      expect(keyArtFor('unknown'), kClassicKeyArt);
    });

    test('an update newer than the list uses the current art', () {
      expect(keyArtFor('26.5'), kCurrentKeyArt);
      expect(keyArtFor('27.1.1-rc-2'), kCurrentKeyArt);
      expect(keyArtFor('26.4.9').updateName, 'Deep Freeze');
    });

    test('the list is newest first with unique ids', () {
      expect({for (final art in kKeyArt) art.id}, hasLength(kKeyArt.length));
      for (final art in kKeyArt) {
        expect(art.url.host, 'www.minecraft.net');
        if (art != kClassicKeyArt) expect(keyArtFor(art.since), art);
      }
    });
  });

  test('pickWallpaper wants the wide one', () {
    expect(
      pickWallpaper([
        'art_1080x1920.png',
        'art_2048x2048.png',
        '__MACOSX/art_2560x1440.png',
        'art_1920x1080.png',
        'art_2560x1440.png',
      ]),
      'art_2560x1440.png',
    );
    expect(
      pickWallpaper(['a_800x450.png', 'a_2058x1440.png']),
      'a_2058x1440.png',
    );
    expect(pickWallpaper(['a_1080x1920.png', 'readme.txt']), isNull);
  });

  test('the live hero only ever comes from Mojang', () {
    String feed(String url) => jsonEncode({
      'entries': [
        {
          'productId': 'bedrock',
          'heroImage': {'url': '/v2/images/other.png'},
        },
        {
          'productId': 'java',
          'heroImage': {'url': url},
        },
      ],
    });
    expect(
      KeyArtStore.currentHeroUrl(feed('/v2/images/New1640x758.png')),
      Uri.parse('https://launchercontent.mojang.com/v2/images/New1640x758.png'),
    );
    for (final bad in [
      'https://example.com/a.png',
      '//example.com/a.png',
      '/v2/images/setup.exe',
    ]) {
      expect(
        () => KeyArtStore.currentHeroUrl(feed(bad)),
        throwsFormatException,
      );
    }
  });

  group('KeyArtStore', () {
    late Directory directory;
    late PathProviderPlatform previous;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('luma-key-art-');
      previous = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _SupportPaths(directory.path);
    });
    tearDown(() {
      PathProviderPlatform.instance = previous;
      directory.deleteSync(recursive: true);
    });

    List<String> kept() => [
      for (final file in Directory(
        '${directory.path}/minecraft/key_art',
      ).listSync())
        file.uri.pathSegments.last,
    ];

    test('downloads an archive once and keeps only the picture', () async {
      var requests = 0;
      KeyArtStore store() => KeyArtStore(
        client: () => MockClient((request) async {
          requests++;
          expect(request.url, keyArtFor('26.3').url);
          return http.Response.bytes(
            _zip({
              'a_1080x1920.png': [1],
              'a_2560x1440.png': [2, 3],
            }),
            200,
          );
        }),
      );
      final first = store();
      var told = 0;
      first.addListener(() => told++);
      await Future.wait([
        first.request(keyArtFor('26.3')),
        first.request(keyArtFor('26.3')),
      ]);
      expect(first.fileFor(keyArtFor('26.3'))!.readAsBytesSync(), [2, 3]);
      expect(told, 1);
      expect(kept(), ['wilderness_bound.png']);

      final second = store();
      await second.request(keyArtFor('26.3'));
      expect(second.fileFor(keyArtFor('26.3')), isNotNull);
      expect(requests, 1);
    });

    test('looks inside an archive of archives', () async {
      final store = KeyArtStore(
        client: () => MockClient(
          (_) async => http.Response.bytes(
            _zip({
              'wild.zip': _zip({
                '__MACOSX/._w_2560x1440.png': [9],
                'w_2560x1440.png': [7],
              }),
            }),
            200,
          ),
        ),
      );
      await store.request(keyArtFor('1.19.2'));
      expect(store.fileFor(keyArtFor('1.19.2'))!.readAsBytesSync(), [7]);
    });

    test(
      'a failure leaves nothing behind and is not retried at once',
      () async {
        var requests = 0;
        final store = KeyArtStore(
          client: () => MockClient((_) async {
            requests++;
            return http.Response('not a zip', requests == 1 ? 200 : 503);
          }),
        );
        await store.request(keyArtFor('26.2'));
        await store.request(keyArtFor('26.2'));
        expect(store.fileFor(keyArtFor('26.2')), isNull);
        expect(requests, 1);
        expect(kept(), isEmpty);
      },
    );
  });

  test('the artwork can be turned off and stays off', () {
    expect(const LauncherPrefs().keyArt, isTrue);
    final off = const LauncherPrefs().copyWith(keyArt: false);
    expect(LauncherPrefs.fromJson(off.toJson()).keyArt, isFalse);
  });
}
