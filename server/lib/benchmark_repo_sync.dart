import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'ai_benchmark_store.dart';
import 'benchmark_github.dart';
import 'util.dart';

/// What one pull from the benchmarks repository did.
class BenchmarkRepoPull {
  BenchmarkRepoPull({
    required this.atMs,
    this.commit,
    this.upToDate = false,
    this.pulled = const [],
    this.kept = const [],
    this.unlisted = const [],
    this.failed = const {},
    this.error,
  });

  final int atMs;
  final String? commit;
  final bool upToDate;

  /// Scenes whose repository version replaced the server's.
  final List<String> pulled;

  /// Existing scenes kept during the first pull or overridden by an operator.
  final List<String> kept;

  /// New scene files waiting for an entry in the repository's manifest.
  final List<String> unlisted;

  /// Scenes the repository has but the server refused, with why.
  final Map<String, String> failed;
  final String? error;

  Map<String, Object?> toJson() => {
        'atMs': atMs,
        if (commit != null) 'commit': commit,
        'upToDate': upToDate,
        'pulled': pulled,
        'kept': kept,
        'unlisted': unlisted,
        'failed': failed,
        if (error != null) 'error': error,
      };
}

/// Brings scene files changed in the benchmarks repository onto this server.
///
/// The server publishes every upload, generation and repair to that
/// repository, but nothing came back the other way: a scene fixed by hand and
/// pushed there kept being served (and rendered) from the server's old copy.
///
/// A file is pulled only when the repository changed it since the last pull,
/// so a server-side edit whose GitHub commit failed is never overwritten by
/// the older repository copy. The first run keeps existing server scenes:
/// commit dates can't say which copy is newer (the repository was
/// filled by one bulk import, so old scenes carry a recent date). New scenes
/// come over only once `manifest.json` lists them, which is how the
/// repository marks a scene as finished.
///
/// What was seen lives in `<dataDir>/ai_benchmarks/repo_sync.json`.
class BenchmarkRepoSync {
  BenchmarkRepoSync(this._store, this._github, String dataDir)
      : _stateFile =
            File('$dataDir/${AiBenchmarkStore.dirName}/repo_sync.json');

  final AiBenchmarkStore _store;
  final BenchmarkGithubPublisher _github;
  final File _stateFile;

  Future<BenchmarkRepoPull>? _running;
  BenchmarkRepoPull? last;

  bool get running => _running != null;

  static final RegExp _scenePath = RegExp(r'^scenes/([a-z0-9_]+)\.(html|glb)$');

  /// Runs one pull, or joins the one already running.
  Future<BenchmarkRepoPull> pull() =>
      _running ??= _pull().whenComplete(() => _running = null);

  Future<BenchmarkRepoPull> _pull() async {
    final atMs = DateTime.now().millisecondsSinceEpoch;
    final pulled = <String>[];
    final kept = <String>[];
    final unlisted = <String>[];
    final failed = <String, String>{};
    final state = await _readState();
    final firstRun = !state.baselined;
    final seen = Map<String, String>.from(state.blobs);
    String? commit;
    String? error;
    var complete = false;
    try {
      commit = await _github.headCommit();
      if (commit == state.commit && state.unlisted != null) {
        return last = BenchmarkRepoPull(
          atMs: atMs,
          commit: commit,
          upToDate: true,
          unlisted: state.unlisted!,
        );
      }
      final snapshot = await _github.snapshot(commit);
      final listed = _manifestEntries(snapshot.manifest);
      for (final MapEntry(key: path, value: sha) in snapshot.blobs.entries) {
        final match = _scenePath.firstMatch(path);
        if (match == null) continue;
        final id = match[1]!;
        final kind = AiBenchmarkStore.kindOfId(id);
        if (kind == null || AiBenchmarkStore.extForKind(kind) != match[2]) {
          continue;
        }
        if (seen[path] == sha) continue;

        final local = await _store.storedScene(id);
        if (local == null && !listed.containsKey(id)) {
          unlisted.add(id);
          continue;
        }
        if (local != null && gitBlobSha(local.bytes) == sha) {
          seen[path] = sha;
          continue;
        }
        if (local != null && local.operatorFile) {
          seen[path] = sha;
          kept.add(id);
          continue;
        }
        if (local != null && firstRun) {
          seen[path] = sha;
          kept.add(id);
          continue;
        }

        final bytes = await _github.blob(sha);
        if (local != null && _sameScene(kind, bytes, local.bytes)) {
          seen[path] = sha;
          continue;
        }
        final current = await _store.rosterEntry(id);
        final stanza = listed[id] ?? const <String, dynamic>{};
        try {
          await _store.saveUpload(
            kind: kind,
            id: id,
            model: current?.model ?? _string(stanza['model'], id),
            vendor: current?.vendor ?? _vendor(stanza['vendor']),
            description:
                current?.description ?? _description(stanza['description']),
            bytes: bytes,
          );
          pulled.add(id);
        } on ArgumentError catch (e) {
          failed[id] = '${e.message}';
        }
        seen[path] = sha;
      }
      complete = true;
    } catch (e) {
      error = '$e';
    }
    // Keep progress after an interrupted pull and retry the same head.
    final progressed = seen.length != state.blobs.length ||
        seen.entries.any((e) => state.blobs[e.key] != e.value);
    try {
      if (complete || progressed) {
        await _writeState(complete ? commit : state.commit, seen,
            baselined: complete || state.baselined,
            unlisted: complete ? unlisted : state.unlisted);
      }
    } on FileSystemException catch (e) {
      error ??= 'Could not save benchmark sync progress: ${e.message}';
    }
    return last = BenchmarkRepoPull(
      atMs: atMs,
      commit: commit,
      pulled: pulled,
      kept: kept,
      unlisted: unlisted,
      failed: failed,
      error: error,
    );
  }

  /// The git blob id of [bytes], as GitHub's tree listing reports it.
  static String gitBlobSha(List<int> bytes) => sha1.convert([
        ...utf8.encode('blob ${bytes.length}\u0000'),
        ...bytes,
      ]).toString();

  /// Uploads store a page trimmed of any prose around it, while the server
  /// commits what it was given, so the two can differ by only that.
  static bool _sameScene(String kind, List<int> repo, List<int> local) {
    final page = AiBenchmarkStore.extForKind(kind) == 'html'
        ? AiBenchmarkStore.trimToPage(repo)
        : repo;
    if (page.length != local.length) return false;
    for (var i = 0; i < page.length; i++) {
      if (page[i] != local[i]) return false;
    }
    return true;
  }

  static Map<String, Map<String, dynamic>> _manifestEntries(String manifest) {
    const invalidManifest = GithubPublishException(
        'The benchmark repository manifest.json must contain a benchmarks list.');
    final Object? decoded;
    try {
      decoded = jsonDecode(manifest);
    } on FormatException {
      throw invalidManifest;
    }
    if (decoded is! Map || decoded['benchmarks'] is! List) {
      throw invalidManifest;
    }
    return {
      for (final e in decoded['benchmarks'] as List)
        if (e is Map<String, dynamic> && e['id'] is String)
          e['id'] as String: e,
    };
  }

  static String _string(Object? value, String fallback) {
    final text = value is String ? value.trim() : '';
    if (text.isEmpty) return fallback;
    return text.length > 80 ? text.substring(0, 80) : text;
  }

  static String _vendor(Object? value) =>
      value is String && AiBenchmarkStore.vendorPattern.hasMatch(value)
          ? value
          : '';

  static String _description(Object? value) {
    final text = value is String ? value.trim() : '';
    return text.length > 300 ? text.substring(0, 300) : text;
  }

  Future<
      ({
        String? commit,
        bool baselined,
        Map<String, String> blobs,
        List<String>? unlisted,
      })> _readState() async {
    try {
      final decoded = jsonDecode(await _stateFile.readAsString());
      if (decoded is Map) {
        final blobs = decoded['blobs'];
        return (
          commit: decoded['commit'] as String?,
          baselined: decoded['baselined'] == true,
          unlisted:
              (decoded['unlisted'] as List?)?.whereType<String>().toList(),
          blobs: {
            if (blobs is Map)
              for (final e in blobs.entries)
                if (e.key is String && e.value is String)
                  e.key as String: e.value as String,
          },
        );
      }
    } catch (_) {
      // First run, or a torn file: start from nothing seen.
    }
    return (
      commit: null,
      baselined: false,
      blobs: <String, String>{},
      unlisted: null,
    );
  }

  Future<void> _writeState(String? commit, Map<String, String> blobs,
      {required bool baselined, required List<String>? unlisted}) async {
    await _stateFile.parent.create(recursive: true);
    final tmp = File('${_stateFile.path}.tmp');
    await tmp.writeAsString(jsonEncode({
      if (commit != null) 'commit': commit,
      'baselined': baselined,
      'blobs': blobs,
      if (unlisted != null) 'unlisted': unlisted,
    }));
    await renameReplacing(tmp, _stateFile.path);
  }
}
