import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../../../../l10n/current_l.dart';
import '../data/minecraft_launcher_database.dart';
import '../minecraft_launcher_repository.dart';
import 'content_api.dart';
import 'content_folder.dart';
import 'curseforge_api_client.dart';
import 'loader_versions.dart';
import 'mc_paths.dart';
import 'mod_installer.dart';
import 'modrinth_api_client.dart';

class InstanceShareException implements Exception {
  InstanceShareException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The content kinds a Luma file can list, in the order they are shown.
const sharedContentKinds = ['mod', 'resourcepack', 'shader', 'datapack'];

/// One file of a shared instance, by its place in a catalogue. The ids are
/// the launcher's own, so a CurseForge one starts with `cf:`.
class SharedContent {
  const SharedContent({
    required this.kind,
    required this.projectId,
    required this.versionId,
    required this.name,
    required this.fileName,
    this.sha1,
    this.enabled = true,
  });

  final String kind;
  final String projectId;
  final String versionId;
  final String name;
  final String fileName;
  final String? sha1;
  final bool enabled;

  ContentSource get source => ContentSource.ofId(versionId);
}

/// What a `.luma` instance file says: the Minecraft version, the loader and
/// which version of which project is installed. It carries no files and no
/// download addresses. The receiving side asks Modrinth and CurseForge for
/// those, so a tampered file can't point luma anywhere else.
class SharedInstance {
  const SharedInstance({
    required this.name,
    required this.minecraftVersion,
    this.loader = 'vanilla',
    this.loaderVersion,
    this.content = const [],
    this.leftOut = const [],
  });

  static const fileExtension = 'luma';
  static const _format = 'luma-minecraft-instance';
  static const _formatVersion = 1;

  /// A list of several thousand mods is still well below this.
  static const maxFileBytes = 8 * 1024 * 1024;
  static const _maxEntries = 5000;

  static final _modrinthId = RegExp(r'^[0-9A-Za-z]{1,32}$');
  static final _curseForgeId = RegExp(r'^[0-9]{1,12}$');
  static final _sha1Hex = RegExp(r'^[0-9a-f]{40}$');
  static final _version = RegExp(r'^[0-9A-Za-z][0-9A-Za-z._+ -]{0,63}$');

  final String name;
  final String minecraftVersion;
  final String loader;
  final String? loaderVersion;
  final List<SharedContent> content;

  /// Names of files that are in neither catalogue, so only the sender has
  /// them.
  final List<String> leftOut;

  /// Whether both ids look like ids of the same catalogue. They end up in
  /// request addresses, so nothing else may pass.
  static bool validIds(String? projectId, String? versionId) {
    if (projectId == null || versionId == null) return false;
    const prefix = CurseForgeApiClient.idPrefix;
    if (projectId.startsWith(prefix) && versionId.startsWith(prefix)) {
      return _curseForgeId.hasMatch(projectId.substring(prefix.length)) &&
          _curseForgeId.hasMatch(versionId.substring(prefix.length));
    }
    return _modrinthId.hasMatch(projectId) && _modrinthId.hasMatch(versionId);
  }

  static String _rawId(String id) => CurseForgeApiClient.isCurseForgeId(id)
      ? id.substring(CurseForgeApiClient.idPrefix.length)
      : id;

  String encode() => const JsonEncoder.withIndent('  ').convert({
    'format': _format,
    'formatVersion': _formatVersion,
    'name': name,
    'minecraft': minecraftVersion,
    'loader': loader,
    'loaderVersion': ?loaderVersion,
    'content': [
      for (final item in content)
        {
          'kind': item.kind,
          'source': item.source.name,
          'project': _rawId(item.projectId),
          'version': _rawId(item.versionId),
          'name': item.name,
          'file': item.fileName,
          'sha1': ?item.sha1,
          if (!item.enabled) 'enabled': false,
        },
    ],
    if (leftOut.isNotEmpty) 'leftOut': leftOut,
  });

  static Future<SharedInstance> read(File file) async {
    if (await file.length() > maxFileBytes) {
      throw InstanceShareException(currentL.mcShareNotValid);
    }
    final String text;
    try {
      text = utf8.decode(await file.readAsBytes());
    } on FormatException {
      throw InstanceShareException(currentL.mcShareNotValid);
    }
    return decode(text);
  }

  static SharedInstance decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw InstanceShareException(currentL.mcShareNotValid);
    }
    if (json is! Map || json['format'] != _format) {
      throw InstanceShareException(currentL.mcShareNotValid);
    }
    final formatVersion = json['formatVersion'];
    if (formatVersion is int && formatVersion > _formatVersion) {
      throw InstanceShareException(currentL.mcShareTooNew);
    }
    final minecraft = json['minecraft'];
    final loader = json['loader'] ?? 'vanilla';
    final loaderVersion = json['loaderVersion'];
    final entries = json['content'] ?? const [];
    final leftOutNames = json['leftOut'] ?? const [];
    if (minecraft is! String ||
        !_version.hasMatch(minecraft) ||
        (loader != 'vanilla' && !modLoaders.contains(loader)) ||
        (loaderVersion != null &&
            (loaderVersion is! String || !_version.hasMatch(loaderVersion))) ||
        entries is! List ||
        leftOutNames is! List ||
        entries.length > _maxEntries ||
        leftOutNames.length > _maxEntries) {
      throw InstanceShareException(currentL.mcShareNotValid);
    }

    final content = <SharedContent>[];
    final leftOut = [
      for (final name in leftOutNames)
        if (_clean(name) case final String clean) clean,
    ];
    for (final entry in entries) {
      final item = entry is Map ? _item(entry) : null;
      if (item != null) {
        content.add(item);
      } else if (entry is Map) {
        final name = _clean(entry['name']) ?? _clean(entry['file']);
        if (name != null) leftOut.add(name);
      }
    }
    return SharedInstance(
      name: _clean(json['name']) ?? minecraft,
      minecraftVersion: minecraft,
      loader: loader as String,
      loaderVersion: loader == 'vanilla' ? null : loaderVersion as String?,
      content: content,
      leftOut: leftOut,
    );
  }

  static SharedContent? _item(Map<dynamic, dynamic> entry) {
    final kind = entry['kind'];
    final project = entry['project'];
    final version = entry['version'];
    final prefix = switch (entry['source']) {
      'modrinth' => '',
      'curseforge' => CurseForgeApiClient.idPrefix,
      _ => null,
    };
    if (prefix == null || project is! String || version is! String) return null;
    if (!sharedContentKinds.contains(kind)) return null;
    final projectId = '$prefix$project';
    final versionId = '$prefix$version';
    if (!validIds(projectId, versionId)) return null;
    final fileName = _clean(entry['file']) ?? '';
    final sha1 = entry['sha1'];
    final hash = sha1 is String ? sha1.toLowerCase() : null;
    return SharedContent(
      kind: kind as String,
      projectId: projectId,
      versionId: versionId,
      name: _clean(entry['name']) ?? (fileName.isEmpty ? project : fileName),
      fileName: fileName,
      sha1: hash != null && _sha1Hex.hasMatch(hash) ? hash : null,
      enabled: entry['enabled'] != false,
    );
  }

  /// A name fit to show and store, or null when there is nothing left of it.
  static String? _clean(Object? value) {
    if (value is! String) return null;
    final text = value
        .replaceAll(RegExp(r'[\u0000-\u001f\u007f\u200e\u200f\u202a-\u202e\u2066-\u2069]'), ' ')
        .trim();
    if (text.isEmpty) return null;
    if (text.length <= 120) return text;
    final cut = text.substring(0, 120);
    final last = cut.codeUnitAt(119);
    return last >= 0xd800 && last <= 0xdbff ? cut.substring(0, 119) : cut;
  }
}

/// The catalogue requests sharing makes, in batches. Tests replace it.
class ShareCatalogue {
  const ShareCatalogue();

  static const _batch = 100;

  static Future<List<T>> _batched<T>(
    Iterable<String> ids,
    Future<List<T>> Function(List<String> ids) fetch,
  ) async {
    final all = ids.toSet().toList();
    return [
      for (var i = 0; i < all.length; i += _batch)
        ...await fetch(all.skip(i).take(_batch).toList()),
    ];
  }

  Future<List<ModrinthVersion>> modrinthVersions(Iterable<String> ids) =>
      _batched(ids, ModrinthApiClient.instance.getVersions);

  Future<List<ModrinthProject>> modrinthProjects(Iterable<String> ids) =>
      _batched(ids, ModrinthApiClient.instance.getProjects);

  Future<Map<String, ModrinthVersion>> modrinthBySha1(
    Iterable<String> hashes,
  ) async => {
    for (final entry in await _batched(
      hashes,
      (batch) async => (await ModrinthApiClient.instance.versionsFromSha1(
        batch,
      )).entries.toList(),
    ))
      entry.key: entry.value,
  };

  Future<bool> hasCurseForgeKey() => CurseForgeApiClient.instance.hasKey();

  Future<List<ModrinthVersion>> curseForgeVersions(Iterable<String> ids) =>
      _batched(ids, CurseForgeApiClient.instance.getVersions);

  Future<List<ModrinthProject>> curseForgeProjects(Iterable<String> ids) =>
      _batched(ids, CurseForgeApiClient.instance.getProjects);
}

/// Turns an instance into the list a Luma file holds.
class InstanceSharer {
  const InstanceSharer._();

  /// Files without catalogue ids (from a modpack, or put there by hand) are
  /// looked up on Modrinth by their hash. [ShareDraft.lookupFailed] says that
  /// this could not be done, so more may be left out than necessary.
  static Future<ShareDraft> prepare({
    required MinecraftLauncherRepository repository,
    required McInstance instance,
    ShareCatalogue catalogue = const ShareCatalogue(),
  }) async {
    try {
      await ContentFolder.pickUpNewFiles(
        repository: repository,
        instance: instance,
      );
    } on FileSystemException {
      // A folder that can't be read leaves the list luma already has.
    }
    final installed = await repository.installedContent(instance.id);

    final content = <SharedContent>[];
    final unknown = <(McInstalledMod, String?)>[];
    for (final item in installed) {
      if (sharedContentKinds.contains(item.kind) &&
          SharedInstance.validIds(item.projectId, item.versionId)) {
        content.add(
          SharedContent(
            kind: item.kind,
            projectId: item.projectId!,
            versionId: item.versionId!,
            name: item.projectName ?? item.fileName,
            fileName: item.fileName,
            sha1: item.sha1?.toLowerCase(),
            enabled: item.enabled,
          ),
        );
      } else {
        unknown.add((item, await _hash(instance.id, item)));
      }
    }

    var lookupFailed = false;
    var found = const <String, ModrinthVersion>{};
    final titles = <String, String>{};
    final hashes = [for (final (_, hash) in unknown) ?hash];
    if (hashes.isNotEmpty) {
      try {
        found = await catalogue.modrinthBySha1(hashes);
        for (final project in await catalogue.modrinthProjects(
          found.values.map((v) => v.projectId),
        )) {
          titles[project.id] = project.title;
        }
      } catch (_) {
        lookupFailed = found.isEmpty;
      }
    }

    final leftOut = <String>[];
    for (final (item, hash) in unknown) {
      final version = found[hash];
      if (version == null || !sharedContentKinds.contains(item.kind)) {
        leftOut.add(item.projectName ?? item.fileName);
        continue;
      }
      content.add(
        SharedContent(
          kind: item.kind,
          projectId: version.projectId,
          versionId: version.id,
          name:
              titles[version.projectId] ?? item.projectName ?? item.fileName,
          fileName: item.fileName,
          sha1: hash,
          enabled: item.enabled,
        ),
      );
    }

    int byName(String a, String b) =>
        a.toLowerCase().compareTo(b.toLowerCase());
    return ShareDraft(
      share: SharedInstance(
        name: instance.name,
        minecraftVersion: instance.versionId,
        loader: instance.loader,
        loaderVersion: instance.loader == 'vanilla'
            ? null
            : instance.loaderVersion,
        content: content..sort((a, b) => byName(a.name, b.name)),
        leftOut: leftOut..sort(byName),
      ),
      lookupFailed: lookupFailed,
    );
  }

  static Future<String?> _hash(String instanceId, McInstalledMod item) async {
    final known = item.sha1?.toLowerCase();
    if (known != null && known.isNotEmpty) return known;
    try {
      final dir = await McPaths.instanceSubDir(
        instanceId,
        contentFolderFor(item.kind),
      );
      final path = '${dir.path}${Platform.pathSeparator}${item.fileName}';
      for (final file in [File(path), File('$path.disabled')]) {
        if (await file.exists()) {
          return (await sha1.bind(file.openRead()).first).toString();
        }
      }
    } on FileSystemException {
      return null;
    }
    return null;
  }
}

class ShareDraft {
  const ShareDraft({required this.share, this.lookupFailed = false});
  final SharedInstance share;
  final bool lookupFailed;
}
