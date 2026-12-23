import 'package:flutter/foundation.dart';

/// What a block of filters in Browse narrows the results by.
enum BrowseSection { loaders, resolutions, performance, categories, features }

/// How several choices in one block work together.
enum BrowseMatch {
  /// Results carry every chosen tag, and tags can be hidden too.
  all,

  /// Results carry at least one of the chosen tags.
  any,

  /// Only one choice at a time, all that CurseForge's search can take.
  one,
}

/// Which side of a multiplayer game a project is for.
enum PlaySide { client, server }

@immutable
class BrowseOption {
  const BrowseOption(this.id, {this.label, this.parentId});

  /// Modrinth's tag, or a CurseForge category id.
  final String id;

  /// What to show when the tag itself doesn't read well.
  final String? label;

  /// The category this one is a part of. CurseForge only.
  final String? parentId;
}

@immutable
class BrowseFilterGroup {
  const BrowseFilterGroup(this.section, this.match, this.options);

  final BrowseSection section;
  final BrowseMatch match;
  final List<BrowseOption> options;

  /// Short names that sit side by side instead of one to a row.
  bool get compact => switch (section) {
    BrowseSection.loaders ||
    BrowseSection.resolutions ||
    BrowseSection.performance => true,
    BrowseSection.categories || BrowseSection.features => false,
  };

  bool contains(String id) => options.any((o) => o.id == id);
}

/// The filters chosen in Browse. Which ones count depends on the groups on
/// offer: a loader picked earlier is ignored while an instance decides it.
@immutable
class BrowseFilters {
  const BrowseFilters({
    this.included = const {},
    this.excluded = const {},
    this.side,
  });

  final Set<String> included;
  final Set<String> excluded;
  final PlaySide? side;

  /// Chooses [id], or lets go of it when it was chosen.
  BrowseFilters toggle(BrowseFilterGroup group, String id) {
    if (included.contains(id)) {
      return _with(included: {...included}..remove(id));
    }
    return _with(
      included: {
        for (final other in included)
          if (group.match != BrowseMatch.one || !group.contains(other)) other,
        id,
      },
      excluded: {...excluded}..remove(id),
    );
  }

  /// Hides everything tagged [id], or stops hiding it.
  BrowseFilters toggleExcluded(String id) => excluded.contains(id)
      ? _with(excluded: {...excluded}..remove(id))
      : _with(
          included: {...included}..remove(id),
          excluded: {...excluded, id},
        );

  BrowseFilters withSide(PlaySide? side) =>
      BrowseFilters(included: included, excluded: excluded, side: side);

  BrowseFilters _with({Set<String>? included, Set<String>? excluded}) =>
      BrowseFilters(
        included: included ?? this.included,
        excluded: excluded ?? this.excluded,
        side: side,
      );

  /// The chosen options of [group], in the order they are listed.
  List<BrowseOption> includedIn(BrowseFilterGroup group) => [
    for (final option in group.options)
      if (included.contains(option.id)) option,
  ];

  List<BrowseOption> excludedIn(BrowseFilterGroup group) => [
    if (group.match == BrowseMatch.all)
      for (final option in group.options)
        if (excluded.contains(option.id)) option,
  ];

  /// How many filters are at work within [groups].
  int countIn(List<BrowseFilterGroup> groups) => groups.fold(
    side == null ? 0 : 1,
    (sum, group) => sum + includedIn(group).length + excludedIn(group).length,
  );

  /// Modrinth's search facets: every inner list is an "or", and all of them
  /// have to hold.
  List<List<String>> modrinthFacets(List<BrowseFilterGroup> groups) {
    final facets = <List<String>>[];
    for (final group in groups) {
      final tags = [for (final o in includedIn(group)) 'categories:${o.id}'];
      if (group.match == BrowseMatch.all) {
        facets.addAll([for (final tag in tags) [tag]]);
      } else if (tags.isNotEmpty) {
        facets.add(tags);
      }
      facets.addAll([
        for (final o in excludedIn(group)) ['categories!=${o.id}'],
      ]);
    }
    // The same reading as Modrinth's own site: it works on this side, and
    // the other side can do without it.
    final (here, there) = switch (side) {
      PlaySide.client => ('client_side', 'server_side'),
      PlaySide.server => ('server_side', 'client_side'),
      null => (null, null),
    };
    if (here != null) {
      facets.add(['$here:required', '$here:optional']);
      facets.add(['$there:optional', '$there:unsupported']);
    }
    return facets;
  }

  /// The single choice made in [section], for a catalogue that takes one.
  String? chosen(List<BrowseFilterGroup> groups, BrowseSection section) {
    for (final group in groups) {
      if (group.section != section) continue;
      return includedIn(group).firstOrNull?.id;
    }
    return null;
  }
}

List<BrowseOption> _tags(List<String> ids) => [
  for (final id in ids) BrowseOption(id),
];

const _modLoaders = [
  BrowseOption('fabric'),
  BrowseOption('neoforge', label: 'NeoForge'),
  BrowseOption('forge'),
  BrowseOption('quilt'),
];

/// Modrinth files data packs under the same subjects as mods.
final _modSubjects = _tags(const [
  'adventure',
  'cursed',
  'decoration',
  'economy',
  'equipment',
  'food',
  'game-mechanics',
  'library',
  'magic',
  'management',
  'minigame',
  'mobs',
  'optimization',
  'social',
  'storage',
  'technology',
  'transportation',
  'utility',
  'worldgen',
]);

/// Modrinth's tags for each kind of project, as `/v2/tag/category` lists
/// them. Kept here so the filters are there before anything has loaded.
List<BrowseFilterGroup> modrinthFilterGroups(String projectType) =>
    _modrinthGroups[projectType] ?? const [];

final _modrinthGroups = <String, List<BrowseFilterGroup>>{
  'mod': [
    const BrowseFilterGroup(
      BrowseSection.loaders,
      BrowseMatch.any,
      _modLoaders,
    ),
    BrowseFilterGroup(
      BrowseSection.categories,
      BrowseMatch.all,
      _modSubjects,
    ),
  ],
  'datapack': [
    BrowseFilterGroup(
      BrowseSection.categories,
      BrowseMatch.all,
      _modSubjects,
    ),
  ],
  'resourcepack': [
    const BrowseFilterGroup(BrowseSection.resolutions, BrowseMatch.any, [
      BrowseOption('8x-', label: '≤ 8x'),
      BrowseOption('16x'),
      BrowseOption('32x'),
      BrowseOption('48x'),
      BrowseOption('64x'),
      BrowseOption('128x'),
      BrowseOption('256x'),
      BrowseOption('512x+', label: '≥ 512x'),
    ]),
    BrowseFilterGroup(
      BrowseSection.categories,
      BrowseMatch.all,
      _tags(const [
        'combat',
        'cursed',
        'decoration',
        'modded',
        'realistic',
        'simplistic',
        'themed',
        'tweaks',
        'utility',
        'vanilla-like',
      ]),
    ),
    const BrowseFilterGroup(BrowseSection.features, BrowseMatch.all, [
      BrowseOption('audio'),
      BrowseOption('blocks'),
      BrowseOption('core-shaders'),
      BrowseOption('entities'),
      BrowseOption('environment'),
      BrowseOption('equipment'),
      BrowseOption('fonts'),
      BrowseOption('gui', label: 'GUI'),
      BrowseOption('items'),
      BrowseOption('locale'),
      BrowseOption('models'),
    ]),
  ],
  'shader': [
    const BrowseFilterGroup(BrowseSection.loaders, BrowseMatch.any, [
      BrowseOption('iris'),
      BrowseOption('optifine', label: 'OptiFine'),
    ]),
    BrowseFilterGroup(
      BrowseSection.performance,
      BrowseMatch.any,
      _tags(const ['potato', 'low', 'medium', 'high', 'screenshot']),
    ),
    BrowseFilterGroup(
      BrowseSection.categories,
      BrowseMatch.all,
      _tags(const [
        'cartoon',
        'cursed',
        'fantasy',
        'realistic',
        'semi-realistic',
        'vanilla-like',
      ]),
    ),
    const BrowseFilterGroup(BrowseSection.features, BrowseMatch.all, [
      BrowseOption('atmosphere'),
      BrowseOption('bloom'),
      BrowseOption('colored-lighting'),
      BrowseOption('foliage'),
      BrowseOption('path-tracing'),
      BrowseOption('pbr', label: 'PBR'),
      BrowseOption('reflections'),
      BrowseOption('shadows'),
    ]),
  ],
  'modpack': [
    const BrowseFilterGroup(
      BrowseSection.loaders,
      BrowseMatch.any,
      _modLoaders,
    ),
    BrowseFilterGroup(
      BrowseSection.categories,
      BrowseMatch.all,
      _tags(const [
        'adventure',
        'challenging',
        'combat',
        'kitchen-sink',
        'lightweight',
        'magic',
        'multiplayer',
        'optimization',
        'quests',
        'technology',
      ]),
    ),
  ],
};

/// CurseForge's filters for a kind of project. Its [categories] only come
/// from its own API, so they are empty until that has answered.
List<BrowseFilterGroup> curseForgeFilterGroups(
  String projectType,
  List<BrowseOption> categories,
) => [
  if (projectType == 'mod')
    const BrowseFilterGroup(
      BrowseSection.loaders,
      BrowseMatch.one,
      _modLoaders,
    ),
  if (categories.isNotEmpty)
    BrowseFilterGroup(BrowseSection.categories, BrowseMatch.one, categories),
];
