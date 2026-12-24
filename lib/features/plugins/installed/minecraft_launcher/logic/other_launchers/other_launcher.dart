import 'dart:convert';
import 'dart:io';

import '../../../../../../l10n/current_l.dart';
import '../../data/minecraft_launcher_database.dart';
import '../external_instance_import.dart';
import '../luma_client.dart';
import '../quick_play.dart';

class OtherLauncherException implements Exception {
  const OtherLauncherException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The player stopped waiting for the other launcher.
class HandOverCancelled implements Exception {
  const HandOverCancelled();
}

/// What the player sees once an instance has been handed to a launcher.
enum LauncherStart {
  /// The game starts and the launcher's own window stays closed.
  hidden,

  /// The game starts, but the launcher's window opens with it.
  window,

  /// The launcher opens and the player presses Play there.
  byHand,
}

/// One instance as another launcher knows it.
class LauncherEntry {
  const LauncherEntry({
    required this.id,
    required this.folder,
    required this.gameDir,
  });

  /// What the launcher is told to start.
  final String id;

  /// Everything the launcher keeps for this instance.
  final String folder;

  /// The folder the game runs in: [folder] itself, or one inside it.
  final String gameDir;
}

/// Starts a program that keeps running without luma.
typedef StartProgram = Future<void> Function(String exe, List<String> args);

/// Another launcher on this PC that can play luma's instances with its own
/// sign-in. luma never reads that launcher's accounts, and only writes files
/// for instances it put there itself.
abstract class OtherLauncher {
  OtherLauncher({
    required this.root,
    required this.exe,
    this.running,
    this.startProgram = _startDetached,
  });

  static final s = Platform.pathSeparator;

  /// The launcher's data folder.
  final Directory root;

  /// Null when only its data is left.
  final File? exe;
  final Future<bool> Function()? running;
  final StartProgram startProgram;

  ExternalLauncher get kind;
  LauncherStart get startsAs;

  /// Whether the Luma Client can go along. It is passed as an argument for
  /// Java, which not every launcher takes from outside.
  bool get takesClient;

  /// Whether luma can change an instance it put there earlier. Otherwise a
  /// changed instance is added again.
  bool get canReconfigure;

  /// Files and folders at the top of a game folder that belong to the
  /// launcher and are worthless to luma.
  Set<String> get ownFiles => const {};

  /// Mods the launcher has set aside instead of renaming them.
  Directory? disabledMods(LauncherEntry entry) => null;

  String get name => kind.displayName;

  /// Whether the launcher is open. It would miss changes, or save its own
  /// version over them.
  Future<bool> isRunning() async => running == null ? isOpen() : running!();

  Future<bool> isOpen();

  /// Adds [instance] with an empty game folder.
  Future<LauncherEntry> create(
    McInstance instance, {
    void Function(String status, double? fraction)? onStatus,
    bool Function()? isCancelled,
  });

  /// Tells the launcher which version, loader and options [instance] has.
  Future<void> configure(
    LauncherEntry entry,
    McInstance instance, {
    LumaClientLaunch? client,
    void Function(String status, double? fraction)? onStatus,
  });

  /// The launcher's own instance that plays from [gameDir], if there is one.
  Future<LauncherEntry?> find(String gameDir);

  Future<void> start(LauncherEntry entry, {QuickPlayTarget? quickPlay});

  /// Takes an instance luma added out of the launcher again, once its files
  /// are back. Anything luma did not expect to find there is left alone.
  Future<void> remove(LauncherEntry entry);

  /// Everything [configure] writes, to tell whether it has to run again.
  String setupOf(McInstance instance, LumaClientLaunch? client) => jsonEncode([
    instance.versionId,
    if (client != null) ...['fabric', client.loaderVersion] else ...[
      instance.loader,
      instance.loaderVersion,
    ],
    if (canReconfigure) ...[
      instance.name,
      instance.minMemoryMb,
      instance.maxMemoryMb,
      instance.jvmArgs,
      instance.javaPath,
      instance.resolutionWidth,
      instance.resolutionHeight,
      instance.fullscreen,
      client?.jvmArgs,
    ],
  ]);

  Future<void> run(List<String> args) async {
    final exe = this.exe;
    if (exe == null) {
      throw OtherLauncherException(currentL.mcOtherMissing(name));
    }
    try {
      await startProgram(exe.path, args);
    } on ProcessException {
      throw OtherLauncherException(currentL.mcOtherStartFailed(name));
    }
  }

  static Future<void> _startDetached(String exe, List<String> args) async {
    await Process.start(
      exe,
      args,
      workingDirectory: File(exe).parent.path,
      mode: ProcessStartMode.detached,
    );
  }

  /// The loader and its build, once the Luma Client has borrowed Fabric.
  static ({String loader, String? version}) loaderFor(
    McInstance instance,
    LumaClientLaunch? client,
  ) {
    final loader = client == null ? instance.loader : 'fabric';
    if (loader == 'vanilla') return (loader: loader, version: null);
    final version = client?.loaderVersion ?? instance.loaderVersion;
    if (version == null || version.isEmpty) {
      throw OtherLauncherException(currentL.mcLaunchNoLoaderVersion(loader));
    }
    return (loader: loader, version: version);
  }

  /// A folder in [parent] nobody uses yet, named after the instance.
  static Future<Directory> freeFolder(Directory parent, String wanted) async {
    var name = wanted
        .replaceAll(RegExp(r'[\\/:*?"<>|!%\x00-\x1f]'), '_')
        .replaceAll(RegExp(r'^[\s.]+|[\s.]+$'), '');
    if (name.isEmpty) name = 'luma';
    for (var i = 1; ; i++) {
      final dir = Directory('${parent.path}$s$name${i == 1 ? '' : ' $i'}');
      if (await FileSystemEntity.type(dir.path) ==
          FileSystemEntityType.notFound) {
        return dir.create(recursive: true);
      }
    }
  }

  /// Written next to it and moved over it, so the launcher never finds half
  /// a file.
  static Future<void> writeWhole(File file, String text) async {
    final part = File('${file.path}.luma');
    await part.writeAsString(text, flush: true);
    await part.rename(file.path);
  }

  /// Deletes [folder] when nothing is in it but [worthless] names and empty
  /// folders.
  static Future<void> deleteIfEmpty(
    Directory folder,
    Set<String> worthless,
  ) async {
    if (!await folder.exists()) return;
    try {
      await for (final child in folder.list(followLinks: false)) {
        final name = child.path.split(s).last.toLowerCase();
        if (!worthless.contains(name) && !await isEmptyTree(child)) return;
      }
      await folder.delete(recursive: true);
    } on FileSystemException {
      // It only takes up space there.
    }
  }

  static Future<bool> isEmptyTree(FileSystemEntity entity) async =>
      entity is Directory &&
      await entity
          .list(recursive: true, followLinks: false)
          .every((child) => child is Directory);

  static bool samePath(String a, String b) {
    String key(String path) =>
        path.replaceAll('/', s).replaceAll(RegExp(r'[\\/]+$'), '').toLowerCase();
    return key(a) == key(b);
  }
}
