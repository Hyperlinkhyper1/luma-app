import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/storymaker/data/storymaker_database.dart';
import 'package:luma/features/plugins/installed/storymaker/model/map_mark.dart';
import 'package:luma/features/plugins/installed/storymaker/model/story_data.dart';
import 'package:luma/features/plugins/installed/storymaker/model/story_kind.dart';
import 'package:luma/features/plugins/installed/storymaker/model/story_terrain.dart';
import 'package:luma/features/plugins/installed/storymaker/ui/map_art.dart';
import 'package:luma/features/plugins/installed/storymaker/storymaker_page.dart';
import 'package:luma/features/plugins/installed/storymaker/storymaker_repository.dart';
import 'package:luma/features/plugins/installed/storymaker/storymaker_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';

final _en = lookupL(const Locale('en'));

/// Set STORYMAKER_SHOTS to a folder to look at every screen.
final _shots = Platform.environment['STORYMAKER_SHOTS'];

void main() {
  late StorymakerDatabase db;
  late StorymakerRepository repo;
  final frame = GlobalKey();

  setUp(() {
    db = StorymakerDatabase(NativeDatabase.memory());
    repo = StorymakerRepository(db);
    StorageGuardService.instance = StorageGuardService();
  });
  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester, [int rounds = 6]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    if (_shots == null) return;
    await tester.runAsync(() async {
      final boundary =
          frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> loadFonts(WidgetTester tester) async {
    if (_shots == null) return;
    final folder =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    await tester.runAsync(() async {
      for (final (family, files) in [
        ('Roboto', ['roboto-regular', 'roboto-bold', 'roboto-medium']),
        ('MaterialIcons', ['materialicons-regular']),
      ]) {
        final loader = FontLoader(family);
        for (final file in files) {
          final match = Directory(folder).listSync().whereType<File>().where(
            (f) => f.path.toLowerCase().contains(file),
          );
          for (final f in match) {
            loader.addFont(
              f.readAsBytes().then((b) => ByteData.sublistView(b)),
            );
          }
        }
        await loader.load();
      }
      final serif = File('C:/Windows/Fonts/palai.ttf');
      if (serif.existsSync()) {
        final loader = FontLoader('Palatino Linotype')
          ..addFont(serif.readAsBytes().then(ByteData.sublistView));
        await loader.load();
      }
    });
  }

  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadFonts(tester);
    // Opened in the page's own clock, the database would never finish.
    await tester.runAsync(repo.stories);
    final theme = LumaTheme.dark;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: _shots == null
            ? theme
            : theme.copyWith(
                textTheme: theme.textTheme.apply(fontFamily: 'Roboto'),
              ),
        builder: (_, child) => RepaintBoundary(key: frame, child: child),
        home: StorymakerScope(
          repository: repo,
          child: const Scaffold(body: StorymakerPage()),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.runAsync(() async {
      final story = await repo.createStory(
        'In the Shadows of History',
        plotName: 'The Archivist',
        timelineName: 'World timeline',
      );
      await repo.updateStory(
        story,
        summary:
            'An elven archivist finds out that the fall of Silvermere '
            'was written by its winners.',
      );
      final ids = <String, int>{};
      Future<StoryEntry> add(
        StoryKind kind,
        String name, {
        String tagline = '',
        String body = '',
        String? place,
        int? year,
        int? endYear,
        int? month,
        int progress = 0,
        List<int>? stats,
      }) async {
        final id = ids[name] = await repo.createEntry(
          story,
          kind,
          name,
          placeId: ids[place],
        );
        final entry = (await repo.load(story))!.entry(id)!;
        await repo.updateEntry(
          entry,
          StoryEntriesCompanion(
            tagline: Value(tagline),
            body: Value(body),
            year: Value(year),
            endYear: Value(endYear),
            month: Value(month),
            progress: Value(progress),
            stats: Value(
              StoryStat.encode([
                for (final (i, v) in (stats ?? const <int>[]).indexed)
                  StoryStat(kind.stats[i].key, v),
              ]),
            ),
          ),
        );
        return entry;
      }

      await add(
        StoryKind.country,
        'Venare',
        tagline: 'The old kingdom',
        stats: [70, 55, 30, 80, 60],
      );
      await add(
        StoryKind.country,
        'Verdant Alliance',
        stats: [50, 65, 75, 60, 40],
      );
      await add(
        StoryKind.city,
        'Silvermere',
        place: 'Venare',
        tagline: 'Drowned, and rebuilt on its own ruins',
      );
      await add(StoryKind.city, 'Westmark', place: 'Venare');
      await add(StoryKind.city, 'Aevyr', place: 'Verdant Alliance');
      await add(StoryKind.faction, 'The Dwarven Syndicates');
      await add(StoryKind.species, 'Elves');
      await add(
        StoryKind.character,
        'Elyran Moonshadow',
        tagline: 'Archivist of the Seventh Circle',
        place: 'Silvermere',
        stats: [35, 60, 55, 95, 70, 80],
        body:
            '## Who he is\nA roughly seven-hundred-year-old elven archivist '
            'and witness to the fall of [[Silvermere]]. Wry, curious and '
            '**emotionally detached**, he believes truth comes from comparing '
            'imperfect accounts.\n\nHis bond with [[Myrin Alastair|Myrin]] '
            'turns him from an observer into someone who *acts*.\n\n'
            '- Speaks nine languages\n- Never signs his own name\n\n'
            '> History is a room full of people interrupting each other.\n\n'
            'He still owes a debt to [[The Pale Clerk]].',
      );
      await add(
        StoryKind.character,
        'Myrin Alastair',
        place: 'Westmark',
        stats: [60, 75, 65, 70, 85, 20],
      );
      await add(
        StoryKind.character,
        'Lorien',
        place: 'Aevyr',
        stats: [80, 50, 85, 40, 45, 10],
      );
      await add(
        StoryKind.character,
        'Lord Keldrin',
        tagline: 'Speaks for the angry',
        stats: [65, 40, 70, 75, 90, 5],
      );
      await add(
        StoryKind.tech,
        'Moon glass',
        tagline: 'Remembers the light that fell on it',
      );
      await add(StoryKind.tech, 'Deep furnaces');
      await add(StoryKind.tech, 'Memory lamps', tagline: 'Play back a room');
      await add(StoryKind.tech, 'Sky barges');
      await add(StoryKind.tech, 'The Archive engine');
      await add(StoryKind.event, 'First enclaves and deep-holds', year: -4002);
      await add(
        StoryKind.event,
        'The fall of Silvermere',
        year: 312,
        endYear: 340,
        place: 'Silvermere',
      );
      await add(
        StoryKind.event,
        'Keldrin’s movement begins',
        year: 1024,
        month: 3,
        tagline: 'Fuelled by anger over trade monopolies',
      );
      await add(StoryKind.event, 'The Archive opens', year: 1025, month: 9);
      await add(
        StoryKind.scene,
        'A letter without a sender',
        progress: 2,
        place: 'Silvermere',
        tagline: 'Elyran receives a page he burned himself.',
        body:
            'The paper smelled of smoke.\n\n[[Elyran Moonshadow]] turned it over twice.',
      );
      await add(
        StoryKind.scene,
        'The road to Westmark',
        progress: 1,
        tagline: 'Myrin refuses to leave the horses.',
      );
      await add(StoryKind.scene, 'What the lamps remember');
      final side = await repo.createGroup(
        story,
        StoryGroupKind.plot,
        'Keldrin’s rise',
      );
      await add(StoryKind.scene, 'The speech at the docks', progress: 1);
      await repo.arrangeScenes(story, side, [ids['The speech at the docks']!]);
      for (final (a, relation, b) in [
        ('Elyran Moonshadow', 'mentor', 'Lorien'),
        ('Elyran Moonshadow', 'spouse', 'Myrin Alastair'),
        ('Elyran Moonshadow', 'enemy', 'Lord Keldrin'),
        ('Myrin Alastair', 'colleague', 'Lorien'),
        ('Lord Keldrin', 'rival', 'Myrin Alastair'),
        ('Lord Keldrin', 'owes money to', 'The Dwarven Syndicates'),
        ('Elyran Moonshadow', 'member', 'Elves'),
        ('Lord Keldrin', 'takesPart', 'Keldrin’s movement begins'),
        ('Memory lamps', 'requires', 'Moon glass'),
        ('Memory lamps', 'requires', 'Deep furnaces'),
        ('Sky barges', 'requires', 'Deep furnaces'),
        ('The Archive engine', 'requires', 'Memory lamps'),
        ('The Archive engine', 'requires', 'Sky barges'),
      ]) {
        await repo.connect(story, ids[a]!, ids[b]!, relation);
      }
      await repo.createMap(
        story,
        'The known world',
        terrain: const StoryTerrain(seed: 11),
      );
      final map = (await repo.load(story))!.maps.single;
      await repo.addPin(map, ids['Silvermere']!, const Offset(.38, .42));
      await repo.addPin(map, ids['Westmark']!, const Offset(.52, .62));
      await repo.addPin(
        map,
        ids['Venare']!,
        const Offset(.44, .52),
        outline: const [
          Offset(.3, .32),
          Offset(.52, .3),
          Offset(.6, .55),
          Offset(.55, .74),
          Offset(.36, .7),
          Offset(.28, .5),
        ],
      );
    });
  }

  testWidgets('every screen opens on a desktop', (tester) async {
    await fill(tester);
    await open(tester, const Size(1500, 900));
    await shoot(tester, '0-shelf');
    await tester.tap(find.text('In the Shadows of History'));
    await settle(tester);
    await shoot(tester, '1-overview');

    for (final (i, label) in [
      _en.storyStoryline,
      _en.storyTimelines,
      _en.storyMaps,
      _en.storyConnections,
      _en.storyTechTree,
      _en.storyStats,
    ].indexed) {
      await tester.tap(find.text(label).first);
      await settle(tester, label == _en.storyMaps ? 40 : 8);
      expect(tester.takeException(), isNull, reason: label);
      await shoot(
        tester,
        '${i + 2}-${label.toLowerCase().replaceAll(' ', '-')}',
      );
    }

    await tester.tap(find.text('Elyran Moonshadow').first);
    await settle(tester);
    expect(find.text(_en.storyLocation), findsOneWidget);
    await shoot(tester, '8-entry');
    await close(tester);
  });

  testWidgets('every screen fits a phone', (tester) async {
    await fill(tester);
    await open(tester, const Size(380, 760));
    await tester.tap(find.text('In the Shadows of History'));
    await settle(tester);
    await shoot(tester, 'p0-list');
    for (final (i, label) in [
      _en.commonOverview,
      _en.storyStoryline,
      _en.storyTimelines,
      _en.storyMaps,
      _en.storyConnections,
      _en.storyTechTree,
      _en.storyStats,
      'Elyran Moonshadow',
    ].indexed) {
      await tester.scrollUntilVisible(
        find.text(label).first,
        120,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text(label).first);
      await settle(tester, label == _en.storyMaps ? 40 : 8);
      expect(tester.takeException(), isNull, reason: label);
      await shoot(tester, 'p${i + 1}');
      if (i < 7) {
        await tester.tap(find.text('In the Shadows of History').first);
        await settle(tester, 2);
      }
    }
    await tester.tap(find.text(_en.commonDetails));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await shoot(tester, 'p9-details');
    await close(tester);
  });

  testWidgets('a story, a character and its writing are made and kept', (
    tester,
  ) async {
    await open(tester, const Size(1400, 900));
    expect(find.text(_en.storyShelfEmpty), findsOneWidget);
    await tester.tap(find.text(_en.storyNewStory));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Venare');
    await tester.tap(find.text(_en.commonCreate));
    await settle(tester);

    await tester.tap(
      find.byTooltip(_en.storyNewKind(_en.storyKindCharacter)).first,
    );
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'Lira');
    await tester.tap(find.text(_en.commonCreate));
    await settle(tester);

    final body = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == _en.storyBodyHint,
    );
    await tester.enterText(body, 'Knows [[Mira]].');
    // Leaving right away must not lose what was typed.
    await tester.tap(find.text(_en.commonOverview).first);
    await settle(tester);
    final data = await tester.runAsync<StoryData?>(() => repo.load(1));
    expect(data!.entries.single.name, 'Lira');
    expect(data.entries.single.body, 'Knows [[Mira]].');
    await close(tester);
  });

  testWidgets('drawing on the map adds land that undo takes away', (
    tester,
  ) async {
    await fill(tester);
    await open(tester, const Size(1400, 900));
    await tester.tap(find.text('In the Shadows of History'));
    await settle(tester);
    await tester.tap(find.text(_en.storyMaps).first);
    await settle(tester, 30);
    await tester.tap(find.byTooltip(_en.storyToolLand));
    await tester.pump();
    final gesture = await tester.startGesture(const Offset(600, 600));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(25, 5));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await settle(tester, 20);

    Future<List<TerrainStroke>> strokes() async => StoryTerrain.decode(
      (await tester.runAsync(() => repo.load(1)))!.maps.single.terrain,
    ).strokes;
    expect((await strokes()).single.land, isTrue);
    expect((await strokes()).single.points.length, greaterThan(3));

    await tester.tap(find.byTooltip(_en.commonUndo));
    await settle(tester, 20);
    expect(await strokes(), isEmpty);
    await close(tester);
  });

  testWidgets('a map is drawn by hand from an empty sheet', (tester) async {
    await tester.runAsync(
      () => repo.createStory('Isles', plotName: 'Plot', timelineName: 'Time'),
    );
    await open(tester, const Size(1400, 900));
    await tester.tap(find.text('Isles'));
    await settle(tester);
    await tester.tap(find.text(_en.storyMaps).first);
    await settle(tester);
    await tester.tap(find.text(_en.storyNewMap));
    await settle(tester, 30);
    await shoot(tester, 'm0-new');
    await tester.tap(find.text(_en.storyStylePirate));
    await tester.pump();
    await tester.tap(find.text(_en.commonCreate));
    await settle(tester, 30);

    Future<StoryTerrain> saved() async => StoryTerrain.decode(
      (await tester.runAsync(() => repo.load(1)))!.maps.single.terrain,
    );
    expect((await saved()).land, 0);
    expect((await saved()).style, MapStyle.pirate);

    Future<void> draw(List<Offset> points) async {
      final gesture = await tester.startGesture(points.first);
      for (final p in points.skip(1)) {
        await gesture.moveTo(p);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await settle(tester, 4);
    }

    await tester.tap(find.byTooltip(_en.storyToolCoast));
    await tester.pump();
    await draw(const [
      Offset(600, 350),
      Offset(800, 300),
      Offset(1000, 380),
      Offset(1020, 600),
      Offset(800, 680),
      Offset(580, 560),
    ]);
    expect((await saved()).strokes.single.filled, isTrue);

    await tester.tap(find.byTooltip(_en.storyToolLine));
    await tester.pump();
    await draw(const [Offset(760, 400), Offset(780, 480), Offset(760, 660)]);
    await tester.tap(find.byTooltip(_en.storyToolPen));
    await tester.pump();
    await draw(const [Offset(660, 460), Offset(700, 380), Offset(740, 460)]);
    await tester.tap(find.byTooltip(_en.storyPenRed));
    await tester.pump();
    await draw(const [Offset(900, 420), Offset(940, 460)]);
    await draw(const [Offset(940, 420), Offset(900, 460)]);
    var marks = (await saved()).marks;
    expect(marks.map((m) => m.line), [MapLine.river, null, null, null]);
    expect(marks.map((m) => m.pen), [null, MapPen.ink, MapPen.red, MapPen.red]);

    await tester.tap(find.byTooltip(_en.storyToolText));
    await tester.pump();
    await draw(const [Offset(850, 550)]);
    await tester.enterText(find.byType(TextField).last, 'Isla Perdida');
    await tester.tap(find.text(_en.commonAdd));
    await settle(tester);
    // Dragging a text moves it.
    await draw(const [Offset(850, 550), Offset(830, 570), Offset(820, 590)]);
    marks = (await saved()).marks;
    expect(marks, hasLength(5));
    expect(marks.last.what, 'Isla Perdida');
    await shoot(tester, 'm1-drawn');

    await tester.tap(find.byTooltip(_en.storyToolErase));
    await tester.pump();
    await draw(const [Offset(680, 420)]);
    marks = (await saved()).marks;
    expect(marks.any((m) => m.pen == MapPen.ink), isFalse);
    await tester.tap(find.byTooltip(_en.commonUndo));
    await settle(tester);
    expect((await saved()).marks, hasLength(5));
    await tester.tap(find.byTooltip(_en.commonRedo));
    await settle(tester);
    expect((await saved()).marks, hasLength(4));

    await tester.tap(find.byTooltip(_en.storyMapStyle));
    await settle(tester);
    expect(find.text(_en.storyStyleAtlas), findsNothing);
    await tester.tap(find.text(_en.storyStyleModern));
    await settle(tester, 20);
    expect((await saved()).style, MapStyle.modern);
    expect((await saved()).marks, hasLength(4));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  for (final style in MapStyle.values) {
    testWidgets('a full ${style.name} map can be drawn', (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadFonts(tester);
      var ready = false;
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: frame,
            child: MapPicture(
              onLandReady: (_) => ready = true,
              terrain: _full(style),
            ),
          ),
        ),
      );
      for (var i = 0; i < 200 && !ready; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(ready, isTrue);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await shoot(tester, 'full-${style.name}');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'dragging a scene onto another plotline moves it there',
    (tester) async {
      await fill(tester);
      await open(tester, const Size(1400, 900));
      await tester.tap(find.text('In the Shadows of History'));
      await settle(tester);
      await tester.tap(find.text(_en.storyStoryline).first);
      await settle(tester);
      final from = tester.getCenter(find.text('1. A letter without a sender'));
      final to = tester.getCenter(find.text('1. The speech at the docks'));
      final gesture = await tester.startGesture(
        from,
        kind: ui.PointerDeviceKind.mouse,
      );
      for (var i = 1; i <= 8; i++) {
        await gesture.moveTo(Offset.lerp(from, to, i / 8)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await settle(tester);
      final data = (await tester.runAsync(() => repo.load(1)))!;
      final side = data.groupsOf(StoryGroupKind.plot).last;
      expect(data.scenesOf(side).map((e) => e.name), [
        'A letter without a sender',
        'The speech at the docks',
      ]);
      await close(tester);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}

/// Two islands with everything on them that can be drawn.
StoryTerrain _full(MapStyle style) => StoryTerrain(
  seed: 11,
  land: style == MapStyle.atlas ? .42 : 0,
  style: style,
  strokes: const [
    TerrainStroke(
      land: true,
      radius: 0,
      filled: true,
      points: [
        Offset(.1, .3),
        Offset(.18, .14),
        Offset(.3, .18),
        Offset(.42, .12),
        Offset(.55, .2),
        Offset(.6, .34),
        Offset(.54, .46),
        Offset(.6, .62),
        Offset(.5, .74),
        Offset(.38, .7),
        Offset(.28, .8),
        Offset(.15, .7),
        Offset(.17, .52),
      ],
    ),
    TerrainStroke(
      land: true,
      radius: .06,
      points: [Offset(.76, .7), Offset(.86, .66)],
    ),
    TerrainStroke(
      land: false,
      radius: .02,
      points: [Offset(.3, .5), Offset(.34, .52)],
    ),
  ],
  marks: [
    for (final (i, ground) in MapGround.values.indexed)
      MapMark.ground(ground, [
        Offset(.2 + i * .08, .3),
        Offset(.22 + i * .08, .62),
      ], .035),
    MapMark.line(MapLine.river, const [
      Offset(.4, .3),
      Offset(.43, .4),
      Offset(.39, .5),
      Offset(.44, .6),
      Offset(.43, .76),
    ], .007),
    MapMark.line(MapLine.road, const [
      Offset(.2, .42),
      Offset(.28, .44),
      Offset(.36, .4),
      Offset(.5, .5),
    ], .005),
    MapMark.line(MapLine.route, const [
      Offset(.55, .66),
      Offset(.62, .74),
      Offset(.7, .72),
      Offset(.82, .68),
    ], .005),
    MapMark.line(MapLine.border, const [
      Offset(.3, .18),
      Offset(.32, .4),
      Offset(.27, .8),
    ], .004),
    for (final (i, pen) in MapPen.values.indexed)
      MapMark.pen(pen, [
        Offset(.66 + i * .035, .3),
        Offset(.68 + i * .035, .2),
        Offset(.7 + i * .035, .3),
        Offset(.72 + i * .035, .2),
      ], .002 + i * .001),
    MapMark.text('Isla Perdida', const Offset(.34, .7), .032),
    MapMark.text('The Quiet Sea', const Offset(.62, .88), .026),
  ],
);
