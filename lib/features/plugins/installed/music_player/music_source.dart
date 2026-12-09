import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

import 'music_source_folders.dart';
import 'music_source_media_store.dart';

/// How much of the device's audio this build may see.
enum MusicAccess { granted, limited, denied, unsupported }

/// Reports scan progress: files taken in so far, and the total where the
/// platform knows it in advance (MediaStore does, a folder walk does not).
typedef MusicScanProgress = void Function(int done, int? total);

/// One audio file as the platform index found it, before tags are read.
class MusicFileEntry {
  const MusicFileEntry({
    required this.path,
    required this.folder,
    this.sizeBytes = 0,
    this.modifiedMs = 0,
    this.durationMs = 0,
  });

  /// Absolute file path used for playback and tag reads. On Android this
  /// is the resolved MediaStore path.
  final String path;

  /// Library-relative folder (`Music/Rock`, `Download`), `/`-separated.
  final String folder;
  final int sizeBytes;
  final int modifiedMs;

  /// MediaStore knows the duration without opening the file; the folder
  /// walk leaves this zero and the tag reader supplies it instead.
  final int durationMs;
}

/// Where a build gets its songs from: a folder walk on desktop, the
/// MediaStore audio index on the phone — the same split the Gallery uses.
abstract class MusicSource {
  MusicSource();

  factory MusicSource.forPlatform() {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      return MediaStoreMusicSource();
    }
    return FolderMusicSource();
  }

  /// Asks for whatever grant this platform needs. Safe to call repeatedly.
  Future<MusicAccess> requestAccess();

  /// Every audio file visible to this source, in no particular order.
  Future<List<MusicFileEntry>> load({MusicScanProgress? onProgress});

  /// Whether the user can point the scan at extra folders selected in a
  /// directory picker (desktop). The phone has no such picker.
  bool get supportsCustomFolders => false;

  /// Custom folders being scanned, beyond the defaults.
  List<String> get customRoots => const [];

  Future<void> addRoot(String path) async {}
  Future<void> removeRoot(String path) async {}

  /// Called once at startup with the roots persisted from last time.
  void restoreRoots(List<String> paths) {}

  /// Opens the OS settings page for this app — the only way back from a
  /// permanently denied media grant on Android.
  Future<void> openSettings() async {}

  void dispose() {}
}
