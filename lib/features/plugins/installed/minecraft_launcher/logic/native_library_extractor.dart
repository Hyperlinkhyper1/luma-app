import 'dart:io';

import 'package:archive/archive_io.dart';

import 'library_resolver.dart';
import 'mc_paths.dart';
import 'safe_path.dart';

/// Unzips each native-classifier library (LWJGL natives etc.) into the
/// `natives/` folder luma keeps for the instance right before launch, skipping any entry path
/// that starts with one of the library's `extract.exclude` prefixes (almost
/// always `META-INF/`, to avoid clobbering signature files across jars).
///
/// The folder is wiped and recreated on every launch since native jars can
/// change between launches (e.g. after switching Minecraft/loader version).
class NativeLibraryExtractor {
  const NativeLibraryExtractor._();

  static const _maxEntriesPerJar = 2000;
  static const _maxUnpackedBytes = 256 * 1024 * 1024;

  static Future<Directory> extractAll(
    String instanceId,
    List<ResolvedLibrary> libraries,
  ) async {
    final nativesDir = await McPaths.ownSubDir(instanceId, 'natives');
    if (await nativesDir.exists()) {
      await nativesDir.delete(recursive: true);
    }
    await nativesDir.create(recursive: true);

    final librariesDir = await McPaths.libraries();
    var totalUnpacked = 0;

    for (final lib in libraries.where((l) => l.isNative)) {
      final jarPath = safeJoin(librariesDir.path, lib.mavenPath);
      if (jarPath == null) continue;
      final jarFile = File(jarPath);
      if (!await jarFile.exists()) continue;

      final archive = ZipDecoder().decodeBytes(await jarFile.readAsBytes());
      if (archive.files.length > _maxEntriesPerJar) {
        throw const FormatException('Native library archive has too many entries.');
      }
      for (final entry in archive) {
        if (!entry.isFile || entry.isSymbolicLink) continue;
        if (lib.extractExclude.any((prefix) => entry.name.startsWith(prefix))) {
          continue;
        }
        final resolved = safeJoin(nativesDir.path, entry.name);
        if (resolved == null) continue;
        if (entry.size > _maxUnpackedBytes) {
          throw const FormatException('Native library entry exceeds size limit.');
        }
        final content = entry.content as List<int>;
        totalUnpacked += content.length;
        if (totalUnpacked > _maxUnpackedBytes) {
          throw const FormatException('Native libraries exceed unpacked size limit.');
        }
        final outFile = File(resolved);
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(content);
      }
    }

    return nativesDir;
  }
}
