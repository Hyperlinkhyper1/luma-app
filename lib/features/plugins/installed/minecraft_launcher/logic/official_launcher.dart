import 'dart:convert';
import 'dart:io';

import '../../../../../l10n/current_l.dart';
import '../data/minecraft_launcher_database.dart';
import 'fabric_installer.dart';
import 'forge_installer.dart';
import 'forge_style_install.dart';
import 'java_runtime_manager.dart';
import 'launcher_prefs.dart';
import 'launcher_process.dart';
import 'launcher_totals.dart';
import 'luma_client.dart';
import 'mc_paths.dart';
import 'memory_arguments.dart';
import 'neoforge_installer.dart';
import 'piston_meta_client.dart';
import 'quilt_installer.dart';
import 'shared_game_settings.dart';

class OfficialLauncherException implements Exception {
  OfficialLauncherException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Mojang's own Minecraft Launcher, used to start luma's instances when luma
/// itself cannot sign the player in.
///
/// luma adds an installation that points at the instance's folder and opens
/// the launcher; the player presses Play there. The sign-in stays entirely
/// between that launcher and Microsoft: luma never opens its account files.
class OfficialLauncher {
  OfficialLauncher({
    this.folder,
    Future<bool> Function()? isRunning,
    Future<bool> Function()? open,
  }) : _isRunning = isRunning ?? _runningNow,
       _open = open ?? _openNow;

  /// Its folder, when it is not the usual `.minecraft`.
  final Directory? folder;
  final Future<bool> Function() _isRunning;
  final Future<bool> Function() _open;

  /// The Microsoft Store build, and the one from minecraft.net.
  static const _storePackage = 'Microsoft.4297127D64EC6_8wekyb3d8bbwe';
  static const _processes = {'minecraft.exe', 'minecraftlauncher.exe'};

  static final _s = Platform.pathSeparator;

  Directory? get _root {
    if (folder != null) return folder;
    final appData = Platform.environment['APPDATA'];
    return appData == null ? null : Directory('$appData$_s.minecraft');
  }

  /// The launcher's lists of installations. An older Store build kept its own.
  Future<List<File>> _profileFiles() async {
    final root = _root;
    if (root == null) return const [];
    return [
      for (final name in const [
        'launcher_profiles.json',
        'launcher_profiles_microsoft_store.json',
      ])
        if (await File('${root.path}$_s$name').exists())
          File('${root.path}$_s$name'),
    ];
  }

  /// Whether it is on this PC and has been opened at least once.
  Future<bool> get isAvailable async =>
      Platform.isWindows && (await _profileFiles()).isNotEmpty;

  /// Puts [instance] in the launcher and opens it. False when everything is in
  /// place but the launcher could not be opened.
  Future<bool> handOff(
    McInstance instance, {
    int launches = 0,
    LauncherTotals? totals,
    void Function(String status, double? fraction)? onStatus,
  }) async {
    final files = await _profileFiles();
    if (files.isEmpty) {
      throw OfficialLauncherException(currentL.mcOfficialMissing);
    }
    final gameFolder = await McPaths.instanceDir(instance.id);
    onStatus?.call(currentL.mcOfficialSettingUp(instance.name), null);
    final client = await LumaClient.prepare(
      instance,
      launches: launches,
      totals: totals,
    );
    final version = await _versionFor(instance, client);

    final lists = {for (final file in files) file: await _read(file)};
    final profile = profileFor(
      await MemoryArguments.addedTo(
        instance,
        detail: await _detailOf(instance.versionId),
      ),
      gameFolder: gameFolder.path,
      versionId: version.id,
      withClient: client != null,
    );
    final key = profileKey(instance.id);
    final changed =
        !await version.isInstalled() ||
        lists.values.any(
          (list) => !_sameProfile((list['profiles'] as Map)[key], profile),
        );

    // It reads both only when it starts and writes its own list back over
    // ours when it closes.
    final running = await _isRunning();
    if (running && changed) {
      throw OfficialLauncherException(currentL.mcOfficialCloseFirst);
    }
    if (!running) {
      if (changed) await version.install(onStatus);
      // An installer for Forge writes to the same list.
      for (final file in files) {
        final list = await _read(file);
        final profiles = list['profiles'] as Map<String, dynamic>;
        final before = profiles[key];
        profiles[key] = {
          'created': before is Map && before['created'] is String
              ? before['created']
              : profile['lastUsed'],
          ...profile,
        };
        await _write(file, list);
      }
      await _removeOldVersions(instance.id, keep: version.id);
    }
    final prefs = await LauncherPrefsStore.instance.load();
    await SharedGameSettings.prepareForLaunch(
      instanceId: instance.id,
      instanceDir: gameFolder,
      prefs: prefs,
      includeLumaClient: client != null,
    );
    return _open();
  }

  /// Arguments of its own make the launcher leave out the ones Mojang
  /// suggests for the version, so luma has to know them. The game also runs
  /// without.
  static Future<VersionDetail?> _detailOf(String versionId) async {
    try {
      return await PistonMetaClient.instance.findVersionDetail(versionId);
    } catch (_) {
      return null;
    }
  }

  static String profileKey(String instanceId) => 'luma-$instanceId';

  /// The installation as the launcher stores it. The newest `lastUsed` is the
  /// one it selects when it opens.
  static Map<String, dynamic> profileFor(
    McInstance instance, {
    required String gameFolder,
    required String versionId,
    required bool withClient,
    DateTime? now,
  }) => {
    'gameDir': gameFolder,
    'icon': 'Crafting_Table',
    'javaArgs': [
      '-Xms${instance.minMemoryMb}M',
      '-Xmx${instance.maxMemoryMb}M',
      // The version carries this one, together with the client's jar.
      ...(instance.jvmArgs ?? '')
          .split(RegExp(r'\s+'))
          .where((a) => a.isNotEmpty)
          .where((a) => !withClient || !a.startsWith(LumaClient.addModsFlag)),
    ].join(' '),
    if (instance.javaPath case final String java) 'javaDir': java,
    'lastUsed': (now ?? DateTime.now()).toUtc().toIso8601String(),
    'lastVersionId': versionId,
    'name': '${instance.name} (luma)',
    'resolution': {
      'width': instance.resolutionWidth,
      'height': instance.resolutionHeight,
    },
    'type': 'custom',
  };

  static bool _sameProfile(Object? saved, Map<String, dynamic> wanted) {
    if (saved is! Map) return false;
    String text(Map<dynamic, dynamic> profile) => jsonEncode({
      for (final key in const [
        'gameDir',
        'javaArgs',
        'javaDir',
        'lastVersionId',
        'name',
      ])
        key: profile[key],
    });
    return text(saved) == text(wanted);
  }

  Future<Map<String, dynamic>> _read(File file) async {
    try {
      final json = jsonDecode(await file.readAsString());
      if (json is Map<String, dynamic> &&
          json['profiles'] is Map<String, dynamic>) {
        return json;
      }
    } on FormatException {
      // Told below.
    } on FileSystemException {
      // Told below.
    }
    throw OfficialLauncherException(currentL.mcOfficialUnreadable);
  }

  /// Written next to it and moved over it, so the launcher's own list is
  /// never left half written.
  Future<void> _write(File file, Map<String, dynamic> json) async {
    final part = File('${file.path}.luma');
    await part.writeAsString(
      const JsonEncoder.withIndent('  ').convert(json),
      flush: true,
    );
    await part.rename(file.path);
  }

  Future<_Version> _versionFor(
    McInstance instance,
    LumaClientLaunch? client,
  ) async {
    final versions = Directory('${_root!.path}${_s}versions');
    final loader = client == null ? instance.loader : 'fabric';
    if (loader == 'vanilla') return _VanillaVersion(instance.versionId);
    final build = client?.loaderVersion ?? instance.loaderVersion;
    if (build == null || build.isEmpty) {
      throw OfficialLauncherException(currentL.mcLaunchNoLoaderVersion(loader));
    }
    switch (loader) {
      case 'fabric' || 'quilt':
        final profile = loader == 'fabric'
            ? await FabricInstaller.fetchProfile(instance.versionId, build)
            : await QuiltInstaller.fetchProfile(instance.versionId, build);
        final id = '${_versionPrefix(instance.id)}$loader-${instance.versionId}';
        return _LoaderVersion(
          folder: Directory('${versions.path}$_s$id'),
          id: id,
          profile: profile,
          clientJar: client?.jar,
          jvmArgs: (jar) => client == null || jar == null
              ? const []
              : [
                  LumaClient.addModsArgument(instance.jvmArgs, jar),
                  ...client.jvmArgs.where(
                    (a) => !a.startsWith(LumaClient.addModsFlag),
                  ),
                ],
        );
      case 'forge' || 'neoforge':
        final installer = loader == 'forge'
            ? await ForgeInstaller.downloadInstaller(instance.versionId, build)
            : await NeoForgeInstaller.downloadInstaller(build);
        final id = await installedVersionId(installer);
        if (id == null) {
          throw OfficialLauncherException(currentL.mcLaunchUnknownLoader(loader));
        }
        return _InstallerVersion(
          id: id,
          installer: installer,
          root: _root!,
          instance: instance,
        );
      default:
        throw OfficialLauncherException(currentL.mcLaunchUnknownLoader(loader));
    }
  }

  /// The version a Forge or NeoForge installer adds, from the installer itself.
  static Future<String?> installedVersionId(File installer) async =>
      ForgeStyleInstall.versionIdOf(
        await ForgeStyleInstall.readInstallProfile(installer),
      );

  static String _versionPrefix(String instanceId) => 'luma-$instanceId-';

  /// Versions luma made for this instance before its loader or Minecraft
  /// version changed. Nothing else in the folder is luma's.
  Future<void> _removeOldVersions(
    String instanceId, {
    required String keep,
  }) async {
    final versions = Directory('${_root!.path}${_s}versions');
    if (instanceId.isEmpty || !await versions.exists()) return;
    await for (final entry in versions.list(followLinks: false)) {
      final name = entry.path.split(_s).last;
      if (entry is! Directory ||
          name == keep ||
          !name.startsWith(_versionPrefix(instanceId))) {
        continue;
      }
      try {
        await entry.delete(recursive: true);
      } on FileSystemException {
        // The game is still running with it.
      }
    }
  }

  static Future<bool> _runningNow() => isProcessRunning(_processes);

  static Future<bool> _openNow() async {
    final local = Platform.environment['LOCALAPPDATA'];
    try {
      if (local != null &&
          await Directory('$local${_s}Packages$_s$_storePackage').exists()) {
        await Process.start('explorer.exe', [
          'shell:AppsFolder\\$_storePackage!Minecraft',
        ], mode: ProcessStartMode.detached);
        return true;
      }
      for (final variable in const ['ProgramFiles(x86)', 'ProgramFiles']) {
        final folder = Platform.environment[variable];
        if (folder == null) continue;
        final exe = File(
          '$folder${_s}Minecraft Launcher${_s}MinecraftLauncher.exe',
        );
        if (!await exe.exists()) continue;
        await Process.start(
          exe.path,
          const [],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
    } on ProcessException {
      // The user can still open it themselves.
    }
    return false;
  }
}

/// The Minecraft version an installation starts, and how it gets there.
abstract class _Version {
  String get id;
  Future<bool> isInstalled();
  Future<void> install(
    void Function(String status, double? fraction)? onStatus,
  );
}

/// The launcher downloads Mojang's own versions itself.
class _VanillaVersion implements _Version {
  _VanillaVersion(this.id);
  @override
  final String id;
  @override
  Future<bool> isInstalled() async => true;
  @override
  Future<void> install(void Function(String, double?)? onStatus) async {}
}

/// Fabric or Quilt: a small file that builds on Mojang's version. The Luma
/// Client goes in with it, as arguments of the version rather than of the
/// installation, because those may hold a path with spaces.
class _LoaderVersion implements _Version {
  _LoaderVersion({
    required this.folder,
    required this.id,
    required this.profile,
    required this.clientJar,
    required this.jvmArgs,
  });

  final Directory folder;
  @override
  final String id;
  final Map<String, dynamic> profile;
  final File? clientJar;
  final List<String> Function(String? jar) jvmArgs;

  static final _s = Platform.pathSeparator;

  File get _file => File('${folder.path}$_s$id.json');

  /// A copy, because luma replaces its own jar when it updates.
  File? get _jar => clientJar == null
      ? null
      : File('${folder.path}$_s${clientJar!.uri.pathSegments.last}');

  Map<String, dynamic> get _json {
    final arguments = switch (profile['arguments']) {
      final Map<String, dynamic> map => map,
      _ => const <String, dynamic>{},
    };
    return {
      ...profile,
      'id': id,
      'arguments': {
        ...arguments,
        'jvm': [...?(arguments['jvm'] as List?), ...jvmArgs(_jar?.path)],
      },
    };
  }

  /// Fabric stamps the moment it was asked, which says nothing.
  static String _comparable(Map<String, dynamic> json) =>
      jsonEncode({...json}..remove('time')..remove('releaseTime'));

  @override
  Future<bool> isInstalled() async {
    if (_jar != null && !await _jar!.exists()) return false;
    try {
      final saved = jsonDecode(await _file.readAsString());
      return saved is Map<String, dynamic> &&
          _comparable(saved) == _comparable(_json);
    } on FormatException {
      return false;
    } on FileSystemException {
      return false;
    }
  }

  @override
  Future<void> install(void Function(String, double?)? onStatus) async {
    await folder.create(recursive: true);
    final jar = _jar;
    if (jar != null && !await jar.exists()) await clientJar!.copy(jar.path);
    await _file.writeAsString(jsonEncode(_json), flush: true);
    await for (final entry in folder.list()) {
      final name = entry.uri.pathSegments.last;
      if (entry is! File ||
          entry.path == jar?.path ||
          !name.startsWith('luma-client-')) {
        continue;
      }
      try {
        await entry.delete();
      } on FileSystemException {
        // The game is still running with it.
      }
    }
  }
}

/// Forge and NeoForge only install through their own installer.
class _InstallerVersion implements _Version {
  _InstallerVersion({
    required this.id,
    required this.installer,
    required this.root,
    required this.instance,
  });

  @override
  final String id;
  final File installer;
  final Directory root;
  final McInstance instance;

  static final _s = Platform.pathSeparator;

  @override
  Future<bool> isInstalled() =>
      File('${root.path}${_s}versions$_s$id$_s$id.json').exists();

  @override
  Future<void> install(void Function(String, double?)? onStatus) async {
    if (await isInstalled()) return;
    final manifest = await PistonMetaClient.instance.fetchManifest();
    final entry = manifest.versions
        .where((v) => v.id == instance.versionId)
        .firstOrNull;
    if (entry == null) {
      throw OfficialLauncherException(
        currentL.mcLaunchVersionNotListed(instance.versionId),
      );
    }
    final detail = await PistonMetaClient.instance.fetchVersionDetail(entry);
    final java =
        instance.javaPath ??
        await JavaRuntimeManager.instance.ensureRuntime(
          detail.javaMajorVersion,
          onProgress: onStatus,
        );
    final neo = instance.loader == 'neoforge';
    onStatus?.call(
      neo
          ? currentL.mcNeoForgeRunningInstaller
          : currentL.mcForgeRunningInstaller,
      null,
    );
    final result = await Process.run(
      java.replaceFirst(RegExp(r'javaw\.exe$', caseSensitive: false), 'java.exe'),
      ['-jar', installer.path, '--installClient', root.path],
      workingDirectory: installer.parent.path,
    );
    if (result.exitCode != 0 || !await isInstalled()) {
      final output = '${result.stdout}\n${result.stderr}'.trim();
      throw OfficialLauncherException(
        neo
            ? currentL.mcNeoForgeInstallerFailed(output)
            : currentL.mcForgeInstallerFailed(output),
      );
    }
  }
}
