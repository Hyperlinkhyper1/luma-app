import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../../../../l10n/current_l.dart';
import '../minecraft_launcher_repository.dart';
import 'content_api.dart';
import 'download_manager.dart';
import 'instance_share.dart';
import 'launcher_storage.dart';
import 'loader_versions.dart';
import 'mc_paths.dart';
import 'mod_installer.dart';
import 'modrinth_api_client.dart';
import 'safe_path.dart';

/// Why a file on the list can't be downloaded here.
enum ShareProblem {
  /// The catalogue no longer has it.
  gone,

  /// It is on CurseForge, and there is no API key on this device.
  needsKey,

  /// Its author only allows downloads on the CurseForge site.
  curseForgeOnly,
}

/// A listed file with what the catalogue says about it. Everything that is
/// shown, downloaded and recorded comes from here, not from the shared file.
class ResolvedContent {
  const ResolvedContent({
    required this.shared,
    required this.project,
    required this.version,
    required this.file,
  });

  final SharedContent shared;
  final ModrinthProject project;
  final ModrinthVersion version;
  final ModrinthVersionFile file;
}

class UnavailableContent {
  const UnavailableContent(this.shared, this.problem, {this.pageUrl});
  final SharedContent shared;
  final ShareProblem problem;
  final String? pageUrl;
}

class ResolvedShare {
  const ResolvedShare({required this.items, required this.unavailable});
  final List<ResolvedContent> items;
  final List<UnavailableContent> unavailable;

  int get totalBytes => items.fold(0, (sum, item) => sum + item.file.size);
  int get needingKey =>
      unavailable.where((u) => u.problem == ShareProblem.needsKey).length;
}

typedef ShareDownloader =
    Future<void> Function(
      List<DownloadItem> items, {
      void Function(DownloadBatchProgress)? onProgress,
    });

/// Rebuilds the instance a Luma file describes, by downloading every listed
/// version from Modrinth or CurseForge.
class InstanceShareImporter {
  const InstanceShareImporter._();

  /// Looks every file up. A CurseForge file that can't be fetched from there
  /// is taken from Modrinth when the very same file is there too. Throws when
  /// a catalogue can't be reached.
  static Future<ResolvedShare> resolve(
    SharedInstance share, {
    ShareCatalogue catalogue = const ShareCatalogue(),
  }) async {
    final fromModrinth = <String>[];
    final fromCurseForge = <String>[];
    for (final item in share.content) {
      (item.source == ContentSource.curseforge ? fromCurseForge : fromModrinth)
          .add(item.versionId);
    }

    final hasKey =
        fromCurseForge.isEmpty || await catalogue.hasCurseForgeKey();
    final versions = <String, ModrinthVersion>{
      for (final version in await catalogue.modrinthVersions(fromModrinth))
        version.id: version,
      if (hasKey)
        for (final version in await catalogue.curseForgeVersions(
          fromCurseForge,
        ))
          version.id: version,
    };

    ModrinthVersionFile? fileOf(ModrinthVersion? version, SharedContent item) {
      if (version == null || version.files.isEmpty) return null;
      final files = version.files;
      return files.where((f) => f.sha1 == item.sha1).firstOrNull ??
          files.where((f) => f.filename == item.fileName).firstOrNull ??
          version.primaryFile;
    }

    String? hashOf(SharedContent item) {
      final hash = item.sha1 ?? fileOf(versions[item.versionId], item)?.sha1;
      return hash == null || hash.isEmpty ? null : hash;
    }

    bool downloadable(SharedContent item) =>
        fileOf(versions[item.versionId], item)?.url.isNotEmpty ?? false;

    final missing = share.content.where((item) => !downloadable(item)).toList();
    final elsewhere = await catalogue.modrinthBySha1([
      for (final item in missing) ?hashOf(item),
    ]);

    final chosen = <SharedContent, ModrinthVersion>{
      for (final item in share.content)
        if (downloadable(item))
          item: versions[item.versionId]!
        else if (elsewhere[hashOf(item)] case final ModrinthVersion version)
          item: version,
    };
    final wanted = {
      for (final version in chosen.values) version.projectId,
      for (final item in missing)
        ?versions[item.versionId]?.projectId,
    };
    bool isCurseForge(String id) =>
        ContentSource.ofId(id) == ContentSource.curseforge;
    final projects = <String, ModrinthProject>{
      for (final project in await catalogue.modrinthProjects(
        wanted.where((id) => !isCurseForge(id)),
      ))
        project.id: project,
      if (wanted.any(isCurseForge))
        for (final project in await catalogue.curseForgeProjects(
          wanted.where(isCurseForge),
        ))
          project.id: project,
    };

    final items = <ResolvedContent>[];
    final unavailable = <UnavailableContent>[];
    for (final item in share.content) {
      final version = chosen[item];
      final file = fileOf(version, item);
      final project = projects[version?.projectId];
      if (version != null &&
          file != null &&
          file.url.isNotEmpty &&
          project != null) {
        items.add(
          ResolvedContent(
            shared: item,
            project: project,
            version: version,
            file: file,
          ),
        );
        continue;
      }
      final original = versions[item.versionId];
      final page = projects[original?.projectId];
      unavailable.add(
        UnavailableContent(
          item,
          item.source == ContentSource.modrinth
              ? ShareProblem.gone
              : !hasKey
              ? ShareProblem.needsKey
              : original == null
              ? ShareProblem.gone
              : ShareProblem.curseForgeOnly,
          pageUrl: page == null ? null : ContentApi.projectPageUrl(page),
        ),
      );
    }
    return ResolvedShare(items: items, unavailable: unavailable);
  }

  /// Creates the instance and downloads [resolved] into it. Files that did
  /// not come through are returned, and can be handed to [download] again.
  static Future<({String instanceId, List<ResolvedContent> failed})> import({
    required MinecraftLauncherRepository repository,
    required SharedInstance share,
    required ResolvedShare resolved,
    required String name,
    void Function(String status, double? fraction)? onStatus,
    ShareDownloader? downloader,
  }) async {
    var loaderVersion = share.loaderVersion;
    if (share.loader != 'vanilla' && loaderVersion == null) {
      loaderVersion = (await fetchLoaderVersions(
        share.loader,
        share.minecraftVersion,
      )).firstOrNull;
    }
    final instanceId = await repository.createInstance(
      name: name,
      versionId: share.minecraftVersion,
      loader: share.loader,
      loaderVersion: loaderVersion,
    );
    try {
      final failed = await download(
        repository: repository,
        instanceId: instanceId,
        items: resolved.items,
        onStatus: onStatus,
        downloader: downloader,
      );
      return (instanceId: instanceId, failed: failed);
    } catch (_) {
      await repository.deleteInstance(instanceId);
      await LauncherStorage.deleteInstanceFiles(instanceId);
      rethrow;
    }
  }

  /// Downloads [items] into an instance and lists the ones that arrived.
  /// Returns the others.
  static Future<List<ResolvedContent>> download({
    required MinecraftLauncherRepository repository,
    required String instanceId,
    required List<ResolvedContent> items,
    void Function(String status, double? fraction)? onStatus,
    ShareDownloader? downloader,
  }) async {
    final failed = <ResolvedContent>[];
    final targets = <String, (ResolvedContent, String)>{};
    for (final item in items) {
      final fileName = item.file.filename;
      final dir = await McPaths.instanceSubDir(
        instanceId,
        contentFolderFor(item.shared.kind),
      );
      final path = fileName.contains('/') || fileName.contains(r'\')
          ? null
          : safeJoin(dir.path, fileName);
      if (path == null) {
        failed.add(item);
      } else {
        targets.putIfAbsent(path.toLowerCase(), () => (item, path));
      }
    }

    var complete = true;
    if (targets.isNotEmpty) {
      onStatus?.call(
        currentL.mcShareDownloading('0', '${targets.length}'),
        0,
      );
      try {
        await (downloader ?? DownloadManager.instance.downloadAll)(
          [
            for (final (item, path) in targets.values)
              DownloadItem(
                url: item.file.url,
                destPath: path,
                sha1: _hashOf(item),
                size: item.file.size == 0 ? null : item.file.size,
                label: item.file.filename,
              ),
          ],
          onProgress: (p) => onStatus?.call(
            currentL.mcShareDownloading('${p.filesDone}', '${p.filesTotal}'),
            p.fraction,
          ),
        );
      } on DownloadManagerException {
        complete = false;
      }
    }

    for (final (item, path) in targets.values) {
      final file = File(path);
      if (!await _arrived(file, item, trusted: complete)) {
        failed.add(item);
        continue;
      }
      final id = await repository.recordInstalledContent(
        instanceId: instanceId,
        projectId: item.project.id,
        versionId: item.version.id,
        projectName: item.project.title,
        projectIconUrl: item.project.iconUrl,
        fileName: item.file.filename,
        sha1: _hashOf(item),
        kind: item.shared.kind,
      );
      if (!item.shared.enabled) {
        await file.rename('$path.disabled');
        await repository.setContentEnabled(id, false);
      }
    }
    return failed;
  }

  static String? _hashOf(ResolvedContent item) =>
      item.file.sha1.isEmpty ? null : item.file.sha1;

  /// The batch reports its failures as one error, so after one every file is
  /// checked: a full disk can leave half of one behind.
  static Future<bool> _arrived(
    File file,
    ResolvedContent item, {
    required bool trusted,
  }) async {
    if (!await file.exists()) return false;
    if (trusted) return true;
    final hash = _hashOf(item);
    final whole = hash != null
        ? (await sha1.bind(file.openRead()).first).toString() ==
              hash.toLowerCase()
        : await file.length() == item.file.size;
    if (!whole) await file.delete();
    return whole;
  }
}
