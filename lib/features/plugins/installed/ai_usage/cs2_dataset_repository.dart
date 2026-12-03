import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cs2_dataset/cs2_dataset.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../sync/server_access.dart';
import '../../../../sync/sync_service.dart';

class Cs2DatasetRepository {
  Cs2DatasetRepository._(
    this._sync,
    this._account,
    this._privateFile,
    this._downloadFile,
  );

  static Future<Cs2DatasetRepository> open(SyncService? sync) async {
    final account = identity(sync);
    final directory = await getApplicationSupportDirectory();
    final profile = sha256.convert(utf8.encode(account)).toString();
    final root = Directory(p.join(directory.path, 'cs2-datasets', profile));
    root.createSync(recursive: true);
    return Cs2DatasetRepository._(
      sync,
      account,
      File(p.join(root.path, 'private.json')),
      File(p.join(root.path, 'download.json')),
    ).._load();
  }

  static String identity(SyncService? sync) => sync?.email == null
      ? 'local'
      : '${sync?.serverUrl}|${sync?.email?.toLowerCase()}';

  final SyncService? _sync;
  final String _account;
  final File _privateFile;
  final File _downloadFile;
  var personal = Cs2Dataset.empty();
  Cs2Dataset? downloaded;

  /// Position heatmaps per map: from the user's own replays, and from the
  /// downloaded copy of the published database.
  var personalHeatmaps = <String, Cs2Heatmap>{};
  var downloadedHeatmaps = <String, Cs2Heatmap>{};
  var _replays = <String>{};

  bool get online => _sync?.serverReady == true;

  void _load() {
    _readPrivate();
    if (_downloadFile.existsSync()) {
      final json = _decode(_downloadFile.readAsStringSync());
      downloaded = Cs2Dataset.fromJson(json);
      downloadedHeatmaps = _readHeatmaps(json['heatmaps']);
    }
  }

  void _readPrivate() {
    if (!_privateFile.existsSync()) return;
    final json = _decode(_privateFile.readAsStringSync());
    personal = Cs2Dataset.fromJson(json['dataset'] as Map<String, dynamic>);
    _replays = (json['replays'] as List).cast<String>().toSet();
    personalHeatmaps = _readHeatmaps(json['heatmaps']);
  }

  static Map<String, Cs2Heatmap> _readHeatmaps(Object? raw) {
    if (raw is! Map<String, dynamic>) return {};
    final heatmaps = <String, Cs2Heatmap>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      try {
        if (cs2BombMapId(key) != key) continue;
        heatmaps[key] = Cs2Heatmap.fromJson(value as Map<String, dynamic>);
      } on FormatException {
        // One bad map leaves the others usable.
      } on TypeError {
        // Same for a map written by a different version.
      }
    }
    return heatmaps;
  }

  /// Returns false if this replay has already been saved on the device.
  bool save(Cs2MatchInput input) {
    _readPrivate();
    final digest = input.digest;
    if (digest != null && _replays.contains(digest)) return false;
    final updated = Cs2Dataset.fromJson(personal.toJson())..add(input.match);
    final replays = {..._replays, ?digest};
    final heatmaps = {...personalHeatmaps};
    if (input.heat case final heat? when heat.samples > 0) {
      final map = input.match.map;
      heatmaps[map] = Cs2Heatmap()
        ..add(heatmaps[map] ?? Cs2Heatmap())
        ..add(heat);
    }
    _write(
      _privateFile,
      jsonEncode({
        'dataset': updated.toJson(),
        'replays': replays.toList(),
        'heatmaps': heatmaps.map((id, heat) => MapEntry(id, heat.toJson())),
      }),
    );
    personal = updated;
    _replays = replays;
    personalHeatmaps = heatmaps;
    return true;
  }

  Future<({bool canDownload, Map<String, int> maps})> catalog() async {
    final data = await _get('');
    return (
      canDownload: data['canDownload'] == true,
      maps: {
        for (final map in (data['maps'] as List).cast<Map<String, dynamic>>())
          map['id'] as String: map['rounds'] as int,
      },
    );
  }

  Future<Cs2Prediction> prediction(String map, Cs2Outcome? previous) async {
    final data = await _get('/prediction', {
      'map': map,
      if (previous != null) 'previous': previous.name,
    });
    final counts = (data['counts'] as List).cast<int>();
    if (counts.length != 3 || counts.any((count) => count < 0)) {
      throw const FormatException('Invalid CS2 prediction.');
    }
    return Cs2Prediction(counts, conditioned: data['conditioned'] == true);
  }

  Future<Cs2Heatmap> heatmap(String map) async =>
      Cs2Heatmap.fromJson(await _get('/heatmap', {'map': map}));

  Future<void> download() async {
    final data = await _get('/download');
    final compiled = Cs2Dataset.fromJson(data);
    final heatmaps = _readHeatmaps(data['heatmaps']);
    final json = jsonEncode({
      ...compiled.toJson(),
      'heatmaps': heatmaps.map((id, heat) => MapEntry(id, heat.toJson())),
    });
    _write(_downloadFile, json);
    downloaded = compiled;
    downloadedHeatmaps = heatmaps;
  }

  Uint8List downloadedBytes() => _downloadFile.readAsBytesSync();

  /// Sends the replay in [cs2ReplayChunkBytes] pieces, since Cloudflare
  /// refuses larger request bodies, then asks again every two seconds while
  /// the server is still reading it. The server deletes the replay as soon as
  /// its rounds are read.
  Future<Cs2MatchInput> importReplay({
    required String name,
    required int size,
    required Stream<List<int>> data,
  }) async {
    final random = Random.secure();
    final upload = [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    var offset = 0;

    Future<Map<String, dynamic>> send(List<int> bytes, Duration limit) async {
      final client = GatedServerClient();
      try {
        final response = await client
            .post(
              _uri('/replay', {
                'name': name,
                'upload': upload,
                'offset': '$offset',
                'total': '$size',
              }),
              headers: {
                ..._headers,
                'Content-Type': 'application/octet-stream',
              },
              body: bytes,
            )
            .timeout(limit);
        return _readResponse(response, accepted: true);
      } finally {
        client.close();
      }
    }

    Map<String, dynamic>? body;
    await for (final piece in replayPieces(data)) {
      body = await send(piece, const Duration(minutes: 6));
      offset += piece.length;
    }
    if (body == null || offset != size) {
      throw const Cs2DatasetRequestException(
        'The replay file could not be read completely.',
      );
    }
    final deadline = DateTime.now().add(const Duration(minutes: 12));
    while (body!['processing'] == true) {
      if (DateTime.now().isAfter(deadline)) {
        throw const Cs2DatasetRequestException(
          'The server took too long to read the replay.',
        );
      }
      await Future<void>.delayed(const Duration(seconds: 2));
      body = await send(const [], const Duration(seconds: 90));
    }
    Cs2Heatmap? heat;
    if (body['heat'] case final Map<String, dynamic> raw) {
      try {
        heat = Cs2Heatmap.fromJson(raw);
      } on FormatException {
        heat = null;
      } on TypeError {
        heat = null;
      }
    }
    return Cs2MatchInput(
      Cs2Match.fromJson(body),
      digest: body['digest'] as String,
      heat: heat,
    );
  }

  /// Regroups a file stream into upload pieces of exactly
  /// [cs2ReplayChunkBytes], the last one shorter.
  static Stream<Uint8List> replayPieces(
    Stream<List<int>> data, {
    int size = cs2ReplayChunkBytes,
  }) async* {
    final buffer = BytesBuilder(copy: false);
    await for (final part in data) {
      var start = 0;
      while (start < part.length) {
        final take = min(part.length - start, size - buffer.length);
        buffer.add(
          start == 0 && take == part.length
              ? part
              : part.sublist(start, start + take),
        );
        start += take;
        if (buffer.length == size) yield buffer.takeBytes();
      }
    }
    if (buffer.isNotEmpty) yield buffer.takeBytes();
  }

  Future<Map<String, dynamic>> _get(
    String path, [
    Map<String, String>? query,
  ]) async {
    final client = GatedServerClient();
    try {
      final response = await client
          .get(_uri(path, query), headers: _headers)
          .timeout(const Duration(seconds: 15));
      return _readResponse(response);
    } finally {
      client.close();
    }
  }

  Uri _uri(String path, Map<String, String>? query) {
    if (!online || identity(_sync) != _account) {
      throw const ServerAccessDeniedException();
    }
    final server = _sync!.serverUrl!.replaceFirst(RegExp(r'/+$'), '');
    return Uri.parse(
      '$server/api/v1/datasets/cs2$path',
    ).replace(queryParameters: query);
  }

  Map<String, String> get _headers => {
    'Authorization': 'Bearer ${_sync!.authToken}',
  };

  static Map<String, dynamic> _readResponse(
    http.Response response, {
    bool accepted = false,
  }) {
    if (response.statusCode != 200 &&
        !(accepted && response.statusCode == 202)) {
      try {
        final message = _decode(utf8.decode(response.bodyBytes))['message'];
        if (message is String) throw Cs2DatasetRequestException(message);
      } on FormatException {
        // A proxy can answer with its own error page.
      } on TypeError {
        // A response without a JSON object has no server error message.
      }
      throw Cs2DatasetRequestException(
        'The server returned HTTP ${response.statusCode}.',
      );
    }
    return _decode(utf8.decode(response.bodyBytes));
  }

  static Map<String, dynamic> _decode(String json) =>
      jsonDecode(json) as Map<String, dynamic>;

  static void _write(File file, String json) {
    final temp = File('${file.path}.tmp');
    temp.writeAsStringSync(json, flush: true);
    temp.renameSync(file.path);
  }
}

class Cs2MatchInput {
  const Cs2MatchInput(this.match, {this.digest, this.heat});

  final Cs2Match match;
  final String? digest;
  final Cs2Heatmap? heat;
}

class Cs2DatasetRequestException implements Exception {
  const Cs2DatasetRequestException(this.message);

  final String message;

  @override
  String toString() => message;
}
