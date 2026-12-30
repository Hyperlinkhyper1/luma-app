import '../data/storymaker_database.dart';
import 'story_kind.dart';
import 'story_text.dart';

extension StoryEntryX on StoryEntry {
  StoryKind get type => StoryKind.parse(kind);
  List<StoryField> get fieldList => StoryField.decode(fields);
  List<StoryStat> get statList => StoryStat.decode(stats);
  List<String> get aliasList => _lines(aliases);
  List<String> get tagList => _lines(tags);

  static List<String> _lines(String text) => [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];

  /// Oldest first, and within a year the ones without a month first.
  int compareDate(StoryEntry other) {
    for (final (a, b) in [
      (year ?? 1 << 40, other.year ?? 1 << 40),
      (month ?? 0, other.month ?? 0),
      (day ?? 0, other.day ?? 0),
      (position, other.position),
    ]) {
      if (a != b) return a.compareTo(b);
    }
    return id.compareTo(other.id);
  }
}

/// A connection as seen from one of its two ends.
class StoryConnection {
  const StoryConnection(this.link, this.other, this.relation);

  final StoryLink link;
  final StoryEntry other;

  /// What the entry it is read from is to [other].
  final String relation;
}

/// Everything in one story, read at one moment.
class StoryData {
  StoryData({
    required this.story,
    required this.entries,
    required this.links,
    required this.groups,
    required this.maps,
    required this.pins,
    this.books = const [],
    this.chapters = const [],
  }) : _byId = {for (final e in entries) e.id: e},
       _bookById = {for (final b in books) b.id: b} {
    for (final entry in entries) {
      for (final alias in entry.aliasList) {
        _byName.putIfAbsent(alias.toLowerCase(), () => entry);
      }
    }
    // A name wins from someone else's alias.
    for (final entry in entries.reversed) {
      _byName[entry.name.toLowerCase()] = entry;
    }
  }

  final Story story;
  final List<StoryEntry> entries;
  final List<StoryLink> links;
  final List<StoryGroup> groups;
  final List<StoryMap> maps;
  final List<StoryPin> pins;
  final List<StoryBook> books;
  final List<StoryChapter> chapters;

  final Map<int, StoryEntry> _byId;
  final Map<int, StoryBook> _bookById;
  final Map<String, StoryEntry> _byName = {};

  late final Map<int, Set<int>> _mentions = {
    for (final entry in entries)
      entry.id: {
        for (final name in StoryText.linksIn(
          [
            entry.tagline,
            entry.body,
            for (final f in entry.fieldList) f.value,
          ].join('\n'),
        ))
          ?_byName[name]?.id,
      }..remove(entry.id),
  };

  late final int wordCount =
      entries.fold(0, (sum, e) => sum + StoryText.wordCount(e.body)) +
      chapters.fold(0, (sum, c) => sum + StoryText.wordCount(c.body));

  StoryEntry? entry(int? id) => _byId[id];

  StoryBook? book(int? id) => _bookById[id];

  List<StoryChapter> chaptersOf(int bookId) => [
    for (final c in chapters)
      if (c.bookId == bookId) c,
  ]..sort((a, b) {
    final order = a.position.compareTo(b.position);
    return order != 0 ? order : a.id.compareTo(b.id);
  });

  int bookWordCount(int bookId) => chaptersOf(
    bookId,
  ).fold(0, (sum, c) => sum + (c.isPart ? 0 : StoryText.wordCount(c.body)));

  int bookChapterCount(int bookId) =>
      chaptersOf(bookId).where((c) => !c.isPart).length;

  /// The entry called [name], by its name or one of its aliases.
  StoryEntry? named(String name) => _byName[name.trim().toLowerCase()];

  List<StoryEntry> ofKind(StoryKind kind) => [
    for (final e in entries)
      if (e.type == kind) e,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  List<StoryGroup> groupsOf(StoryGroupKind kind) => [
    for (final g in groups)
      if (g.kind == kind.name) g,
  ];

  /// Scenes of a plotline in order. Those without one belong to the first.
  List<StoryEntry> scenesOf(StoryGroup plot) =>
      _inGroup(plot, StoryKind.scene, StoryGroupKind.plot)..sort((a, b) {
        final order = a.position.compareTo(b.position);
        return order != 0 ? order : a.id.compareTo(b.id);
      });

  List<StoryEntry> eventsOf(StoryGroup timeline) =>
      _inGroup(timeline, StoryKind.event, StoryGroupKind.timeline)
        ..sort((a, b) => a.compareDate(b));

  List<StoryEntry> _inGroup(
    StoryGroup group,
    StoryKind kind,
    StoryGroupKind groupKind,
  ) {
    final groups = groupsOf(groupKind);
    final known = {for (final g in groups) g.id};
    final first = groups.firstOrNull?.id == group.id;
    return [
      for (final e in entries)
        if (e.type == kind &&
            (e.groupId == group.id || (first && !known.contains(e.groupId))))
          e,
    ];
  }

  StoryCalendar calendarOf(StoryEntry event) {
    final timelines = groupsOf(StoryGroupKind.timeline);
    final own = timelines.where((g) => g.id == event.groupId).firstOrNull;
    return StoryCalendar.decode(
      (own ?? timelines.firstOrNull)?.calendar ?? '{}',
    );
  }

  List<StoryConnection> connectionsOf(int id) => [
    for (final link in links)
      if (link.fromId == id && _byId[link.toId] != null)
        StoryConnection(link, _byId[link.toId]!, link.relation)
      else if (link.toId == id && _byId[link.fromId] != null)
        StoryConnection(
          link,
          _byId[link.fromId]!,
          StoryRelation.parse(link.relation)?.inverse.name ?? link.relation,
        ),
  ];

  /// Entries whose text links to [id].
  List<StoryEntry> mentionsOf(int id) => [
    for (final e in entries)
      if (_mentions[e.id]!.contains(id)) e,
  ];

  /// What is located in [id].
  List<StoryEntry> locatedIn(int id) => [
    for (final e in entries)
      if (e.placeId == id) e,
  ];

  /// Whether putting [entry] in [place] would make it end up in itself.
  bool wouldLoop(int entry, int place) {
    final seen = <int>{};
    int? at = place;
    while (at != null && seen.add(at)) {
      if (at == entry) return true;
      at = _byId[at]?.placeId;
    }
    return false;
  }

  bool matches(StoryEntry entry, String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty ||
        entry.name.toLowerCase().contains(q) ||
        entry.aliases.toLowerCase().contains(q) ||
        entry.tags.toLowerCase().contains(q);
  }

  /// The techs [id] needs first, straight from its connections.
  Set<int> requirementsOf(int id) => {
    for (final c in connectionsOf(id))
      if (c.relation == StoryRelation.requires.name) c.other.id,
  };
}
