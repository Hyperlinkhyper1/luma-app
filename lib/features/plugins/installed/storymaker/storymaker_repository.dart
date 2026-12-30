import 'dart:ui' show Offset;

import 'package:drift/drift.dart';

import '../../../../storage/storage_guard.dart';
import 'data/storymaker_database.dart';
import 'model/book_model.dart';
import 'model/story_data.dart';
import 'model/story_kind.dart';
import 'model/story_terrain.dart';
import 'model/story_text.dart';

/// A story on the shelf, with how much is in it.
class StorySummary {
  const StorySummary(this.story, this.counts);
  final Story story;
  final Map<StoryKind, int> counts;

  int get total => counts.values.fold(0, (a, b) => a + b);
}

class StorymakerRepository {
  StorymakerRepository(this._db);

  final StorymakerDatabase _db;

  Stream<List<StorySummary>> watchStories() => _db
      .customSelect('SELECT 1', readsFrom: {_db.stories, _db.storyEntries})
      .watch()
      .asyncMap((_) => stories());

  Future<List<StorySummary>> stories() async {
    final rows = await (_db.select(
      _db.stories,
    )..orderBy([(s) => OrderingTerm.desc(s.updatedAt)])).get();
    final e = _db.storyEntries;
    final count = e.id.count();
    final counted =
        await (_db.selectOnly(e)
              ..addColumns([e.storyId, e.kind, count])
              ..groupBy([e.storyId, e.kind]))
            .get();
    final counts = <int, Map<StoryKind, int>>{};
    for (final row in counted) {
      final kind = StoryKind.parse(row.read(e.kind)!);
      final own = counts.putIfAbsent(row.read(e.storyId)!, () => {});
      own[kind] = (own[kind] ?? 0) + row.read(count)!;
    }
    return [for (final s in rows) StorySummary(s, counts[s.id] ?? const {})];
  }

  /// The whole story, again after every change to it. Pictures are not in
  /// it; see [watchImage].
  Stream<StoryData?> watchStory(int id) => _db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          _db.stories,
          _db.storyGroups,
          _db.storyEntries,
          _db.storyLinks,
          _db.storyMaps,
          _db.storyPins,
          _db.storyBooks,
          _db.storyChapters,
        },
      )
      .watch()
      .asyncMap((_) => load(id));

  Future<StoryData?> load(int id) => _db.transaction(() async {
    final story = await (_db.select(
      _db.stories,
    )..where((s) => s.id.equals(id))).getSingleOrNull();
    if (story == null) return null;
    final maps =
        await (_db.select(_db.storyMaps)
              ..where((m) => m.storyId.equals(id))
              ..orderBy([(m) => OrderingTerm.asc(m.id)]))
            .get();
    final books =
        await (_db.select(_db.storyBooks)
              ..where((b) => b.storyId.equals(id))
              ..orderBy([(b) => OrderingTerm.asc(b.id)]))
            .get();
    return StoryData(
      story: story,
      entries:
          await (_db.select(_db.storyEntries)
                ..where((e) => e.storyId.equals(id))
                ..orderBy([(e) => OrderingTerm.asc(e.id)]))
              .get(),
      links: await (_db.select(
        _db.storyLinks,
      )..where((l) => l.storyId.equals(id))).get(),
      groups:
          await (_db.select(_db.storyGroups)
                ..where((g) => g.storyId.equals(id))
                ..orderBy([
                  (g) => OrderingTerm.asc(g.position),
                  (g) => OrderingTerm.asc(g.id),
                ]))
              .get(),
      maps: maps,
      pins: await (_db.select(
        _db.storyPins,
      )..where((p) => p.mapId.isIn([for (final m in maps) m.id]))).get(),
      books: books,
      chapters: books.isEmpty
          ? const []
          : await (_db.select(_db.storyChapters)
                  ..where((c) => c.bookId.isIn([for (final b in books) b.id]))
                  ..orderBy([
                    (c) => OrderingTerm.asc(c.position),
                    (c) => OrderingTerm.asc(c.id),
                  ]))
                .get(),
    );
  });

  // ─── Stories ─────────────────────────────────────────────────────────────

  /// A story starts with one plotline and one timeline, so there is always
  /// somewhere to put a scene or an event.
  Future<int> createStory(
    String title, {
    required String plotName,
    required String timelineName,
  }) async {
    final id = await _db.transaction(() async {
      final id = await _db
          .into(_db.stories)
          .insert(StoriesCompanion.insert(title: title));
      await _insertGroup(id, StoryGroupKind.plot, plotName, 0);
      await _insertGroup(id, StoryGroupKind.timeline, timelineName, 0);
      return id;
    });
    StorageGuard.instance.scheduleRefresh();
    return id;
  }

  Future<void> updateStory(int id, {String? title, String? summary}) =>
      (_db.update(_db.stories)..where((s) => s.id.equals(id))).write(
        StoriesCompanion(
          title: Value.absentIfNull(title),
          summary: Value.absentIfNull(summary),
          updatedAt: Value(DateTime.now()),
        ),
      );

  Future<void> deleteStory(int id) async {
    await (_db.delete(_db.stories)..where((s) => s.id.equals(id))).go();
    StorageGuard.instance.scheduleRefresh();
  }

  Future<void> _touch(int storyId) =>
      (_db.update(_db.stories)..where((s) => s.id.equals(storyId))).write(
        StoriesCompanion(updatedAt: Value(DateTime.now())),
      );

  // ─── Entries ─────────────────────────────────────────────────────────────

  /// Adds an entry with the details its kind starts with. The name is made
  /// unique, because links find an entry by its name.
  Future<int> createEntry(
    int storyId,
    StoryKind kind,
    String name, {
    int? groupId,
    int? placeId,
  }) async {
    final id = await _db.transaction(() async {
      final position = _db.storyEntries.position.max();
      final last =
          await (_db.selectOnly(_db.storyEntries)
                ..addColumns([position])
                ..where(_db.storyEntries.storyId.equals(storyId)))
              .getSingle();
      final id = await _db
          .into(_db.storyEntries)
          .insert(
            StoryEntriesCompanion.insert(
              storyId: storyId,
              kind: kind.name,
              name: await _freeName(storyId, StoryText.cleanName(name)),
              fields: Value(
                StoryField.encode([
                  for (final term in kind.fields) StoryField(term.key, ''),
                ]),
              ),
              groupId: Value(groupId),
              placeId: Value(placeId),
              position: Value((last.read(position) ?? -1) + 1),
            ),
          );
      await _touch(storyId);
      return id;
    });
    StorageGuard.instance.scheduleRefresh();
    return id;
  }

  Future<String> _freeName(int storyId, String name, {int? except}) async {
    final taken = {
      for (final e in await (_db.select(
        _db.storyEntries,
      )..where((e) => e.storyId.equals(storyId))).get())
        if (e.id != except) e.name.toLowerCase(),
    };
    var free = name;
    for (var n = 2; taken.contains(free.toLowerCase()); n++) {
      free = '$name $n';
    }
    return free;
  }

  Future<void> updateEntry(
    StoryEntry entry,
    StoryEntriesCompanion changes,
  ) async {
    await _db.transaction(() async {
      await (_db.update(_db.storyEntries)..where((e) => e.id.equals(entry.id)))
          .write(changes.copyWith(updatedAt: Value(DateTime.now())));
      await _touch(entry.storyId);
    });
  }

  /// Renames an entry and every link to it, and returns the name it got.
  Future<String> renameEntry(StoryEntry entry, String name) async {
    final clean = StoryText.cleanName(name);
    if (clean.isEmpty) return entry.name;
    return _db.transaction(() async {
      final rows = await (_db.select(
        _db.storyEntries,
      )..where((e) => e.storyId.equals(entry.storyId))).get();
      final current = rows.where((e) => e.id == entry.id).firstOrNull;
      if (current == null || current.name == clean) return clean;
      final free = await _freeName(entry.storyId, clean, except: entry.id);
      for (final row in rows) {
        String fix(String text) =>
            StoryText.renameLinks(text, current.name, free);
        final fields = StoryField.encode([
          for (final f in row.fieldList) StoryField(f.name, fix(f.value)),
        ]);
        final changed =
            fix(row.body) != row.body ||
            fix(row.tagline) != row.tagline ||
            row.fieldList.any((f) => fix(f.value) != f.value);
        if (!changed && row.id != entry.id) continue;
        await (_db.update(
          _db.storyEntries,
        )..where((e) => e.id.equals(row.id))).write(
          StoryEntriesCompanion(
            name: row.id == entry.id ? Value(free) : const Value.absent(),
            body: Value(fix(row.body)),
            tagline: Value(fix(row.tagline)),
            fields: Value(fields),
            updatedAt: Value(DateTime.now()),
          ),
        );
      }
      final books = await (_db.select(
        _db.storyBooks,
      )..where((b) => b.storyId.equals(entry.storyId))).get();
      if (books.isNotEmpty) {
        final chapters = await (_db.select(
          _db.storyChapters,
        )..where((c) => c.bookId.isIn([for (final b in books) b.id]))).get();
        for (final ch in chapters) {
          final body = StoryText.renameLinks(ch.body, current.name, free);
          final notes = StoryText.renameLinks(ch.notes, current.name, free);
          if (body == ch.body && notes == ch.notes) continue;
          await (_db.update(
            _db.storyChapters,
          )..where((c) => c.id.equals(ch.id))).write(
            StoryChaptersCompanion(
              body: Value(body),
              notes: Value(notes),
              updatedAt: Value(DateTime.now()),
            ),
          );
        }
      }
      await _touch(entry.storyId);
      return free;
    });
  }

  Future<void> deleteEntry(StoryEntry entry) async {
    await _db.transaction(() async {
      await (_db.delete(
        _db.storyEntries,
      )..where((e) => e.id.equals(entry.id))).go();
      await _dropImage(entry.imageId);
      await _touch(entry.storyId);
    });
    StorageGuard.instance.scheduleRefresh();
  }

  /// Puts [ids] in this order in [groupId].
  Future<void> arrangeScenes(int storyId, int groupId, List<int> ids) =>
      _db.transaction(() async {
        for (final (position, id) in ids.indexed) {
          await (_db.update(
            _db.storyEntries,
          )..where((e) => e.id.equals(id))).write(
            StoryEntriesCompanion(
              groupId: Value(groupId),
              position: Value(position),
            ),
          );
        }
        await _touch(storyId);
      });

  Future<void> placeOnGraph(int entryId, Offset? at) =>
      (_db.update(_db.storyEntries)..where((e) => e.id.equals(entryId))).write(
        StoryEntriesCompanion(graphX: Value(at?.dx), graphY: Value(at?.dy)),
      );

  Future<void> resetGraph(int storyId) =>
      (_db.update(
        _db.storyEntries,
      )..where((e) => e.storyId.equals(storyId))).write(
        const StoryEntriesCompanion(graphX: Value(null), graphY: Value(null)),
      );

  // ─── Connections ─────────────────────────────────────────────────────────

  /// Connects two entries. Saying the same thing twice, or from the other
  /// side, changes nothing.
  Future<void> connect(
    int storyId,
    int fromId,
    int toId,
    String relation,
  ) async {
    final word = relation.trim();
    if (fromId == toId || word.isEmpty) return;
    final inverse = StoryRelation.parse(word)?.inverse.name ?? word;
    await _db.transaction(() async {
      final links = await (_db.select(
        _db.storyLinks,
      )..where((l) => l.storyId.equals(storyId))).get();
      final known = links.any(
        (l) =>
            (l.fromId == fromId && l.toId == toId && l.relation == word) ||
            (l.fromId == toId && l.toId == fromId && l.relation == inverse),
      );
      if (known) return;
      await _db
          .into(_db.storyLinks)
          .insert(
            StoryLinksCompanion.insert(
              storyId: storyId,
              fromId: fromId,
              toId: toId,
              relation: word,
            ),
          );
      await _touch(storyId);
    });
  }

  Future<void> disconnect(StoryLink link) async {
    await (_db.delete(_db.storyLinks)..where((l) => l.id.equals(link.id))).go();
    await _touch(link.storyId);
  }

  // ─── Plotlines and timelines ─────────────────────────────────────────────

  Future<int> _insertGroup(
    int storyId,
    StoryGroupKind kind,
    String name,
    int position,
  ) => _db
      .into(_db.storyGroups)
      .insert(
        StoryGroupsCompanion.insert(
          storyId: storyId,
          kind: kind.name,
          name: name,
          position: Value(position),
        ),
      );

  Future<int> createGroup(int storyId, StoryGroupKind kind, String name) async {
    final groups =
        await (_db.select(_db.storyGroups)..where(
              (g) => g.storyId.equals(storyId) & g.kind.equals(kind.name),
            ))
            .get();
    final last = groups.fold(-1, (n, g) => g.position > n ? g.position : n);
    final id = await _insertGroup(storyId, kind, name, last + 1);
    await _touch(storyId);
    return id;
  }

  Future<void> updateGroup(
    StoryGroup group, {
    String? name,
    StoryCalendar? calendar,
  }) async {
    await (_db.update(
      _db.storyGroups,
    )..where((g) => g.id.equals(group.id))).write(
      StoryGroupsCompanion(
        name: Value.absentIfNull(name),
        calendar: Value.absentIfNull(calendar?.encode()),
      ),
    );
    await _touch(group.storyId);
  }

  /// Removes a plotline or timeline. What was in it moves to the first one
  /// that is left, and the last one can't be removed.
  Future<void> deleteGroup(StoryGroup group) => _db.transaction(() async {
    final others =
        await (_db.select(_db.storyGroups)..where(
              (g) =>
                  g.storyId.equals(group.storyId) &
                  g.kind.equals(group.kind) &
                  g.id.equals(group.id).not(),
            ))
            .get();
    if (others.isEmpty) return;
    await (_db.delete(
      _db.storyGroups,
    )..where((g) => g.id.equals(group.id))).go();
    await _touch(group.storyId);
  });

  // ─── Maps ────────────────────────────────────────────────────────────────

  Future<int> createMap(
    int storyId,
    String name, {
    StoryTerrain? terrain,
    Uint8List? picture,
  }) async {
    final id = await _db.transaction(() async {
      final imageId = picture == null
          ? null
          : await _insertImage(storyId, picture);
      final id = await _db
          .into(_db.storyMaps)
          .insert(
            StoryMapsCompanion.insert(
              storyId: storyId,
              name: name,
              imageId: Value(imageId),
              terrain: Value.absentIfNull(terrain?.encode()),
            ),
          );
      await _touch(storyId);
      return id;
    });
    StorageGuard.instance.scheduleRefresh();
    return id;
  }

  Future<void> updateMap(
    StoryMap map, {
    String? name,
    StoryTerrain? terrain,
  }) async {
    await (_db.update(_db.storyMaps)..where((m) => m.id.equals(map.id))).write(
      StoryMapsCompanion(
        name: Value.absentIfNull(name),
        terrain: Value.absentIfNull(terrain?.encode()),
      ),
    );
    await _touch(map.storyId);
  }

  Future<void> deleteMap(StoryMap map) async {
    await _db.transaction(() async {
      await (_db.delete(_db.storyMaps)..where((m) => m.id.equals(map.id))).go();
      await _dropImage(map.imageId);
      await _touch(map.storyId);
    });
    StorageGuard.instance.scheduleRefresh();
  }

  Future<void> addPin(
    StoryMap map,
    int entryId,
    Offset at, {
    List<Offset> outline = const [],
  }) async {
    await _db
        .into(_db.storyPins)
        .insert(
          StoryPinsCompanion.insert(
            mapId: map.id,
            entryId: entryId,
            x: at.dx,
            y: at.dy,
            outline: Value(encodeOutline(outline)),
          ),
        );
    await _touch(map.storyId);
  }

  Future<void> movePin(StoryPin pin, Offset at) =>
      (_db.update(_db.storyPins)..where((p) => p.id.equals(pin.id))).write(
        StoryPinsCompanion(x: Value(at.dx), y: Value(at.dy)),
      );

  Future<void> deletePin(StoryPin pin) =>
      (_db.delete(_db.storyPins)..where((p) => p.id.equals(pin.id))).go();

  // ─── Pictures ────────────────────────────────────────────────────────────

  /// The bytes of a picture. Watched, because a sync can put another picture
  /// under the same id.
  Stream<Uint8List?> watchImage(int id) =>
      (_db.select(_db.storyImages)..where((i) => i.id.equals(id)))
          .watchSingleOrNull()
          .map((row) => row?.bytes);

  Future<void> setPortrait(StoryEntry entry, Uint8List? bytes) async {
    await _db.transaction(() async {
      final id = bytes == null
          ? null
          : await _insertImage(entry.storyId, bytes);
      await updateEntry(entry, StoryEntriesCompanion(imageId: Value(id)));
      await _dropImage(entry.imageId);
    });
    StorageGuard.instance.scheduleRefresh();
  }

  Future<int> _insertImage(int storyId, Uint8List bytes) => _db
      .into(_db.storyImages)
      .insert(StoryImagesCompanion.insert(storyId: storyId, bytes: bytes));

  Future<void> _dropImage(int? id) async {
    if (id == null) return;
    await (_db.delete(_db.storyImages)..where((i) => i.id.equals(id))).go();
  }

  // ─── Books & chapters ────────────────────────────────────────────────────

  /// Creates a book with one initial chapter so writing can begin right away.
  Future<int> createBook(
    int storyId,
    String title, {
    required String firstChapterTitle,
  }) async {
    final id = await _db.transaction(() async {
      final id = await _db
          .into(_db.storyBooks)
          .insert(StoryBooksCompanion.insert(storyId: storyId, title: title));
      await _db
          .into(_db.storyChapters)
          .insert(
            StoryChaptersCompanion.insert(
              bookId: id,
              title: firstChapterTitle,
              position: const Value(0),
            ),
          );
      await _touch(storyId);
      return id;
    });
    StorageGuard.instance.scheduleRefresh();
    return id;
  }

  Future<void> updateBook(
    StoryBook book,
    StoryBooksCompanion changes,
  ) async {
    await _db.transaction(() async {
      await (_db.update(_db.storyBooks)..where((b) => b.id.equals(book.id)))
          .write(changes.copyWith(updatedAt: Value(DateTime.now())));
      await _touch(book.storyId);
    });
  }

  Future<void> deleteBook(StoryBook book) async {
    await _db.transaction(() async {
      await (_db.delete(_db.storyBooks)..where((b) => b.id.equals(book.id)))
          .go();
      await _touch(book.storyId);
    });
    StorageGuard.instance.scheduleRefresh();
  }

  Future<int> createChapter(
    StoryBook book,
    String title, {
    bool isPart = false,
  }) async {
    final id = await _db.transaction(() async {
      final position = _db.storyChapters.position.max();
      final last =
          await (_db.selectOnly(_db.storyChapters)
                ..addColumns([position])
                ..where(_db.storyChapters.bookId.equals(book.id)))
              .getSingle();
      final id = await _db
          .into(_db.storyChapters)
          .insert(
            StoryChaptersCompanion.insert(
              bookId: book.id,
              isPart: Value(isPart),
              title: title,
              position: Value((last.read(position) ?? -1) + 1),
            ),
          );
      await _touch(book.storyId);
      return id;
    });
    StorageGuard.instance.scheduleRefresh();
    return id;
  }

  Future<void> updateChapter(
    StoryBook book,
    StoryChapter chapter,
    StoryChaptersCompanion changes, {
    DateTime? now,
  }) async {
    await _db.transaction(() async {
      final time = now ?? DateTime.now();
      if (changes.body.present && !chapter.isPart) {
        final current = await (_db.select(
          _db.storyChapters,
        )..where((c) => c.id.equals(chapter.id))).getSingleOrNull();
        final oldWords = StoryText.wordCount(current?.body ?? chapter.body);
        final newWords = StoryText.wordCount(changes.body.value);
        final delta = newWords - oldWords;
        if (delta != 0) {
          final freshBook = await (_db.select(
            _db.storyBooks,
          )..where((b) => b.id.equals(book.id))).getSingleOrNull();
          if (freshBook != null) {
            final updatedDaily = BookDailyWords.add(
              freshBook.dailyWords,
              time,
              delta,
            );
            await (_db.update(
              _db.storyBooks,
            )..where((b) => b.id.equals(book.id))).write(
              StoryBooksCompanion(
                dailyWords: Value(updatedDaily),
                updatedAt: Value(time),
              ),
            );
          }
        }
      }
      await (_db.update(
        _db.storyChapters,
      )..where((c) => c.id.equals(chapter.id))).write(
        changes.copyWith(updatedAt: Value(time)),
      );
      await _touch(book.storyId);
    });
  }

  Future<void> deleteChapter(StoryBook book, StoryChapter chapter) async {
    await _db.transaction(() async {
      await (_db.delete(
        _db.storyChapters,
      )..where((c) => c.id.equals(chapter.id))).go();
      await _touch(book.storyId);
    });
    StorageGuard.instance.scheduleRefresh();
  }

  Future<void> reorderChapters(StoryBook book, List<int> ids) =>
      _db.transaction(() async {
        for (final (position, id) in ids.indexed) {
          await (_db.update(
            _db.storyChapters,
          )..where((c) => c.id.equals(id))).write(
            StoryChaptersCompanion(position: Value(position)),
          );
        }
        await _touch(book.storyId);
      });
}
