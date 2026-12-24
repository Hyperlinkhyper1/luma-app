import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../../../../../../l10n/current_l.dart';
import '../../data/minecraft_launcher_database.dart';
import '../external_instance_import.dart';
import '../fabric_installer.dart';
import '../forge_installer.dart';
import '../java_runtime_manager.dart';
import '../launcher_process.dart';
import '../luma_client.dart';
import '../mc_paths.dart';
import '../neoforge_installer.dart';
import '../official_launcher.dart';
import '../piston_meta_client.dart';
import '../quick_play.dart';
import '../quilt_installer.dart';
import '../safe_path.dart';
import 'other_launcher.dart';

/// ATLauncher, whose `--launch` starts an instance without its main window.
/// Its `instance.json` is a complete version file, loader included, so luma
/// puts that together here.
class AtLauncher extends OtherLauncher {
  AtLauncher({
    required super.root,
    required super.exe,
    super.running,
    super.startProgram,
  });

  static final _s = OtherLauncher.s;

  @override
  ExternalLauncher get kind => ExternalLauncher.atLauncher;
  @override
  LauncherStart get startsAs => LauncherStart.hidden;
  @override
  bool get takesClient => true;
  @override
  bool get canReconfigure => true;

  static const _metadata = {
    'instance.json',
    'instance.json.bak',
    'instance.png',
  };

  @override
  Set<String> get ownFiles => _metadata;

  @override
  Directory disabledMods(LauncherEntry entry) =>
      Directory('${entry.gameDir}${_s}disabledmods');

  @override
  Future<bool> isOpen() =>
      isJavaRunningWith(const {'com.atlauncher.App', 'ATLauncher.exe'});

  Directory get _instances => Directory('${root.path}${_s}instances');
  Directory get _libraries => Directory('${root.path}${_s}libraries');

  /// How `--launch` finds an instance. Only letters and digits, which also
  /// survive the way through a Windows command line.
  static String safeName(String name) =>
      name.replaceAll(RegExp('[^A-Za-z0-9]'), '');

  /// The name the player sees there. It has to go on matching [id], so an
  /// instance that was renamed in luma keeps its first name in ATLauncher.
  static String nameFor(
    McInstance instance,
    String id,
    Map<String, dynamic> before,
  ) {
    final name = '${instance.name} (luma)';
    final safe = safeName(name);
    if (id == safe) return name;
    final number = id.startsWith(safe) ? id.substring(safe.length) : '';
    if (int.tryParse(number) != null) return '$name $number';
    return switch (before) {
      {'launcher': {'name': final String kept}} => kept,
      _ => id,
    };
  }

  Future<Set<String>> _takenNames() async => {
    if (await _instances.exists())
      await for (final entry in _instances.list(followLinks: false))
        if (await _nameOf(entry.path) case final String name)
          safeName(name).toLowerCase(),
  };

  static Future<String?> _nameOf(String folder) async {
    try {
      final json = jsonDecode(
        await File('$folder${_s}instance.json').readAsString(),
      );
      return switch (json) {
        {'launcher': {'name': final String name}} => name,
        _ => null,
      };
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<LauncherEntry> create(
    McInstance instance, {
    void Function(String status, double? fraction)? onStatus,
    bool Function()? isCancelled,
  }) async {
    final taken = await _takenNames();
    final wanted = safeName('${instance.name} luma');
    for (var i = 1; ; i++) {
      final id = i == 1 ? wanted : '$wanted$i';
      final folder = Directory('${_instances.path}$_s$id');
      if (taken.contains(id.toLowerCase()) || await folder.exists()) continue;
      await folder.create(recursive: true);
      return LauncherEntry(id: id, folder: folder.path, gameDir: folder.path);
    }
  }

  @override
  Future<void> configure(
    LauncherEntry entry,
    McInstance instance, {
    LumaClientLaunch? client,
    void Function(String status, double? fraction)? onStatus,
  }) async {
    final (:loader, :version) = OtherLauncher.loaderFor(instance, client);
    final manifest = await PistonMetaClient.instance.fetchManifest();
    final listed = manifest.versions
        .where((v) => v.id == instance.versionId)
        .firstOrNull;
    if (listed == null) {
      throw OtherLauncherException(
        currentL.mcLaunchVersionNotListed(instance.versionId),
      );
    }
    final vanilla = await PistonMetaClient.instance.fetchVersionJson(listed);
    final profile = switch (loader) {
      'vanilla' => null,
      'fabric' => await FabricInstaller.fetchProfile(
        instance.versionId,
        version!,
      ),
      'quilt' => await QuiltInstaller.fetchProfile(
        instance.versionId,
        version!,
      ),
      'forge' || 'neoforge' => await _installForge(
        instance,
        listed,
        neo: loader == 'neoforge',
        build: version!,
        onStatus: onStatus,
      ),
      _ => throw OtherLauncherException(
        currentL.mcLaunchUnknownLoader(loader),
      ),
    };
    final libraries = [
      for (final library in (profile?['libraries'] as List?) ?? const [])
        if (library is Map<String, dynamic>) await _library(library),
    ];

    final file = File('${entry.folder}${_s}instance.json');
    Map<String, dynamic> before = const {};
    try {
      before = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } on FileSystemException {
      // The first time.
    } on FormatException {
      // Written again below.
    }
    await OtherLauncher.writeWhole(
      file,
      jsonEncode(
        instanceJson(
          instance,
          id: entry.id,
          vanilla: vanilla,
          vanillaSha1: listed.sha1,
          profile: profile,
          profileLibraries: libraries,
          loader: loader,
          loaderVersion: version,
          client: client,
          before: before,
        ),
      ),
    );
  }

  /// Mojang's version file with the loader's on top and ATLauncher's own
  /// settings under `launcher`.
  static Map<String, dynamic> instanceJson(
    McInstance instance, {
    required String id,
    required Map<String, dynamic> vanilla,
    required String vanillaSha1,
    required String loader,
    Map<String, dynamic>? profile,
    List<Map<String, dynamic>> profileLibraries = const [],
    String? loaderVersion,
    LumaClientLaunch? client,
    Map<String, dynamic> before = const {},
  }) {
    // Old versions have one line instead of a list, and a loader for them
    // repeats the whole line.
    final line = profile?['minecraftArguments'] ?? vanilla['minecraftArguments'];
    List<dynamic> arguments(String kind) => [
      for (final json in [vanilla, ?profile])
        if (json['arguments'] case final Map<String, dynamic> lists)
          ...?(lists[kind] as List?),
    ];
    final ownArgs = (instance.jvmArgs ?? '')
        .split(RegExp(r'\s+'))
        .where((a) => a.isNotEmpty)
        .where((a) => client == null || !a.startsWith(LumaClient.addModsFlag))
        .join(' ');
    final java = instance.javaPath;
    return {
      ...vanilla,
      if (before['uuid'] case final String uuid) 'uuid': uuid,
      'mainClass': profile?['mainClass'] ?? vanilla['mainClass'],
      'libraries': [...profileLibraries, ...vanilla['libraries'] as List],
      'arguments': {
        'game': [
          if (line is String) ...line.split(' ').where((a) => a.isNotEmpty),
          ...arguments('game'),
        ],
        // Here and not with the settings, because those are cut at every
        // space and the client's path may hold one.
        'jvm': [...arguments('jvm'), ...?client?.jvmArgs],
      },
      'launcher': {
        'mods': const <Object>[],
        ...?before['launcher'] as Map<String, dynamic>?,
        'name': nameFor(instance, id, before),
        'pack': 'Minecraft',
        'description': '${instance.name} (luma)',
        'packId': 0,
        'externalPackId': 0,
        'version': instance.versionId,
        'minecraftVersionSha1': vanillaSha1,
        'enableCurseForgeIntegration': true,
        'enableEditingMods': true,
        'loaderVersion': loader == 'vanilla'
            ? null
            : {
                'version': loaderVersion,
                'rawVersion': loaderVersion,
                'recommended': false,
                'type': const {
                  'fabric': 'Fabric',
                  'quilt': 'Quilt',
                  'forge': 'Forge',
                  'neoforge': 'NeoForge',
                }[loader],
                'downloadables': const <String, Object>{},
              },
        'requiredMemory': 0,
        'requiredPermGen': 0,
        'maximumMemory': instance.maxMemoryMb,
        'javaArguments': ownArgs.isEmpty ? null : ownArgs,
        // It wants the folder that `bin` is in.
        'javaPath': java == null ? null : File(java).parent.parent.path,
        'useJavaProvidedByMinecraft': java == null ? null : false,
        'quickPlay': const <String, Object>{},
        'isDev': false,
        'isPlayable': true,
        'assetsMapToResources': false,
        'overridePaths': const <Object>[],
        'checkForUpdates': true,
        'ignoredUpdates': const <Object>[],
        'ignoreAllUpdates': false,
        'vanillaInstance': true,
      },
    };
  }

  /// A loader's library the way Mojang describes them. ATLauncher checks
  /// every file against its hash, so one that comes without is fetched here.
  Future<Map<String, dynamic>> _library(Map<String, dynamic> library) async {
    if (library['downloads'] is Map) return library;
    final name = library['name'] as String;
    final base = library['url'] as String? ?? 'https://libraries.minecraft.net/';
    final path = mavenPath(name);
    final url = '${base.endsWith('/') ? base : '$base/'}$path';
    var sha1Hex = library['sha1'];
    var size = library['size'];
    if (sha1Hex is! String || size is! int) {
      final target = safeJoin(_libraries.path, path);
      if (target == null) {
        throw OtherLauncherException(currentL.mcLaunchUnsafeLibraryPath(path));
      }
      final file = File(target);
      if (!await file.exists()) {
        final response = await http
            .get(Uri.parse(url))
            .timeout(const Duration(minutes: 2));
        if (response.statusCode != 200) {
          throw OtherLauncherException(
            currentL.mcPistonRequestFailed('${response.statusCode}', url),
          );
        }
        await file.parent.create(recursive: true);
        final part = File('$target.luma');
        await part.writeAsBytes(response.bodyBytes, flush: true);
        await part.rename(target);
      }
      final bytes = await file.readAsBytes();
      sha1Hex = sha1.convert(bytes).toString();
      size = bytes.length;
    }
    return {
      'name': name,
      'downloads': {
        'artifact': {'path': path, 'sha1': sha1Hex, 'size': size, 'url': url},
      },
    };
  }

  /// `group:artifact:version[:classifier][@extension]` as a path.
  static String mavenPath(String name) {
    final at = name.split('@');
    final parts = at.first.split(':');
    final [group, artifact, version, ...rest] = parts;
    final classifier = rest.isEmpty ? '' : '-${rest.first}';
    final extension = at.length > 1 ? at[1] : 'jar';
    return '${group.replaceAll('.', '/')}/$artifact/$version/'
        '$artifact-$version$classifier.$extension';
  }

  /// Runs the Forge or NeoForge installer in a folder of its own and copies
  /// the libraries it made to ATLauncher, which can't make them itself.
  Future<Map<String, dynamic>> _installForge(
    McInstance instance,
    VersionManifestEntry listed, {
    required bool neo,
    required String build,
    void Function(String status, double? fraction)? onStatus,
  }) async {
    onStatus?.call(
      neo
          ? currentL.mcNeoForgeDownloadingInstaller
          : currentL.mcForgeDownloadingInstaller,
      null,
    );
    final installer = neo
        ? await NeoForgeInstaller.downloadInstaller(build)
        : await ForgeInstaller.downloadInstaller(instance.versionId, build);
    final id = await OfficialLauncher.installedVersionId(installer);
    if (id == null) {
      throw OtherLauncherException(
        currentL.mcLaunchUnknownLoader(neo ? 'neoforge' : 'forge'),
      );
    }
    final detail = await PistonMetaClient.instance.fetchVersionDetail(listed);
    final java =
        instance.javaPath ??
        await JavaRuntimeManager.instance.ensureRuntime(
          detail.javaMajorVersion,
          onProgress: onStatus,
        );
    onStatus?.call(
      neo
          ? currentL.mcNeoForgeRunningInstaller
          : currentL.mcForgeRunningInstaller,
      null,
    );
    final stage = await (await McPaths.root()).createTemp('forge-');
    try {
      // The installer refuses a folder no launcher has been in.
      await File(
        '${stage.path}${_s}launcher_profiles.json',
      ).writeAsString('{"profiles":{}}');
      final result = await Process.run(
        java.replaceFirst(
          RegExp(r'javaw\.exe$', caseSensitive: false),
          'java.exe',
        ),
        ['-jar', installer.path, '--installClient', stage.path],
        workingDirectory: stage.path,
      );
      final version = File(
        '${stage.path}${_s}versions$_s$id$_s$id.json',
      );
      if (result.exitCode != 0 || !await version.exists()) {
        final output = '${result.stdout}\n${result.stderr}'.trim();
        throw OtherLauncherException(
          neo
              ? currentL.mcNeoForgeInstallerFailed(output)
              : currentL.mcForgeInstallerFailed(output),
        );
      }
      await _copyLibraries(Directory('${stage.path}${_s}libraries'));
      return jsonDecode(await version.readAsString()) as Map<String, dynamic>;
    } finally {
      await stage.delete(recursive: true).then((_) {}, onError: (_) {});
    }
  }

  Future<void> _copyLibraries(Directory from) async {
    if (!await from.exists()) return;
    await for (final file in from.list(recursive: true, followLinks: false)) {
      if (file is! File) continue;
      final target = File(
        '${_libraries.path}${file.path.substring(from.path.length)}',
      );
      if (await target.exists() &&
          await target.length() == await file.length()) {
        continue;
      }
      await target.parent.create(recursive: true);
      await file.copy(target.path);
    }
  }

  @override
  Future<LauncherEntry?> find(String gameDir) async {
    final folder = Directory(gameDir);
    if (!OtherLauncher.samePath(folder.parent.path, _instances.path)) {
      return null;
    }
    final name = await _nameOf(gameDir);
    if (name == null) return null;
    final safe = safeName(name);
    return LauncherEntry(
      id: safe.isEmpty ? name : safe,
      folder: gameDir,
      gameDir: gameDir,
    );
  }

  /// It can't take a world or a server along.
  @override
  Future<void> start(LauncherEntry entry, {QuickPlayTarget? quickPlay}) =>
      run([
        '--launch',
        entry.id,
        '--close-launcher',
        '--no-console',
        '--no-launcher-update',
      ]);

  @override
  Future<void> remove(LauncherEntry entry) => OtherLauncher.deleteIfEmpty(
    Directory(entry.folder),
    const {..._metadata, 'logs'},
  );
}
