import '../../../../../l10n/current_l.dart';
import '../data/minecraft_launcher_database.dart';

enum LibrarySort { name, lastPlayed, playtime, dateCreated, gameVersion }

enum LibraryGroup { none, custom, loader, gameVersion }

/// `fabric` → `Fabric`, `neoforge` → `NeoForge`. Loader names are product
/// names and stay as written; only "Vanilla" is translated.
String loaderDisplayName(String loader) => switch (loader) {
  'vanilla' => currentL.minecraftLauncherLoaderVanilla,
  'fabric' => 'Fabric',
  'forge' => 'Forge',
  'neoforge' => 'NeoForge',
  'quilt' => 'Quilt',
  _ => loader.isEmpty ? loader : loader[0].toUpperCase() + loader.substring(1),
};

/// The line under an instance's name, the way Modrinth prints it:
/// `Fabric 26.2`, `Vanilla 1.21.4`.
String instanceSubtitle(McInstance instance) =>
    '${loaderDisplayName(instance.loader)} ${instance.versionId}';

/// Compares Minecraft version ids so newer sorts first: `26.2` before
/// `1.21.4`, `1.21.10` before `1.21.9`. Ids are split into number runs and
/// compared run by run; a snapshot id like `24w14a` still lands near its
/// year instead of failing to parse.
int compareGameVersionsNewestFirst(String a, String b) {
  final left = _numberRuns(a);
  final right = _numberRuns(b);
  for (var i = 0; i < left.length || i < right.length; i++) {
    final l = i < left.length ? left[i] : -1;
    final r = i < right.length ? right[i] : -1;
    if (l != r) return r.compareTo(l);
  }
  return b.compareTo(a);
}

List<int> _numberRuns(String id) => RegExp(
  r'\d+',
).allMatches(id).map((m) => int.tryParse(m.group(0)!) ?? 0).toList();

/// Filters the library by [query] (name, version, loader or group) and
/// sorts it, pinned instances first.
List<McInstance> sortAndFilterInstances(
  List<McInstance> instances, {
  String query = '',
  LibrarySort sort = LibrarySort.name,
}) {
  final needle = query.trim().toLowerCase();
  final result = needle.isEmpty
      ? [...instances]
      : instances.where((instance) {
          return instance.name.toLowerCase().contains(needle) ||
              instance.versionId.toLowerCase().contains(needle) ||
              loaderDisplayName(
                instance.loader,
              ).toLowerCase().contains(needle) ||
              (instance.groupName?.toLowerCase().contains(needle) ?? false);
        }).toList();

  int byName(McInstance a, McInstance b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());

  final int Function(McInstance, McInstance) bySort = switch (sort) {
    LibrarySort.name => byName,
    LibrarySort.lastPlayed => (a, b) {
      final at = a.lastPlayedAt;
      final bt = b.lastPlayedAt;
      if (at == null && bt == null) return byName(a, b);
      if (at == null) return 1;
      if (bt == null) return -1;
      return bt.compareTo(at);
    },
    LibrarySort.playtime => (a, b) {
      final cmp = b.totalPlayTimeSeconds.compareTo(a.totalPlayTimeSeconds);
      return cmp != 0 ? cmp : byName(a, b);
    },
    LibrarySort.dateCreated => (a, b) {
      final cmp = b.createdAt.compareTo(a.createdAt);
      return cmp != 0 ? cmp : byName(a, b);
    },
    LibrarySort.gameVersion => (a, b) {
      final cmp = compareGameVersionsNewestFirst(a.versionId, b.versionId);
      return cmp != 0 ? cmp : byName(a, b);
    },
  };
  result.sort(
    (a, b) => a.pinned == b.pinned ? bySort(a, b) : (a.pinned ? -1 : 1),
  );
  return result;
}

/// Splits an already-sorted list into labelled groups, keeping the sort
/// inside each group. [LibraryGroup.none] returns one unlabelled group, and
/// instances without a [LibraryGroup.custom] group end up last, unlabelled.
List<({String label, List<McInstance> instances})> groupInstances(
  List<McInstance> sorted,
  LibraryGroup group,
) {
  if (group == LibraryGroup.none) {
    return [(label: '', instances: sorted)];
  }
  final groups = <String, List<McInstance>>{};
  for (final instance in sorted) {
    final key = switch (group) {
      LibraryGroup.custom => instance.groupName ?? '',
      LibraryGroup.loader => loaderDisplayName(instance.loader),
      LibraryGroup.gameVersion => instance.versionId,
      LibraryGroup.none => '',
    };
    groups.putIfAbsent(key, () => []).add(instance);
  }
  final keys = groups.keys.toList()
    ..sort(
      group == LibraryGroup.gameVersion
          ? compareGameVersionsNewestFirst
          : (a, b) {
              if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
              return a.toLowerCase().compareTo(b.toLowerCase());
            },
    );
  return [for (final key in keys) (label: key, instances: groups[key]!)];
}
