import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cs2_dataset/cs2_dataset.dart';
import 'package:shelf/shelf.dart';

import 'cs2_heatmap.dart';
import 'util.dart';

typedef Cs2ReplayAccept = FutureOr<Response> Function(
    Cs2Match match, String digest, Cs2Heatmap heat);

/// Streams an uploaded replay to a private scratch folder, runs the parser on
/// it and hands back the extracted rounds and positions. The replay itself is
/// never kept: its folder is deleted as soon as the parser is done, whatever
/// the outcome, an abandoned upload is deleted once it goes idle, and
/// anything a crash left behind is swept on startup.
///
/// Cloudflare refuses request bodies over 100 MB, so a replay arrives as a
/// series of POSTs carrying `upload` (32 hex characters the client picked),
/// `offset` and `total`, each at most [cs2ReplayChunkBytes]. Every piece but
/// the last is answered 202 with the bytes received. Parsing a full match can
/// outlast Cloudflare's 100-second response limit, so the last piece waits a
/// 45 seconds at most and then answers 202 `{"processing": true}`; the client
/// repeats an empty POST at `offset == total` until the result comes back.
/// A POST without `upload` is a whole replay in one body, answered when done.
class Cs2ReplayImporter {
  Cs2ReplayImporter(
    this.executable, {
    this.arguments = const [],
    Directory? scratchRoot,
    this.resultWait = const Duration(seconds: 45),
    this.idleTimeout = const Duration(minutes: 2),
  }) : scratchRoot = scratchRoot ??
            Directory('${Directory.systemTemp.path}/luma-cs2-replays') {
    _sweep();
  }

  final String executable;

  /// Placed before the replay path; lets tests run a script as the parser.
  final List<String> arguments;

  /// Holds one sub-folder per replay being processed, and nothing else.
  final Directory scratchRoot;

  /// How long a request waits on the parser before answering "processing".
  final Duration resultWait;

  /// An upload with no new piece, or a finished result nobody collected, for
  /// this long is deleted.
  final Duration idleTimeout;

  static final _digestPattern = RegExp(r'^[a-f0-9]{64}$');
  static final _uploadPattern = RegExp(r'^[a-f0-9]{32}$');
  _Upload? _upload;

  Future<Response> import(Request request, Cs2ReplayAccept accept) async {
    final query = request.url.queryParameters;
    final name = query['name']?.toLowerCase() ?? '';
    if (request.headers['content-type'] != 'application/octet-stream' ||
        (!name.endsWith('.dem') && !name.endsWith('.dem.bz2'))) {
      return errorResponse(
          415, 'replay_type', 'Choose a .dem or .dem.bz2 file.');
    }
    final id = query['upload'];
    final chunked = id != null;
    final length = request.contentLength;
    final offset = chunked ? int.tryParse(query['offset'] ?? '') : 0;
    final total = chunked ? int.tryParse(query['total'] ?? '') : length;
    if (total != null && total > cs2MaxReplayBytes) return _tooLarge();
    if ((id != null && !_uploadPattern.hasMatch(id)) ||
        offset == null ||
        total == null ||
        offset < 0 ||
        offset > total ||
        (length != null && length > total - offset) ||
        (chunked && (length ?? 0) > cs2ReplayChunkBytes)) {
      return errorResponse(
          400, 'replay_invalid', 'The replay upload was malformed.');
    }
    if (total < 8) {
      return errorResponse(
          400, 'replay_invalid', 'The replay is empty or incomplete.');
    }

    var upload = _upload;
    if (chunked && upload != null && upload.id == id) {
      if (upload.writing || upload.total != total) return _lost();
      if (upload.result != null) {
        if (offset == total && (length ?? 0) == 0) {
          return _collect(upload, resultWait);
        }
        return _lost();
      }
      if (offset != upload.received) return _lost();
    } else {
      if (offset != 0) return _lost();
      if (upload != null) {
        return errorResponse(429, 'replay_busy',
            'A replay is already being processed. Try again shortly.');
      }
      upload = _upload = _Upload(id ?? _randomId(), scratchRoot, total);
    }

    upload.expiry?.cancel();
    upload.writing = true;
    try {
      await _receive(request, upload);
    } on _Rejected catch (rejected) {
      await _drop(upload);
      return rejected.response;
    } on TimeoutException {
      await _drop(upload);
      return errorResponse(
          408, 'replay_upload_timeout', 'Replay upload timed out.');
    } catch (_) {
      await _drop(upload);
      rethrow;
    } finally {
      upload.writing = false;
    }

    if (upload.received < upload.total) {
      if (!chunked) {
        await _drop(upload);
        return errorResponse(
            400, 'replay_invalid', 'The replay is empty or incomplete.');
      }
      _armExpiry(upload);
      return jsonResponse(202, {'received': upload.received});
    }
    upload.result = _finish(upload, accept);
    return _collect(upload, chunked ? resultWait : null);
  }

  Future<void> _receive(Request request, _Upload upload) async {
    await upload.folder.create(recursive: true);
    final sink = await upload.file.open(mode: FileMode.writeOnlyAppend);
    final stopwatch = Stopwatch()..start();
    try {
      await for (final chunk
          in request.read().timeout(const Duration(seconds: 30))) {
        upload.received += chunk.length;
        if (upload.received > upload.total) {
          throw _Rejected(errorResponse(400, 'replay_invalid',
              'The replay is larger than the upload announced.'));
        }
        if (stopwatch.elapsed > const Duration(minutes: 5)) {
          throw TimeoutException('Replay upload timed out.');
        }
        await sink.writeFrom(chunk);
      }
    } finally {
      await sink.close();
    }
  }

  /// Answers with the parse result, or 202 "processing" if [wait] runs out
  /// first. Once the result has been handed over the upload is forgotten.
  Future<Response> _collect(_Upload upload, Duration? wait) async {
    final result = upload.result!;
    if (wait != null) {
      final done = await result
          .then((_) => true, onError: (Object _) => true)
          .timeout(wait, onTimeout: () => false);
      if (!done) {
        return jsonResponse(202, {'processing': true});
      }
    }
    try {
      return await result;
    } finally {
      _forget(upload);
    }
  }

  Future<Response> _finish(_Upload upload, Cs2ReplayAccept accept) async {
    try {
      return await _parse(upload, accept);
    } finally {
      await _discard(upload.folder);
      if (identical(_upload, upload)) _armExpiry(upload);
    }
  }

  Future<Response> _parse(_Upload upload, Cs2ReplayAccept accept) async {
    final Process process;
    try {
      process = await Process.start(
        executable,
        [...arguments, upload.file.path],
        workingDirectory: upload.folder.path,
        includeParentEnvironment: false,
        environment: {
          'GOMAXPROCS': '2',
          'GOMEMLIMIT': '256MiB',
          if (Platform.isWindows)
            'SYSTEMROOT': Platform.environment['SYSTEMROOT'] ?? r'C:\Windows',
        },
      );
    } on ProcessException {
      return errorResponse(503, 'replay_unavailable',
          'Replay processing is unavailable on this server.');
    }
    final output = utf8.decoder.bind(process.stdout).join();
    final errors = process.stderr.drain<void>();
    final limit = Duration(
        seconds: (35 + upload.total ~/ (2 * 1024 * 1024)).clamp(35, 600));
    try {
      final exit = await process.exitCode.timeout(limit);
      if (exit != 0) return _unreadable();
      final decoded = jsonDecode(await output) as Map<String, dynamic>;
      final match = Cs2Match.fromJson(decoded);
      final digest = decoded['digest'];
      if (digest is! String || !_digestPattern.hasMatch(digest)) {
        throw const FormatException('Invalid replay digest.');
      }
      final heat = Cs2Heatmap.fromSamples(
          decoded['heat'] ?? const [], decoded['moves']);
      await _discard(upload.folder);
      return await accept(match, digest, heat);
    } on FormatException {
      return _unreadable();
    } on TypeError {
      return _unreadable();
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
      await process.exitCode;
      return errorResponse(
          422, 'replay_timeout', 'This replay took too long to analyze.');
    } finally {
      await output;
      await errors;
    }
  }

  void _armExpiry(_Upload upload) {
    upload.expiry?.cancel();
    upload.expiry = Timer(idleTimeout, () {
      if (!upload.writing && identical(_upload, upload)) {
        unawaited(_drop(upload));
      }
    });
  }

  void _forget(_Upload upload) {
    upload.expiry?.cancel();
    if (identical(_upload, upload)) _upload = null;
  }

  Future<void> _drop(_Upload upload) async {
    _forget(upload);
    await _discard(upload.folder);
  }

  /// Deletes a replay folder. On Windows a just-killed parser can hold the
  /// file for a moment, so retry briefly; a failure must never replace the
  /// response, and the startup sweep catches anything still left.
  static Future<void> _discard(Directory folder) async {
    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        if (await folder.exists()) await folder.delete(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(Duration(milliseconds: 100 << attempt));
      }
    }
  }

  void _sweep() {
    try {
      if (!scratchRoot.existsSync()) return;
      for (final entry in scratchRoot.listSync(followLinks: false)) {
        try {
          entry.deleteSync(recursive: true);
        } on FileSystemException {
          continue;
        }
      }
    } on FileSystemException {
      return;
    }
  }

  static String _randomId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  Response _tooLarge() => errorResponse(413, 'replay_too_large',
      'Replay files must be ${cs2MaxReplayBytes >> 30} GiB or smaller.');

  Response _lost() => errorResponse(409, 'replay_upload_lost',
      'The replay upload was interrupted. Start it again.');

  Response _unreadable() => errorResponse(422, 'replay_unreadable',
      'No supported CS2 bomb-defusal rounds could be read from this replay.');
}

class _Upload {
  _Upload(this.id, Directory root, this.total)
      : folder = Directory('${root.path}/replay-$id');

  final String id;
  final Directory folder;
  final int total;
  var received = 0;
  var writing = false;
  Future<Response>? result;
  Timer? expiry;

  File get file => File('${folder.path}/replay');
}

class _Rejected implements Exception {
  _Rejected(this.response);
  final Response response;
}
