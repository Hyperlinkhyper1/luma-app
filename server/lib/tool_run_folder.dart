import 'dart:convert';
import 'dart:io';

/// The tool-calling runs that can still be picked up: for each one its
/// checkpoint (`<id>.tool.json`, tens of megabytes with every picture in it)
/// and what a list needs to know about it (`<id>.tool.meta.json`).
class ToolRunFolder {
  ToolRunFolder(this.path, {this.keep = 25});

  final String path;

  /// How many are kept; the oldest go first.
  final int keep;

  static final _id = RegExp(r'^[0-9a-z]{1,20}$');

  static bool isRunId(String id) => _id.hasMatch(id);

  File _state(String id) => File('$path/$id.tool.json');
  File _meta(String id) => File('$path/$id.tool.meta.json');

  /// The old checkpoint stays until the new one is whole: a server that goes
  /// down halfway must not take the run with it.
  Future<void> save(String id, {required Map<String, Object?> meta, required Map<String, Object?> state}) async {
    await Directory(path).create(recursive: true);
    for (final (file, value) in [(_state(id), state), (_meta(id), meta)]) {
      final next = File('${file.path}.new');
      await next.writeAsString(jsonEncode(value), flush: true);
      await next.rename(file.path);
    }
    final all = await list();
    for (final old in all.skip(keep)) {
      if (old['id'] != id) await drop('${old['id']}');
    }
  }

  /// What was kept about each run, newest first.
  Future<List<Map<String, dynamic>>> list() async {
    final dir = Directory(path);
    if (!await dir.exists()) return const [];
    final out = <Map<String, dynamic>>[];
    await for (final file in dir.list()) {
      if (file is! File || !file.path.endsWith('.tool.meta.json')) continue;
      final id = file.uri.pathSegments.last.split('.').first;
      final meta = await _read(file);
      if (meta != null && isRunId(id) && await _state(id).exists()) out.add({...meta, 'id': id});
    }
    int at(Map<String, dynamic> m) => (m['savedAtMs'] as num?)?.toInt() ?? 0;
    return out..sort((a, b) => at(b).compareTo(at(a)));
  }

  Future<Map<String, dynamic>?> meta(String id) async =>
      isRunId(id) && await _state(id).exists() ? _read(_meta(id)) : null;

  Future<Map<String, dynamic>?> state(String id) async => isRunId(id) ? _read(_state(id)) : null;

  Future<void> drop(String id) async {
    if (!isRunId(id)) return;
    for (final file in [_meta(id), _state(id)]) {
      try {
        await file.delete();
      } on FileSystemException {
        // Never kept, or already gone.
      }
    }
  }

  static Future<Map<String, dynamic>?> _read(File file) async {
    try {
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}
