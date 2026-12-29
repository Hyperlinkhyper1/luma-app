import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Copies and renames that never leave half a file and never replace one: on
/// every platform a plain rename writes over a file that is in its way.
class SafeCopy {
  const SafeCopy._();

  /// The end of a copy's name for as long as it is not complete.
  static const partial = '.luma-part';

  static Future<bool> exists(String path) async =>
      await FileSystemEntity.type(path, followLinks: false) !=
      FileSystemEntityType.notFound;

  /// Copies [from] to [target], which only appears once every byte in it is
  /// the same. Returns what [from] looked like then, for [changed]. [flush]
  /// waits until the drive has it, for when the original goes afterwards.
  static Future<FileStat> copy(
    File from,
    String target, {
    bool flush = false,
  }) async {
    if (await exists(target)) {
      throw FileSystemException('Already exists', target);
    }
    final before = await from.stat();
    final part = File('$target$partial');
    try {
      await part.parent.create(recursive: true);
      await from.copy(part.path);
      if (flush) await _flush(part);
      if (await part.length() != before.size ||
          !await isStartOf(part, from) ||
          changed(before, await from.stat())) {
        throw FileSystemException('Incomplete copy', target);
      }
      await rename(part, target);
      return before;
    } catch (_) {
      await deleteQuietly(part);
      rethrow;
    }
  }

  static bool changed(FileStat before, FileStat now) =>
      now.type != before.type ||
      now.size != before.size ||
      now.modified != before.modified;

  /// Whether everything in [part] is in [whole] too, from its first byte on.
  static Future<bool> isStartOf(File part, File whole) async {
    final length = await part.length();
    if (length > await whole.length()) return false;
    final a = await part.open();
    try {
      final b = await whole.open();
      try {
        final (left, right) = (Uint8List(1 << 20), Uint8List(1 << 20));
        for (var done = 0; done < length;) {
          final wanted = min(left.length, length - done);
          if (!await _fill(a, left, wanted) || !await _fill(b, right, wanted)) {
            return false;
          }
          if (!_same(left, right, wanted)) return false;
          done += wanted;
        }
        return true;
      } finally {
        await b.close();
      }
    } finally {
      await a.close();
    }
  }

  static Future<bool> _fill(RandomAccessFile file, Uint8List to, int n) async {
    for (var at = 0; at < n;) {
      final read = await file.readInto(to, at, n);
      if (read <= 0) return false;
      at += read;
    }
    return true;
  }

  static bool _same(Uint8List a, Uint8List b, int length) {
    final words = length ~/ 8;
    final (left, right) = (Uint64List.view(a.buffer), Uint64List.view(b.buffer));
    for (var i = 0; i < words; i++) {
      if (left[i] != right[i]) return false;
    }
    for (var i = words * 8; i < length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static Future<void> _flush(File file) async {
    try {
      final open = await file.open(mode: FileMode.append);
      try {
        await open.flush();
      } finally {
        await open.close();
      }
    } on FileSystemException {
      // A read-only file can't be opened for this. It is compared all the same.
    }
  }

  /// Renames [entity] to [target] unless something is there. A virus scanner
  /// can hold a file it just saw appear for a moment, so it tries a few times.
  static Future<FileSystemEntity> rename(
    FileSystemEntity entity,
    String target,
  ) async {
    for (var attempt = 1; ; attempt++) {
      if (await exists(target)) {
        throw FileSystemException('Already exists', target);
      }
      try {
        return await entity.rename(target);
      } on FileSystemException {
        if (attempt == 4) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 100 * attempt));
      }
    }
  }

  static Future<void> deleteQuietly(FileSystemEntity entity) async {
    try {
      await entity.delete();
    } on FileSystemException {
      // Not there, or still open somewhere. Only space is lost.
    }
  }
}
