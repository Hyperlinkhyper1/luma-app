import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:luma/features/plugins/installed/minecraft_launcher/logic/nbt_bytes.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_map/map_colors.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_map/map_picture.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_map/region_painter.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_map/world_map.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_map/xaero_maps.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_map/xaero_region.dart';
import 'package:luma/features/plugins/installed/storymaker/ui/xaero_import.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

final _en = lookupL(const Locale('en'));
final _sep = Platform.pathSeparator;

/// Set XAERO_SHOTS to a folder to see the dialog, and XAERO_GAME to a game
/// folder to see it with real maps.
final _shots = Platform.environment['XAERO_SHOTS'];

final _colors = MapColors(const {
  'stone': 0xFF808080,
  'sand': 0xFFE0D0A0,
  'glass': 0xFFFFFFFF,
});

class _Out {
  final bytes = BytesBuilder();
  void u8(int v) => bytes.addByte(v);
  void i32(int v) =>
      bytes.add([v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255]);
  void text(String v) {
    final coded = encodeJavaUtf8(v);
    bytes.add([coded.length >> 8, coded.length & 255, ...coded]);
  }

  void block(String name) {
    u8(10);
    text('');
    u8(8);
    text('Name');
    text(name);
    u8(0);
  }

  void header(int major, int minor) {
    u8(255);
    i32(major << 16 | minor);
  }
}

int _heightBits(int height) => (height & 255) << 12 | (height >> 8 & 15) << 25;

/// A file as Xaero's writes it today, with one chunk: a column of [columns]
/// per x, repeated over z, then plain stone.
Uint8List _today({int spot = 0}) {
  final out = _Out()
    ..header(8, 8)
    ..u8(spot);
  for (var column = 0; column < 256; column++) {
    final x = column ~/ 16;
    final first = column % 16 == 0;
    switch (x) {
      case 0:
        // Grass, which is written without a block, in a biome.
        out.i32(_heightBits(64) | 0x100000 | (first ? 0x400000 : 0));
        first ? out.text('minecraft:desert') : out.i32(0);
      case 1:
        // Sand under nine blocks of water, whose top crosses 256.
        out.i32(
          1 |
              2 |
              0x100000 |
              0x1000000 |
              _heightBits(250) |
              (first ? 0x200000 : 0),
        );
        first ? out.block('minecraft:sand') : out.i32(0);
        out.u8(259 & 255);
        out.u8(1);
        out.i32(9 << 11);
        out.i32(0);
      case 2:
        // Nothing at all, as in the End.
        out.i32(1 | (first ? 0x200000 : 0));
        first ? out.block('minecraft:air') : out.i32(1);
      case 3:
        // Two overlays from the top down: glass over water.
        out.i32(1 | 2 | _heightBits(-20));
        out.i32(0);
        out.u8(2);
        out.i32(1 | (first ? 1024 : 0) | 1 << 11);
        first ? out.block('minecraft:glass') : out.i32(2);
        out.i32(1 << 11);
      default:
        out.i32(1 | _heightBits(-20) | (x == 4 && first ? 0x200000 : 0));
        x == 4 && first ? out.block('minecraft:stone') : out.i32(3);
    }
  }
  out
    ..u8(1)
    ..i32(0x7FFFFFFF)
    ..u8(32);
  for (var chunk = 1; chunk < 16; chunk++) {
    out.i32(-1);
  }
  return out.bytes.takeBytes();
}

/// The format of 2018: numbers for blocks and biomes, a colour per pixel and
/// no version.
Uint8List _first() {
  final out = _Out()..u8(0x11);
  for (var column = 0; column < 256; column++) {
    out
      ..i32(1 | 64 | 1 << 2)
      ..i32(1)
      ..u8(70)
      ..u8(1);
  }
  for (var chunk = 1; chunk < 16; chunk++) {
    out.i32(-1);
  }
  return out.bytes.takeBytes();
}

Uint8List _zip(Uint8List region) => ZipEncoder().encodeBytes(
  Archive()..addFile(ArchiveFile.bytes('region.xaero', region)),
);

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('luma_xaero'));
  tearDown(() => temp.deleteSync(recursive: true));

  File put(String path, List<int> bytes) =>
      File('${temp.path}$_sep${path.replaceAll('/', _sep)}')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);

  int pixel(Uint8List pixels, int x, int z) {
    final at = (z * kRegionSize + x) * 4;
    return pixels[at + 3] << 24 |
        pixels[at] << 16 |
        pixels[at + 1] << 8 |
        pixels[at + 2];
  }

  group('a saved region', () {
    test('is read in today\'s format', () {
      final pixels = XaeroRegionPainter(_colors).paintBytes(_today());
      final desert = multiplyColor(0xA0A0A0, BiomeTint.of('desert').grass);
      final sea = multiplyColor(0xD0D0D0, BiomeTint.of('desert').water);
      final plains = multiplyColor(0xD0D0D0, BiomeTint.of('plains').water);
      expect(pixel(pixels, 2, 9), 0);
      expect(pixel(pixels, 10, 5), 0xFF808080);
      expect(pixel(pixels, 16, 0), 0);
      // Away from a slope the colours are the plain sums.
      final flat = XaeroRegionPainter(_colors).paintBytes(_today());
      expect(pixel(flat, 0, 5) >>> 24, 255);
      final under = mixColor(0xE0D0A0, sea, .5 + 9 * .03);
      final glass = mixColor(mixColor(0xE0D0A0, plains, .53), 0xFFFFFF, .45);
      int light(int color, double by) {
        int c(int shift) =>
            ((color >> shift & 255) * by).round().clamp(0, 255) << shift;
        return 0xFF000000 | c(16) | c(8) | c(0);
      }

      // The first two columns rise from 64 to the water's top at 259.
      expect(pixel(pixels, 0, 5), light(desert, 1.2));
      expect(pixel(pixels, 1, 5), light(under, 1.2));
      expect(pixel(pixels, 3, 5), light(glass, 1));
    });

    test('is read in the first format', () {
      final pixels = XaeroRegionPainter(_colors).paintBytes(_first());
      expect(pixel(pixels, 64, 64), 0xFF808080);
      expect(pixel(pixels, 79, 79), 0xFF808080);
      expect(pixel(pixels, 80, 64), 0);
    });

    test('keeps what came before it was cut off', () {
      final whole = _today();
      final pixels = XaeroRegionPainter(
        _colors,
      ).paintBytes(Uint8List.sublistView(whole, 0, whole.length - 300));
      expect(pixel(pixels, 5, 5), 0xFF808080);
    });

    test('from a newer version is refused', () {
      final out = _Out()..header(9, 0);
      expect(
        () => XaeroRegionPainter(_colors).paintBytes(out.bytes.takeBytes()),
        throwsFormatException,
      );
    });
  });

  test(
    'finds servers, their maps and caves, and worlds by their save',
    () async {
      const root = 'game/xaero/world-map';
      const server = '$root/Multiplayer_play.example.com';
      put(
        '$server/server_config.txt',
        'MWName:mw\$1:Survival: new\n'.codeUnits,
      );
      put('$server/null/mw\$1/0_-1.zip', const [1]);
      put('$server/null/mw\$1/0_0.zip', const [1]);
      put('$server/null/mw\$1/cache_1/0_0.xwmc', const [1]);
      put('$server/null/mw\$default/0_0.zip', const [1]);
      put('$server/null/9_9.zip', const [1]);
      put('$server/DIM-1/mw\$1/caves/4/0_0.zip', const [1]);
      put('$server/mod\$moon/mw\$1/0_0.xaero', const [1]);
      put('$root/My^us^world/null/cache_1/0_0.xwmc', const [1]);
      put('game/saves/My_world/region/r.-1.2.mca', Uint8List(9000));
      put('$root/Gone/null/cache_1/0_0.xwmc', const [1]);

      for (final picked in ['game', root, 'game/..']) {
        final maps = await XaeroMaps.findIn(
          Directory(
            '${temp.path}$_sep${picked.replaceAll('/', _sep)}',
          ).resolveSymbolicLinksSync(),
        );
        expect(maps.map((m) => m.world).toSet(), {
          'play.example.com',
          'My_world',
        });
        final server = maps.singleWhere((m) => m.server);
        expect(
          [for (final l in server.layers) (l.dimension, l.name, l.cave)],
          [
            (WorldDimension.overworld, 'Survival: new', null),
            (WorldDimension.overworld, 'default', null),
            (WorldDimension.nether, null, 4),
            ('mod:moon', null, null),
          ],
        );
        expect(server.layers.first.files.keys.toSet(), {(0, -1), (0, 0)});
        final save = maps.singleWhere((m) => !m.server).layers.single;
        expect(save.fromSave, isTrue);
        expect(save.files.keys, [(-1, 2)]);
      }
      final one = await XaeroMaps.findIn(
        '${temp.path}$_sep${server.replaceAll('/', _sep)}',
      );
      expect(one.single.world, 'play.example.com');
      final dimension = await XaeroMaps.findIn(
        '${temp.path}$_sep${server.replaceAll('/', _sep)}${_sep}DIM-1',
      );
      expect(dimension.single.layers.single.cave, 4);
    },
  );

  test('the largest piece of land is chosen, not a visit far away', () {
    final land = [for (var x = 0; x < 5; x++) (x, 0), (6, 2), (400, -300)];
    expect(MapPictureJob.mainPart(land), (
      left: 0,
      top: 0,
      right: 6,
      bottom: 2,
    ));
    expect(MapPictureJob.blocksPerPixel(MapPictureJob.partOf(land), 4096), 64);
    expect(MapPictureJob.blocksPerPixel(MapPictureJob.mainPart(land), 4096), 1);
  });

  test('draws the explored part as one picture', () async {
    final files = {
      (0, 0): put('0_0.zip', _zip(_today())).path,
      (1, 0): put('1_0.zip', _zip(_today())).path,
      (1, 1): put('1_1.zip', const [1, 2, 3]).path,
    };
    final layer = XaeroLayer(dimension: WorldDimension.overworld, files: files);
    final progress = <double>[];
    final bytes = await MapPictureJob(
      layer: layer,
      part: MapPictureJob.partOf(files.keys),
      colors: _colors,
    ).draw(onProgress: progress.add);
    final picture = img.decodeJpg(bytes!)!;
    // Only one chunk of each region was explored.
    expect((picture.width, picture.height), (512 + 16, 16));
    expect(picture.getPixel(522, 8).r, closeTo(0x80, 6));
    expect(picture.getPixel(200, 8).r, closeTo(0x16, 6));
    expect(progress, hasLength(3));
    expect(progress.last, 1);

    final cancelled = MapPictureJob(
      layer: layer,
      part: MapPictureJob.partOf(files.keys),
      colors: _colors,
    );
    final result = cancelled.draw();
    cancelled.cancel();
    expect(await result, isNull);
  });

  testWidgets('a world, a map and a part of it are picked', (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final frame = GlobalKey();
    final game = Platform.environment['XAERO_GAME'];
    final maps = game != null
        ? (await tester.runAsync(() => XaeroMaps.findIn(game)))!
        : [
            XaeroMap(
              world: 'play.example.com',
              server: true,
              source: 'My pack',
              used: DateTime(2026, 12, 1),
              layers: [
                XaeroLayer(
                  dimension: WorldDimension.overworld,
                  files: {
                    for (var x = 0; x < 8; x++)
                      for (var z = 0; z < 6; z++) (x, z): '',
                    (30, 20): '',
                  },
                ),
                const XaeroLayer(
                  dimension: WorldDimension.nether,
                  cave: 4,
                  files: {(0, 0): ''},
                ),
              ],
            ),
          ];
    Future<void> shoot(String name) async {
      if (_shots == null) return;
      await tester.runAsync(() async {
        final box =
            frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final picture = await box.toImage();
        final png = await picture.toByteData(format: ui.ImageByteFormat.png);
        File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        builder: (_, child) => RepaintBoundary(key: frame, child: child),
        home: XaeroImportDialog(find: () async => maps),
      ),
    );
    await tester.pumpAndSettle();
    await shoot('xaero-list');
    await tester.tap(find.text(maps.first.world));
    await tester.pumpAndSettle();
    await shoot('xaero-area');
    XaeroAreaPicker picker() => tester.widget(find.byType(XaeroAreaPicker));
    if (game == null) {
      expect(picker().part, (left: 0, top: 0, right: 7, bottom: 5));
    }
    await tester.tap(find.text(_en.storyXaeroWhole));
    await tester.pumpAndSettle();
    expect(picker().part, picker().whole);

    final canvas = find.descendant(
      of: find.byType(XaeroAreaPicker),
      matching: find.byType(CustomPaint),
    );
    final corner = tester.getTopLeft(canvas);
    await tester.dragFrom(
      corner + const Offset(2, 2),
      Offset(tester.getSize(canvas).width / 2, 1),
    );
    await tester.pumpAndSettle();
    expect(picker().part.left, picker().whole.left);
    expect(picker().part.right, lessThan(picker().whole.right));
    if (game == null) expect(picker().part.bottom, picker().whole.top);

    await tester.tap(find.text(_en.commonBack));
    await tester.pumpAndSettle();
    expect(find.text(maps.first.world), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
