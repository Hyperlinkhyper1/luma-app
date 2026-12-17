import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';

import '../../../../../l10n/current_l.dart';
import '../minecraft_launcher_repository.dart';
import 'download_manager.dart';
import 'mc_paths.dart';
import 'safe_path.dart';

class ModpackImportException implements Exception {
  ModpackImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Imports a `.mrpack` file: creates a new instance from its declared
/// Minecraft version + loader, downloads every file `modrinth.index.json`
/// lists (via [DownloadManager], same as any other batch of game files),
/// then extracts the `overrides/`/`client-overrides/` folders on top.
class ModpackImporter {
  const ModpackImporter._();

  /// Modrinth's `.mrpack` specification restricts remote file downloads to a
  /// small set of trusted HTTPS hosts (plus GitHub's asset redirect hosts).
  static const allowedDownloadHosts = <String>{
    'cdn.modrinth.com',
    'github.com',
    'raw.githubusercontent.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
    'gitlab.com',
  };

  static const _maxArchiveEntries = 10000;
  static const _maxUnpackedBytes = 1024 * 1024 * 1024;
  static final _sha1Hex = RegExp(r'^[0-9a-fA-F]{40}$');
  static final _sha512Hex = RegExp(r'^[0-9a-fA-F]{128}$');

  static bool isAllowedDownloadUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    return uri != null &&
        uri.scheme == 'https' &&
        uri.userInfo.isEmpty &&
        allowedDownloadHosts.contains(uri.host.toLowerCase());
  }

  static Future<String> importMrpack({
    required MinecraftLauncherRepository repository,
    required File mrpackFile,
    void Function(String status, double? fraction)? onStatus,
  }) async {
    onStatus?.call(currentL.mcModpackReading, null);
    final archive = ZipDecoder().decodeBytes(await mrpackFile.readAsBytes());
    if (archive.files.length > _maxArchiveEntries) {
      throw ModpackImportException(currentL.mcModpackNotValid);
    }
    final indexEntry = archive.files.where((f) => f.name == 'modrinth.index.json').firstOrNull;
    if (indexEntry == null || !indexEntry.isFile || indexEntry.isSymbolicLink) {
      throw ModpackImportException(currentL.mcModpackNotValid);
    }
    final index = jsonDecode(utf8.decode(indexEntry.content as List<int>)) as Map<String, dynamic>;

    final dependencies = (index['dependencies'] as Map<String, dynamic>?) ?? const {};
    final mcVersion = dependencies['minecraft'] as String?;
    if (mcVersion == null) {
      throw ModpackImportException(currentL.mcModpackNoMinecraftVersion);
    }

    var loader = 'vanilla';
    String? loaderVersion;
    for (final entry in dependencies.entries) {
      switch (entry.key) {
        case 'fabric-loader':
          loader = 'fabric';
          loaderVersion = entry.value as String;
        case 'forge':
          loader = 'forge';
          loaderVersion = entry.value as String;
        case 'neoforge':
          loader = 'neoforge';
          loaderVersion = entry.value as String;
        case 'quilt-loader':
          loader = 'quilt';
          loaderVersion = entry.value as String;
      }
    }

    final name = index['name'] as String? ?? currentL.mcModpackDefaultName;
    final instanceId = await repository.createInstance(
      name: name,
      versionId: mcVersion,
      loader: loader,
      loaderVersion: loaderVersion,
    );
    final instanceDir = await McPaths.instanceDir(instanceId);

    final files = (index['files'] as List?) ?? const [];
    final downloadItems = <DownloadItem>[];
    final toRecord = <(String relPath, String? sha1)>[];

    for (final entry in files) {
      final map = entry as Map<String, dynamic>;
      final relPath = map['path'] as String;
      final downloads = (map['downloads'] as List).cast<String>();
      if (downloads.isEmpty) continue;
      final destPath = safeJoin(instanceDir.path, relPath);
      if (destPath == null) continue;
      final allowedUrl = downloads.where(isAllowedDownloadUrl).firstOrNull;
      if (allowedUrl == null) {
        throw ModpackImportException(currentL.mcModpackNotValid);
      }
      final hashes = map['hashes'] as Map<String, dynamic>?;
      final rawSha1 = hashes?['sha1'] as String?;
      final rawSha512 = hashes?['sha512'] as String?;
      final sha1 = rawSha1 != null && _sha1Hex.hasMatch(rawSha1.trim())
          ? rawSha1.trim().toLowerCase()
          : null;
      final sha512 = rawSha512 != null && _sha512Hex.hasMatch(rawSha512.trim())
          ? rawSha512.trim().toLowerCase()
          : null;
      if (sha1 == null && sha512 == null) {
        throw ModpackImportException(currentL.mcModpackNotValid);
      }
      final size = (map['fileSize'] as num?)?.toInt();
      downloadItems.add(DownloadItem(
        url: allowedUrl,
        destPath: destPath,
        sha1: sha1,
        sha512: sha512,
        size: size,
        label: relPath.split('/').last,
        allowedHosts: allowedDownloadHosts,
      ));
      toRecord.add((relPath, sha1));
    }

    if (downloadItems.isNotEmpty) {
      onStatus?.call(currentL.mcModpackDownloadingFiles, 0);
      await DownloadManager.instance.downloadAll(
        downloadItems,
        onProgress: (p) => onStatus?.call(
          currentL.mcModpackDownloadingFilesProgress('${p.filesDone}', '${p.filesTotal}'),
          p.fraction,
        ),
      );
    }

    onStatus?.call(currentL.mcModpackExtractingOverrides, null);
    const overridePrefixes = ['overrides/', 'client-overrides/'];
    var totalUnpacked = 0;
    for (final entry in archive.files) {
      if (!entry.isFile || entry.isSymbolicLink) continue;
      String? relative;
      for (final prefix in overridePrefixes) {
        if (entry.name.startsWith(prefix)) {
          relative = entry.name.substring(prefix.length);
          break;
        }
      }
      if (relative == null || relative.isEmpty) continue;
      final resolved = safeJoin(instanceDir.path, relative);
      if (resolved == null) continue;
      if (entry.size > _maxUnpackedBytes) {
        throw ModpackImportException(currentL.mcModpackNotValid);
      }
      final content = entry.content as List<int>;
      totalUnpacked += content.length;
      if (totalUnpacked > _maxUnpackedBytes) {
        throw ModpackImportException(currentL.mcModpackNotValid);
      }
      final outFile = File(resolved);
      await outFile.parent.create(recursive: true);
      await outFile.writeAsBytes(content);
    }

    onStatus?.call(currentL.mcModpackRecording, null);
    for (final (relPath, sha1) in toRecord) {
      final segments = relPath.split('/');
      final kind = _kindForFolder(segments.first);
      if (kind == null) continue; // not under a recognized content folder
      await repository.recordInstalledContent(
        instanceId: instanceId,
        fileName: segments.last,
        sha1: sha1,
        kind: kind,
      );
    }

    onStatus?.call(currentL.mcModpackDone, 1);
    return instanceId;
  }

  static String? _kindForFolder(String folder) => switch (folder) {
        'mods' => 'mod',
        'resourcepacks' => 'resourcepack',
        'shaderpacks' => 'shader',
        'datapacks' => 'datapack',
        _ => null,
      };
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
