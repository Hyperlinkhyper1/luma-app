import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../../../../profiles/luma_profiles.dart';
import '../../../../../l10n/current_l.dart';

/// A linked instance's folder was moved or deleted outside luma.
class LinkedFolderMissingException implements Exception {
  const LinkedFolderMissingException(this.path);
  final String path;

  @override
  String toString() => currentL.mcLinkedFolderMissingBody(path);
}

/// Resolves the on-disk layout under `<app support dir>/minecraft/`, shared
/// by every piece of download/launch logic in this plugin. This whole tree is
/// excluded from [StorageGuardService]'s cap and from sync (see
/// `_excludedDirNames` in storage_guard.dart) since it holds large,
/// device-specific game files rather than user data.
class McPaths {
  const McPaths._();

  static Future<Directory> _ensure(String relative) async =>
      _ensureIn(await getApplicationSupportDirectory(), relative);

  static Future<Directory> _ensureShared(String relative) async =>
      _ensureIn(await getSharedSupportDirectory(), relative);

  static Future<Directory> _ensureIn(Directory support, String relative) async {
    final dir = Directory(
        '${support.path}${Platform.pathSeparator}minecraft${Platform.pathSeparator}$relative');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// What belongs to the account: instances, settings, skins and the wardrobe.
  static Future<Directory> root() => _ensure('');

  /// The game's own files, which every account on this device uses.
  static Future<Directory> sharedRoot() => _ensureShared('');
  static Future<Directory> versions() => _ensureShared('versions');
  static Future<Directory> libraries() => _ensureShared('libraries');
  static Future<Directory> assetsRoot() => _ensureShared('assets');
  static Future<Directory> assetsIndexes() => _ensureShared('assets${Platform.pathSeparator}indexes');
  static Future<Directory> assetsObjects() => _ensureShared('assets${Platform.pathSeparator}objects');
  static Future<Directory> runtimes() => _ensureShared('runtimes');
  static Future<Directory> client() => _ensureShared('client');
  static Future<Directory> keyArt() => _ensureShared('key_art');
  static Future<Directory> instancesRoot() => _ensure('instances');

  /// Rejects any id that could act as a path segment escape (`..`, slashes,
  /// drive letters). Version ids come from a downloaded manifest and Forge/
  /// NeoForge installer output; instance ids are locally generated hex — but
  /// validating both keeps every McPaths caller traversal-safe by
  /// construction.
  static String _safeSegment(String segment) {
    if (segment.isEmpty ||
        segment == '.' ||
        segment == '..' ||
        segment.contains('/') ||
        segment.contains('\\') ||
        segment.contains(':')) {
      throw ArgumentError.value(segment, 'segment', 'Unsafe path segment');
    }
    return segment;
  }

  static Future<Directory> versionDir(String versionId) =>
      _ensureShared('versions${Platform.pathSeparator}${_safeSegment(versionId)}');

  /// Game folders of linked instances by instance id. The repository fills
  /// this in before it hands out an instance, so nobody holding one can look
  /// up its folder too early.
  static final Map<String, String> _linked = {};

  static void setLinkedFolder(String instanceId, String? path) {
    if (path == null) {
      _linked.remove(instanceId);
    } else {
      _linked[instanceId] = path;
    }
  }

  /// One spelling per folder, without a separator at the end, so paths inside
  /// it can be cut off by length and two links to it can be compared.
  static String normalizeFolder(Directory dir) {
    var path = dir.absolute.path;
    if (Platform.isWindows) path = path.replaceAll('/', r'\');
    while (path.length > 3 && path.endsWith(Platform.pathSeparator)) {
      path = path.substring(0, path.length - 1);
    }
    return path;
  }

  /// The folder the game runs in: luma's own, or the other launcher's for a
  /// linked instance. A linked folder that is gone is never created again.
  static Future<Directory> instanceDir(String instanceId) async {
    final linked = _linked[instanceId];
    if (linked == null) return ownDir(instanceId);
    final dir = Directory(linked);
    if (!await dir.exists()) throw LinkedFolderMissingException(linked);
    return dir;
  }

  static Future<Directory> instanceSubDir(String instanceId, String sub) async {
    final segment = _safeSegment(sub);
    final parent = await instanceDir(instanceId);
    final dir = Directory('${parent.path}${Platform.pathSeparator}$segment');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// luma's folder for an instance, also when it is linked. Anything only
  /// luma needs (logs, natives, icons) goes here, and this is the only
  /// instance folder that may ever be deleted.
  static Future<Directory> ownDir(String instanceId) =>
      _ensure('instances${Platform.pathSeparator}${_safeSegment(instanceId)}');

  static Future<Directory> ownSubDir(String instanceId, String sub) => _ensure(
      'instances${Platform.pathSeparator}${_safeSegment(instanceId)}${Platform.pathSeparator}${_safeSegment(sub)}');
}
