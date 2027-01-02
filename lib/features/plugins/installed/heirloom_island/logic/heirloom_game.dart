import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../../../../profiles/luma_profiles.dart';
import '../../../../../security/guarded_download.dart';
import 'heirloom_release.dart';

enum HeirloomStatus {
  checking,

  /// This computer can't run the game.
  unsupported,
  missing,
  downloading,
  unpacking,
  ready,
  running,
}

enum HeirloomProblem { offline, unavailable, damaged, disk, start }

/// What the saved game says about itself.
class HeirloomSave {
  const HeirloomSave({required this.player, required this.island});

  final String player;

  /// Empty until the player has chosen an island.
  final String island;
}

/// Downloads, starts and removes the game Heirloom Island.
///
/// The game lives in `<app support>/heirloom_island/game-<version>` and its
/// saved games next to it in `saves`, which only the player ever deletes.
class HeirloomGame extends ChangeNotifier {
  HeirloomGame({
    this.release = heirloomRelease,
    Directory? root,
    bool? supported,
    http.Client Function()? client,
    Future<Process> Function(String exe, List<String> arguments)? starter,
  }) : _root = root,
       _given = root,
       supported = supported ?? Platform.isWindows,
       _client = client ?? http.Client.new,
       _starter = starter ?? _start;

  static const exeName = 'HeirloomIsland.exe';
  static const _prefix = 'game-';

  final HeirloomRelease release;
  final bool supported;
  final http.Client Function() _client;
  final Future<Process> Function(String exe, List<String> arguments) _starter;

  Directory? _root;
  final Directory? _given;
  http.Client? _download;
  bool _cancelled = false;
  bool _removeAfterwards = false;
  bool _disposed = false;

  HeirloomStatus status = HeirloomStatus.checking;
  HeirloomProblem? problem;

  /// How much of the download is in, from 0 to 1.
  double progress = 0;
  String? installedVersion;
  HeirloomSave? save;

  bool get outdated =>
      installedVersion != null && installedVersion != release.version;

  bool get busy =>
      status == HeirloomStatus.downloading ||
      status == HeirloomStatus.unpacking;

  static Future<Process> _start(String exe, List<String> arguments) =>
      Process.start(exe, arguments, workingDirectory: File(exe).parent.path);

  Future<Directory> _folder() async => _root ??= Directory(
    '${(await getSharedSupportDirectory()).path}'
    '${Platform.pathSeparator}heirloom_island',
  );

  /// The game is shared by every account on this device, the islands are not.
  Future<Directory> _saves() async => Directory(
    [
      _given?.path ??
          _join(await getApplicationSupportDirectory(), 'heirloom_island'),
      'saves',
    ].join(Platform.pathSeparator),
  );

  String _join(Directory folder, String name) =>
      '${folder.path}${Platform.pathSeparator}$name';

  void _set(HeirloomStatus value) {
    status = value;
    if (!_disposed) notifyListeners();
  }

  /// Looks at what is on the disk. Does nothing while something is going on.
  Future<void> load() async {
    if (busy || status == HeirloomStatus.running) return;
    if (!supported) return _set(HeirloomStatus.unsupported);
    final root = await _folder();
    final versions = await _installed(root);
    if (busy || status == HeirloomStatus.running) return;
    installedVersion = versions.contains(release.version)
        ? release.version
        : versions.lastOrNull;
    save = await _readSave();
    _set(
      installedVersion == null ? HeirloomStatus.missing : HeirloomStatus.ready,
    );
  }

  Future<List<String>> _installed(Directory root) async {
    if (!root.existsSync()) return const [];
    final found = <String>[];
    await for (final entry in root.list()) {
      final name = entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (entry is Directory &&
          name.startsWith(_prefix) &&
          !name.endsWith('.part') &&
          File(_join(entry, exeName)).existsSync()) {
        found.add(name.substring(_prefix.length));
      }
    }
    return found..sort();
  }

  Future<HeirloomSave?> _readSave() async {
    try {
      final file = File(_join(await _saves(), 'island.json'));
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map<String, dynamic>) return null;
      final player = json['name'];
      if (player is! String || player.isEmpty) return null;
      final island = json['islandName'];
      return HeirloomSave(
        player: player,
        island: island is String ? island : '',
      );
    } on Exception {
      return null;
    }
  }

  /// Downloads the game, or its new version, and puts it in place once every
  /// byte was checked. The version that is there stays until then.
  Future<void> install() async {
    if (!supported || busy || status == HeirloomStatus.running) return;
    if (release.url.isEmpty) {
      problem = HeirloomProblem.unavailable;
      if (!_disposed) notifyListeners();
      return;
    }
    problem = null;
    progress = 0;
    _cancelled = false;
    _set(HeirloomStatus.downloading);
    final root = await _folder();
    final zip = File(_join(root, 'download.part'));
    final unpacked = Directory(_join(root, '$_prefix${release.version}.part'));
    try {
      await root.create(recursive: true);
      final client = _download = _client();
      var shown = 0.0;
      final bytes = await guardedDownload(
        Uri.parse(release.url),
        client: client,
        maxBytes: release.bytes,
        onProgress: (received, _) {
          progress = received / release.bytes;
          if (progress - shown < .005) return;
          shown = progress;
          if (!_disposed) notifyListeners();
        },
      );
      if (_cancelled) return;
      _set(HeirloomStatus.unpacking);
      await zip.writeAsBytes(bytes, flush: true);
      if (unpacked.existsSync()) await unpacked.delete(recursive: true);
      await _unpack(zip.path, unpacked.path, release.sha256);
      final home = Directory(_join(root, '$_prefix${release.version}'));
      if (home.existsSync()) await home.delete(recursive: true);
      await unpacked.rename(home.path);
      for (final old in await _installed(root)) {
        if (old == release.version) continue;
        await Directory(_join(root, '$_prefix$old')).delete(recursive: true);
      }
    } on GuardedDownloadException catch (e) {
      problem = e.failure == GuardedDownloadFailure.status
          ? HeirloomProblem.unavailable
          : HeirloomProblem.damaged;
    } on FormatException {
      problem = HeirloomProblem.damaged;
    } on FileSystemException {
      problem = HeirloomProblem.disk;
    } on Exception {
      problem = HeirloomProblem.offline;
    } finally {
      _download?.close();
      _download = null;
      if (_cancelled) problem = null;
      try {
        if (zip.existsSync()) await zip.delete();
        if (unpacked.existsSync()) await unpacked.delete(recursive: true);
      } on FileSystemException {
        // The next download clears it away.
      }
      status = HeirloomStatus.checking;
      await (_removeAfterwards ? remove() : load());
    }
  }

  /// On its own, because an isolate gets everything its closure can reach, and
  /// the widgets that listen to this can't be sent.
  static Future<void> _unpack(String zip, String to, String hash) =>
      Isolate.run(() => unpackHeirloom(zip, to, hash));

  void cancel() {
    if (status != HeirloomStatus.downloading) return;
    _cancelled = true;
    _download?.close();
  }

  /// Starts the game in its own window, in luma's language.
  Future<void> play(String languageCode) async {
    final version = installedVersion;
    if (version == null || busy || status == HeirloomStatus.running) return;
    problem = null;
    _set(HeirloomStatus.running);
    try {
      final root = await _folder();
      final home = Directory(_join(root, '$_prefix$version'));
      final process = await _starter(_join(home, exeName), [
        '-saves',
        (await _saves()).path,
        '-lang',
        languageCode,
      ]);
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      await process.exitCode;
    } on Exception {
      problem = HeirloomProblem.start;
    }
    status = HeirloomStatus.checking;
    if (_removeAfterwards) return remove();
    await load();
  }

  /// Deletes the game and gives its space back. Saved games stay. A game that
  /// is being played goes once it is closed, and one that is being unpacked once
  /// that is done.
  Future<void> remove() async {
    if (!supported) return;
    if (status == HeirloomStatus.running ||
        status == HeirloomStatus.unpacking) {
      _removeAfterwards = true;
      return;
    }
    _removeAfterwards = false;
    cancel();
    final root = await _folder();
    if (root.existsSync()) {
      try {
        await for (final entry in root.list()) {
          final name = entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
          if (entry is Directory && name.startsWith(_prefix)) {
            await entry.delete(recursive: true);
          }
        }
      } on FileSystemException {
        problem = HeirloomProblem.disk;
      }
    }
    if (!busy) await load();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelled = true;
    _download?.close();
    super.dispose();
  }
}

/// Checks a downloaded zip against its hash and unpacks it. Runs in an isolate.
@visibleForTesting
Future<void> unpackHeirloom(String zip, String to, String hash) async {
  final digest = await sha256.bind(File(zip).openRead()).first;
  if (digest.toString() != hash.toLowerCase()) {
    throw const FormatException('The download is not the game');
  }
  final input = InputFileStream(zip);
  try {
    for (final entry in ZipDecoder().decodeStream(input)) {
      final parts = entry.name
          .replaceAll('\\', '/')
          .split('/')
          .where((part) => part.isNotEmpty && part != '.')
          .toList();
      if (entry.isSymbolicLink ||
          entry.name.startsWith('/') ||
          parts.any((part) => part == '..' || part.contains(':'))) {
        throw const FormatException('Unsafe path in the zip');
      }
      if (!entry.isFile || parts.isEmpty) continue;
      final file = File([to, ...parts].join(Platform.pathSeparator));
      file.parent.createSync(recursive: true);
      final output = OutputFileStream(file.path);
      try {
        entry.writeContent(output);
      } finally {
        output.closeSync();
      }
      if (file.lengthSync() != entry.size) {
        throw const FormatException('A file in the zip was cut off');
      }
    }
  } finally {
    input.closeSync();
  }
  if (!File(
    '$to${Platform.pathSeparator}${HeirloomGame.exeName}',
  ).existsSync()) {
    throw const FormatException('The game is not in the zip');
  }
}
