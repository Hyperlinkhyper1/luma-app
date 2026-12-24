import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../../../../../l10n/current_l.dart';
import '../../data/minecraft_launcher_database.dart';
import '../external_instance_import.dart';
import '../launcher_process.dart';
import '../luma_client.dart';
import '../quick_play.dart';
import 'other_launcher.dart';

/// The Modrinth App. It keeps its instances in a database that luma only
/// reads: a new one is added by opening an empty modpack with it, and one is
/// started with the link its own shortcuts use. That opens its window.
class ModrinthLauncher extends OtherLauncher {
  ModrinthLauncher({
    required super.root,
    required super.exe,
    super.running,
    super.startProgram,
    this.pollEvery = const Duration(seconds: 1),
    this.giveUpAfter = const Duration(minutes: 15),
  });

  /// It downloads Minecraft before it reports an instance as installed.
  final Duration pollEvery;
  final Duration giveUpAfter;

  static final _s = OtherLauncher.s;

  @override
  ExternalLauncher get kind => ExternalLauncher.modrinth;
  @override
  LauncherStart get startsAs => LauncherStart.window;
  @override
  bool get takesClient => false;
  @override
  bool get canReconfigure => false;

  @override
  Future<bool> isOpen() => isProcessRunning(const {'modrinth app.exe'});

  static const _loaderKeys = {
    'fabric': 'fabric-loader',
    'quilt': 'quilt-loader',
    'forge': 'forge',
    'neoforge': 'neoforge',
  };

  @override
  Future<LauncherEntry> create(
    McInstance instance, {
    void Function(String status, double? fraction)? onStatus,
    bool Function()? isCancelled,
  }) async {
    final mark = markOf(instance);
    final asked = DateTime.now();
    final known = _read(mark: mark);
    if (known != null) return known;

    final folder = await Directory.systemTemp.createTemp('luma-modrinth-');
    try {
      final pack = File('${folder.path}$_s$mark.mrpack');
      await pack.writeAsBytes(emptyPack(instance, mark), flush: true);
      await run([pack.path]);
      onStatus?.call(currentL.mcOtherWaiting(name), null);
      while (DateTime.now().difference(asked) < giveUpAfter) {
        await Future<void>.delayed(pollEvery);
        if (isCancelled?.call() ?? false) throw const HandOverCancelled();
        try {
          if (_read(mark: mark) case final entry?) return entry;
        } on OtherLauncherException {
          // Busy writing: the next look will do.
        }
      }
      throw OtherLauncherException(currentL.mcOtherNotAdded(name));
    } finally {
      await folder.delete(recursive: true).then((_) {}, onError: (_) {});
    }
  }

  /// The pack's version, which the Modrinth App keeps with the instance.
  /// Another Minecraft or loader version gives another one.
  String markOf(McInstance instance) {
    final setup = sha1.convert(utf8.encode(setupOf(instance, null)));
    return 'luma-${instance.id}-${'$setup'.substring(0, 10)}';
  }

  /// A modpack with a Minecraft version and a loader, and no files.
  static List<int> emptyPack(McInstance instance, String mark) {
    final (:loader, :version) = OtherLauncher.loaderFor(instance, null);
    final index = utf8.encode(
      jsonEncode({
        'formatVersion': 1,
        'game': 'minecraft',
        'versionId': mark,
        'name': '${instance.name} (luma)',
        'files': const <Object>[],
        'dependencies': {
          'minecraft': instance.versionId,
          ?_loaderKeys[loader]: ?version,
        },
      }),
    );
    return ZipEncoder().encodeBytes(
      Archive()
        ..addFile(ArchiveFile('modrinth.index.json', index.length, index)),
    );
  }

  /// The installed instance with this [mark], or the one in [gameDir].
  LauncherEntry? _read({String? mark, String? gameDir}) {
    final file = File('${root.path}${_s}app.db');
    if (!file.existsSync()) return null;
    sqlite.Database? db;
    try {
      db = sqlite.sqlite3.open(file.path, mode: sqlite.OpenMode.readOnly);
      db.execute('PRAGMA busy_timeout = 2000');
      final profiles = '${_dataFolder(db)}${_s}profiles';
      final rows = mark == null
          ? db.select(
              "SELECT id, path FROM instances WHERE install_stage = 'installed'",
            )
          : db.select(
              'SELECT i.id AS id, i.path AS path FROM instances i '
              'JOIN instance_links l ON l.instance_id = i.id '
              "WHERE i.install_stage = 'installed' "
              'AND l.imported_version_number = ?',
              [mark],
            );
      for (final row in rows) {
        final (id, path) = (row['id'], row['path']);
        if (id is! String || path is! String || path.contains('..')) continue;
        final folder = File(path).isAbsolute ? path : '$profiles$_s$path';
        if (gameDir != null && !OtherLauncher.samePath(folder, gameDir)) {
          continue;
        }
        if (!Directory(folder).existsSync()) continue;
        return LauncherEntry(id: id, folder: folder, gameDir: folder);
      }
      return null;
    } on sqlite.SqliteException {
      throw OtherLauncherException(currentL.mcOtherUnreadable(name));
    } finally {
      db?.close();
    }
  }

  /// Its data can be somewhere else than its database.
  String _dataFolder(sqlite.Database db) {
    try {
      final custom = db
          .select('SELECT custom_dir FROM settings')
          .firstOrNull?['custom_dir'];
      if (custom is String && custom.isNotEmpty) return custom;
    } on sqlite.SqliteException {
      // An older version without that setting.
    }
    return root.path;
  }

  /// The pack said everything already.
  @override
  Future<void> configure(
    LauncherEntry entry,
    McInstance instance, {
    LumaClientLaunch? client,
    void Function(String status, double? fraction)? onStatus,
  }) async {}

  @override
  Future<LauncherEntry?> find(String gameDir) async => _read(gameDir: gameDir);

  @override
  Future<void> start(LauncherEntry entry, {QuickPlayTarget? quickPlay}) =>
      run([launchLink(entry.id, quickPlay)]);

  static String launchLink(String id, QuickPlayTarget? quickPlay) {
    final target = switch (quickPlay) {
      QuickPlayWorld(:final folderName) =>
        '?singleplayer_world=${Uri.encodeQueryComponent(folderName)}',
      QuickPlayServer(:final address) =>
        '?server=${Uri.encodeQueryComponent(address)}',
      null => '',
    };
    return 'modrinth://launch/instance/${Uri.encodeComponent(id)}$target';
  }

  /// The empty instance stays in its list, ready for the next time: only the
  /// Modrinth App itself can take it out.
  @override
  Future<void> remove(LauncherEntry entry) async {}
}
