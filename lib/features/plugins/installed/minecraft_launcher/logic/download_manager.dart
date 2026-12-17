import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../../../../l10n/current_l.dart';
import '../../../../../security/guarded_download.dart';

/// One file to fetch: [sha512] or [sha1] is strongly preferred — without a
/// digest we can only fall back to a size check to decide whether an existing
/// file is already valid.
class DownloadItem {
  DownloadItem({
    required this.url,
    required this.destPath,
    this.sha1,
    this.sha512,
    this.size,
    this.label,
    this.allowedHosts,
    this.maxBytes = defaultMaxFileBytes,
  });

  static const defaultMaxFileBytes = 512 * 1024 * 1024;

  final String url;
  final String destPath;
  final String? sha1;
  final String? sha512;
  final int? size;

  /// Short human-readable name for progress UI (defaults to the file name).
  final String? label;

  /// Optional allowlist of lowercase hostnames permitted on the initial URL
  /// and every redirect hop.
  final Set<String>? allowedHosts;

  /// Hard upper bound on downloaded bytes for this file.
  final int maxBytes;
}

class DownloadManagerException implements Exception {
  DownloadManagerException(this.message);
  final String message;
  @override
  String toString() => message;
}

class DownloadBatchProgress {
  DownloadBatchProgress({
    required this.filesDone,
    required this.filesTotal,
    required this.bytesDone,
    required this.bytesTotal,
    required this.currentFile,
  });

  final int filesDone;
  final int filesTotal;
  final int bytesDone;
  final int bytesTotal;
  final String currentFile;

  double? get fraction => bytesTotal > 0 ? bytesDone / bytesTotal : null;
}

/// Downloads a batch of files with bounded concurrency, verifying content
/// against its expected SHA1 when known, and skipping any file that's
/// already present and valid — so retrying a failed batch (or re-creating an
/// instance that shares libraries/assets with an existing one) is cheap.
class DownloadManager {
  DownloadManager._();
  static final DownloadManager instance = DownloadManager._();

  static const _maxConcurrent = 10;

  Future<void> downloadAll(
    List<DownloadItem> items, {
    void Function(DownloadBatchProgress)? onProgress,
  }) async {
    final totalBytes = items.fold<int>(0, (sum, i) => sum + (i.size ?? 0));
    var doneBytes = 0;
    var doneFiles = 0;
    final totalFiles = items.length;

    void reportDone(DownloadItem item, int bytes) {
      doneFiles++;
      doneBytes += bytes;
      onProgress?.call(DownloadBatchProgress(
        filesDone: doneFiles,
        filesTotal: totalFiles,
        bytesDone: doneBytes,
        bytesTotal: totalBytes,
        currentFile: item.label ?? item.destPath.split(Platform.pathSeparator).last,
      ));
    }

    final queue = List<DownloadItem>.from(items);
    final errors = <String>[];

    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final item = queue.removeLast();
        try {
          final bytes = await _downloadOne(item);
          reportDone(item, bytes);
        } catch (e) {
          errors.add('${item.label ?? item.destPath}: $e');
          reportDone(item, item.size ?? 0);
        }
      }
    }

    await Future.wait(List.generate(_maxConcurrent, (_) => worker()));

    if (errors.isNotEmpty) {
      throw DownloadManagerException(
        currentL.mcDownloadBatchFailed(errors.length, errors.take(5).join('\n')),
      );
    }
  }

  /// Returns the number of bytes written (0 if the file was already valid
  /// and skipped).
  Future<int> _downloadOne(DownloadItem item) async {
    final file = File(item.destPath);
    if (await _isValid(file, item)) return 0;
    await file.parent.create(recursive: true);

    final uri = Uri.tryParse(item.url);
    if (uri == null) {
      throw DownloadManagerException(currentL.mcDownloadFailed(item.url));
    }
    final allowedHosts = item.allowedHosts;

    for (var attempt = 0; attempt < 2; attempt++) {
      final Uint8List bytes;
      try {
        bytes = await guardedDownload(
          uri,
          maxBytes: item.maxBytes,
          allowUri: allowedHosts == null
              ? null
              : (u) => allowedHosts.contains(u.host.toLowerCase()),
        ).timeout(const Duration(minutes: 5));
      } on GuardedDownloadException catch (e) {
        if (e.failure == GuardedDownloadFailure.insecure) {
          throw DownloadManagerException(currentL.mcDownloadFailed(item.url));
        }
        if (attempt == 1) {
          if (e.statusCode != null) {
            throw DownloadManagerException(
              currentL.mcDownloadHttpError('${e.statusCode}', item.url),
            );
          }
          throw DownloadManagerException(currentL.mcDownloadCouldNotReach(item.url));
        }
        continue;
      } catch (_) {
        if (attempt == 1) {
          throw DownloadManagerException(currentL.mcDownloadCouldNotReach(item.url));
        }
        continue;
      }
      if (item.sha512 != null && item.sha512!.isNotEmpty) {
        final actual512 = sha512.convert(bytes).toString().toLowerCase();
        if (actual512 != item.sha512!.toLowerCase()) {
          if (attempt == 1) {
            throw DownloadManagerException(
              currentL.mcDownloadChecksumMismatch(item.destPath),
            );
          }
          continue;
        }
      }
      if (item.sha1 != null && item.sha1!.isNotEmpty) {
        final actual = sha1.convert(bytes).toString().toLowerCase();
        if (actual != item.sha1!.toLowerCase()) {
          if (attempt == 1) {
            throw DownloadManagerException(
              currentL.mcDownloadChecksumMismatch(item.destPath),
            );
          }
          continue;
        }
      }
      await file.writeAsBytes(bytes, flush: true);
      return bytes.length;
    }
    throw DownloadManagerException(currentL.mcDownloadFailed(item.url));
  }

  Future<bool> _isValid(File file, DownloadItem item) async {
    if (!await file.exists()) return false;
    if (item.sha512 != null && item.sha512!.isNotEmpty) {
      final bytes = await file.readAsBytes();
      if (sha512.convert(bytes).toString().toLowerCase() !=
          item.sha512!.toLowerCase()) {
        return false;
      }
      if (item.sha1 != null && item.sha1!.isNotEmpty) {
        return sha1.convert(bytes).toString().toLowerCase() ==
            item.sha1!.toLowerCase();
      }
      return true;
    }
    if (item.sha1 != null && item.sha1!.isNotEmpty) {
      final bytes = await file.readAsBytes();
      return sha1.convert(bytes).toString().toLowerCase() ==
          item.sha1!.toLowerCase();
    }
    if (item.size != null) {
      return await file.length() == item.size;
    }
    return true;
  }
}
