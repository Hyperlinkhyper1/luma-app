import 'dart:async';

import 'package:flutter/material.dart';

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
/// the global search results. Keeping it here means dependencies come along
/// and the "already installed" check behaves the same wherever the user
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

  static final _busy = <String, Future<void>>{};

  /// Installs into one instance wait for each other. Two mods that need the
  /// same library would otherwise both find it missing and both add it.
  static Future<T> _oneAtATime<T>(
    String instanceId,
    Future<T> Function() body,
  ) async {
    while (_busy.containsKey(instanceId)) {
      await _busy[instanceId];
    }
    final done = Completer<void>();
    _busy[instanceId] = done.future;
    try {
      return await body();
    } finally {
      _busy.remove(instanceId);
      done.complete();
    }
  }

  /// Installs what [version] needs and [instance] doesn't have yet, each in
  /// the folder for what it is: a resource pack can need a mod.
  static Future<DependencyResolution> _installDependencies({
    required MinecraftLauncherRepository repository,
    required McInstance instance,
    required ModrinthVersion version,
  }) async {
    final deps = await ModDependencyResolver.resolveRequired(
      rootVersion: version,
      gameVersion: instance.versionId,
      loader: instance.loader,
      accepts: (project, _) =>
          modrinthProjectTypes.containsKey(project.projectType),
      installed: await repository.watchInstalledContent(instance.id).first,
    );
    for (final dep in deps.found) {
      await ModInstaller.installVersion(
        repository: repository,
        instance: instance,
        project: dep.project,
        version: dep.version,
        kind: dep.project.projectType,
      );
    }
    return deps;
  }

  static String _summary(
    L t,
    String title,
    String target,
    DependencyResolution deps,
  ) => [
    deps.found.isEmpty
        ? t.mcModInstalledInto(title, target)
        : t.mcModInstalledWithDeps(title, deps.found.length, target),
    if (deps.missing.isNotEmpty)
      t.mcWorldDataPackNeeds(deps.missing.join(', ')),
  ].join(' ');

  /// Downloads [version] plus anything it hard-depends on into [instance].
  /// Returns false if the install failed (the reason is shown as a snack
  /// bar). The dependencies go first, so a failed download never leaves a mod
  /// behind that stops the game from starting.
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
      final deps = await _oneAtATime(instance.id, () async {
        if (world != null) {
          return _installDataPack(
            repository: repository,
            instance: instance,
            project: project,
            version: version,
            world: world,
          );
        }
        final deps = await _installDependencies(
          repository: repository,
          instance: instance,
          version: version,
        );
        final before =
            await repository.watchInstalledContent(instance.id).first;
        await ModInstaller.installVersion(
          repository: repository,
          instance: instance,
          project: project,
          version: version,
          kind: kind,
          category: before
              .where((item) => item.projectId == project.id)
              .map((item) => item.category)
              .nonNulls
              .firstOrNull,
        );
        for (final item in before) {
          if (item.versionId == version.id && item.enabled) {
            await repository.deleteInstalledContent(item.id);
          }
        }
        return deps;
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _summary(t, project.title, world?.name ?? instance.name, deps),
          ),
        ),
      );
      return true;
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
      return false;
    }
  }

  /// Replaces [current] with [newVersion], along with anything the new version
  /// needs that the old one didn't. Returns the names of what it needs and
  /// luma could not find.
  static Future<List<String>> update({
    required MinecraftLauncherRepository repository,
    required McInstance instance,
    required McInstalledMod current,
    required ModrinthProject project,
    required ModrinthVersion newVersion,
  }) => _oneAtATime(instance.id, () async {
    final deps = await _installDependencies(
      repository: repository,
      instance: instance,
      version: newVersion,
    );
    await ModInstaller.updateToVersion(
      repository: repository,
      instance: instance,
      current: current,
      project: project,
      newVersion: newVersion,
    );
    return deps.missing;
  });

  static Future<DependencyResolution> _installDataPack({
    required MinecraftLauncherRepository repository,
    required McInstance instance,
    required ModrinthProject project,
    required ModrinthVersion version,
    required McWorldInfo world,
  }) async {
    final packs = WorldDataPacks(instance.id, world.folderName);
    final deps = await ModDependencyResolver.resolveRequired(
      rootVersion: version,
      gameVersion: instance.versionId,
      loader: null,
      accepts: (project, version) =>
          WorldDataPacks.kindOfDependency(project, version) != null,
      installed: await repository.watchInstalledContent(instance.id).first,
      alreadyInstalledProjectIds: {
        for (final pack in await packs.list()) ?pack.projectId,
      },
    );
    for (final dep in deps.found) {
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
    await packs.install(project, version);
    return deps;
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
}
