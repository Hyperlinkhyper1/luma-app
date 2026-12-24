import 'dart:convert';
import 'dart:io';

import '../../data/minecraft_launcher_database.dart';
import '../external_instance_import.dart';
import '../launcher_process.dart';
import '../luma_client.dart';
import '../quick_play.dart';
import 'other_launcher.dart';

/// Prism Launcher and MultiMC, which share their instance format and their
/// `--launch` argument. With it the main window stays closed.
class MmcLauncher extends OtherLauncher {
  MmcLauncher({
    required this.kind,
    required super.root,
    required super.exe,
    super.running,
    super.startProgram,
  });

  @override
  final ExternalLauncher kind;

  @override
  LauncherStart get startsAs => LauncherStart.hidden;
  @override
  bool get takesClient => true;
  @override
  bool get canReconfigure => true;

  static final _s = OtherLauncher.s;

  static const _loaders = {
    'fabric': 'net.fabricmc.fabric-loader',
    'quilt': 'org.quiltmc.quilt-loader',
    'forge': 'net.minecraftforge',
    'neoforge': 'net.neoforged',
  };

  @override
  Future<bool> isOpen() =>
      isProcessRunning({
        kind == ExternalLauncher.prism ? 'prismlauncher.exe' : 'multimc.exe',
      });

  Future<Directory> _instances() =>
      ExternalInstanceScanner.mmcInstancesDir(kind, root);

  @override
  Future<LauncherEntry> create(
    McInstance instance, {
    void Function(String status, double? fraction)? onStatus,
    bool Function()? isCancelled,
  }) async {
    final folder = await OtherLauncher.freeFolder(
      await _instances(),
      '${instance.name} (luma)',
    );
    final game = await Directory('${folder.path}$_s.minecraft').create();
    return _entry(folder, game);
  }

  LauncherEntry _entry(Directory folder, Directory game) => LauncherEntry(
    id: folder.path.split(_s).last,
    folder: folder.path,
    gameDir: game.path,
  );

  @override
  Future<void> configure(
    LauncherEntry entry,
    McInstance instance, {
    LumaClientLaunch? client,
    void Function(String status, double? fraction)? onStatus,
  }) async {
    final (:loader, :version) = OtherLauncher.loaderFor(instance, client);
    await OtherLauncher.writeWhole(
      File('${entry.folder}${_s}mmc-pack.json'),
      jsonEncode({
        'components': [
          {
            'uid': 'net.minecraft',
            'version': instance.versionId,
            'important': true,
          },
          if (_loaders[loader] case final String uid)
            {'uid': uid, 'version': version},
        ],
        'formatVersion': 1,
      }),
    );
    final file = File('${entry.folder}${_s}instance.cfg');
    final before = await file.exists()
        ? parseLauncherIni(await file.readAsString())
        : const <String, String>{};
    await OtherLauncher.writeWhole(
      file,
      instanceCfg(
        instance,
        client: client,
        // What the launcher counted itself.
        counted: {
          for (final key in const [
            'totalTimePlayed',
            'lastTimePlayed',
            'lastLaunchTime',
          ])
            if (int.tryParse(before[key] ?? '') case final int value)
              key: '$value',
        },
      ),
    );
  }

  /// The plain format both launchers read. Prism Launcher only expects its
  /// newer one, with other escapes, once there is a `ConfigVersion`.
  static String instanceCfg(
    McInstance instance, {
    LumaClientLaunch? client,
    Map<String, String> counted = const {},
  }) {
    final own = (instance.jvmArgs ?? '')
        .split(RegExp(r'\s+'))
        .where((a) => a.isNotEmpty)
        .where(
          (a) => client == null || !a.startsWith(LumaClient.addModsFlag),
        );
    final jvmArgs = [...own, ...?client?.jvmArgs.map(_quoted)].join(' ');
    final values = {
      'InstanceType': 'OneSix',
      'name': '${instance.name} (luma)',
      'OverrideMemory': 'true',
      'MinMemAlloc': '${instance.minMemoryMb}',
      'MaxMemAlloc': '${instance.maxMemoryMb}',
      'OverrideWindow': 'true',
      'LaunchMaximized': '${instance.fullscreen}',
      'MinecraftWinWidth': '${instance.resolutionWidth}',
      'MinecraftWinHeight': '${instance.resolutionHeight}',
      if (jvmArgs.isNotEmpty) ...{
        'OverrideJavaArgs': 'true',
        'JvmArgs': jvmArgs,
      },
      if (instance.javaPath case final String java) ...{
        'OverrideJavaLocation': 'true',
        'JavaPath': java.replaceAll(r'\', '/'),
      },
      ...counted,
    };
    return values.entries
        .map((e) => '${e.key}=${_escaped(e.value)}\n')
        .join();
  }

  /// `-Dkey="C:/a b"`: they split arguments on spaces outside quotes, and a
  /// backslash counts as an escape in MultiMC.
  static String _quoted(String argument) {
    final value = argument.indexOf('=') + 1;
    return '${argument.substring(0, value)}'
        '"${argument.substring(value).replaceAll(r'\', '/')}"';
  }

  static String _escaped(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('\n', r'\n')
      .replaceAll('\t', r'\t')
      .replaceAll('#', r'\#');

  @override
  Future<LauncherEntry?> find(String gameDir) async {
    final game = Directory(gameDir);
    final folder = game.parent;
    return OtherLauncher.samePath(
              folder.parent.path,
              (await _instances()).path,
            ) &&
            await File('${folder.path}${_s}instance.cfg').exists()
        ? _entry(folder, game)
        : null;
  }

  @override
  Future<void> start(LauncherEntry entry, {QuickPlayTarget? quickPlay}) => run([
    '--launch',
    entry.id,
    ...switch (quickPlay) {
      QuickPlayWorld(:final folderName) => ['--world', folderName],
      QuickPlayServer(:final address) => ['--server', address],
      null => const [],
    },
  ]);

  @override
  Future<void> remove(LauncherEntry entry) async {
    await OtherLauncher.deleteIfEmpty(Directory(entry.gameDir), const {
      'logs',
    });
    if (await Directory(entry.gameDir).exists()) return;
    // `patches` and `jarmods` hold what the player changed there.
    await OtherLauncher.deleteIfEmpty(Directory(entry.folder), const {
      'instance.cfg',
      'mmc-pack.json',
      'natives',
      'libraries',
    });
  }
}
