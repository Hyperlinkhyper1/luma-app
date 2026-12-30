import '../data/minecraft_launcher_database.dart';
import 'curseforge_api_client.dart';
import 'modrinth_api_client.dart';

/// The headings mods are sorted under by themselves. A mod the catalogues file
/// under several goes to the first of them here, so what says most about it
/// comes first.
enum AutoCategory {
  performance({'optimization', 'performance'}),
  libraries({'library', 'library-api', 'api-and-library'}),
  world({
    'worldgen',
    'world-gen',
    'world-biomes',
    'world-dimensions',
    'world-structures',
    'world-ores-resources',
  }),
  mobs({'mobs', 'world-mobs'}),
  magic({'magic'}),
  food({'food', 'mc-food', 'technology-farming'}),
  storage({'storage'}),
  technology({
    'technology',
    'technology-automation',
    'technology-energy',
    'technology-item-fluid-energy-transport',
    'technology-player-transport',
    'technology-processing',
    'technology-genetics',
    'redstone',
    'transportation',
  }),
  adventure({'adventure', 'adventure-rpg', 'equipment', 'armor-weapons-tools'}),
  decoration({'decoration', 'cosmetic'}),
  utility({
    'utility',
    'management',
    'utility-qol',
    'map-information',
    'server-utility',
    'social',
  }),
  gameplay({
    'game-mechanics',
    'economy',
    'minigame',
    'cursed',
    'mc-miscellaneous',
  });

  const AutoCategory(this.slugs);

  /// Modrinth's and CurseForge's names for it.
  final Set<String> slugs;

  static AutoCategory? of(Iterable<String> categories) {
    final found = categories.toSet();
    return values.where((c) => c.slugs.any(found.contains)).firstOrNull;
  }
}

/// Where the categories come from.
class AutoCategorySource {
  const AutoCategorySource();

  Future<List<ModrinthProject>> modrinthProjects(List<String> ids) =>
      ModrinthApiClient.instance.getProjects(ids);

  Future<Map<String, ModrinthVersion>> modrinthBySha1(List<String> hashes) =>
      ModrinthApiClient.instance.versionsFromSha1(hashes);

  Future<List<ModrinthProject>> curseForgeProjects(List<String> ids) async =>
      await CurseForgeApiClient.instance.hasKey()
      ? CurseForgeApiClient.instance.getProjects(ids)
      : const [];
}

/// Asks the catalogues what each mod of [items] is for. Mods already in a
/// category are left out, and so are those no catalogue knows. A file without a
/// catalogue id is looked up on Modrinth by its hash. Throws when Modrinth
/// can't be reached.
Future<Map<int, AutoCategory>> suggestCategories(
  Iterable<McInstalledMod> items, {
  AutoCategorySource source = const AutoCategorySource(),
}) async {
  final open = [
    for (final item in items)
      if (item.kind == 'mod' && item.category == null) item,
  ];
  final projects = <String, AutoCategory?>{};

  Future<void> read(
    Iterable<String> ids,
    Future<List<ModrinthProject>> Function(List<String>) fetch,
  ) async {
    for (final batch in _batches(ids)) {
      for (final project in await fetch(batch)) {
        projects[project.id] = AutoCategory.of(project.categories);
      }
    }
  }

  final ids = {for (final item in open) ?item.projectId};
  await read(
    ids.where((id) => !CurseForgeApiClient.isCurseForgeId(id)),
    source.modrinthProjects,
  );
  try {
    await read(
      ids.where(CurseForgeApiClient.isCurseForgeId),
      source.curseForgeProjects,
    );
  } catch (_) {
    // Their files may still be on Modrinth.
  }

  final unknown = {
    for (final item in open)
      if (projects[item.projectId] == null) ?item.sha1,
  };
  final byHash = <String, String>{};
  for (final batch in _batches(unknown)) {
    for (final entry in (await source.modrinthBySha1(batch)).entries) {
      byHash[entry.key] = entry.value.projectId;
    }
  }
  await read(
    byHash.values.toSet().difference(projects.keys.toSet()),
    source.modrinthProjects,
  );

  return {
    for (final item in open)
      item.id: ?(projects[item.projectId] ?? projects[byHash[item.sha1]]),
  };
}

Iterable<List<String>> _batches(Iterable<String> all) sync* {
  final list = all.toList();
  for (var i = 0; i < list.length; i += 100) {
    yield list.sublist(i, i + 100 > list.length ? list.length : i + 100);
  }
}
