import 'dart:math' show max;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:luma/features/plugins/installed/storymaker/data/storymaker_database.dart';
import 'package:luma/features/plugins/installed/storymaker/model/book_compiler.dart';
import 'package:luma/features/plugins/installed/storymaker/model/book_model.dart';
import 'package:luma/features/plugins/installed/storymaker/model/map_coast.dart';
import 'package:luma/features/plugins/installed/storymaker/model/map_mark.dart';
import 'package:luma/features/plugins/installed/storymaker/model/map_scatter.dart';
import 'package:luma/features/plugins/installed/storymaker/model/story_data.dart';
import 'package:luma/features/plugins/installed/storymaker/model/story_kind.dart';
import 'package:luma/features/plugins/installed/storymaker/model/story_layout.dart';
import 'package:luma/features/plugins/installed/storymaker/model/story_terrain.dart';
import 'package:luma/features/plugins/installed/storymaker/model/story_text.dart';
import 'package:luma/features/plugins/installed/storymaker/storymaker_repository.dart';
import 'package:luma/features/plugins/installed/storymaker/ui/story_parts.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/sync/sync_collections.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StoryText', () {
    test('reads blocks, emphasis and links', () {
      final blocks = StoryText.parse(
        '## The fall\nShe met [[Lira|an old friend]] and **ran *fast***.\n'
        '\n- one\n> two',
      );
      expect(
        [for (final b in blocks) b.kind],
        [
          StoryBlockKind.heading,
          StoryBlockKind.paragraph,
          StoryBlockKind.bullet,
          StoryBlockKind.quote,
        ],
      );
      final spans = blocks[1].spans;
      expect(spans[1].text, 'an old friend');
      expect(spans[1].link, 'Lira');
      expect(spans.any((s) => s.bold && s.text == 'ran '), isTrue);
    });

    test('renames links but keeps their own words', () {
      expect(
        StoryText.renameLinks(
          '[[lira]] [[Lira|her]] [[Liran]]',
          'Lira',
          'Mira',
        ),
        '[[Mira]] [[Mira|her]] [[Liran]]',
      );
    });

    test('counts words, and Chinese by character', () {
      expect(StoryText.wordCount('Two words.'), 2);
      expect(StoryText.wordCount('你好，世界'), 4);
      expect(StoryText.wordCount(''), 0);
    });
  });

  group('StoryLayout', () {
    test('puts a tech after everything it needs, even in a circle', () {
      final columns = StoryLayout.techColumns({
        1: {},
        2: {1},
        3: {1, 2},
        4: {5},
        5: {4},
      });
      expect(columns[1], 0);
      expect(columns[2], 1);
      expect(columns[3], 2);
      expect(columns.keys, containsAll([4, 5]));
    });

    test('keeps entries apart and dragged ones in place', () {
      final at = StoryLayout.connections(
        [for (var i = 0; i < 30; i++) i],
        [for (var i = 1; i < 30; i++) (0, i)],
        fixed: {3: const Offset(400, 400)},
      );
      expect(at[3], const Offset(400, 400));
      for (var i = 0; i < 30; i++) {
        for (var j = i + 1; j < 30; j++) {
          expect((at[i]! - at[j]!).distance, greaterThan(40));
        }
      }
    });
  });

  group('StoryTerrain', () {
    double land(StoryTerrain t) {
      final h = t.heights();
      return h.where((v) => v > 0).length / h.length;
    }

    test('gives the land that was asked for, the same every time', () {
      const terrain = StoryTerrain(seed: 7, land: .4);
      expect(land(terrain), closeTo(.4, .02));
      expect(land(const StoryTerrain(seed: 7, land: 0)), 0);
      expect(
        StoryTerrain.decode(terrain.encode()).paint(),
        orderedEquals(terrain.paint()),
      );
    });

    test('brushes draw land and dig sea', () {
      const middle =
          StoryTerrain.height ~/ 2 * StoryTerrain.width +
          StoryTerrain.width ~/ 2;
      TerrainStroke stroke(bool land) => TerrainStroke(
        land: land,
        radius: .08,
        points: const [Offset(.45, .5), Offset(.55, .5)],
      );
      final island = const StoryTerrain(
        seed: 3,
        land: 0,
      ).copyWith(strokes: [stroke(true)]);
      expect(island.heights()[middle], greaterThan(0));
      final lake = StoryTerrain.decode(
        island.copyWith(strokes: [stroke(true), stroke(false)]).encode(),
      );
      expect(lake.heights()[middle], lessThan(0));
    });
  });

  group('MapCoast', () {
    const box = [
      Offset(.3, .3),
      Offset(.7, .3),
      Offset(.7, .7),
      Offset(.3, .7),
    ];
    StoryTerrain drawn(List<TerrainStroke> strokes) => StoryTerrain(
      seed: 1,
      land: 0,
      style: MapStyle.modern,
      strokes: strokes,
    );
    const island = TerrainStroke(
      land: true,
      radius: 0,
      points: box,
      filled: true,
    );

    test('an empty sheet has no coast', () {
      final empty = MapCoast.trace(drawn(const []));
      expect(empty.coast, isEmpty);
      expect(empty.rings.expand((r) => r), isEmpty);
    });

    test('land that was drawn around has one coast, a lake adds one', () {
      final coast = MapCoast.trace(drawn(const [island])).coast.single;
      final across = [for (var i = 0; i < coast.length; i += 2) coast[i]]
        ..sort();
      expect(across.first, closeTo(.3 * StoryTerrain.width, 3));
      expect(across.last, closeTo(.7 * StoryTerrain.width, 3));
      const lake = TerrainStroke(
        land: false,
        radius: .04,
        points: [Offset(.5, .5)],
      );
      expect(MapCoast.trace(drawn(const [island, lake])).coast, hasLength(2));
    });

    test('land that runs off the sheet still closes', () {
      const edge = TerrainStroke(
        land: true,
        radius: .1,
        points: [Offset(0, .5), Offset(1, .5)],
      );
      expect(MapCoast.trace(drawn(const [edge])).coast, hasLength(1));
    });

    test('a drawing is kept, and marks from a newer luma are skipped', () {
      final terrain = drawn(const [island]).copyWith(
        marks: [
          MapMark.pen(MapPen.red, const [Offset(.1, .2)], .01),
          MapMark.text('Here "be" dragons', const Offset(.5, .5), .03),
        ],
      );
      final code = terrain.encode();
      final read = StoryTerrain.decode(code);
      expect(read.encode(), code);
      expect(read.strokes.single.filled, isTrue);
      expect(read.marks.first.pen, MapPen.red);
      final newer = StoryTerrain.decode(code.replaceFirst('"pen"', '"new"'));
      expect(newer.marks.single.what, 'Here "be" dragons');
      expect(
        StoryTerrain.decode('{"seed":4,"land":0.4,"strokes":[]}').style,
        MapStyle.atlas,
      );
    });
  });

  group('scattering', () {
    bool land(Offset at) => at.dx < .8;
    const path = [Offset(.2, .5), Offset(.5, .5)];
    List<MapSprite> of(List<MapMark> marks) =>
        MapScattering.of(marks, isLand: land).sprites;

    test('sweeping twice plants nothing double, and trees stay put', () {
      final once = of([MapMark.scatter(MapScatter.forest, path, .04)]);
      expect(once.length, greaterThan(100));
      final twice = of([
        MapMark.scatter(MapScatter.forest, path, .04),
        MapMark.scatter(MapScatter.forest, path, .04),
      ]);
      expect(twice.length, once.length);
      final longer = of([
        MapMark.scatter(MapScatter.forest, [
          ...path,
          const Offset(.7, .5),
        ], .04),
      ]).map((s) => s.foot).toSet();
      expect(once.every((s) => longer.contains(s.foot)), isTrue);
    });

    test('trees keep to land and off the river, waves to the sea', () {
      const all = [Offset(.1, .5), Offset(.95, .5)];
      final trees = of([
        MapMark.scatter(MapScatter.pines, all, .05),
        MapMark.line(MapLine.river, const [Offset(.4, 0), Offset(.4, 1)], .01),
      ]);
      expect(trees.every((s) => s.foot.dx / StoryTerrain.width < .8), isTrue);
      expect(
        trees.any((s) => (s.foot.dx - .4 * StoryTerrain.width).abs() < 4),
        isFalse,
      );
      final waves = of([MapMark.scatter(MapScatter.waves, all, .05)]);
      expect(waves, isNotEmpty);
      expect(waves.every((s) => s.foot.dx / StoryTerrain.width >= .8), isTrue);
    });

    test('taking away only counts for what was there before', () {
      final forest = MapMark.scatter(MapScatter.forest, path, .04);
      final clear = MapMark.scatter(MapScatter.clear, path, .08);
      expect(of([forest, clear]), isEmpty);
      expect(of([clear, forest]), isNotEmpty);
    });
  });

  test('ground is poured over one land up to the next ground', () {
    const west = [
      Offset(.1, .2),
      Offset(.4, .2),
      Offset(.4, .8),
      Offset(.1, .8),
    ];
    final terrain = StoryTerrain(
      seed: 4,
      land: 0,
      style: MapStyle.modern,
      strokes: [
        const TerrainStroke(land: true, radius: 0, points: west, filled: true),
        TerrainStroke(
          land: true,
          radius: 0,
          points: [for (final p in west) p + const Offset(.5, 0)],
          filled: true,
        ),
      ],
      marks: [
        MapMark.ground(MapGround.desert, const [
          Offset(.05, .5),
          Offset(.45, .5),
        ], .05),
        MapMark.fill(MapGround.forest, const Offset(.25, .28)),
      ],
    );
    final read = StoryTerrain.decode(terrain.encode());
    expect(read.encode(), terrain.encode());
    final coast = MapCoast.trace(read);
    double top(MapGround ground) => [
      for (final line in coast.grounds[ground]!)
        for (var i = 1; i < line.length; i += 2) line[i],
    ].reduce(max);
    double right(MapGround ground) => [
      for (final line in coast.grounds[ground]!)
        for (var i = 0; i < line.length; i += 2) line[i],
    ].reduce(max);
    expect(coast.grounds[MapGround.forest], hasLength(1));
    // Only the part north of the desert, and not the other island.
    expect(top(MapGround.forest), lessThan(.5 * StoryTerrain.height));
    expect(right(MapGround.forest), lessThan(.5 * StoryTerrain.width));
    expect(coast.relief, isNotNull);
  });

  test('pictures are made smaller and nonsense is refused', () {
    final big = img.encodePng(img.Image(width: 900, height: 300));
    final small = img.decodeImage(shrinkStoryPicture((big, 300))!)!;
    expect((small.width, small.height), (300, 100));
    expect(shrinkStoryPicture((Uint8List.fromList([1, 2, 3]), 300)), isNull);
  });

  group('StorymakerRepository', () {
    late StorymakerDatabase db;
    late StorymakerRepository repo;
    late int story;

    setUp(() async {
      StorageGuardService.instance = StorageGuardService();
      db = StorymakerDatabase(NativeDatabase.memory());
      repo = StorymakerRepository(db);
      story = await repo.createStory(
        'Venare',
        plotName: 'Main',
        timelineName: 'World',
      );
    });
    tearDown(() async {
      StorageGuardService.instance.dispose();
      await db.close();
    });

    Future<StoryData> load() async => (await repo.load(story))!;

    test('renaming an entry takes every link to it along', () async {
      final elyran = await repo.createEntry(
        story,
        StoryKind.character,
        'Elyran',
      );
      final scene = await repo.createEntry(story, StoryKind.scene, 'Arrival');
      await repo.updateEntry(
        (await load()).entry(scene)!,
        const StoryEntriesCompanion(body: Value('[[elyran]] walks in.')),
      );
      expect((await load()).mentionsOf(elyran).single.id, scene);

      await repo.renameEntry((await load()).entry(elyran)!, 'Elyran [Moon]');
      final data = await load();
      expect(data.entry(elyran)!.name, 'Elyran  Moon');
      expect(data.entry(scene)!.body, '[[Elyran  Moon]] walks in.');
      expect(data.mentionsOf(elyran).single.id, scene);
    });

    test('names stay unique, because links find entries by name', () async {
      final a = await repo.createEntry(story, StoryKind.city, 'Westmark');
      final b = await repo.createEntry(story, StoryKind.country, 'westmark');
      var data = await load();
      expect(data.entry(b)!.name, 'westmark 2');
      expect(await repo.renameEntry(data.entry(b)!, 'Westmark'), 'Westmark 2');
      data = await load();
      expect(data.named('WESTMARK')!.id, a);
    });

    test(
      'a connection reads the other way round from the other side',
      () async {
        final a = await repo.createEntry(story, StoryKind.character, 'A');
        final b = await repo.createEntry(story, StoryKind.character, 'B');
        await repo.connect(story, a, b, 'mentor');
        await repo.connect(story, b, a, 'student');
        await repo.connect(story, a, b, 'owes money to');
        final data = await load();
        expect(data.links, hasLength(2));
        expect(data.connectionsOf(b).map((c) => c.relation), [
          'student',
          'owes money to',
        ]);
      },
    );

    test('scenes keep their order and outlive their plotline', () async {
      final first = (await load()).groupsOf(StoryGroupKind.plot).single;
      final side = await repo.createGroup(story, StoryGroupKind.plot, 'Side');
      final one = await repo.createEntry(
        story,
        StoryKind.scene,
        'One',
        groupId: side,
      );
      final two = await repo.createEntry(
        story,
        StoryKind.scene,
        'Two',
        groupId: side,
      );
      await repo.arrangeScenes(story, side, [two, one]);
      var data = await load();
      final group = data.groups.firstWhere((g) => g.id == side);
      expect(data.scenesOf(group).map((e) => e.id), [two, one]);

      await repo.deleteGroup(group);
      data = await load();
      expect(data.scenesOf(first).map((e) => e.id), [two, one]);
      await repo.deleteGroup(first);
      expect((await load()).groupsOf(StoryGroupKind.plot), hasLength(1));
    });

    test('events sort by date, years before year 1 first', () async {
      final timeline = (await load()).groupsOf(StoryGroupKind.timeline).single;
      Future<void> event(String name, int? year, [int? month]) async {
        final id = await repo.createEntry(story, StoryKind.event, name);
        await repo.updateEntry(
          (await load()).entry(id)!,
          StoryEntriesCompanion(year: Value(year), month: Value(month)),
        );
      }

      await event('undated', null);
      await event('late', 12, 6);
      await event('early', 12, 2);
      await event('ancient', -4002);
      expect((await load()).eventsOf(timeline).map((e) => e.name), [
        'ancient',
        'early',
        'late',
        'undated',
      ]);
    });

    test('places can hold each other, but never themselves', () async {
      final land = await repo.createEntry(story, StoryKind.country, 'Land');
      final city = await repo.createEntry(
        story,
        StoryKind.city,
        'City',
        placeId: land,
      );
      final data = await load();
      expect(data.locatedIn(land).single.id, city);
      expect(data.wouldLoop(land, city), isTrue);
      expect(data.wouldLoop(land, land), isTrue);
      expect(data.wouldLoop(city, land), isFalse);
    });

    test('deleting takes along what hangs on it, and nothing else', () async {
      final a = await repo.createEntry(story, StoryKind.city, 'A');
      final b = await repo.createEntry(
        story,
        StoryKind.character,
        'B',
        placeId: a,
      );
      await repo.connect(story, a, b, 'owner');
      final map = await repo.createMap(
        story,
        'World',
        terrain: const StoryTerrain(seed: 1),
      );
      await repo.addPin(
        (await load()).maps.single,
        a,
        const Offset(.5, .5),
        outline: const [Offset(0, 0), Offset(1, 0), Offset(1, 1)],
      );
      await repo.setPortrait(
        (await load()).entry(a)!,
        Uint8List.fromList([1, 2]),
      );
      expect(decodeOutline((await load()).pins.single.outline), hasLength(3));

      await repo.deleteEntry((await load()).entry(a)!);
      var data = await load();
      expect(data.entries.single.id, b);
      expect(data.entries.single.placeId, isNull);
      expect(data.links, isEmpty);
      expect(data.pins, isEmpty);
      expect(data.maps.single.id, map);
      expect(await db.select(db.storyImages).get(), isEmpty);

      await repo.deleteStory(story);
      expect(await repo.load(story), isNull);
      expect(await db.select(db.storyEntries).get(), isEmpty);
    });

    test('a story survives a sync to another device', () async {
      final a = await repo.createEntry(story, StoryKind.country, 'A');
      final b = await repo.createEntry(
        story,
        StoryKind.character,
        'B',
        placeId: a,
      );
      // The country lies in a place that has a higher id than itself.
      final c = await repo.createEntry(story, StoryKind.place, 'C');
      await repo.updateEntry(
        (await load()).entry(a)!,
        StoryEntriesCompanion(placeId: Value(c)),
      );
      await repo.connect(story, a, b, 'ruler');
      await repo.setPortrait(
        (await load()).entry(b)!,
        Uint8List.fromList([9, 8, 7]),
      );

      DriftSyncCollection sync(StorymakerDatabase db) => DriftSyncCollection(
        id: 'storymaker',
        label: 'Stories',
        icon: Icons.history_edu_rounded,
        db: db,
      );
      final other = StorymakerDatabase(NativeDatabase.memory());
      addTearDown(other.close);
      final snapshot = await sync(db).export();
      await sync(other).import(snapshot);
      // Twice, because the second time there is something to replace.
      await sync(other).import(snapshot);
      final there = StorymakerRepository(other);
      final data = (await there.load(story))!;
      expect(data.entries, hasLength(3));
      expect(data.entry(a)!.placeId, c);
      expect(data.connectionsOf(b).single.relation, 'subject');
      expect(await there.watchImage(data.entry(b)!.imageId!).first, [9, 8, 7]);
    });

    test('books, chapters, daily words, renaming links and sync work', () async {
      final elyran = await repo.createEntry(
        story,
        StoryKind.character,
        'Elyran',
      );
      final bookId = await repo.createBook(
        story,
        'In the Shadows of History',
        firstChapterTitle: 'Chapter 1',
      );
      var data = await load();
      final book = data.book(bookId)!;
      expect(data.chaptersOf(bookId), hasLength(1));

      final ch1 = data.chaptersOf(bookId).single;
      final today = DateTime(2026, 5, 10);
      await repo.updateChapter(
        book,
        ch1,
        StoryChaptersCompanion(
          body: const Value('[[Elyran]] looked over the eastern wall.'),
          notes: const Value('Introduce [[Elyran]] early.'),
          povEntryId: Value(elyran),
          wordGoal: const Value(2000),
        ),
        now: today,
      );
      data = await load();
      expect(data.bookWordCount(bookId), 6);
      expect(BookDailyWords.forDay(data.book(bookId)!.dailyWords, today), 6);

      // Renaming an entry renames links inside chapter bodies and notes.
      await repo.renameEntry(data.entry(elyran)!, 'Elyran Moonshadow');
      data = await load();
      final updatedCh1 = data.chaptersOf(bookId).single;
      expect(
        updatedCh1.body,
        '[[Elyran Moonshadow]] looked over the eastern wall.',
      );
      expect(updatedCh1.notes, 'Introduce [[Elyran Moonshadow]] early.');

      // Parts and chapter reordering.
      final partId = await repo.createChapter(
        data.book(bookId)!,
        'Part I',
        isPart: true,
      );
      final ch2Id = await repo.createChapter(data.book(bookId)!, 'Chapter 2');
      await repo.reorderChapters(data.book(bookId)!, [partId, ch1.id, ch2Id]);
      data = await load();
      expect(data.chaptersOf(bookId).map((c) => c.id), [partId, ch1.id, ch2Id]);
      expect(data.bookChapterCount(bookId), 2);

      // Sync preserves books and chapters.
      DriftSyncCollection sync(StorymakerDatabase db) => DriftSyncCollection(
        id: 'storymaker',
        label: 'Stories',
        icon: Icons.history_edu_rounded,
        db: db,
      );
      final other = StorymakerDatabase(NativeDatabase.memory());
      addTearDown(other.close);
      final snapshot = await sync(db).export();
      await sync(other).import(snapshot);
      final synced = (await StorymakerRepository(other).load(story))!;
      expect(synced.books, hasLength(1));
      expect(synced.chaptersOf(bookId), hasLength(3));
      expect(synced.chaptersOf(bookId)[1].povEntryId, elyran);

      // Deleting the book removes its chapters but keeps story entries.
      await repo.deleteBook(data.book(bookId)!);
      data = await load();
      expect(data.books, isEmpty);
      expect(data.chapters, isEmpty);
      expect(data.entry(elyran), isNotNull);
    });
  });

  group('BookCompiler', () {
    final now = DateTime(2026, 5, 10);
    final book = StoryBook(
      id: 1,
      storyId: 1,
      title: 'In the Shadows of History',
      subtitle: 'Book One of Venare',
      wordGoal: 50000,
      font: BookFont.serif.name,
      dailyWords: '{}',
      createdAt: now,
      updatedAt: now,
    );
    final chapters = [
      StoryChapter(
        id: 1,
        bookId: 1,
        isPart: true,
        title: 'Part I: The Wall',
        body: '',
        notes: '',
        status: ChapterStatus.draft.name,
        position: 0,
        createdAt: now,
        updatedAt: now,
      ),
      StoryChapter(
        id: 2,
        bookId: 1,
        isPart: false,
        title: 'Chapter 1',
        body:
            '## Morning\n[[Elyran Moonshadow|Elyran]] walked toward **[[Westmark]]**.\n\n'
            '> History remembers the loud.',
        notes: '',
        status: ChapterStatus.draft.name,
        position: 1,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    test('compiles markdown and plain text with links resolved', () {
      final md = BookCompiler.toMarkdown(book, chapters);
      expect(md, contains('# In the Shadows of History'));
      expect(md, contains('## Part I: The Wall'));
      expect(md, contains('### Chapter 1'));
      expect(md, contains('Elyran walked toward **Westmark**.'));
      expect(md, isNot(contains('[[')));

      final txt = BookCompiler.toPlainText(book, chapters);
      expect(txt, contains('IN THE SHADOWS OF HISTORY'));
      expect(txt, contains('Elyran walked toward Westmark.'));
      expect(txt, isNot(contains('**')));
    });

    test('compiles valid docx archive and pdf bytes', () {
      final docx = BookCompiler.compile(
        book: book,
        chapters: chapters,
        format: BookExportFormat.docx,
        font: BookFont.mono,
      );
      final archive = ZipDecoder().decodeBytes(docx);
      final docFile = archive.findFile('word/document.xml');
      expect(docFile, isNotNull);
      final docXml = String.fromCharCodes(docFile!.content as List<int>);
      expect(docXml, contains('In the Shadows of History'));
      expect(docXml, contains('Part I: The Wall'));
      expect(docXml, contains('Elyran'));
      expect(docXml, contains('Westmark'));
      expect(docXml, contains('Courier New'));
      expect(docXml, isNot(contains('[[')));

      final pdf = BookCompiler.compile(
        book: book,
        chapters: chapters,
        format: BookExportFormat.pdf,
        font: BookFont.serif,
      );
      expect(pdf.length, greaterThan(500));
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    });
  });
}
