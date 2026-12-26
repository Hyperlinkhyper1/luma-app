import 'dart:async';

import '../data/minecraft_launcher_database.dart';
import 'content_api.dart';
import 'curseforge_api_client.dart';
import 'mod_dependency_resolver.dart';
import 'mod_install_flow.dart';
import 'mod_installer.dart';
import 'modrinth_api_client.dart';

/// One verified optimization mod recommendation ready for one-click install.
class RecommendedOptimizationMod {
  const RecommendedOptimizationMod({
    required this.hit,
    required this.project,
    required this.version,
    this.requiredDependencies = const [],
  });

  final ModrinthSearchHit hit;
  final ModrinthProject project;
  final ModrinthVersion version;
  final List<ResolvedDependency> requiredDependencies;
}

class _TimedValue<T> {
  const _TimedValue(this.value, this.storedAt);
  final T value;
  final DateTime storedAt;
}

/// Discovers and verifies optimization mods for a Minecraft instance.
///
/// Every returned recommendation is verified against:
/// - the instance's exact Minecraft version and mod loader (vanilla returns
///   nothing because vanilla cannot load mods),
/// - already-installed mods (by project id, SHA-1 lookup on Modrinth, and
///   normalized name/filename so manually dropped or CurseForge jars are
///   recognized too),
/// - Modrinth `incompatible` dependencies in BOTH directions (candidate ->
///   installed and installed -> candidate),
/// - mutually exclusive optimization groups (e.g. Sodium/Embeddium/Rubidium/
///   VulkanMod/OptiFine, Starlight/ScalableLux/Phosphor, Lithium/Canary/Radium,
///   Dynamic FPS/FPS Reducer),
/// - transitive `required` dependencies (all must exist for the instance's
///   version and loader, must not be disabled locally, and must not conflict),
/// - mutual compatibility across all returned recommendations so quick-adding
///   every suggested mod works without conflicts.
class OptimizationModRecommender {
  OptimizationModRecommender({
    DateTime Function()? clock,
    this.ttl = const Duration(minutes: 10),
    this.searchLimit = 30,
  }) : _clock = clock ?? DateTime.now;

  static final OptimizationModRecommender instance =
      OptimizationModRecommender();

  final DateTime Function() _clock;
  final Duration ttl;
  final int searchLimit;

  final Map<String, _TimedValue<List<ModrinthSearchHit>>> _searchCache = {};
  final Map<String, Future<List<ModrinthSearchHit>>> _searchInFlight = {};
  final Map<String, _TimedValue<ModrinthVersion?>> _sha1Cache = {};
  final Map<String, _TimedValue<ModrinthVersion?>> _versionCache = {};
  final Map<String, _TimedValue<List<ModrinthVersion>>> _projectVersionsCache =
      {};
  final Map<String, _TimedValue<ModrinthProject?>> _projectCache = {};

  /// Known well-tested optimization mods ordered by general usefulness and
  /// stability. Any other Modrinth optimization mod that passes all checks
  /// still appears after these, sorted by downloads.
  static const List<String> _curatedOrder = [
    'sodium',
    'embeddium',
    'lithium',
    'radium',
    'canary',
    'ferrite-core',
    'immediatelyfast',
    'entityculling',
    'modernfix',
    'moreculling',
    'dynamic-fps',
    'scalablelux',
    'starlight',
    'krypton',
    'badoptimizations',
    'noisium',
    'memoryleakfix',
    'fastload',
    'sodium-extra',
    'reeses-sodium-options',
    'c2me-fabric',
    'c2me-neoforge',
  ];

  static final Map<String, int> _curatedRank = {
    for (final (i, slug) in _curatedOrder.indexed) slug: i,
  };

  /// Projects often tagged `optimization` on Modrinth that are libraries,
  /// shader loaders, or menus rather than standalone optimization mods.
  static const Set<String> _excludedSlugs = {
    'fabric-api',
    'qsl',
    'qfapi',
    'forgified-fabric-api',
    'sinytra-connector',
    'cloth-config',
    'yacl',
    'architectury-api',
    'modmenu',
    'iris',
    'oculus',
    'indium',
    'optifabric',
    'optifine',
    'vulkanmod',
  };

  /// Mutually exclusive groups: installing two mods in the same group either
  /// crashes Minecraft or duplicates the exact same subsystem.
  static const Map<String, Set<String>> _conflictGroups = {
    'renderer': {
      'aanobbmi', // sodium
      'sk9rgfia', // embeddium
      'fm515jnw', // rubidium
      'kzwxhsjp', // vulkanmod
      'sodium',
      'embeddium',
      'rubidium',
      'magnesium',
      'xenon',
      'vulkanmod',
      'optifine',
      'optifabric',
      'canvas',
    },
    'lighting': {
      'h8caayzc', // starlight
      'ps1zyz6x', // scalablelux
      'heocdogw', // phosphor
      'starlight',
      'scalablelux',
      'phosphor',
      'radon',
    },
    'tick_engine': {
      'gvqqbuqz', // lithium
      'qa2hifss', // canary
      '2ecvyz49', // radium
      'lithium',
      'canary',
      'radium',
      'roadrunner',
    },
    'background_fps': {
      'lq3k71q1', // dynamic-fps
      'iz10hxdj', // fpsreducer
      'dynamicfps',
      'fpsreducer',
    },
  };

  /// Mods that replace OpenGL rendering in a way incompatible with Sodium
  /// addons and GL-hooking rendering optimizers.
  static const Set<String> _rendererHostileKeys = {
    'kzwxhsjp', // vulkanmod
    'vulkanmod',
    'optifine',
    'optifabric',
  };

  /// Rendering optimizers / addons that break alongside VulkanMod or OptiFine.
  static const Set<String> _glRenderingAddonKeys = {
    'aanobbmi', // sodium
    'sk9rgfia', // embeddium
    'fm515jnw', // rubidium
    '5zwdcrci', // immediatelyfast
    'ptjywjkn', // sodium-extra
    'bh5vjr1s', // reeses-sodium-options
    'orvt0mra', // indium
    'yl57xq9u', // iris
    'sodium',
    'embeddium',
    'rubidium',
    'immediatelyfast',
    'sodiumextra',
    'reesessodiumoptions',
    'indium',
    'iris',
    'oculus',
    'nvidium',
  };

  /// Stable fingerprint for deciding when an instance's recommendations need
  /// to be recomputed. Category changes are intentionally ignored.
  static String signatureFor(
    McInstance instance,
    List<McInstalledMod> installed,
  ) {
    final mods = [
      for (final item in installed)
        if (item.kind == 'mod')
          '${item.projectId ?? ''}|${item.versionId ?? ''}|'
              '${item.fileName.toLowerCase()}|${item.sha1 ?? ''}|'
              '${item.enabled ? 1 : 0}',
    ]..sort();
    return '${instance.versionId}::${instance.loader}::${mods.join(';')}';
  }

  /// Computes up to [limit] verified compatible optimization mod
  /// recommendations for [instance] given its currently [installed] content.
  Future<List<RecommendedOptimizationMod>> recommend({
    required McInstance instance,
    required List<McInstalledMod> installed,
    int limit = 6,
    bool forceRefresh = false,
  }) async {
    final loader = instance.loader.toLowerCase();
    if (loader.isEmpty || loader == 'vanilla' || limit <= 0) {
      return const [];
    }

    final installedMods = [
      for (final item in installed)
        if (item.kind == 'mod') item,
    ];

    final searchHits = await _searchOptimizationMods(
      gameVersion: instance.versionId,
      loader: loader,
      forceRefresh: forceRefresh,
    );
    if (searchHits.isEmpty) return const [];

    final state = await _analyzeInstalled(installedMods);
    final candidates = _rankCandidates(searchHits);

    final picked = <RecommendedOptimizationMod>[];
    final pickedProjectIds = <String>{};
    final pickedVersionIds = <String>{};
    final occupiedGroups = <String>{...state.occupiedGroups};
    final blockedProjectIds = <String>{...state.blockedProjectIds};
    final blockedVersionIds = <String>{...state.blockedVersionIds};
    var hasRendererHostile = state.hasRendererHostile;

    for (final hit in candidates) {
      if (picked.length >= limit) break;

      if (_isAlreadyInstalled(hit, state)) continue;
      if (blockedProjectIds.contains(hit.projectId)) continue;
      if (pickedProjectIds.contains(hit.projectId)) continue;

      final candidateKeys = _keysFor(
        projectId: hit.projectId,
        slug: hit.slug,
        name: hit.title,
      );
      final candidateGroups = _groupsForKeys(candidateKeys);
      if (candidateGroups.any(occupiedGroups.contains)) continue;
      if (hasRendererHostile && _matchesAny(candidateKeys, _glRenderingAddonKeys)) {
        continue;
      }

      final versions = await _getProjectVersions(
        hit.projectId,
        gameVersion: instance.versionId,
        loader: loader,
        forceRefresh: forceRefresh,
      );
      if (versions.isEmpty) continue;

      final compatibleVersions = [
        for (final v in versions)
          if (_versionMatchesInstance(v, instance.versionId, loader) &&
              !blockedVersionIds.contains(v.id) &&
              !_hasDirectConflict(
                v,
                enabledProjectIds: state.enabledProjectIds,
                enabledVersionIds: state.enabledVersionIds,
                pickedProjectIds: pickedProjectIds,
                pickedVersionIds: pickedVersionIds,
              ))
            v,
      ];
      if (compatibleVersions.isEmpty) continue;

      final best = ModInstallFlow.bestVersion(compatibleVersions);
      if (best == null) continue;

      if (_dependsOnDisabledMod(best, state)) continue;

      final depResolution = await _verifyDependencies(
        rootVersion: best,
        instance: instance,
        installed: installed,
        state: state,
        pickedProjectIds: pickedProjectIds,
        pickedVersionIds: pickedVersionIds,
        occupiedGroups: {...occupiedGroups, ...candidateGroups},
        blockedProjectIds: blockedProjectIds,
        blockedVersionIds: blockedVersionIds,
        hasRendererHostile:
            hasRendererHostile ||
            _matchesAny(candidateKeys, _rendererHostileKeys),
      );
      if (depResolution == null) continue;

      final project = await _getProject(hit.projectId);
      if (project == null) continue;

      picked.add(
        RecommendedOptimizationMod(
          hit: hit,
          project: project,
          version: best,
          requiredDependencies: depResolution,
        ),
      );

      pickedProjectIds.add(hit.projectId);
      pickedVersionIds.add(best.id);
      occupiedGroups.addAll(candidateGroups);
      if (_matchesAny(candidateKeys, _rendererHostileKeys)) {
        hasRendererHostile = true;
      }
      _recordIncompatibilities(
        best,
        blockedProjectIds: blockedProjectIds,
        blockedVersionIds: blockedVersionIds,
      );
      for (final dep in depResolution) {
        pickedProjectIds.add(dep.project.id);
        pickedVersionIds.add(dep.version.id);
        final depKeys = _keysFor(
          projectId: dep.project.id,
          slug: dep.project.slug,
          name: dep.project.title,
        );
        occupiedGroups.addAll(_groupsForKeys(depKeys));
        _recordIncompatibilities(
          dep.version,
          blockedProjectIds: blockedProjectIds,
          blockedVersionIds: blockedVersionIds,
        );
      }
    }

    return picked;
  }

  void clear() {
    _searchCache.clear();
    _searchInFlight.clear();
    _sha1Cache.clear();
    _versionCache.clear();
    _projectVersionsCache.clear();
    _projectCache.clear();
  }

  T? _fresh<T>(_TimedValue<T>? entry) {
    if (entry == null) return null;
    if (_clock().difference(entry.storedAt) >= ttl) return null;
    return entry.value;
  }

  Future<List<ModrinthSearchHit>> _searchOptimizationMods({
    required String gameVersion,
    required String loader,
    bool forceRefresh = false,
  }) {
    final key = '$gameVersion::$loader';
    if (!forceRefresh) {
      final cached = _fresh(_searchCache[key]);
      if (cached != null) return Future.value(cached);
      final pending = _searchInFlight[key];
      if (pending != null) return pending;
    }

    late final Future<List<ModrinthSearchHit>> future;
    future = () async {
      try {
        final result = await ModrinthApiClient.instance.search(
          projectType: 'mod',
          gameVersion: gameVersion,
          loader: loader,
          index: 'downloads',
          facets: const [
            ['categories:optimization'],
            ['client_side:required', 'client_side:optional'],
          ],
          limit: searchLimit,
        );
        _searchCache[key] = _TimedValue(result.hits, _clock());
        return result.hits;
      } finally {
        if (identical(_searchInFlight[key], future)) {
          _searchInFlight.remove(key);
        }
      }
    }();
    _searchInFlight[key] = future;
    return future;
  }

  List<ModrinthSearchHit> _rankCandidates(List<ModrinthSearchHit> hits) {
    final filtered = <ModrinthSearchHit>[];
    for (final hit in hits) {
      if (hit.clientSide == 'unsupported') continue;
      final slug = hit.slug.toLowerCase();
      if (_excludedSlugs.contains(slug)) continue;
      final isCurated = _curatedRank.containsKey(slug);
      if (!isCurated && hit.categories.contains('library')) continue;
      filtered.add(hit);
    }

    filtered.sort((a, b) {
      final rankA = _curatedRank[a.slug.toLowerCase()];
      final rankB = _curatedRank[b.slug.toLowerCase()];
      if (rankA != null && rankB != null) return rankA.compareTo(rankB);
      if (rankA != null) return -1;
      if (rankB != null) return 1;
      return b.downloads.compareTo(a.downloads);
    });
    return filtered;
  }

  Future<_InstalledModState> _analyzeInstalled(
    List<McInstalledMod> installedMods,
  ) async {
    final allProjectIds = <String>{};
    final allPlainNames = <String>{};
    final enabledProjectIds = <String>{};
    final enabledVersionIds = <String>{};
    final disabledProjectIds = <String>{};
    final occupiedGroups = <String>{};
    final blockedProjectIds = <String>{};
    final blockedVersionIds = <String>{};
    var hasRendererHostile = false;

    final hashesToLookup = <String>{};
    final modrinthVersionIdsToLookup = <String>{};
    final curseForgeVersionIdsToLookup = <String>{};
    final byHash = <String, List<McInstalledMod>>{};

    for (final item in installedMods) {
      final keys = _keysFor(
        projectId: item.projectId,
        name: item.projectName,
        fileName: item.fileName,
      );
      allPlainNames.addAll(keys);
      if (item.projectId != null) {
        allProjectIds.add(item.projectId!);
        if (item.enabled) {
          enabledProjectIds.add(item.projectId!);
        } else {
          disabledProjectIds.add(item.projectId!);
        }
      }
      if (item.enabled) {
        occupiedGroups.addAll(_groupsForKeys(keys));
        if (_matchesAny(keys, _rendererHostileKeys)) {
          hasRendererHostile = true;
        }
        final vid = item.versionId;
        if (vid != null && vid.isNotEmpty) {
          enabledVersionIds.add(vid);
          if (CurseForgeApiClient.isCurseForgeId(vid)) {
            curseForgeVersionIdsToLookup.add(vid);
          } else {
            modrinthVersionIdsToLookup.add(vid);
          }
        }
      }

      final sha1 = item.sha1?.toLowerCase();
      final needsHashResolution =
          sha1 != null &&
          sha1.isNotEmpty &&
          (item.projectId == null ||
              item.versionId == null ||
              CurseForgeApiClient.isCurseForgeId(item.projectId!));
      if (needsHashResolution) {
        hashesToLookup.add(sha1);
        byHash.putIfAbsent(sha1, () => []).add(item);
      }
    }

    if (hashesToLookup.isNotEmpty) {
      final resolvedByHash = await _lookupVersionsBySha1(hashesToLookup);
      for (final entry in resolvedByHash.entries) {
        final version = entry.value;
        if (version == null) continue;
        allProjectIds.add(version.projectId);
        final matchingItems = byHash[entry.key] ?? const [];
        final anyEnabled = matchingItems.any((item) => item.enabled);
        if (anyEnabled) {
          enabledProjectIds.add(version.projectId);
          enabledVersionIds.add(version.id);
          final keys = _keysFor(projectId: version.projectId);
          occupiedGroups.addAll(_groupsForKeys(keys));
          if (_matchesAny(keys, _rendererHostileKeys)) {
            hasRendererHostile = true;
          }
          _recordIncompatibilities(
            version,
            blockedProjectIds: blockedProjectIds,
            blockedVersionIds: blockedVersionIds,
          );
          modrinthVersionIdsToLookup.remove(version.id);
        } else if (!enabledProjectIds.contains(version.projectId)) {
          disabledProjectIds.add(version.projectId);
        }
      }
    }

    if (modrinthVersionIdsToLookup.isNotEmpty) {
      final resolved = await _lookupModrinthVersions(
        modrinthVersionIdsToLookup,
      );
      for (final version in resolved.values) {
        if (version == null) continue;
        _recordIncompatibilities(
          version,
          blockedProjectIds: blockedProjectIds,
          blockedVersionIds: blockedVersionIds,
        );
      }
    }

    for (final cfVersionId in curseForgeVersionIdsToLookup) {
      final version = await _lookupCurseForgeVersion(cfVersionId);
      if (version == null) continue;
      _recordIncompatibilities(
        version,
        blockedProjectIds: blockedProjectIds,
        blockedVersionIds: blockedVersionIds,
      );
    }

    return _InstalledModState(
      allProjectIds: allProjectIds,
      allPlainNames: allPlainNames,
      enabledProjectIds: enabledProjectIds,
      enabledVersionIds: enabledVersionIds,
      disabledProjectIds: disabledProjectIds,
      occupiedGroups: occupiedGroups,
      blockedProjectIds: blockedProjectIds,
      blockedVersionIds: blockedVersionIds,
      hasRendererHostile: hasRendererHostile,
    );
  }

  Future<Map<String, ModrinthVersion?>> _lookupVersionsBySha1(
    Set<String> hashes,
  ) async {
    final result = <String, ModrinthVersion?>{};
    final uncached = <String>[];
    for (final hash in hashes) {
      final entry = _sha1Cache[hash];
      if (entry != null && _clock().difference(entry.storedAt) < ttl) {
        result[hash] = entry.value;
      } else {
        uncached.add(hash);
      }
    }
    if (uncached.isEmpty) return result;
    try {
      final fetched = await ModrinthApiClient.instance.versionsFromSha1(
        uncached,
      );
      final now = _clock();
      for (final hash in uncached) {
        final version = fetched[hash];
        _sha1Cache[hash] = _TimedValue(version, now);
        if (version != null) {
          _versionCache[version.id] = _TimedValue(version, now);
        }
        result[hash] = version;
      }
    } catch (_) {
      // Best-effort hash enrichment: continue with known metadata.
    }
    return result;
  }

  Future<Map<String, ModrinthVersion?>> _lookupModrinthVersions(
    Set<String> ids,
  ) async {
    final result = <String, ModrinthVersion?>{};
    final uncached = <String>[];
    for (final id in ids) {
      final entry = _versionCache[id];
      if (entry != null && _clock().difference(entry.storedAt) < ttl) {
        result[id] = entry.value;
      } else {
        uncached.add(id);
      }
    }
    if (uncached.isEmpty) return result;
    try {
      final fetched = await ModrinthApiClient.instance.getVersions(uncached);
      final byId = {for (final v in fetched) v.id: v};
      final now = _clock();
      for (final id in uncached) {
        final version = byId[id];
        _versionCache[id] = _TimedValue(version, now);
        result[id] = version;
      }
    } catch (_) {
      // Best-effort version lookup.
    }
    return result;
  }

  Future<ModrinthVersion?> _lookupCurseForgeVersion(String id) async {
    final entry = _versionCache[id];
    if (entry != null && _clock().difference(entry.storedAt) < ttl) {
      return entry.value;
    }
    try {
      final version = await ContentApi.getVersion(id);
      _versionCache[id] = _TimedValue(version, _clock());
      return version;
    } catch (_) {
      return null;
    }
  }

  Future<List<ModrinthVersion>> _getProjectVersions(
    String projectId, {
    required String gameVersion,
    required String loader,
    bool forceRefresh = false,
  }) async {
    final key = '$projectId::$gameVersion::$loader';
    if (!forceRefresh) {
      final cached = _fresh(_projectVersionsCache[key]);
      if (cached != null) return cached;
    }
    try {
      final versions = await ModrinthApiClient.instance.getProjectVersions(
        projectId,
        gameVersion: gameVersion,
        loader: loader,
      );
      final now = _clock();
      _projectVersionsCache[key] = _TimedValue(versions, now);
      for (final v in versions) {
        _versionCache[v.id] = _TimedValue(v, now);
      }
      return versions;
    } catch (_) {
      return const [];
    }
  }

  Future<ModrinthProject?> _getProject(String projectId) async {
    final entry = _projectCache[projectId];
    if (entry != null && _clock().difference(entry.storedAt) < ttl) {
      return entry.value;
    }
    try {
      final project = await ModrinthApiClient.instance.getProject(projectId);
      _projectCache[projectId] = _TimedValue(project, _clock());
      return project;
    } catch (_) {
      return null;
    }
  }

  Future<List<ResolvedDependency>?> _verifyDependencies({
    required ModrinthVersion rootVersion,
    required McInstance instance,
    required List<McInstalledMod> installed,
    required _InstalledModState state,
    required Set<String> pickedProjectIds,
    required Set<String> pickedVersionIds,
    required Set<String> occupiedGroups,
    required Set<String> blockedProjectIds,
    required Set<String> blockedVersionIds,
    required bool hasRendererHostile,
  }) async {
    final hasRequired = rootVersion.dependencies.any(
      (d) => d.dependencyType == 'required',
    );
    if (!hasRequired) return const [];

    final DependencyResolution resolved;
    try {
      resolved = await ModDependencyResolver.resolveRequired(
        rootVersion: rootVersion,
        gameVersion: instance.versionId,
        loader: instance.loader,
        accepts: (project, _) =>
            modrinthProjectTypes.containsKey(project.projectType),
        installed: installed,
        alreadyInstalledProjectIds: state.allProjectIds,
      );
    } catch (_) {
      return null;
    }

    if (resolved.missing.isNotEmpty) return null;

    final depProjectIds = {
      rootVersion.projectId,
      for (final d in resolved.found) d.project.id,
    };
    final depVersionIds = {
      rootVersion.id,
      for (final d in resolved.found) d.version.id,
    };

    if (_hasDirectConflict(
      rootVersion,
      enabledProjectIds: state.enabledProjectIds,
      enabledVersionIds: state.enabledVersionIds,
      pickedProjectIds: {
        ...pickedProjectIds,
        for (final d in resolved.found) d.project.id,
      },
      pickedVersionIds: {
        ...pickedVersionIds,
        for (final d in resolved.found) d.version.id,
      },
    )) {
      return null;
    }

    for (final dep in resolved.found) {
      if (blockedProjectIds.contains(dep.project.id)) return null;
      if (blockedVersionIds.contains(dep.version.id)) return null;
      if (_dependsOnDisabledMod(dep.version, state)) return null;

      final depKeys = _keysFor(
        projectId: dep.project.id,
        slug: dep.project.slug,
        name: dep.project.title,
      );
      if (_groupsForKeys(depKeys).any(occupiedGroups.contains)) return null;
      if (hasRendererHostile && _matchesAny(depKeys, _glRenderingAddonKeys)) {
        return null;
      }

      if (_hasDirectConflict(
        dep.version,
        enabledProjectIds: state.enabledProjectIds,
        enabledVersionIds: state.enabledVersionIds,
        pickedProjectIds: {...pickedProjectIds, ...depProjectIds},
        pickedVersionIds: {...pickedVersionIds, ...depVersionIds},
      )) {
        return null;
      }
    }

    return resolved.found;
  }

  static bool _versionMatchesInstance(
    ModrinthVersion version,
    String gameVersion,
    String loader,
  ) =>
      version.files.isNotEmpty &&
      version.primaryFile.url.isNotEmpty &&
      version.gameVersions.contains(gameVersion) &&
      version.loaders.any((l) => l.toLowerCase() == loader);

  static bool _hasDirectConflict(
    ModrinthVersion version, {
    required Set<String> enabledProjectIds,
    required Set<String> enabledVersionIds,
    required Set<String> pickedProjectIds,
    required Set<String> pickedVersionIds,
  }) {
    for (final dep in version.dependencies) {
      if (dep.dependencyType != 'incompatible') continue;
      final pid = dep.projectId;
      if (pid != null &&
          (enabledProjectIds.contains(pid) || pickedProjectIds.contains(pid))) {
        return true;
      }
      final vid = dep.versionId;
      if (vid != null &&
          (enabledVersionIds.contains(vid) || pickedVersionIds.contains(vid))) {
        return true;
      }
    }
    return false;
  }

  static bool _dependsOnDisabledMod(
    ModrinthVersion version,
    _InstalledModState state,
  ) {
    for (final dep in version.dependencies) {
      if (dep.dependencyType != 'required') continue;
      final pid = dep.projectId;
      if (pid != null &&
          state.disabledProjectIds.contains(pid) &&
          !state.enabledProjectIds.contains(pid)) {
        return true;
      }
    }
    return false;
  }

  static void _recordIncompatibilities(
    ModrinthVersion version, {
    required Set<String> blockedProjectIds,
    required Set<String> blockedVersionIds,
  }) {
    for (final dep in version.dependencies) {
      if (dep.dependencyType != 'incompatible') continue;
      if (dep.projectId != null) blockedProjectIds.add(dep.projectId!);
      if (dep.versionId != null) blockedVersionIds.add(dep.versionId!);
    }
  }

  static bool _isAlreadyInstalled(
    ModrinthSearchHit hit,
    _InstalledModState state,
  ) {
    if (state.allProjectIds.contains(hit.projectId)) return true;
    final slugKey = plainName(hit.slug);
    final titleKey = plainName(hit.title);
    if (slugKey.isNotEmpty && state.allPlainNames.contains(slugKey)) {
      return true;
    }
    if (titleKey.isNotEmpty && state.allPlainNames.contains(titleKey)) {
      return true;
    }
    return false;
  }

  static Set<String> _keysFor({
    String? projectId,
    String? slug,
    String? name,
    String? fileName,
  }) {
    final keys = <String>{};
    if (projectId != null && projectId.isNotEmpty) {
      keys.add(projectId.toLowerCase());
    }
    if (slug != null) {
      final p = plainName(slug);
      if (p.isNotEmpty) keys.add(p);
    }
    if (name != null) {
      final p = plainName(name);
      if (p.isNotEmpty) keys.add(p);
    }
    if (fileName != null) {
      final stem = fileStemPlain(fileName);
      if (stem.isNotEmpty) keys.add(stem);
    }
    return keys;
  }

  static Set<String> _groupsForKeys(Set<String> keys) {
    final groups = <String>{};
    for (final entry in _conflictGroups.entries) {
      if (_matchesAny(keys, entry.value)) {
        groups.add(entry.key);
      }
    }
    return groups;
  }

  static bool _matchesAny(Set<String> keys, Set<String> targets) =>
      keys.any(targets.contains);

  /// Normalizes a mod title or slug for duplicate/conflict matching, stripping
  /// parenthetical loader tags and punctuation.
  static String plainName(String raw) => raw
      .toLowerCase()
      .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

  static const Set<String> _loaderTokens = {
    'fabric',
    'forge',
    'neoforge',
    'quilt',
    'minecraft',
    'mc',
    'mod',
  };

  /// Extracts a normalized mod name from a jar filename such as
  /// `sodium-fabric-0.6.5+mc1.21.4.jar` -> `sodium` or
  /// `OptiFine_1.20.4_HD_U_I7.jar` -> `optifine`.
  static String fileStemPlain(String fileName) {
    var base = fileName.trim().toLowerCase();
    if (base.endsWith('.disabled')) {
      base = base.substring(0, base.length - 9);
    }
    if (base.endsWith('.jar') || base.endsWith('.zip')) {
      base = base.substring(0, base.length - 4);
    }
    final tokens = base.split(RegExp(r'[-_\s+]+'));
    final kept = <String>[];
    for (final token in tokens) {
      if (token.isEmpty) continue;
      if (RegExp(r'^(?:mc|v)?\d').hasMatch(token)) break;
      if (_loaderTokens.contains(token)) continue;
      kept.add(token);
    }
    return plainName(kept.join());
  }
}

class _InstalledModState {
  const _InstalledModState({
    required this.allProjectIds,
    required this.allPlainNames,
    required this.enabledProjectIds,
    required this.enabledVersionIds,
    required this.disabledProjectIds,
    required this.occupiedGroups,
    required this.blockedProjectIds,
    required this.blockedVersionIds,
    required this.hasRendererHostile,
  });

  final Set<String> allProjectIds;
  final Set<String> allPlainNames;
  final Set<String> enabledProjectIds;
  final Set<String> enabledVersionIds;
  final Set<String> disabledProjectIds;
  final Set<String> occupiedGroups;
  final Set<String> blockedProjectIds;
  final Set<String> blockedVersionIds;
  final bool hasRendererHostile;
}
