import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;

/// Serves the bundled engine to the WebView on a short-lived loopback
/// address, because a page opened from a file may not start a Worker. The
/// page has no way to reach anything but this server.
class EngineServer {
  EngineServer._(this._server, this._prefix);

  static const _folder = 'assets/chess_analysis/engine/';
  static const _csp =
      "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; "
      "worker-src 'self'; connect-src 'self'; base-uri 'none'; "
      "form-action 'none'; frame-ancestors 'none'";
  static final _files = {
    'index.html': ContentType.html,
    'host.js': ContentType('text', 'javascript', charset: 'utf-8'),
    'stockfish-19-lite-single.js': ContentType(
      'text',
      'javascript',
      charset: 'utf-8',
    ),
    'stockfish-19-lite-single.wasm': ContentType('application', 'wasm'),
  };

  final HttpServer _server;
  final String _prefix;

  static Future<EngineServer> start() async {
    final random = Random.secure();
    final prefix = List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final engine = EngineServer._(server, prefix);
    server.listen((request) => unawaited(engine._serve(request)));
    return engine;
  }

  Uri get url => Uri(
    scheme: 'http',
    host: '127.0.0.1',
    port: _server.port,
    path: '/$_prefix/index.html',
  );

  Future<void> close() => _server.close(force: true);

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    response.headers
      ..set('Cache-Control', 'no-store')
      ..set('Referrer-Policy', 'no-referrer')
      ..set('X-Content-Type-Options', 'nosniff')
      ..set('Cross-Origin-Resource-Policy', 'same-origin')
      ..set('Content-Security-Policy', _csp);
    try {
      final path = request.uri.pathSegments;
      final type = path.length == 2 && path.first == _prefix
          ? _files[path.last]
          : null;
      if (request.method != 'GET' ||
          request.headers.value(HttpHeaders.hostHeader) != url.authority ||
          type == null) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final data = await rootBundle.load('$_folder${path.last}');
      response.headers.contentType = type;
      response.add(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } catch (_) {
      response.statusCode = HttpStatus.notFound;
    } finally {
      try {
        await response.close();
      } on IOException {
        // The WebView can be closed while the engine is still loading.
      }
    }
  }
}
