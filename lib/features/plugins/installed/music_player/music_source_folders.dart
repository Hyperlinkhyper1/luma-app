import 'dart:io';
import 'dart:math' as math;

import 'music_source.dart';
import 'music_track.dart';

/// The desktop half of the library (Windows/Linux): walk the user's Music
/// folder — plus OneDrive's when present — and any folder the user adds.
/// Mirrors `FolderGallerySource`: batched stats because each awaited
/// `stat()` costs about a millisecond of pure latency on Windows, yields
/// every [_progressStride] files so a multi-thousand-file walk never
/// starves the frame, and refuses a list of folders that are never music.
///
/// OneDrive placeholders stat fine (the real size without downloading),
/// but reading tags from one would fetch it — so cloud-only files are
/// listed with filename-derived titles and no cover, exactly like the
/// gallery refuses to download a photo for a thumbnail.
class FolderMusicSource extends MusicSource {
  final List<String> _customRoots = [];
  bool _disposed = false;

  static const _maxDepth = 8;
  static const _progressStride = 64;
  static const _statBatch = 24;

  @override
  Future<MusicAccess> requestAccess() async =>
      _scanRoots().isEmpty ? MusicAccess.unsupported : MusicAccess.granted;

  @override
  bool get supportsCustomFolders => true;

  @override
  List<String> get customRoots => List.unmodifiable(_customRoots);

  @override
  void restoreRoots(List<String> paths) {
    _customRoots
      ..clear()
      ..addAll(paths.where((p) => p.trim().isNotEmpty));
  }

  @override
  Future<void> addRoot(String path) async {
    final normalised = _trimTrailingSeparator(path);
    if (normalised.isEmpty || _customRoots.contains(normalised)) return;
    _customRoots.add(normalised);
  }

  @override
  Future<void> removeRoot(String path) async {
    _customRoots.remove(_trimTrailingSeparator(path));
  }

  /// The folders scanned without the user asking for anything: Music, and
  /// the OneDrive redirect Windows applies to it on many machines (an
  /// empty local Music folder with the real library in OneDrive).
  List<Directory> _defaultRoots() {
    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        '';
    if (home.isEmpty) return const [];
    final separator = Platform.pathSeparator;
    final candidates = [
      '$home${separator}Music',
      '$home${separator}OneDrive${separator}Music',
    ];
    return [
      for (final path in candidates)
        if (Directory(path).existsSync()) Directory(path),
    ];
  }

  List<Directory> _scanRoots() => [
        ..._defaultRoots(),
        for (final path in _customRoots)
          if (Directory(path).existsSync()) Directory(path),
      ];

  @override
  Future<List<MusicFileEntry>> load({MusicScanProgress? onProgress}) async {
    final seen = <String>{};
    final items = <MusicFileEntry>[];
    onProgress?.call(0, null);
    for (final root in _scanRoots()) {
      await _walk(root, root, 0, seen, items, onProgress);
    }
    onProgress?.call(items.length, items.length);
    return items;
  }

  Future<void> _walk(
    Directory root,
    Directory directory,
    int depth,
    Set<String> seen,
    List<MusicFileEntry> into,
    MusicScanProgress? onProgress,
  ) async {
    if (depth > _maxDepth) return;

    final List<FileSystemEntity> entries;
    try {
      entries = await directory.list(followLinks: false).toList();
    } on FileSystemException {
      return;
    }

    var sinceYield = 0;
    Future<void> breathe() async {
      onProgress?.call(into.length, null);
      await Future<void>.delayed(Duration.zero);
    }

    final subDirectories = <Directory>[];
    final candidates = <File>[];

    for (final entry in entries) {
      final name = _basename(entry.path);
      if (name.startsWith('.')) continue;
      if (entry is Directory) {
        if (!isSkippedMusicFolder(name)) subDirectories.add(entry);
        continue;
      }
      if (entry is! File) continue;
      if (!isMusicFileName(name)) continue;
      if (!seen.add(entry.path)) continue;
      candidates.add(entry);
    }

    for (var start = 0; start < candidates.length; start += _statBatch) {
      final end = math.min(start + _statBatch, candidates.length);
      final batch = candidates.sublist(start, end);
      final stats = await Future.wait([for (final f in batch) _quietStat(f)]);
      for (var i = 0; i < batch.length; i++) {
        final stat = stats[i];
        if (stat == null || stat.size <= 0) continue;
        into.add(MusicFileEntry(
          path: batch[i].path,
          folder: _folderFor(root, batch[i].path),
          sizeBytes: stat.size,
          modifiedMs: stat.modified.millisecondsSinceEpoch,
        ));
        if (into.length % _progressStride == 0) {
          await breathe();
          sinceYield = 0;
        }
      }
      sinceYield += batch.length;
    }

    for (final subDirectory in subDirectories) {
      if (_disposed) return;
      await _walk(root, subDirectory, depth + 1, seen, into, onProgress);
      if (++sinceYield >= _progressStride) {
        await breathe();
        sinceYield = 0;
      }
    }
  }

  static Future<FileStat?> _quietStat(File file) async {
    try {
      return await file.stat();
    } on FileSystemException {
      return null;
    }
  }

  /// Folders never worth walking for music (mirrors the gallery's list,
  /// trimmed to what can contain audio by the thousand for other reasons).
  static const skippedFolders = {
    'appdata',
    'programdata',
    'program files',
    'program files (x86)',
    'windows',
    '\$recycle.bin',
    'system volume information',
    'cache',
    'caches',
    '.cache',
    'temp',
    'tmp',
    'logs',
    '.minecraft',
    'node_modules',
    '.git',
    '.gradle',
    '.idea',
    '.vscode',
    'venv',
    '.venv',
    'site-packages',
    'build',
    'obj',
    'target',
    'vendor',
  };

  static String _folderFor(Directory root, String filePath) {
    final rootParent = root.parent.path;
    final directory = _dirname(filePath).replaceAll('\\', '/');
    final parent = rootParent.replaceAll('\\', '/');
    if (directory.length > parent.length && directory.startsWith(parent)) {
      return _normalise(directory.substring(parent.length));
    }
    return _normalise(_basename(directory));
  }

  static String _normalise(String folder) =>
      folder.replaceAll('\\', '/').replaceAll(RegExp(r'^/+|/+$'), '');

  static String _basename(String path) {
    for (var i = path.length - 1; i >= 0; i--) {
      final unit = path.codeUnitAt(i);
      if (unit == 0x2F || unit == 0x5C) return path.substring(i + 1);
    }
    return path;
  }

  static String _dirname(String path) {
    for (var i = path.length - 1; i >= 0; i--) {
      final unit = path.codeUnitAt(i);
      if (unit == 0x2F || unit == 0x5C) return path.substring(0, i);
    }
    return '';
  }

  static String _trimTrailingSeparator(String path) {
    var out = path.trim();
    while (out.length > 3 && (out.endsWith('/') || out.endsWith('\\'))) {
      out = out.substring(0, out.length - 1);
    }
    return out;
  }

  @override
  void dispose() {
    _disposed = true;
  }
}

bool isSkippedMusicFolder(String name) =>
    FolderMusicSource.skippedFolders.contains(name.trim().toLowerCase());
