import 'dart:io';
import 'dart:math' as math;

import 'package:photo_manager/photo_manager.dart';

import 'music_source.dart';

/// The phone's own audio index (MediaStore, via photo_manager). The OS
/// already indexed every song, its folder and its duration, so — like the
/// gallery's MediaStore source — we page through it with yields rather
/// than walking a filesystem scoped storage would hide anyway.
///
/// One difference from the gallery: playback and tag reads need a real
/// file path, which MediaStore only hands out per asset. Resolving every
/// asset up front is a platform call each, so resolution happens in small
/// batches inside the page loop (with yields), and the repository's cache
/// means later scans mostly re-resolve the same paths quickly from the
/// OS — still the slowest part of a phone rescan, noted in the summary.
class MediaStoreMusicSource extends MusicSource {
  static const _pageSize = 400;
  static const _resolveBatch = 24;

  @override
  Future<MusicAccess> requestAccess() async {
    final state = await PhotoManager.requestPermissionExtend();
    return switch (state) {
      PermissionState.authorized => MusicAccess.granted,
      PermissionState.limited => MusicAccess.limited,
      _ => MusicAccess.denied,
    };
  }

  @override
  Future<List<MusicFileEntry>> load({MusicScanProgress? onProgress}) async {
    final albums = await PhotoManager.getAssetPathList(
      onlyAll: true,
      type: RequestType.audio,
      filterOption: FilterOptionGroup(
        orders: const [
          OrderOption(type: OrderOptionType.createDate, asc: false),
        ],
      ),
    );
    if (albums.isEmpty) return const [];

    final all = albums.first;
    final total = await all.assetCountAsync;
    final items = <MusicFileEntry>[];
    onProgress?.call(0, total);

    for (var start = 0; start < total; start += _pageSize) {
      final end = math.min(start + _pageSize, total);
      final page = await all.getAssetListRange(start: start, end: end);
      for (var b = 0; b < page.length; b += _resolveBatch) {
        final batchEnd = math.min(b + _resolveBatch, page.length);
        final resolved = await Future.wait([
          for (final asset in page.sublist(b, batchEnd)) _resolve(asset),
        ]);
        for (final entry in resolved) {
          if (entry != null) items.add(entry);
        }
        await Future<void>.delayed(Duration.zero);
      }
      onProgress?.call(end, total);
      await Future<void>.delayed(Duration.zero);
    }
    return items;
  }

  Future<MusicFileEntry?> _resolve(AssetEntity asset) async {
    try {
      final file = await asset.file;
      if (file == null) return null;
      return _withFileInfo(asset, file);
    } catch (_) {
      return null;
    }
  }

  MusicFileEntry _withFileInfo(AssetEntity asset, File file) {
    int size = 0;
    int modified = 0;
    try {
      final stat = file.statSync();
      size = stat.size;
      modified = stat.modified.millisecondsSinceEpoch;
    } catch (_) {}
    final createdMs = asset.createDateTime.millisecondsSinceEpoch;
    final mediaModifiedMs = asset.modifiedDateTime.millisecondsSinceEpoch;
    return MusicFileEntry(
      path: file.path,
      folder: _folderOf(asset),
      sizeBytes: size,
      modifiedMs: modified > 0
          ? modified
          : (mediaModifiedMs > 0 ? mediaModifiedMs : createdMs),
      durationMs: asset.duration * 1000,
    );
  }

  static String _folderOf(AssetEntity asset) {
    var raw = asset.relativePath ?? '';
    if (raw.isEmpty) return '';
    for (final prefix in _storagePrefixes) {
      if (raw.startsWith(prefix)) {
        raw = raw.substring(prefix.length);
        break;
      }
    }
    raw = raw.replaceFirst(_removableCard, '');
    return raw.replaceAll('\\', '/').replaceAll(RegExp(r'^/+|/+$'), '');
  }

  static final _removableCard = RegExp(r'^/storage/[A-Za-z0-9-]+/');

  static const _storagePrefixes = [
    '/storage/emulated/0/',
    '/storage/self/primary/',
    '/sdcard/',
  ];

  @override
  Future<void> openSettings() => PhotoManager.openSetting();

  @override
  void dispose() {
    PhotoManager.clearFileCache();
  }
}
