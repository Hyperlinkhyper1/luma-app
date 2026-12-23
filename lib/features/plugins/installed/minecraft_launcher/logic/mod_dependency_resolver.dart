import '../data/minecraft_launcher_database.dart';
import 'content_api.dart';
import 'modrinth_api_client.dart';

class ResolvedDependency {
  ResolvedDependency({required this.project, required this.version});
  final ModrinthProject project;
  final ModrinthVersion version;
}

/// What a version needs next to itself: the [found] projects to install, and
/// the names of those the catalogue has nothing fitting for.
typedef DependencyResolution = ({
  List<ResolvedDependency> found,
  List<String> missing,
});

/// Walks a chosen version's `required` dependencies (recursively, since a
/// dependency can itself depend on something else) and resolves each to the
/// newest version compatible with the target Minecraft version + loader.
/// Depth is capped so a bad dependency graph can't hang; results are
/// de-duplicated by project so the caller gets one list rather than a tree.
///
/// The loader only narrows down mods: a resource or shader pack that something
/// needs has no mod loader. With [accepts], only versions it says yes to are
/// considered, and a dependency without one counts as missing.
///
/// Anything in [installed] is left alone, also when it came from the other
/// catalogue or was added by hand: a second copy of a mod can stop the game
/// from starting.
class ModDependencyResolver {
  const ModDependencyResolver._();

  static Future<DependencyResolution> resolveRequired({
    required ModrinthVersion rootVersion,
    required String gameVersion,
    required String? loader,
    bool Function(ModrinthProject, ModrinthVersion)? accepts,
    List<McInstalledMod> installed = const [],
    Set<String> alreadyInstalledProjectIds = const {},
    int maxDepth = 4,
  }) async {
    final found = <ResolvedDependency>[];
    final missing = <String>[];
    final seen = {
      rootVersion.projectId,
      ...alreadyInstalledProjectIds,
      for (final item in installed) ?item.projectId,
    };

    Future<void> visit(ModrinthVersion version, int depth) async {
      if (depth > maxDepth) return;
      for (final dep in version.dependencies) {
        if (dep.dependencyType != 'required') continue;
        var projectId = dep.projectId;
        if (projectId != null && seen.contains(projectId)) continue;

        ModrinthVersion? pinned;
        if (dep.versionId != null) {
          try {
            pinned = await ContentApi.getVersion(dep.versionId!);
            projectId ??= pinned.projectId;
          } on ModrinthApiException {
            pinned = null;
          }
        }
        if (projectId == null || !seen.add(projectId)) continue;

        final ModrinthProject project;
        try {
          project = await ContentApi.getProject(projectId);
        } on ModrinthApiException {
          missing.add(projectId);
          continue;
        }
        if (installed.any((item) => _sameName(item, project))) continue;

        final match = await _bestVersion(
          project: project,
          pinned: pinned,
          gameVersion: gameVersion,
          loader: loader,
          accepts: accepts,
        );
        if (match == null) {
          missing.add(project.title);
          continue;
        }
        if (installed.any((item) => _sameFile(item, match))) continue;

        found.add(ResolvedDependency(project: project, version: match));
        await visit(match, depth + 1);
      }
    }

    await visit(rootVersion, 0);
    return (found: found, missing: missing);
  }

  /// The version the author asked for when it fits the instance, else the
  /// newest one that does. A file without an address can't be downloaded.
  static Future<ModrinthVersion?> _bestVersion({
    required ModrinthProject project,
    required ModrinthVersion? pinned,
    required String gameVersion,
    required String? loader,
    required bool Function(ModrinthProject, ModrinthVersion)? accepts,
  }) async {
    final loaders = project.projectType != 'mod' || loader == null
        ? const <String>[]
        : [loader, if (loader == 'quilt') 'fabric'];
    if (loaders.contains('vanilla')) return null;
    bool fits(ModrinthVersion version) =>
        version.files.isNotEmpty &&
        version.primaryFile.url.isNotEmpty &&
        (accepts == null || accepts(project, version));

    if (pinned != null &&
        (!fits(pinned) ||
            loaders.isNotEmpty && !loaders.any(pinned.loaders.contains))) {
      pinned = null;
    }
    if (pinned != null && pinned.gameVersions.contains(gameVersion)) {
      return pinned;
    }
    for (final loader in loaders.isEmpty ? const [null] : loaders) {
      try {
        final versions = await ContentApi.getProjectVersions(
          project.id,
          gameVersion: gameVersion,
          loader: loader,
        );
        final match = versions.where(fits).firstOrNull;
        if (match != null) return match;
      } on ModrinthApiException {
        continue;
      }
    }
    return pinned;
  }

  static bool _sameName(McInstalledMod item, ModrinthProject project) {
    if (item.kind != project.projectType) return false;
    final name = _plainName(item.projectName ?? '');
    return name.isNotEmpty && name == _plainName(project.title);
  }

  static bool _sameFile(McInstalledMod item, ModrinthVersion version) {
    final file = version.primaryFile;
    return item.fileName.toLowerCase() == file.filename.toLowerCase() ||
        file.sha1.isNotEmpty && item.sha1 == file.sha1;
  }

  /// "Cloth Config API (Fabric/Forge/NeoForge)" on one catalogue is
  /// "Cloth Config API" on the other.
  static String _plainName(String name) => name
      .toLowerCase()
      .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
}
