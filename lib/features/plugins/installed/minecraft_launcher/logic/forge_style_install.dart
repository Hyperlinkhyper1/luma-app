import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

import 'safe_path.dart';

typedef InstallerRun = Future<ProcessResult> Function(
  String java,
  List<String> arguments,
  String workingDirectory,
);

/// One Forge or NeoForge version in luma's own `minecraft/` folder.
///
/// Its installer takes a while, so it only runs when it has to. A version
/// JSON alone doesn't say that an install finished, because the installer
/// writes it before it makes the patched game files. So luma keeps a record
/// of its own, written once the installer succeeded, with the files that
/// can't be downloaded and how large they were.
class ForgeStyleInstall {
  ForgeStyleInstall({required this.root, required this.folder});

  /// luma's `minecraft/` folder, where the installer puts everything.
  final Directory root;

  /// Where the installer jar of this version is kept.
  final Directory folder;

  static final _s = Platform.pathSeparator;
  static final _safeId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._+-]*$');

  File get _record => File('${folder.path}${_s}installed.json');

  File _profileFile(String id) =>
      File('${root.path}${_s}versions$_s$id$_s$id.json');

  /// The launch profile of an install that finished and is still whole.
  Future<Map<String, dynamic>?> installedProfile() async {
    try {
      final record = jsonDecode(await _record.readAsString()) as Map<String, dynamic>;
      final id = record['id'] as String;
      if (!_safeId.hasMatch(id)) return null;
      for (final MapEntry(:key, :value) in (record['files'] as Map<String, dynamic>).entries) {
        final path = safeJoin(root.path, key);
        if (path == null) return null;
        final stat = await FileStat.stat(path);
        if (stat.type != FileSystemEntityType.file || stat.size != value) return null;
      }
      return jsonDecode(await _profileFile(id).readAsString()) as Map<String, dynamic>;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  /// Runs [installer] and returns the launch profile it made.
  Future<Map<String, dynamic>> install(
    File installer, {
    required String java,
    required Exception Function(String output) failed,
    required Exception Function() unknownVersion,
    required Exception Function(String id) noProfile,
    InstallerRun? run,
  }) async {
    final about = await readInstallProfile(installer);
    final id = versionIdOf(about);
    if (id == null) throw unknownVersion();

    if (await _record.exists()) await _record.delete();
    // The installer refuses a folder no launcher has been in.
    final profiles = File('${root.path}${_s}launcher_profiles.json');
    if (!await profiles.exists()) await profiles.writeAsString('{"profiles":{}}');

    final result = await (run ?? _run)(
      java.replaceFirst(RegExp(r'javaw\.exe$', caseSensitive: false), 'java.exe'),
      ['-jar', installer.path, '--installClient', root.path],
      root.path,
    );
    if (result.exitCode != 0) {
      throw failed('${result.stdout}\n${result.stderr}'.trim());
    }
    final file = _profileFile(id);
    if (!await file.exists()) throw noProfile(id);
    final profile = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    await _remember(id, about!, profile);
    return profile;
  }

  static Future<ProcessResult> _run(
    String java,
    List<String> arguments,
    String workingDirectory,
  ) => Process.run(java, arguments, workingDirectory: workingDirectory);

  Future<void> _remember(
    String id,
    Map<String, dynamic> about,
    Map<String, dynamic> profile,
  ) async {
    final files = <String, int>{};
    for (final relative in {
      'versions/$id/$id.json',
      for (final path in _madeByInstaller(about, profile)) 'libraries/$path',
    }) {
      final path = safeJoin(root.path, relative);
      if (path == null) continue;
      final stat = await FileStat.stat(path);
      if (stat.type == FileSystemEntityType.file) files[relative] = stat.size;
    }
    try {
      final part = File('${_record.path}.part');
      await part.writeAsString(jsonEncode({'id': id, 'files': files}), flush: true);
      await part.rename(_record.path);
    } on FileSystemException {
      return;
    }
  }

  /// Files under `libraries/` that only the installer can make: what its own
  /// steps work with, and libraries of the profile without an address.
  static Iterable<String> _madeByInstaller(
    Map<String, dynamic> about,
    Map<String, dynamic> profile,
  ) sync* {
    if (about['data'] case final Map<String, dynamic> data) {
      for (final value in data.values) {
        if (value case {'client': final String client}) {
          final path = _mavenPath(client);
          if (path != null) yield path;
        }
      }
    }
    if (profile['libraries'] case final List<dynamic> libraries) {
      for (final library in libraries) {
        if (library case {
          'downloads': {'artifact': {'path': final String path, 'url': ''}},
        }) {
          yield path;
        }
      }
    }
  }

  /// `[group:artifact:version:classifier@extension]` as a path.
  static String? _mavenPath(String value) {
    final match = RegExp(
      r'^\[([^:\[\]@]+):([^:\[\]@]+):([^:\[\]@]+)(?::([^:\[\]@]+))?(?:@([^:\[\]@]+))?\]$',
    ).firstMatch(value);
    if (match == null) return null;
    final [group, artifact, version, classifier, extension] =
        match.groups([1, 2, 3, 4, 5]);
    final suffix = classifier == null ? '' : '-$classifier';
    return '${group!.replaceAll('.', '/')}/$artifact/$version/'
        '$artifact-$version$suffix.${extension ?? 'jar'}';
  }

  /// `install_profile.json` out of the installer jar.
  static Future<Map<String, dynamic>?> readInstallProfile(File installer) async {
    final archive = ZipDecoder().decodeBytes(await installer.readAsBytes());
    final entry = archive.findFile('install_profile.json');
    if (entry == null) return null;
    final json = jsonDecode(utf8.decode(entry.content as List<int>));
    return json is Map<String, dynamic> ? json : null;
  }

  /// The version an installer adds. It becomes part of a path.
  static String? versionIdOf(Map<String, dynamic>? installProfile) {
    final id = switch (installProfile) {
      {'version': final String id} => id,
      {'versionInfo': {'id': final String id}} => id,
      _ => null,
    };
    return id != null && _safeId.hasMatch(id) ? id : null;
  }
}
