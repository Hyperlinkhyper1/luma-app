import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'util.dart';

/// The chat models the server's Google key can use, from Google's own list.
/// The last good list is kept in the data directory, so a failed fetch right
/// after a restart doesn't leave the dashboard with only the "-latest"
/// aliases.
class GoogleModelList {
  GoogleModelList(String dataDir, this._apiKey,
      {Future<String> Function()? fetch,
      this.retryDelay = const Duration(seconds: 1)})
      : _path = '$dataDir/google_models.json' {
    _fetch = fetch ?? _fetchList;
    try {
      final decoded = jsonDecode(File(_path).readAsStringSync());
      if (decoded is List) _ids = decoded.whereType<String>().toList();
    } on FileSystemException {
      return;
    } on FormatException {
      return;
    }
  }

  static const refreshEvery = Duration(minutes: 15);

  final String _path;
  final String? _apiKey;
  final Duration retryDelay;
  late final Future<String> Function() _fetch;
  List<String> _ids = const [];
  DateTime? _fetchedAt;
  Future<List<String>>? _running;

  /// The models, fetched again once [refreshEvery] has passed. Never throws:
  /// a failed fetch answers with the last good list.
  Future<List<String>> ids({DateTime? now}) {
    if (_apiKey?.isEmpty ?? true) return Future.value(const []);
    final at = now ?? DateTime.now();
    final fetched = _fetchedAt;
    if (fetched != null && at.difference(fetched) < refreshEvery) {
      return Future.value(_ids);
    }
    return _running ??= _refresh(at).whenComplete(() => _running = null);
  }

  Future<List<String>> _refresh(DateTime at) async {
    // With a saved list there is something to show, so one try is enough.
    final tries = _ids.isEmpty ? 2 : 1;
    for (var i = 1; i <= tries; i++) {
      try {
        final ids = parseGoogleChatModels(await _fetch());
        if (ids.isEmpty) throw const FormatException('no chat models listed');
        _ids = ids;
        _fetchedAt = at;
        break;
      } catch (e) {
        stderr.writeln('[luma] could not list the Google AI models, '
            'keeping the last ${_ids.length}: $e');
        if (i == tries) return _ids;
        await Future<void>.delayed(retryDelay);
      }
    }
    try {
      await atomicWriteString(_path, jsonEncode(_ids));
    } catch (e) {
      stderr.writeln('[luma] could not save the Google AI models: $e');
    }
    return _ids;
  }

  Future<String> _fetchList() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      return await () async {
        final request = await client.getUrl(Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models?pageSize=1000'));
        request.headers.set('x-goog-api-key', _apiKey!);
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException('HTTP ${response.statusCode}');
        }
        return response.transform(utf8.decoder).join();
      }()
          .timeout(const Duration(seconds: 8));
    } finally {
      client.close(force: true);
    }
  }
}

/// The ids in a `/v1beta/models` reply that answer `generateContent`.
List<String> parseGoogleChatModels(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! Map || decoded['models'] is! List) {
    throw const FormatException('unexpected reply');
  }
  return [
    for (final m in decoded['models'] as List)
      if (m
          case {
            'name': final String name,
            'supportedGenerationMethods': final List methods
          } when methods.contains('generateContent'))
        name.replaceFirst('models/', ''),
  ]..sort();
}
