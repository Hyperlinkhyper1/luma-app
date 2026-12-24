import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/converter/schematic/nbt.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_nbt_reader.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/nbt_bytes.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_level.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_map/map_colors.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_map/region_painter.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_map/world_map.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_reader.dart';

final _sep = Platform.pathSeparator;

NbtCompound _c(Map<String, NbtTag> values) => NbtCompound(values);

Uint8List _nbt(NbtCompound root, NbtCompression compression) =>
    Nbt.write(NamedTag('', root), compression: compression);

/// A region file with one chunk, in its first place.
Uint8List _region(NbtCompound chunk) {
  final packed = _nbt(chunk, NbtCompression.zlib);
  final out = Uint8List(8192 + 5 + packed.length);
  ByteData.sublistView(out)
    ..setUint32(0, 2 << 8 | 1)
    ..setUint32(8192, packed.length + 1)
    ..setUint8(8196, 2);
  return out..setAll(8197, packed);
}

/// [values] packed into longs, with or without splitting one over two.
Int64List _pack(List<int> values, int bits, {bool split = false}) {
  final perLong = 64 ~/ bits;
  final out = Int64List(
    split
        ? (values.length * bits + 63) ~/ 64
        : (values.length / perLong).ceil(),
  );
  for (final (i, value) in values.indexed) {
    if (split) {
      for (var b = 0; b < bits; b++) {
        if (value >> b & 1 == 0) continue;
        final at = i * bits + b;
        out[at >> 6] |= 1 << (at & 63);
      }
    } else {
      out[i ~/ perLong] |= value << (i % perLong * bits);
    }
  }
  return out;
}

NbtList _palette(List<String> names) => NbtList.of([
  for (final name in names) _c({'Name': NbtString('minecraft:$name')}),
]);

/// 17 kinds need five bits, which don't fit a long evenly.
const _names = [
  'air', 'stone', 'gold_block', 'water', 'grass_block', 'short_grass', //
  'dirt', 'sand', 'gravel', 'clay', 'bricks', 'obsidian', 'bedrock',
  'netherrack', 'melon', 'pumpkin', 'glowstone',
];

/// Stone with, from the west: gold, a pond, grass with a plant on it.
List<int> _ground({int roofAt = -1}) => [
  for (var i = 0; i < 4096; i++)
    switch ((i >> 8, i & 15)) {
      (final y, _) when y == roofAt => 12,
      (4, 0) => 2,
      (3 || 4, 1) => 3,
      (4, 2) => 4,
      (5, 2) => 5,
      (<= 4, _) => 1,
      _ => 0,
    },
];

NbtCompound _modern(List<int> blocks, {String status = 'minecraft:full'}) =>
    _c({
      'DataVersion': const NbtInt(4903),
      'Status': NbtString(status),
      'sections': NbtList.of([
        _c({
          'Y': const NbtByte(0),
          'block_states': _c({
            'palette': _palette(_names),
            'data': NbtLongArray(_pack(blocks, 5)),
          }),
          'biomes': _c({
            'palette': NbtList.of([const NbtString('minecraft:desert')]),
          }),
        }),
      ]),
    });

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('luma-world-map-'));
  tearDown(() => temp.deleteSync(recursive: true));

  File put(String path, List<int> bytes) =>
      File([temp.path, ...path.split('/')].join(_sep))
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);

  List<int> pixel(Uint8List pixels, int x, int z) =>
      pixels.sublist((z * kRegionSize + x) * 4, (z * kRegionSize + x) * 4 + 4);

  Uint8List paint(NbtCompound chunk, {bool underRoof = false}) => RegionPainter(
    MapColors(const {}),
    underRoof: underRoof,
  ).paint(put('r.0.0.mca', _region(chunk)));

  /// Colours past the first rows, where the ground is level on both sides.
  void expectGround(Uint8List pixels) {
    final [r, g, b, a] = pixel(pixels, 0, 5);
    expect(r > 180 && g > 160 && b < 130 && a == 255, isTrue, reason: 'gold');
    final water = pixel(pixels, 1, 5);
    expect(water[2] > water[0], isTrue, reason: 'water');
    final grass = pixel(pixels, 2, 5);
    expect(grass[1] > grass[2] + 20, isTrue, reason: 'grass, not its plant');
    final stone = pixel(pixels, 9, 5);
    expect(stone[0], stone[2]);
    expect(pixel(pixels, 16, 5), [0, 0, 0, 0]);
  }

  group('chunks', () {
    test('of today', () => expectGround(paint(_modern(_ground()))));

    test('from before 1.16, with numbers split over two longs', () {
      expectGround(
        paint(
          _c({
            'DataVersion': const NbtInt(1976),
            'Level': _c({
              'Status': const NbtString('full'),
              'Biomes': NbtIntArray(Int32List(256)..fillRange(0, 256, 2)),
              'Sections': NbtList.of([
                _c({
                  'Y': const NbtByte(0),
                  'Palette': _palette(_names),
                  'BlockStates': NbtLongArray(_pack(_ground(), 5, split: true)),
                }),
              ]),
            }),
          }),
        ),
      );
    });

    test('from before 1.13, with numbers for blocks', () {
      const ids = {0: 0, 1: 1, 2: 41, 3: 9, 4: 2, 5: 31};
      final data = Int8List(2048);
      // Tall grass is number 31 with 1 as its data.
      for (final (i, block) in _ground().indexed) {
        if (block == 5) data[i >> 1] |= i.isEven ? 1 : 16;
      }
      expectGround(
        paint(
          _c({
            'Level': _c({
              'Biomes': NbtByteArray(Int8List(256)..fillRange(0, 256, 2)),
              'Sections': NbtList.of([
                _c({
                  'Y': const NbtByte(0),
                  'Blocks': NbtByteArray(
                    Int8List.fromList([for (final b in _ground()) ids[b]!]),
                  ),
                  'Data': NbtByteArray(data),
                }),
              ]),
            }),
          }),
        ),
      );
    });

    test('that are not finished stay empty', () {
      final pixels = paint(
        _modern(_ground(), status: 'minecraft:structure_starts'),
      );
      expect(pixels.every((v) => v == 0), isTrue);
    });

    test('the Nether is shown from under its roof', () {
      expectGround(paint(_modern(_ground(roofAt: 15)), underRoof: true));
    });

    test('a broken one leaves the rest of the map alone', () {
      final bytes = _region(_modern(_ground()));
      bytes.setAll(4, [0, 0, 2, 1]);
      bytes.fillRange(8300, 8400, 7);
      final pixels = RegionPainter(
        MapColors(const {}),
      ).paint(put('r.0.0.mca', bytes));
      expect(pixels.every((v) => v == 0), isTrue);
    });
  });

  test('dimensions are found in the old and the new layout', () async {
    final region = _region(_modern(_ground()));
    put('old/region/r.0.0.mca', region);
    put('old/region/r.-1.2.mca', region);
    put('old/DIM-1/region/r.0.0.mca', region);
    put('old/DIM1/region/r.0.0.mca', const []);
    final old = await WorldMap.dimensions('${temp.path}${_sep}old');
    expect(
      [for (final d in old) d.id],
      [WorldDimension.overworld, WorldDimension.nether],
    );
    expect(old.first.regions.keys, unorderedEquals([(0, 0), (-1, 2)]));

    put('new/region/r.9.9.mca', region);
    put('new/dimensions/minecraft/overworld/region/r.0.0.mca', region);
    put('new/dimensions/mod/deep/sky/region/r.0.0.mca', region);
    final fresh = await WorldMap.dimensions('${temp.path}${_sep}new');
    expect(
      [for (final d in fresh) d.id],
      ['minecraft:overworld', 'mod:deep/sky'],
    );
    expect(fresh.first.regions.keys, [(0, 0)]);
  });

  test('a finished piece is kept until its region changes', () async {
    put('w/region/r.0.0.mca', _region(_modern(_ground())));
    final colors = MapColors(const {});
    final cache = '${temp.path}${_sep}cache';
    Future<Uint8List> tile({int shrink = 1}) async {
      final dimension = (await WorldMap.dimensions(
        '${temp.path}${_sep}w',
      )).single;
      return WorldMap.tile(
        dimension: dimension,
        region: dimension.regions.values.single,
        colors: colors,
        cache: cache,
        shrink: shrink,
      );
    }

    final first = await tile();
    expectGround(first);
    final kept = File('$cache${_sep}0.0.tile');
    final written = kept.readAsBytesSync();
    expect(await tile(), first);
    expect(kept.readAsBytesSync(), written);
    expect((await tile(shrink: 4)).length, 128 * 128 * 4);

    put(
      'w/region/r.0.0.mca',
      _region(_modern(_ground(), status: 'minecraft:noise')) +
          List.filled(99, 0),
    );
    expect((await tile()).every((v) => v == 0), isTrue);
  });

  group('the settings of a world', () {
    late WorldLevelFile file;

    NbtCompound level({required bool newer}) => _c({
      'Data': _c({
        'LevelName': const NbtString('Home'),
        'GameType': const NbtInt(0),
        'allowCommands': const NbtByte(0),
        'ModStuff': NbtLongArray(Int64List.fromList([1, -2, 3])),
        if (newer) ...{
          'difficulty_settings': _c({
            'difficulty': const NbtString('easy'),
            'hardcore': const NbtByte(0),
            'locked': const NbtByte(0),
          }),
          'singleplayer_uuid': NbtIntArray(Int32List.fromList([1, -1, 2, 3])),
          'spawn': _c({
            'dimension': const NbtString('minecraft:overworld'),
            'pos': NbtIntArray(Int32List.fromList([10, 70, -20])),
          }),
        } else ...{
          'Difficulty': const NbtByte(1),
          'SpawnX': const NbtInt(10),
          'SpawnY': const NbtInt(70),
          'SpawnZ': const NbtInt(-20),
          'Player': _player(),
        },
      }),
    });

    void write({required bool newer}) {
      put('w/level.dat', _nbt(level(newer: newer), NbtCompression.gzip));
      if (newer) {
        put(
          'w/players/data/00000001-ffff-ffff-0000-000200000003.dat',
          _nbt(_player(), NbtCompression.gzip),
        );
      }
      file = WorldLevelFile(Directory('${temp.path}${_sep}w'));
    }

    for (final newer in [false, true]) {
      test(
        'are read and changed, ${newer ? 'since' : 'before'} 26.1',
        () async {
          write(newer: newer);
          var now = await file.read();
          expect((now.name, now.gameType, now.difficulty), ('Home', 0, 1));
          expect((now.commands, now.hardcore), (false, false));
          expect((now.spawn!.x, now.spawn!.z), (10, -20));
          expect(
            (now.player!.dimension, now.player!.x),
            (WorldDimension.nether, -4),
          );

          await file.rename('Het huis 🏡');
          await file.setDifficulty(3);
          await file.setCommands(true);
          await file.setGameMode(1);
          now = await file.read();
          expect(
            (now.name, now.gameType, now.difficulty, now.commands),
            ('Het huis 🏡', 1, 3, true),
          );

          final data =
              NbtReader(
                    Uint8List.fromList(
                      gzip.decode(
                        File(
                          '${file.world.path}${_sep}level.dat',
                        ).readAsBytesSync(),
                      ),
                    ),
                  ).parseRoot()['Data']
                  as Map;
          expect(data['ModStuff'], [1, -2, 3]);
          final player = newer
              ? NbtReader(
                  Uint8List.fromList(
                    gzip.decode(
                      File(
                        '${file.world.path}${_sep}players${_sep}data$_sep'
                        '00000001-ffff-ffff-0000-000200000003.dat',
                      ).readAsBytesSync(),
                    ),
                  ),
                ).parseRoot()
              : data['Player'] as Map;
          expect(player['playerGameType'], 1);
          expect(
            file.world.listSync().any((f) => f.path.endsWith('_luma')),
            isFalse,
          );
        },
      );
    }

    test('changing one back gives the same bytes', () {
      final before = _nbt(level(newer: true), NbtCompression.none);
      final there = replaceNbt(before, ['Data', 'LevelName'], 'Other name')!;
      expect(there, isNot(before));
      expect(replaceNbt(there, ['Data', 'LevelName'], 'Home'), before);
      expect(replaceNbt(before, ['Data', 'Nothing'], 1), isNull);
      expect(replaceNbt(before, ['Data', 'LevelName'], 1), isNull);
    });

    test('are left alone while the game has the world open', () async {
      write(newer: false);
      put('w/session.lock', [1, 2, 3]);
      expect(await file.inUse(), isFalse);
      // Only another program is kept out by a lock on Linux.
      if (!Platform.isWindows) return;
      final before = File(
        '${file.world.path}${_sep}level.dat',
      ).readAsBytesSync();
      final game = await File(
        '${file.world.path}${_sep}session.lock',
      ).open(mode: FileMode.append);
      await game.lock(FileLock.exclusive);
      await expectLater(
        file.rename('Nope'),
        throwsA(isA<WorldReaderException>()),
      );
      await game.unlock();
      await game.close();
      expect(
        File('${file.world.path}${_sep}level.dat').readAsBytesSync(),
        before,
      );
      expect(File('${file.world.path}${_sep}session.lock').readAsBytesSync(), [
        1,
        2,
        3,
      ]);
    });
  });

  test('a world from 26.1 or later still has its seed', () async {
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathProvider, (_) async => temp.path);
    addTearDown(() => messenger.setMockMethodCallHandler(pathProvider, null));
    const world = 'minecraft/instances/cozy/saves/Home';
    put(
      '$world/level.dat',
      _nbt(
        _c({
          'Data': _c({'LevelName': const NbtString('🏡')}),
        }),
        NbtCompression.gzip,
      ),
    );
    put(
      '$world/data/minecraft/world_gen_settings.dat',
      _nbt(
        _c({
          'data': _c({'seed': const NbtLong(-42)}),
        }),
        NbtCompression.gzip,
      ),
    );
    final found = (await WorldReader.listWorlds('cozy')).single;
    expect((found.name, found.seed), ('🏡', -42));

    final maps = await WorldReader.mapFolder('cozy', 'Home');
    maps.createSync(recursive: true);
    await WorldReader.deleteWorld('cozy', 'Home');
    expect(maps.existsSync(), isFalse);
    expect(await WorldReader.readWorld('cozy', 'Home'), isNull);
  });
}

NbtCompound _player() => _c({
  'playerGameType': const NbtInt(0),
  'Dimension': const NbtString('minecraft:the_nether'),
  'Pos': NbtList.of([
    const NbtDouble(-3.5),
    const NbtDouble(64),
    const NbtDouble(8.2),
  ]),
});
