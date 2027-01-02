import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../data/minecraft_launcher_database.dart';
import 'fabric_installer.dart';
import 'launcher_prefs.dart';
import 'launcher_totals.dart';
import 'mc_paths.dart';
import 'wardrobe/cosmetics_pass.dart';
import 'wardrobe/game_shop.dart';
import 'wardrobe/wardrobe_store.dart';

/// Whether an instance can run the Luma Client, and if not, why.
enum LumaClientFit {
  /// Fabric, or vanilla that Fabric can be put under for the launch.
  ready,

  /// The client is made for other Minecraft versions.
  otherVersion,

  /// Forge, NeoForge and Quilt instances cannot load it.
  otherLoader,

  /// Fabric is there, but older than the client needs.
  oldLoader,
}

/// What a launch with the client needs on top of a normal one.
class LumaClientLaunch {
  const LumaClientLaunch({
    required this.loaderVersion,
    required this.jar,
    required this.jvmArgs,
  });

  /// The Fabric loader to launch with.
  final String loaderVersion;
  final File jar;
  final List<String> jvmArgs;
}

/// The in-game side of the launcher: a Fabric mod with luma's own main menu,
/// HUD and zoom, built from `minecraft_client/` and bundled as an asset.
///
/// It is handed to Fabric with `-Dfabric.addMods`, so it is never put in the
/// instance's own mods folder: nothing to clean up when it is switched off,
/// and an update of luma updates it everywhere.
class LumaClient {
  const LumaClient._();

  /// The Minecraft releases with a jar of their own, and the oldest Fabric
  /// loader each runs on. Matches `minecraft_client/versions/`.
  static const oldestLoaders = {
    '26.2': '0.19.0',
    '26.3': '0.20.0',
    '26.4': '0.20.0',
  };

  /// Shown to the user.
  static final versions =
      '${oldestLoaders.keys.first}–${oldestLoaders.keys.last}';

  static const addModsFlag = '-Dfabric.addMods=';

  static String asset(String release) =>
      'assets/minecraft_client/luma-client-$release.jar';

  /// `26.4` for 26.4 and its hotfixes such as 26.4.1; null when the client
  /// has no jar for [versionId], snapshots included.
  static String? releaseOf(String versionId) {
    final release = RegExp(
      r'^(\d+\.\d+)(\.\d+)?$',
    ).firstMatch(versionId)?.group(1);
    return oldestLoaders.containsKey(release) ? release : null;
  }

  static LumaClientFit fit({
    required String versionId,
    required String loader,
    String? loaderVersion,
  }) {
    final release = releaseOf(versionId);
    if (release == null) return LumaClientFit.otherVersion;
    return switch (loader) {
      'vanilla' => LumaClientFit.ready,
      'fabric' =>
        _isNewEnough(loaderVersion ?? '', oldestLoaders[release]!)
            ? LumaClientFit.ready
            : LumaClientFit.oldLoader,
      _ => LumaClientFit.otherLoader,
    };
  }

  static LumaClientFit fitOf(McInstance instance) => fit(
    versionId: instance.versionId,
    loader: instance.loader,
    loaderVersion: instance.loaderVersion,
  );

  static bool _isNewEnough(String loaderVersion, String oldest) {
    final parts = loaderVersion.split(RegExp('[.+-]')).map(int.tryParse);
    for (final (i, needed) in oldest.split('.').map(int.parse).indexed) {
      final part = parts.elementAtOrNull(i) ?? 0;
      if (part != needed) return part > needed;
    }
    return true;
  }

  /// Unpacks the client and writes what it shows about the instance. Null
  /// when this instance starts without it.
  static Future<LumaClientLaunch?> prepare(
    McInstance instance, {
    required int launches,
    LauncherTotals? totals,
  }) async {
    final prefs = await LauncherPrefsStore.instance.load();
    if (!prefs.usesLumaClient(instance.id)) return null;
    final release = releaseOf(instance.versionId);
    if (release == null || fitOf(instance) != LumaClientFit.ready) return null;

    var loaderVersion = instance.loaderVersion;
    if (instance.loader == 'vanilla') {
      // Mods left from an earlier loader would suddenly load again.
      final mods = await McPaths.instanceSubDir(instance.id, 'mods');
      if (await mods.list().any((f) => f.path.endsWith('.jar'))) return null;
      loaderVersion = await _newestLoader(instance.versionId, release);
    }
    if (loaderVersion == null) return null;

    final File jar;
    final File info;
    try {
      jar = await unpack(release);
      final ownDir = await McPaths.ownDir(instance.id);
      info = File(
        '${ownDir.path}${Platform.pathSeparator}.luma-client.json',
      );
      await info.writeAsString(
        jsonEncode({
          'instanceName': instance.name,
          'playTimeSeconds': instance.totalPlayTimeSeconds,
          'launches': launches,
          'launcher': ?totals?.toJson(),
          'wardrobe': (await WardrobeStore.instance.fileForGame()).path,
          'wardrobeOwned': (await WardrobeStore.instance.ownedForGame()).path,
          'cosmeticsPass': (await CosmeticsPass.file()).path,
          'luminaShop': (await GameShop.instance.forGame()).path,
        }),
      );
      unawaited(CosmeticsPass.instance.refresh());
    } on FileSystemException {
      // A full disk or a locked file should not keep the game from starting.
      return null;
    }
    return LumaClientLaunch(
      loaderVersion: loaderVersion,
      jar: jar,
      jvmArgs: [
        addModsArgument(instance.jvmArgs, jar.path),
        '-Dluma.client.info=${info.path}',
      ],
    );
  }

  /// A later `-Dfabric.addMods` replaces an earlier one, so the user's own
  /// has to be carried along.
  static String addModsArgument(String? userArgs, String jarPath) {
    final own = (userArgs ?? '')
        .split(RegExp(r'\s+'))
        .where((a) => a.startsWith(addModsFlag))
        .map((a) => a.substring(addModsFlag.length))
        .where((a) => a.isNotEmpty)
        .lastOrNull;
    final separator = Platform.isWindows ? ';' : ':';
    return '$addModsFlag${[?own, jarPath].join(separator)}';
  }

  static Future<String?> _newestLoader(String versionId, String release) async {
    try {
      final builds = await FabricInstaller.fetchLoaderVersions(versionId);
      final build = builds.where((b) => b.stable).firstOrNull;
      return build != null &&
              _isNewEnough(build.version, oldestLoaders[release]!)
          ? build.version
          : null;
    } catch (_) {
      // Without Fabric's server the instance still starts as plain vanilla.
      return null;
    }
  }

  /// Puts the bundled jar in `minecraft/client/`. Its name carries its hash:
  /// a running game keeps its jar locked, so a new one cannot replace it.
  static Future<File> unpack(
    String release, {
    AssetBundle? bundle,
    Directory? into,
  }) async {
    final data = await (bundle ?? rootBundle).load(asset(release));
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final hash = sha1.convert(bytes).toString();
    final folder = into ?? await McPaths.client();
    final jar = File(
      '${folder.path}${Platform.pathSeparator}'
      'luma-client-$release-${hash.substring(0, 12)}.jar',
    );
    // Until there were jars for more than one version, theirs had no release
    // in the name.
    final replaced = RegExp(
      '^luma-client-(${RegExp.escape(release)}-)?[0-9a-f]{12}\\.jar\$',
    );
    final intact =
        await jar.exists() &&
        sha1.convert(await jar.readAsBytes()).toString() == hash;
    if (!intact) await jar.writeAsBytes(bytes, flush: true);
    await for (final old in folder.list()) {
      final name = old.uri.pathSegments.last;
      if (old is! File || old.path == jar.path) continue;
      if (!replaced.hasMatch(name)) continue;
      try {
        await old.delete();
      } on FileSystemException {
        // Another instance is still running with it.
      }
    }
    return jar;
  }
}
