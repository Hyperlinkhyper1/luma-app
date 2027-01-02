import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

import 'download_manager.dart';
import 'mc_paths.dart';

/// Remembers which of the shared game files were already checked against
/// their SHA-1. Minecraft has thousands of them, and hashing every one on
/// each launch takes far longer than looking whether a file is still the one
/// that was checked: the same size and the same time of last change.
class VerifiedFiles {
  VerifiedFiles(this.record);

  final File record;

  static Future<VerifiedFiles> open() async {
    final root = await McPaths.sharedRoot();
    return VerifiedFiles(File('${root.path}${Platform.pathSeparator}verified_files.json'));
  }

  static Future<void> _last = Future.value();

  /// The [items] that have to be downloaded, each file once. Anything that
  /// changed since it was checked is hashed again, off the UI thread.
  Future<List<DownloadItem>> missing(List<DownloadItem> items) async {
    final unique = {for (final item in items) item.destPath: item}.values.toList();
    final files = [for (final item in unique) _Wanted.of(item)];
    final missing = await _run(files);
    return [for (final i in missing) unique[i]];
  }

  /// Records [items] that [DownloadManager] just downloaded and checked, so
  /// the next launch doesn't have to.
  Future<void> remember(List<DownloadItem> items) async {
    await _run([for (final item in items) _Wanted.of(item)], trusted: true);
  }

  /// One at a time, because two launches share the record.
  Future<List<int>> _run(List<_Wanted> files, {bool trusted = false}) {
    final path = record.path;
    final result = _last.then((_) => _inIsolate(path, files, trusted));
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  static Future<List<int>> _inIsolate(String path, List<_Wanted> files, bool trusted) =>
      Isolate.run(() => _check(path, files, trusted));

  static List<int> _check(String recordPath, List<_Wanted> files, bool trusted) {
    final known = _read(recordPath);
    final missing = <int>[];
    var changed = false;
    for (final (i, file) in files.indexed) {
      final stat = FileStat.statSync(file.path);
      if (stat.type != FileSystemEntityType.file) {
        missing.add(i);
        continue;
      }
      final sha = file.sha1;
      if (sha == null) {
        if (file.size != null && stat.size != file.size) missing.add(i);
        continue;
      }
      final mark = '$sha ${stat.size} ${stat.modified.millisecondsSinceEpoch}';
      if (known[file.path] == mark) continue;
      if (!trusted && !_matches(file, stat.size)) {
        missing.add(i);
        continue;
      }
      known[file.path] = mark;
      changed = true;
    }
    if (changed) _write(recordPath, known);
    return missing;
  }

  static bool _matches(_Wanted file, int size) {
    if (file.size != null && size != file.size) return false;
    try {
      return sha1.convert(File(file.path).readAsBytesSync()).toString() == file.sha1;
    } on FileSystemException {
      return false;
    }
  }

  static Map<String, String> _read(String path) {
    try {
      return (jsonDecode(File(path).readAsStringSync()) as Map).map((k, v) => MapEntry(k as String, v as String));
    } catch (_) {
      return {};
    }
  }

  /// Without a record the files are only hashed again, so failing to write
  /// it never stops a launch.
  static void _write(String path, Map<String, String> known) {
    try {
      final part = File('$path.part')..writeAsStringSync(jsonEncode(known), flush: true);
      part.renameSync(path);
    } on FileSystemException {
      return;
    }
  }
}

class _Wanted {
  const _Wanted(this.path, this.sha1, this.size);

  factory _Wanted.of(DownloadItem item) {
    final sha = item.sha1;
    return _Wanted(
      item.destPath,
      sha == null || sha.isEmpty ? null : sha.toLowerCase(),
      item.size,
    );
  }

  final String path;
  final String? sha1;
  final int? size;
}
