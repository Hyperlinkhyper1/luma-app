import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../data/minecraft_launcher_database.dart';
import '../minecraft_launcher_repository.dart';
import 'mod_dependency_resolver.dart';
import 'mod_installer.dart';
import 'content_api.dart';
import 'modrinth_api_client.dart';
import 'world_data_packs.dart';
import 'world_reader.dart';

/// The one install path shared by every Modrinth surface in the launcher:
/// the quick "+" on a browse tile, the version list on a project page, and
/// the global search results. Keeping it here means the dependency prompt
/// and the "already installed" check behave identically wherever the user
/// starts from.
class ModInstallFlow {
  const ModInstallFlow._();

  /// Picks the version a one-tap install should use: newest first, and a
  /// full release in preference to a beta/alpha of the same age.
  static ModrinthVersion? bestVersion(List<ModrinthVersion> versions) {
    if (versions.isEmpty) return null;
    final sorted = [...versions]
      ..sort((a, b) => b.datePublished.compareTo(a.datePublished));
    return sorted.firstWhere(
      (v) => v.versionType == 'release',
      orElse: () => sorted.first,
    );
  }

  /// Loads the versions of [projectId] that fit [instance]. Resource packs
  /// and shaders aren't loader-specific, so the loader facet only applies to
  /// mods, and to data packs, which Modrinth lists as a loader of their own.
  static Future<List<ModrinthVersion>> compatibleVersions({
    required String projectId,
    required McInstance instance,
    required String kind,
  }) async {
    final loaderFilter = switch (kind) {
      'mod' when instance.loader != 'vanilla' => instance.loader,
      'datapack' => 'datapack',
      _ => null,
    };
    final versions = await ContentApi.getProjectVersions(
      projectId,
      gameVersion: instance.versionId,
      loader: loaderFilter,
    );
    if (kind != 'datapack') return versions;
    return [
      for (final version in versions)
        if (WorldDataPacks.fileOf(version) != null) version,
    ];
  }

  static Future<Set<String>> installedProjectIds(
    MinecraftLauncherRepository repository,
    String instanceId,
  ) async {
    final rows = await repository.watchInstalledContent(instanceId).first;
    return rows
        .map((r) => r.projectId)
        .whereType<String>()
        .toSet();
  }

  /// Downloads [version] plus anything it hard-depends on into [instance].
  /// Asks before pulling dependencies in; returns false if the user backed
  /// out or the install failed (the reason is shown as a snack bar).
  ///
  /// A data pack goes into [world], one of the instance's own.
  static Future<bool> install({
    required BuildContext context,
    required MinecraftLauncherRepository repository,
    required McInstance instance,
    required ModrinthProject project,
    required ModrinthVersion version,
    required String kind,
    McWorldInfo? world,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final t = L.of(context);
    try {
      if (world != null) {
        return await _installDataPack(
          context: context,
          repository: repository,
          instance: instance,
          project: project,
          version: version,
          world: world,
        );
      }
      final alreadyInstalled =
          await installedProjectIds(repository, instance.id);
      final deps = await ModDependencyResolver.resolveRequired(
        rootVersion: version,
        gameVersion: instance.versionId,
        loader: instance.loader,
        alreadyInstalledProjectIds: alreadyInstalled,
      );

      if (deps.isNotEmpty) {
        if (!context.mounted) return false;
        final proceed = await _confirmDependencies(context, project, deps);
        if (proceed != true) return false;
      }

      await ModInstaller.installVersion(
        repository: repository,
        instance: instance,
        project: project,
        version: version,
        kind: kind,
      );
      for (final dep in deps) {
        await ModInstaller.installVersion(
          repository: repository,
          instance: instance,
          project: dep.project,
          version: dep.version,
          kind: kind,
        );
      }

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            deps.isEmpty
                ? t.mcModInstalledInto(project.title, instance.name)
                : t.mcModInstalledWithDeps(project.title, deps.length, instance.name),
          ),
        ),
      );
      return true;
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
      return false;
    }
  }

  static Future<bool> _installDataPack({
    required BuildContext context,
    required MinecraftLauncherRepository repository,
    required McInstance instance,
    required ModrinthProject project,
    required ModrinthVersion version,
    required McWorldInfo world,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final t = L.of(context);
    final packs = WorldDataPacks(instance.id, world.folderName);
    final present = {
      ...await installedProjectIds(repository, instance.id),
      for (final pack in await packs.list()) ?pack.projectId,
    };
    final deps = await ModDependencyResolver.resolveRequired(
      rootVersion: version,
      gameVersion: instance.versionId,
      loader: null,
      accepts: (project, version) =>
          WorldDataPacks.kindOfDependency(project, version) != null,
      alreadyInstalledProjectIds: present,
    );
    if (deps.isNotEmpty) {
      if (!context.mounted) return false;
      final proceed = await _confirmDependencies(context, project, deps);
      if (proceed != true) return false;
    }

    await packs.install(project, version);
    for (final dep in deps) {
      if (WorldDataPacks.kindOfDependency(dep.project, dep.version) ==
          'datapack') {
        await packs.install(dep.project, dep.version);
      } else {
        await ModInstaller.installVersion(
          repository: repository,
          instance: instance,
          project: dep.project,
          version: dep.version,
          kind: 'resourcepack',
        );
      }
    }

    final added = {for (final dep in deps) dep.project.id};
    final missing = <String>[];
    for (final dep in version.dependencies) {
      final id = dep.projectId;
      if (dep.dependencyType != 'required' ||
          id == null ||
          present.contains(id) ||
          added.contains(id)) {
        continue;
      }
      try {
        missing.add((await ContentApi.getProject(id)).title);
      } on ModrinthApiException {
        continue;
      }
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          [
            deps.isEmpty
                ? t.mcModInstalledInto(project.title, world.name)
                : t.mcModInstalledWithDeps(
                    project.title,
                    deps.length,
                    world.name,
                  ),
            if (missing.isNotEmpty) t.mcWorldDataPackNeeds(missing.join(', ')),
          ].join(' '),
        ),
      ),
    );
    return true;
  }

  /// One-tap install used by the browse tiles: resolve the best compatible
  /// version for the instance, then run the normal install.
  static Future<bool> installLatest({
    required BuildContext context,
    required MinecraftLauncherRepository repository,
    required McInstance instance,
    required String projectId,
    required String kind,
    McWorldInfo? world,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final t = L.of(context);
    final ModrinthProject project;
    final ModrinthVersion? version;
    try {
      project = await ContentApi.getProject(projectId);
      version = bestVersion(await compatibleVersions(
        projectId: projectId,
        instance: instance,
        kind: kind,
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
      return false;
    }
    if (version == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            instance.loader == 'vanilla' || kind == 'datapack'
                ? t.mcModNoBuildVanilla(instance.versionId)
                : t.mcModNoBuildForLoader(instance.versionId, instance.loader),
          ),
        ),
      );
      return false;
    }
    if (!context.mounted) return false;
    return install(
      context: context,
      repository: repository,
      instance: instance,
      project: project,
      version: version,
      kind: kind,
      world: world,
    );
  }

  static Future<bool?> _confirmDependencies(
    BuildContext context,
    ModrinthProject project,
    List<ResolvedDependency> deps,
  ) {
    final t = L.of(context);
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mcModDepsPromptTitle),
        content: SizedBox(
          width: lumaDialogWidth(context, 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.mcModNeedsDeps(project.title)),
              const SizedBox(height: 8),
              for (final d in deps) Text('• ${d.project.title}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.mcModInstallAll),
          ),
        ],
      ),
    );
  }
}
