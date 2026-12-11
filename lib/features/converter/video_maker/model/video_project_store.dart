import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'video_project.dart';

/// Keeps each video as a JSON file on this device. The pictures, videos and
/// music it uses stay where they are; only their paths are saved.
class VideoProjectStore {
  VideoProjectStore({Future<Directory> Function()? folder})
      : _folder = folder ?? _defaultFolder;

  final Future<Directory> Function() _folder;

  static Future<Directory> _defaultFolder() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}video_maker');
  }

  Future<File> _file(String id) async {
    final dir = await _folder();
    final safe = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return File('${dir.path}${Platform.pathSeparator}$safe.json');
  }

  /// Every saved video, newest first. A file that will not read is skipped.
  Future<List<VideoProject>> list() async {
    final dir = await _folder();
    if (!await dir.exists()) return [];
    final out = <VideoProject>[];
    await for (final f in dir.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        final p = VideoProject.fromJson(jsonDecode(await f.readAsString()));
        if (p != null) out.add(p);
      } catch (_) {}
    }
    return out..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<void> save(VideoProject project) async {
    final file = await _file(project.id);
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsString(jsonEncode(project.toJson()), flush: true);
    await part.rename(file.path);
  }

  Future<void> delete(String id) async {
    final file = await _file(id);
    if (await file.exists()) await file.delete();
  }
}
