import 'dart:convert';
import 'dart:io';

import '../../../../../../l10n/current_l.dart';
import '../../data/minecraft_launcher_database.dart';
import '../curseforge_api_client.dart';
import '../external_instance_import.dart';
import '../fabric_installer.dart';
import '../launcher_process.dart';
import '../luma_client.dart';
import '../quick_play.dart';
import 'other_launcher.dart';

/// CurseForge has no way to start an instance from outside. luma puts the
/// instance in its folder, which it looks through when it opens, and the
/// player presses Play there.
class CurseForgeLauncher extends OtherLauncher {
  CurseForgeLauncher({
    required super.root,
    required super.exe,
    super.running,
    super.startProgram,
  });

  static final _s = OtherLauncher.s;

  @override
  ExternalLauncher get kind => ExternalLauncher.curseForge;
  @override
  LauncherStart get startsAs => LauncherStart.byHand;
  @override
  bool get takesClient => false;
  @override
  bool get canReconfigure => true;

  static const _metadata = {
    'minecraftinstance.json',
    '.curseclient',
    'user-prefs.json',
  };

  @override
  Set<String> get ownFiles => _metadata;

  @override
  Future<bool> isOpen() => isProcessRunning(const {'curseforge.exe'});

  /// [root] is the folder set in CurseForge's settings, which holds
  /// `Instances`.
  Directory get _instances => Directory('${root.path}${_s}Instances');

  @override
  Future<LauncherEntry> create(
    McInstance instance, {
    void Function(String status, double? fraction)? onStatus,
    bool Function()? isCancelled,
  }) async {
    final folder = await OtherLauncher.freeFolder(
      _instances,
      '${instance.name} (luma)',
    );
    return _entry(folder.path);
  }

  LauncherEntry _entry(String folder) => LauncherEntry(
    id: folder.split(_s).last,
    folder: folder,
    gameDir: folder,
  );

  @override
  Future<void> configure(
    LauncherEntry entry,
    McInstance instance, {
    LumaClientLaunch? client,
    void Function(String status, double? fraction)? onStatus,
  }) async {
    final (:loader, :version) = OtherLauncher.loaderFor(instance, null);
    final baseModLoader = switch (loader) {
      'vanilla' => null,
      'fabric' => fabricLoader(
        instance.versionId,
        version!,
        await FabricInstaller.fetchProfile(instance.versionId, version),
      ),
      // CurseForge wants more about these than only its own service knows.
      'quilt' => await CurseForgeApiClient.instance.modLoader(
        'quilt-$version-${instance.versionId}',
      ),
      _ => await CurseForgeApiClient.instance.modLoader('$loader-$version'),
    };
    final file = File('${entry.folder}${_s}minecraftinstance.json');
    Map<String, dynamic> before = const {};
    try {
      before = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } on FileSystemException {
      // The first time.
    } on FormatException {
      throw OtherLauncherException(currentL.mcOtherUnreadable(name));
    }
    await OtherLauncher.writeWhole(
      file,
      jsonEncode(
        instanceJson(
          instance,
          folder: entry.folder,
          baseModLoader: baseModLoader,
          before: before,
        ),
      ),
    );
  }

  static Map<String, dynamic> instanceJson(
    McInstance instance, {
    required String folder,
    required Map<String, dynamic>? baseModLoader,
    Map<String, dynamic> before = const {},
  }) {
    const never = '0001-01-01T00:00:00';
    return {
      'isUnlocked': true,
      'lastPlayed': never,
      'playedCount': 0,
      'timePlayed': 0,
      'manifest': null,
      'fileDate': never,
      'installedModpack': null,
      'projectID': 0,
      'fileID': 0,
      'customAuthor': null,
      'modpackOverrides': const <Object>[],
      'profileImagePath': null,
      'guid': _guid(instance.id),
      'gameTypeID': 432,
      'cachedScans': const <Object>[],
      'isValid': true,
      'lastPreviousMatchUpdate': never,
      'lastRefreshAttempt': never,
      'isEnabled': true,
      'gameVersionFlavor': null,
      'gameVersionTypeId': null,
      'preferenceReleaseType': 1,
      'installDate': instance.createdAt.toUtc().toIso8601String(),
      'installedAddons': const <Object>[],
      'installedGamePrerequisites': const <Object>[],
      ...before,
      'name': '${instance.name} (luma)',
      'installPath': '$folder$_s',
      'gameVersion': instance.versionId,
      'baseModLoader': baseModLoader,
      'isVanilla': baseModLoader == null,
      'isMemoryOverride': true,
      'allocatedMemory': instance.maxMemoryMb,
      'javaArgsOverride': (instance.jvmArgs ?? '').trim().isEmpty
          ? null
          : instance.jvmArgs!.trim(),
    };
  }

  /// luma's instance ids are 32 hex digits.
  static String _guid(String id) {
    final hex = id
        .replaceAll(RegExp('[^0-9a-f]'), '')
        .padRight(32, '0')
        .substring(0, 32);
    return [
      for (final (from, to) in const [(0, 8), (8, 12), (12, 16), (16, 20)])
        hex.substring(from, to),
      hex.substring(20),
    ].join('-');
  }

  /// Fabric as CurseForge describes it, with Fabric's own version file.
  static Map<String, dynamic> fabricLoader(
    String minecraft,
    String version,
    Map<String, dynamic> profile,
  ) {
    const path = 'net/fabricmc/fabric-loader';
    final jar = 'fabric-loader-$version.jar';
    return {
      'forgeVersion': version,
      'name': 'fabric-$version-$minecraft',
      'type': 4,
      'downloadUrl': 'https://maven.fabricmc.net/$path/$version/$jar',
      'filename': jar,
      'installMethod': 4,
      'latest': false,
      'recommended': false,
      'versionJson': jsonEncode({
        ...profile,
        'id': 'fabric-loader-$version-$minecraft',
      }),
      'librariesInstallLocation': '{0}libraries/$path/$version',
      'minecraftVersion': minecraft,
    };
  }

  @override
  Future<LauncherEntry?> find(String gameDir) async =>
      OtherLauncher.samePath(Directory(gameDir).parent.path, _instances.path)
      ? _entry(gameDir)
      : null;

  @override
  Future<void> start(LauncherEntry entry, {QuickPlayTarget? quickPlay}) =>
      run(const []);

  @override
  Future<void> remove(LauncherEntry entry) => OtherLauncher.deleteIfEmpty(
    Directory(entry.folder),
    const {..._metadata, 'logs'},
  );
}
