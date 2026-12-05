import 'dart:io';
import 'dart:typed_data';

import '../../plugins/installed/ai_usage/ai_usage_files.dart'
    show listFilesTolerant;
import '../media/ffmpeg_service.dart';
import 'batch_plan.dart';
import 'batch_runner.dart';

/// Batch mode runs on the desktop, where the app can read any folder the
/// user picks and write next to it. Android's scoped storage hands out
/// paths that plain file access cannot write to.
bool get batchSupported =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;

class LocalBatchIo implements BatchIo {
  @override
  String get separator => Platform.pathSeparator;

  @override
  Future<bool> exists(String path) async =>
      await FileSystemEntity.type(path, followLinks: false) !=
      FileSystemEntityType.notFound;

  @override
  Future<void> createDir(String path) async {
    if (path.isEmpty) return;
    await Directory(path).create(recursive: true);
  }

  @override
  Future<Uint8List> read(String path) => File(path).readAsBytes();

  @override
  Future<void> write(String path, Uint8List bytes) async {
    final part = File('$path.part');
    try {
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(path);
    } catch (_) {
      try {
        if (await part.exists()) await part.delete();
      } catch (_) {}
      rethrow;
    }
  }

  @override
  Future<int> transcode({
    required String input,
    required List<String> args,
    required String output,
  }) =>
      Ffmpeg.transcodeToFile(
        inputPath: input,
        args: args,
        outputPath: output,
      );
}

/// Every convertible file in [root], sorted by path. Folders that cannot be
/// opened are skipped rather than ending the scan.
Future<List<BatchSource>> scanBatchFolder(
  String root, {
  required bool recursive,
}) async {
  final dir = Directory(root);
  final List<File> files;
  if (recursive) {
    files = await listFilesTolerant(dir, (p) => batchKindOf(p) != null);
  } else {
    files = [
      await for (final e in dir.list(followLinks: false))
        if (e is File && batchKindOf(e.path) != null) e,
    ];
  }
  files.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));

  final rootPath = _trimSeparators(dir.path);
  final rootName = batchBaseName(rootPath);
  final rootKey = rootPath.toLowerCase();
  final sources = <BatchSource>[];
  for (final f in files) {
    final parent = batchParentDir(f.path);
    final below = parent.length > rootPath.length &&
            parent.toLowerCase().startsWith(rootKey)
        ? parent.substring(rootPath.length + 1).replaceAll('\\', '/')
        : '';
    sources.add(BatchSource(
      path: f.path,
      size: await _sizeOf(f),
      relativeDir: below.isEmpty ? rootName : '$rootName/$below',
    ));
  }
  return sources;
}

/// Sources for individually picked files, dropping any that no converter
/// takes.
Future<List<BatchSource>> batchSourcesFromPaths(List<String> paths) async => [
      for (final p in paths)
        if (batchKindOf(p) != null)
          BatchSource(path: p, size: await _sizeOf(File(p))),
    ];

/// Opens [path] in the system file manager.
Future<void> revealBatchFolder(String path) async {
  try {
    if (Platform.isWindows) {
      await Process.start('explorer', [path], mode: ProcessStartMode.detached);
    } else if (Platform.isMacOS) {
      await Process.start('open', [path], mode: ProcessStartMode.detached);
    } else {
      await Process.start('xdg-open', [path], mode: ProcessStartMode.detached);
    }
  } catch (_) {}
}

Future<int> _sizeOf(File f) async {
  try {
    return await f.length();
  } catch (_) {
    return 0;
  }
}

String _trimSeparators(String path) {
  var p = path;
  while (p.length > 1 && (p.endsWith('/') || p.endsWith('\\'))) {
    p = p.substring(0, p.length - 1);
  }
  return p;
}
