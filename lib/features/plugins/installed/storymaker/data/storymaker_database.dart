import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'storymaker_database.g.dart';

@DataClassName('Story')
class Stories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get summary => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

/// Portraits and imported maps. They have a table of their own so typing in
/// an entry never has to read them back.
@DataClassName('StoryImage')
class StoryImages extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get storyId =>
      integer().references(Stories, #id, onDelete: KeyAction.cascade)();
  BlobColumn get bytes => blob()();
}

/// A plotline on the storyline board or a timeline; `kind` says which.
@DataClassName('StoryGroup')
class StoryGroups extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get storyId =>
      integer().references(Stories, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => text()();
  TextColumn get name => text()();
  IntColumn get position => integer().withDefault(const Constant(0))();

  /// Era names and month names of a timeline, as JSON.
  TextColumn get calendar => text().withDefault(const Constant('{}'))();
}

/// Everything the story is about: characters, countries, cities, events,
/// tech, scenes and so on. They share one table because they share one
/// editor, and because any of them can be linked to any other.
@DataClassName('StoryEntry')
class StoryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get storyId =>
      integer().references(Stories, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => text()();
  TextColumn get name => text()();
  TextColumn get tagline => text().withDefault(const Constant(''))();
  TextColumn get body => text().withDefault(const Constant(''))();

  /// Other names, one per line.
  TextColumn get aliases => text().withDefault(const Constant(''))();
  TextColumn get tags => text().withDefault(const Constant(''))();

  /// JSON lists of `StoryField` and `StoryStat`.
  TextColumn get fields => text().withDefault(const Constant('[]'))();
  TextColumn get stats => text().withDefault(const Constant('[]'))();

  IntColumn get imageId => integer()
      .nullable()
      .references(StoryImages, #id, onDelete: KeyAction.setNull)();

  /// Where it is: a character's home, a city's country, an event's stage.
  IntColumn get placeId => integer()
      .nullable()
      .references(StoryEntries, #id, onDelete: KeyAction.setNull)();

  /// The plotline of a scene or the timeline of an event.
  IntColumn get groupId => integer()
      .nullable()
      .references(StoryGroups, #id, onDelete: KeyAction.setNull)();
  IntColumn get position => integer().withDefault(const Constant(0))();

  /// How far a scene is: 0 idea, 1 draft, 2 done.
  IntColumn get progress => integer().withDefault(const Constant(0))();

  /// Years before the first one are negative; there is no year 0.
  IntColumn get year => integer().nullable()();
  IntColumn get month => integer().nullable()();
  IntColumn get day => integer().nullable()();
  IntColumn get endYear => integer().nullable()();

  /// Where the user dragged it on the connections canvas.
  RealColumn get graphX => real().nullable()();
  RealColumn get graphY => real().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

/// `from` is `relation` of `to`. The relation is the name of a
/// `StoryRelation` or the user's own words.
@DataClassName('StoryLink')
class StoryLinks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get storyId =>
      integer().references(Stories, #id, onDelete: KeyAction.cascade)();
  IntColumn get fromId =>
      integer().references(StoryEntries, #id, onDelete: KeyAction.cascade)();
  IntColumn get toId =>
      integer().references(StoryEntries, #id, onDelete: KeyAction.cascade)();
  TextColumn get relation => text()();
}

/// A map is either an imported picture or land luma draws from `terrain`.
@DataClassName('StoryMap')
class StoryMaps extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get storyId =>
      integer().references(Stories, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  IntColumn get imageId => integer()
      .nullable()
      .references(StoryImages, #id, onDelete: KeyAction.setNull)();
  TextColumn get terrain => text().withDefault(const Constant('{}'))();
}

/// Something on a map: a marker, or an area when `outline` has points.
/// Positions run from 0 to 1 over the width and height of the map.
@DataClassName('StoryPin')
class StoryPins extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get mapId =>
      integer().references(StoryMaps, #id, onDelete: KeyAction.cascade)();
  IntColumn get entryId =>
      integer().references(StoryEntries, #id, onDelete: KeyAction.cascade)();
  RealColumn get x => real()();
  RealColumn get y => real()();
  TextColumn get outline => text().withDefault(const Constant('[]'))();
}

@DriftDatabase(
  tables: [
    Stories,
    StoryImages,
    StoryGroups,
    StoryEntries,
    StoryLinks,
    StoryMaps,
    StoryPins,
  ],
)
class StorymakerDatabase extends _$StorymakerDatabase {
  StorymakerDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'luma_storymaker',
              native: DriftNativeOptions(
                databaseDirectory: getApplicationSupportDirectory,
              ),
            ),
      );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
