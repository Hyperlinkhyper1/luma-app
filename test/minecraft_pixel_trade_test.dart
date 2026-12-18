import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/converter/schematic/schematic_model.dart';
import 'package:luma/features/converter/schematic/schematic_service.dart';
import 'package:luma/features/converter/schematic/textures/block_atlas.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/data/mc_registries_data.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/data/pixel_art.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/data/pixel_blocks_data.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/data/villager_command.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/mc_tool_catalog.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/minecraft_tools_page.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/tools/players/pixel_art_tool.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/ui/mc_pixel_canvas.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/ui/mc_style.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

final int _red = mcPixelBlockIndex('red_concrete');
final int _blue = mcPixelBlockIndex('blue_concrete');

McPixelArt _random(int w, int h) {
  final random = math.Random(7);
  final art = McPixelArt(w, h);
  for (var i = 0; i < art.cells.length; i++) {
    art.cells[i] = [-1, _red, _blue][random.nextInt(3)];
  }
  return art;
}

/// Runs fill/setblock commands into a map of positions, failing on overlap.
Map<(int, int, int), String> _run(List<String> commands) {
  final out = <(int, int, int), String>{};
  for (final c in commands) {
    final parts = c.split(' ');
    final n = [
      for (final p in parts.where((p) => p.startsWith('~')))
        p == '~' ? 0 : int.parse(p.substring(1)),
    ];
    final to = parts.first == 'fill' ? n.sublist(3) : n;
    var changed = 0;
    for (var x = math.min(n[0], to[0]); x <= math.max(n[0], to[0]); x++) {
      for (var y = math.min(n[1], to[1]); y <= math.max(n[1], to[1]); y++) {
        for (var z = math.min(n[2], to[2]); z <= math.max(n[2], to[2]); z++) {
          expect(out.containsKey((x, y, z)), isFalse, reason: 'placed twice: $c');
          out[(x, y, z)] = parts.last;
          changed++;
        }
      }
    }
    expect(changed, lessThanOrEqualTo(32768));
  }
  return out;
}

/// Brackets balance outside quoted strings.
void _expectBalanced(String snbt) {
  final stack = <String>[];
  String? quote;
  for (var i = 0; i < snbt.length; i++) {
    final c = snbt[i];
    if (quote != null) {
      if (c == r'\') {
        i++;
      } else if (c == quote) {
        quote = null;
      }
      continue;
    }
    if (c == '"' || c == "'") quote = c;
    if ('{['.contains(c)) stack.add(c);
    if ('}]'.contains(c)) expect(stack.removeLast(), c == '}' ? '{' : '[');
  }
  expect(stack, isEmpty);
  expect(quote, isNull);
}

Widget _app(McTool tool) => MaterialApp(
  theme: LumaTheme.light,
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: Scaffold(body: MinecraftToolsPage(initialTool: tool)),
);

void main() {
  setUpAll(() => BlockAtlas.autoLoad = false);

  group('pixel art', () {
    test('every block is a real block, once', () {
      final ids = [for (final b in kMcPixelBlocks) b.id];
      expect(ids.toSet(), hasLength(ids.length));
      expect(kMcBlocks, containsAll(ids));
    });

    test('a line has no gaps and a fill stays inside it', () {
      final art = McPixelArt(20, 20)..line(0, 10, 19, 10, _red);
      art.flood(5, 2, _blue);
      expect(art.at(0, 0), _blue);
      expect(art.at(19, 9), _blue);
      expect(art.at(7, 10), _red);
      expect(art.at(5, 11), -1);
      expect(art.counts(), containsAll([(_blue, 200), (_red, 20)]));
    });

    test('a brush at the edge stays on the canvas', () {
      final art = McPixelArt(4, 4)..stamp(0, 0, _red, size: 3);
      expect(art.counts(), [(_red, 4)]);
    });

    test('an exact block colour becomes that block, see-through stays empty', () {
      final rgb = kMcPixelBlocks[_blue].rgb;
      final pixels = Uint8List.fromList([
        (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, 255, //
        0, 0, 0, 0,
      ]);
      for (final dither in [false, true]) {
        final art = mcPixelsToBlocks(
          pixels, 2, 1, const McPixelPalette().indices, dither: dither);
        expect(art.cells, [_blue, -1]);
      }
    });

    test('the palette switches leave their blocks out', () {
      final picked = [
        for (final i in const McPixelPalette(creative: false, glowing: false).indices)
          kMcPixelBlocks[i].id,
      ];
      expect(picked, contains('stone'));
      for (final id in ['bedrock', 'sand', 'glass', 'glowstone', 'red_concrete_powder']) {
        expect(picked, isNot(contains(id)));
      }
    });

    for (final placement in McPixelPlacement.values) {
      test('commands and schematic agree when placed ${placement.name}', () {
        final art = _random(13, 9);
        final built = _run(mcPixelCommands(art, placement));
        for (var y = 0; y < art.height; y++) {
          for (var x = 0; x < art.width; x++) {
            final block = art.at(x, y);
            expect(
              built[placement.position(x, y, art.width, art.height)],
              block < 0 ? isNull : 'minecraft:${kMcPixelBlocks[block].id}',
            );
          }
        }

        final s = mcPixelSchematic(art, placement);
        final corner = [
          for (var axis = 0; axis < 3; axis++)
            [
              for (var i = 0; i < art.cells.length; i++)
                switch (placement.position(i % art.width, i ~/ art.width, art.width, art.height)) {
                  (final x, final y, final z) => [x, y, z][axis],
                },
            ].reduce(math.min),
        ];
        expect(s.blockCount, built.length);
        built.forEach((at, id) {
          expect(
            s.blockAt(at.$1 - corner[0], at.$2 - corner[1], at.$3 - corner[2]).name,
            id,
          );
        });

        final cleared = _run(mcPixelCommands(art, placement, remove: true));
        expect(cleared.keys.toSet(), built.keys.toSet());
        expect(cleared.values.toSet(), {'minecraft:air'});
      });
    }

    test('one colour becomes one fill, split at the game limit', () {
      final small = McPixelArt(16, 16)..flood(0, 0, _red);
      expect(mcPixelCommands(small, McPixelPlacement.south), [
        'fill ~-8 ~ ~-3 ~7 ~15 ~-3 minecraft:red_concrete',
      ]);
      final large = McPixelArt(512, 512)..flood(0, 0, _red);
      expect(_run(mcPixelCommands(large, McPixelPlacement.flat)), hasLength(512 * 512));
    });

    test('a saved schematic opens as the same picture', () {
      final art = _random(17, 11);
      for (final placement in [McPixelPlacement.south, McPixelPlacement.west, McPixelPlacement.flat]) {
        for (final format in [SchematicFormat.sponge, SchematicFormat.litematic, SchematicFormat.mcedit]) {
          final file = SchematicService.save(mcPixelSchematic(art, placement), format);
          final read = mcPixelArtFromSchematic(
            SchematicService.load(file.bytes, 'a.${format.extension}'),
          )!;
          expect(read.$1.cells, art.cells, reason: '${placement.name} ${format.name}');
          expect(read.$2, 0);
        }
      }
    });

    test('blocks the editor lacks get the closest colour and are counted', () {
      final s = Schematic(
        width: 2,
        height: 1,
        length: 1,
        palette: [BlockState.air, BlockState('minecraft:oak_stairs')],
        blocks: Uint16List.fromList([1, 0]),
      );
      final (art, replaced) = mcPixelArtFromSchematic(s)!;
      expect(art.at(0, 0), greaterThanOrEqualTo(0));
      expect(art.at(1, 0), -1);
      expect(replaced, 1);
    });
  });

  group('villager trades', () {
    McVillagerSpec spec() => McVillagerSpec(
      offers: [
        McVillagerOffer(
          buyCount: 10,
          buyB: 'book',
          sell: 'diamond_sword',
          sellName: "Bob's \"best\"",
          sellLore: 'one\n\ntwo',
          enchantments: {'sharpness': 5},
          specialPrice: -2,
        ),
      ],
    )..name = "O'Neil";

    test('current versions write text and enchantments as plain SNBT', () {
      final c = mcVillagerCommand(spec(), McCommandEra.current);
      expect(c, startsWith('/summon minecraft:villager ~ ~ ~ {VillagerData:'
          '{profession:"minecraft:librarian",level:99,type:"minecraft:plains"}'));
      expect(c, contains('CustomName:"O\'Neil"'));
      expect(c, contains('buy:{id:"minecraft:emerald",count:10}'));
      expect(c, contains('buyB:{id:"minecraft:book",count:1}'));
      expect(c, contains('"minecraft:enchantments":{"minecraft:sharpness":5}'));
      expect(c, contains(r'"minecraft:custom_name":{"text":"Bob' "'" r's \"best\"","italic":false}'));
      expect(c, contains('"minecraft:lore":[{"text":"one","italic":false},{"text":"two","italic":false}]'));
      expect(c, contains('specialPrice:-2'));
      expect(c, contains('priceMultiplier:0.05f'));
      _expectBalanced(c);
    });

    test('1.20.5 to 1.21.4 quote their text and wrap the levels', () {
      final c = mcVillagerCommand(spec(), McCommandEra.components);
      expect(c, contains(r"""CustomName:'"O\'Neil"'"""));
      expect(c, contains('"minecraft:enchantments":{levels:{"minecraft:sharpness":5}}'));
      expect(c, contains(r"""'{"text":"Bob\'s \\"best\\"","italic":false}'"""));
      _expectBalanced(c);
    });

    test('older versions use Count and tag', () {
      final c = mcVillagerCommand(
        spec()..effects.add(McVillagerEffect('speed')),
        McCommandEra.tags,
      );
      expect(c, contains('buy:{id:"minecraft:emerald",Count:10b}'));
      expect(c, contains('Enchantments:[{id:"minecraft:sharpness",lvl:5s}]'));
      expect(c, isNot(contains('components')));
      expect(c, isNot(contains('active_effects')));
      _expectBalanced(c);
    });

    test('enchanted books store their enchantment', () {
      final v = McVillagerSpec(
        offers: [McVillagerOffer(sell: 'enchanted_book', enchantments: {'mending': 1})],
      );
      expect(mcVillagerCommand(v, McCommandEra.current), contains('"minecraft:stored_enchantments"'));
      expect(mcVillagerCommand(v, McCommandEra.tags), contains('StoredEnchantments:['));
    });

    test('a novice gets experience, so it keeps its profession', () {
      expect(mcVillagerCommand(McVillagerSpec()..level = 1, McCommandEra.current), contains('Xp:1,'));
      expect(mcVillagerCommand(McVillagerSpec(), McCommandEra.current), isNot(contains(',Xp:')));
    });

    test('an effect without an end lasts for ever', () {
      final v = McVillagerSpec(
        effects: [McVillagerEffect('glowing'), McVillagerEffect('speed', level: 2, seconds: 30, particles: false)],
      );
      final c = mcVillagerCommand(v, McCommandEra.current);
      expect(c, contains('{id:"minecraft:glowing",amplifier:0,duration:-1,show_particles:1b}'));
      expect(c, contains('{id:"minecraft:speed",amplifier:1,duration:600,show_particles:0b}'));
    });
  });

  group('screens', () {
    setUp(PixelArtTool.forgetDrawing);

    void size(WidgetTester tester) {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    McPixelArt art(WidgetTester tester) =>
        tester.widget<McPixelCanvas>(find.byType(McPixelCanvas)).art;

    testWidgets('drawing, undo, redo and the shortcuts', (tester) async {
      size(tester);
      await tester.pumpWidget(_app(McTool.pixelArtEditor));
      await tester.pump();
      final centre = tester.getCenter(find.byType(McPixelCanvas));

      await tester.dragFrom(centre, const Offset(120, 0), kind: PointerDeviceKind.mouse);
      await tester.pump();
      final drawn = art(tester).counts();
      expect(drawn.single.$1, _red);
      expect(drawn.single.$2, greaterThan(3));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.pump();
      expect(art(tester).isEmpty, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(art(tester).counts(), drawn);

      // U is the bucket: it fills everything around the line.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
      await tester.pump();
      await tester.tapAt(centre + const Offset(0, 150));
      await tester.pump();
      expect(art(tester).counts(), [(_red, 32 * 32)]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('typing in a field does not switch tools', (tester) async {
      size(tester);
      await tester.pumpWidget(_app(McTool.pixelArtEditor));
      await tester.pump();
      await tester.tap(find.widgetWithText(TextField, 'Search blocks'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
      await tester.pump();
      await tester.tapAt(tester.getCenter(find.byType(McPixelCanvas)));
      await tester.pump();
      expect(art(tester).counts(), [(_red, 1)]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a drawing survives leaving the tool', (tester) async {
      size(tester);
      await tester.pumpWidget(_app(McTool.pixelArtEditor));
      await tester.pump();
      await tester.tapAt(tester.getCenter(find.byType(McPixelCanvas)));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(McTool.pixelArtEditor));
      await tester.pump();
      expect(art(tester).counts(), [(_red, 1)]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the trade form changes the command', (tester) async {
      size(tester);
      await tester.pumpWidget(_app(McTool.villagerTradeGenerator));
      await tester.pump();
      String code() => tester.widget<McCodeBox>(find.byType(McCodeBox)).code;
      expect('{buy:'.allMatches(code()), hasLength(1));
      expect(code(), contains('Excalibur'));

      await tester.ensureVisible(find.text('Add trade'));
      await tester.tap(find.text('Add trade'));
      await tester.pump();
      expect('{buy:'.allMatches(code()), hasLength(2));
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text(McCommandEra.tags.label));
      await tester.tap(find.text(McCommandEra.tags.label));
      await tester.pump();
      expect(code(), contains('Count:10b'));
      await tester.pumpWidget(const SizedBox());
    });
  });
}
