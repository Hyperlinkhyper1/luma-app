import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;

import '../data/minecraft_launcher_database.dart';
import '../minecraft_launcher_repository.dart';
import 'content_api.dart';
import 'content_folder.dart';
import 'instance_share.dart';
import 'mc_paths.dart';
import 'mod_dependency_resolver.dart';
import 'mod_install_flow.dart';
import 'mod_installer.dart';
import 'modrinth_api_client.dart';
import 'other_launchers/hand_over.dart';
import 'safe_path.dart';
import 'world_reader.dart';

/// The Minecraft version and loader an instance goes to.
class VersionTarget {
  const VersionTarget({
    required this.versionId,
    required this.loader,
    this.loaderVersion,
  });
  final String versionId;
  final String loader;
  final String? loaderVersion;

  bool isWhereItIs(McInstance instance) =>
      instance.versionId == versionId &&
      instance.loader == loader &&
      (loader == 'vanilla' || instance.loaderVersion == loaderVersion);
}

/// Why a mod can't come along.
enum LeftOutReason {
  /// Its page has nothing for this version and loader.
  noVersion,

  /// Neither catalogue id nor hash leads to a page.
  unknown,

  /// Its author only allows downloads on CurseForge itself.
  noDownload,

  /// It is from CurseForge, and there is no key to ask with.
  noKey,

  /// The instance won't have a mod loader.
  noLoader,

  /// Something it can't do without is left out.
  needs,

  /// Its new file is already there, for another entry in the list.
  duplicate,
}

enum LeftOutChoice { disable, remove, keep }

class LeftOutMod {
  const LeftOutMod(this.item, this.reason, {this.needs});
  final McInstalledMod item;
  final LeftOutReason reason;

  /// The name of what is missing, for [LeftOutReason.needs].
  final String? needs;
}

class PlannedUpdate {
  const PlannedUpdate({
    required this.item,
    required this.project,
    required this.version,
  });
  final McInstalledMod item;
  final ModrinthProject project;
  final ModrinthVersion version;
}

/// What moving an instance to another version comes down to. Making one
/// changes nothing; `VersionChange.apply` carries it out.
class VersionPlan {
  const VersionPlan({
    required this.instance,
    required this.target,
    required this.content,
    required this.updates,
    required this.kept,
    required this.leftOut,
    required this.added,
    required this.missing,
    required this.worlds,
    required this.worldsAtRisk,
    required this.otherLauncherDir,
  });

  final McInstance instance;
  final VersionTarget target;

  /// Everything that was installed when the plan was made.
  final List<McInstalledMod> content;
  final List<PlannedUpdate> updates;

  /// Fits already, or is not a mod and usually works in any version.
  final List<McInstalledMod> kept;
  final List<LeftOutMod> leftOut;

  /// New requirements of the updated versions.
  final List<ResolvedDependency> added;

  /// Names of requirements that luma can't find.
  final List<String> missing;
  final List<McWorldInfo> worlds;

  /// Worlds a newer Minecraft than the target has written to.
  final List<McWorldInfo> worldsAtRisk;

  /// The folder of a launcher that goes on using it with the old version.
  final String? otherLauncherDir;
}

typedef _Known = ({ModrinthProject project, ModrinthVersion? current});

class VersionPlanner {
  const VersionPlanner({
    required this.repository,
    this.catalogue = const ShareCatalogue(),
    this.retryAfter = const [
      Duration(seconds: 2),
      Duration(seconds: 15),
      Duration(seconds: 45),
    ],
  });

  final MinecraftLauncherRepository repository;
  final ShareCatalogue catalogue;

  /// A large instance can run into the catalogue's limit per minute.
  final List<Duration> retryAfter;

  static const _checkedKinds = {'mod', 'resourcepack', 'shader'};

  /// [releases] tells which Minecraft version is newer than which. Throws
  /// when a catalogue can't be reached: a mod it says nothing about must not
  /// be taken for one without a new version.
  Future<VersionPlan> make({
    required McInstance instance,
    required VersionTarget target,
    Map<String, DateTime> releases = const {},
    void Function(int done, int total)? onProgress,
  }) async {
    await ContentFolder.pickUpNewFiles(
      repository: repository,
      instance: instance,
    );
    final content = await repository.installedContent(instance.id);
    final updates = <PlannedUpdate>[];
    final kept = <McInstalledMod>[];
    final leftOut = <LeftOutMod>[];

    final toCheck = <McInstalledMod>[];
    for (final item in content) {
      if (!_checkedKinds.contains(item.kind) || !isPlainName(item.fileName)) {
        kept.add(item);
      } else if (item.kind == 'mod' && target.loader == 'vanilla') {
        leftOut.add(LeftOutMod(item, LeftOutReason.noLoader));
      } else {
        toCheck.add(item);
      }
    }

    final (known, withoutKey) = await _identify(instance, toCheck);
    var done = 0;
    onProgress?.call(0, toCheck.length);
    Future<void> check(McInstalledMod item) async {
      final info = known[item.id];
      if (info == null) {
        _cannot(
          item,
          withoutKey.contains(item.id)
              ? LeftOutReason.noKey
              : LeftOutReason.unknown,
          kept,
          leftOut,
        );
        return;
      }
      if (info.current case final current?
          when _fits(current, item.kind, instance, target)) {
        kept.add(item);
        return;
      }
      final versions = await _versions(info.project, item.kind, target);
      final best = ModInstallFlow.bestVersion([
        for (final v in versions)
          if (_downloadable(v)) v,
      ]);
      if (best == null) {
        _cannot(
          item,
          versions.isEmpty ? LeftOutReason.noVersion : LeftOutReason.noDownload,
          kept,
          leftOut,
        );
      } else if (best.id == info.current?.id) {
        kept.add(item);
      } else {
        updates.add(
          PlannedUpdate(item: item, project: info.project, version: best),
        );
      }
    }

    final queue = [...toCheck].reversed.toList();
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        await check(queue.removeLast());
        onProgress?.call(++done, toCheck.length);
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);

    _settle(updates, kept, leftOut, known);
    int byName(McInstalledMod a, McInstalledMod b) =>
        nameOf(a).toLowerCase().compareTo(nameOf(b).toLowerCase());
    updates.sort((a, b) => byName(a.item, b.item));
    kept.sort(byName);
    leftOut.sort((a, b) => byName(a.item, b.item));
    final (added, missing) = await _requirements(
      updates,
      kept,
      leftOut,
      known,
      target,
    );

    final worlds = await WorldReader.listWorlds(instance.id);
    final targetTime = releases[target.versionId];
    final link = instance.linkedDir;
    return VersionPlan(
      instance: instance,
      target: target,
      content: content,
      updates: updates,
      kept: kept,
      leftOut: leftOut,
      added: added,
      missing: missing,
      worlds: worlds,
      worldsAtRisk: [
        for (final world in worlds)
          if (releases[world.versionName] ?? releases[instance.versionId]
              case final time?
              when targetTime != null && time.isAfter(targetTime))
            world,
      ],
      otherLauncherDir:
          link != null && await LauncherHandOver.recordOf(instance.id) == null
          ? link
          : null,
    );
  }

  static String nameOf(McInstalledMod item) =>
      item.projectName ?? item.fileName;

  static bool isPlainName(String name) =>
      !name.contains(RegExp(r'[/\\]')) && safeJoin('x', name) != null;

  static bool _downloadable(ModrinthVersion version) =>
      version.files.isNotEmpty &&
      version.primaryFile.url.isNotEmpty &&
      isPlainName(version.primaryFile.filename);

  /// A mod for another version stops the game from starting. A pack at most
  /// looks off, so that stays.
  static void _cannot(
    McInstalledMod item,
    LeftOutReason reason,
    List<McInstalledMod> kept,
    List<LeftOutMod> leftOut,
  ) {
    if (item.kind == 'mod') {
      leftOut.add(LeftOutMod(item, reason));
    } else {
      kept.add(item);
    }
  }

  static List<String> _loadersOf(String loader) => [
    loader,
    if (loader == 'quilt') 'fabric',
  ];

  static bool _fits(
    ModrinthVersion version,
    String kind,
    McInstance instance,
    VersionTarget target,
  ) {
    if (!version.gameVersions.contains(target.versionId)) return false;
    if (kind != 'mod') return true;
    // Not every CurseForge file says which loader it is for.
    if (version.loaders.isEmpty) return instance.loader == target.loader;
    return _loadersOf(target.loader).any(version.loaders.contains);
  }

  Future<T> _ask<T>(Future<T> Function() request) async {
    for (final wait in retryAfter) {
      try {
        return await request();
      } on ModrinthApiException {
        await Future<void>.delayed(wait);
      }
    }
    return request();
  }

  Future<List<ModrinthVersion>> _versions(
    ModrinthProject project,
    String kind,
    VersionTarget target,
  ) async {
    if (ContentSource.ofId(project.id) == ContentSource.modrinth &&
        project.gameVersions.isNotEmpty &&
        !project.gameVersions.contains(target.versionId)) {
      return const [];
    }
    var found = const <ModrinthVersion>[];
    for (final loader
        in kind == 'mod' ? _loadersOf(target.loader) : const <String?>[null]) {
      final versions = await _ask(
        () => ContentApi.getProjectVersions(
          project.id,
          gameVersion: target.versionId,
          loader: loader,
        ),
      );
      if (versions.any(_downloadable)) return versions;
      if (versions.isNotEmpty) found = versions;
    }
    return found;
  }

  /// Finds the page of every item, by its ids or else by its hash. Also
  /// returns the items that would need a CurseForge key.
  Future<(Map<int, _Known>, Set<int>)> _identify(
    McInstance instance,
    List<McInstalledMod> items,
  ) async {
    bool isCurseForge(String id) =>
        ContentSource.ofId(id) == ContentSource.curseforge;
    final withoutKey = <int>{};
    final modrinth = <McInstalledMod>[];
    final curseForge = <McInstalledMod>[];
    final byHash = <String, List<McInstalledMod>>{};
    final hasKey =
        items.any((i) => i.projectId != null && isCurseForge(i.projectId!)) &&
        await catalogue.hasCurseForgeKey();
    for (final item in items) {
      final project = item.projectId;
      if (project == null) {
        final hash = await _hashOf(instance.id, item);
        if (hash != null) byHash.putIfAbsent(hash, () => []).add(item);
      } else if (!isCurseForge(project)) {
        modrinth.add(item);
      } else if (hasKey) {
        curseForge.add(item);
      } else {
        withoutKey.add(item.id);
      }
    }

    final versions = {
      for (final v in await catalogue.modrinthVersions([
        for (final item in modrinth) ?item.versionId,
      ]))
        v.id: v,
      for (final v in await catalogue.curseForgeVersions([
        for (final item in curseForge) ?item.versionId,
      ]))
        v.id: v,
    };
    final hashed = await catalogue.modrinthBySha1(byHash.keys);
    final projects = {
      for (final p in await catalogue.modrinthProjects([
        for (final item in modrinth) item.projectId!,
        for (final v in hashed.values) v.projectId,
      ]))
        p.id: p,
      for (final p in await catalogue.curseForgeProjects([
        for (final item in curseForge) item.projectId!,
      ]))
        p.id: p,
    };
    final known = <int, _Known>{};
    for (final item in [...modrinth, ...curseForge]) {
      if (projects[item.projectId] case final project?) {
        known[item.id] = (project: project, current: versions[item.versionId]);
      }
    }
    for (final MapEntry(key: hash, value: version) in hashed.entries) {
      final project = projects[version.projectId];
      if (project == null) continue;
      for (final item in byHash[hash] ?? const <McInstalledMod>[]) {
        known[item.id] = (project: project, current: version);
      }
    }
    return (known, withoutKey);
  }

  static Future<String?> _hashOf(String instanceId, McInstalledMod item) async {
    if (item.sha1 case final String hash when hash.isNotEmpty) {
      return hash.toLowerCase();
    }
    final dir = await McPaths.instanceSubDir(
      instanceId,
      contentFolderFor(item.kind),
    );
    final path = '${dir.path}${Platform.pathSeparator}${item.fileName}';
    for (final file in [File(path), File('$path.disabled')]) {
      if (await file.exists()) {
        return (await sha1.bind(file.openRead()).first).toString();
      }
    }
    return null;
  }

  static String _place(String kind, String fileName) =>
      '$kind/${fileName.toLowerCase()}';

  /// Leaves out what can't work because of something else that is left out,
  /// and updates that would end up in a file that is taken.
  static void _settle(
    List<PlannedUpdate> updates,
    List<McInstalledMod> kept,
    List<LeftOutMod> leftOut,
    Map<int, _Known> known,
  ) {
    // What is switched off gives way to what is on.
    updates.sort(
      (a, b) => (a.item.enabled ? 0 : 1).compareTo(b.item.enabled ? 0 : 1),
    );
    String? projectOf(McInstalledMod item) =>
        known[item.id]?.project.id ?? item.projectId;

    while (true) {
      final there = {
        for (final u in updates)
          if (u.item.enabled) u.project.id,
        for (final item in kept)
          if (item.enabled) ?projectOf(item),
      };
      final gone = {
        for (final out in leftOut)
          if (out.item.enabled)
            if (projectOf(out.item) case final id? when !there.contains(id))
              id: nameOf(out.item),
      };
      String? needed(ModrinthVersion? version) => version?.dependencies
          .where((d) => d.dependencyType == 'required')
          .map((d) => gone[d.projectId])
          .nonNulls
          .firstOrNull;

      final taken = {
        for (final item in kept) _place(item.kind, item.fileName),
        for (final out in leftOut) _place(out.item.kind, out.item.fileName),
      };
      LeftOutMod? next;
      for (final update in updates) {
        final item = update.item;
        if (item.enabled && item.kind == 'mod') {
          if (needed(update.version) case final name?) {
            next = LeftOutMod(item, LeftOutReason.needs, needs: name);
            break;
          }
        }
        if (!taken.add(
          _place(item.kind, update.version.primaryFile.filename),
        )) {
          next = LeftOutMod(item, LeftOutReason.duplicate);
          break;
        }
      }
      if (next == null) {
        for (final item in kept) {
          if (!item.enabled || item.kind != 'mod') continue;
          if (needed(known[item.id]?.current) case final name?) {
            next = LeftOutMod(item, LeftOutReason.needs, needs: name);
            break;
          }
        }
      }
      if (next == null) return;
      final id = next.item.id;
      updates.removeWhere((u) => u.item.id == id);
      kept.removeWhere((item) => item.id == id);
      leftOut.add(next);
    }
  }

  Future<(List<ResolvedDependency>, List<String>)> _requirements(
    List<PlannedUpdate> updates,
    List<McInstalledMod> kept,
    List<LeftOutMod> leftOut,
    Map<int, _Known> known,
    VersionTarget target,
  ) async {
    McInstalledMod found(McInstalledMod item) =>
        switch (known[item.id]?.project) {
          final project? => item.copyWith(projectId: Value(project.id)),
          null => item,
        };
    final installed = [
      for (final item in kept) found(item),
      for (final u in updates)
        u.item.copyWith(
          projectId: Value(u.project.id),
          projectName: Value(u.project.title),
          fileName: u.version.primaryFile.filename,
          sha1: Value(u.version.primaryFile.sha1),
        ),
    ];
    final taken = {
      for (final item in installed) _place(item.kind, item.fileName),
      for (final out in leftOut) _place(out.item.kind, out.item.fileName),
    };
    final added = <ResolvedDependency>[];
    final missing = <String>{};
    for (final update in updates) {
      if (!update.item.enabled) continue;
      final result = await ModDependencyResolver.resolveRequired(
        rootVersion: update.version,
        gameVersion: target.versionId,
        loader: target.loader,
        accepts: (project, version) =>
            modrinthProjectTypes.containsKey(project.projectType) &&
            _downloadable(version),
        installed: installed,
        alreadyInstalledProjectIds: {for (final d in added) d.project.id},
      );
      missing.addAll(result.missing);
      for (final dep in result.found) {
        final place = _place(
          dep.project.projectType,
          dep.version.primaryFile.filename,
        );
        if (taken.add(place)) {
          added.add(dep);
        } else {
          missing.add(dep.project.title);
        }
      }
    }
    return (added, missing.toList());
  }
}
