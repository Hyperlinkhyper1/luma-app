import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;

import '../../../../../../l10n/app_localizations.dart';

/// The arena floors `assets/robot_battles/engine/match.js` knows, by the name
/// it uses for them.
enum RobotArenaFloor {
  flat('none'),
  ramp('ramp'),
  pit('pit');

  const RobotArenaFloor(this.hazard);

  final String hazard;
}

/// One model's robot, as its Robot Battles page carries it.
class ArenaRobot {
  const ArenaRobot({required this.model, required this.spec});

  final String model;

  /// The robot, with its model's `ai.js` in `aiSource`. Pages the server made
  /// before it kept that lack the key, and get a stand-in driver.
  final Map<String, dynamic> spec;

  /// Reads the robot out of a Robot Battles [page], or null when there is
  /// none in it that could fight.
  static ArenaRobot? fromPage(String model, String page) {
    final json = RegExp(
      r'<script type="application/json" id="robot-battles-robot">([\s\S]*?)</script>',
    ).firstMatch(page)?[1];
    if (json == null) return null;
    try {
      final spec = jsonDecode(json);
      if (spec is! Map<String, dynamic>) return null;
      final parts = spec['parts'];
      if (parts is! List || parts.isEmpty) return null;
      return ArenaRobot(model: model, spec: spec);
    } on FormatException {
      return null;
    }
  }
}

/// Serves the bundled 3D arena with the chosen robots on a short-lived
/// loopback address.
///
/// The robots' AIs are code a model wrote. The page runs each in a Worker,
/// and [_csp] leaves it, and them, no way to reach any network.
class RobotArenaServer {
  RobotArenaServer._(this._server, this._prefix, this._config);

  static const _csp =
      "default-src 'none'; script-src 'self' blob:; style-src 'self'; "
      "img-src 'self' data: blob:; worker-src blob:; connect-src 'none'; "
      "base-uri 'none'; form-action 'none'; frame-ancestors 'none'";
  static const _page = 'robot_battles/index.html';
  static const _configSlot = 'id="arena-config">{}';
  static const _folders = {'robot_battles', 'model_viewer'};
  static final _segment = RegExp(r'^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*$');

  final HttpServer _server;
  final String _prefix;
  final String _config;

  static Future<RobotArenaServer> start(
    List<ArenaRobot> robots,
    RobotArenaFloor floor,
    L t,
  ) async {
    final random = Random.secure();
    final prefix = List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final config = jsonEncode({
      'lang': t.localeName,
      'hazard': floor.hazard,
      'robots': [
        for (final robot in robots) {'model': robot.model, 'spec': robot.spec},
      ],
      'labels': {
        'loading': t.robotArenaLoading,
        'fight': t.robotArenaStart,
        'pause': t.robotArenaPause,
        'play': t.robotArenaPlay,
        'restart': t.robotArenaRestart,
        'rematch': t.robotArenaRematch,
        'follow': t.robotArenaFollow,
        'fell': t.robotArenaFell,
        'knockedOut': t.robotArenaKnockedOut,
        'guarding': t.robotArenaGuarding,
        'standIn': t.robotArenaStandIn,
        'aiError': t.robotArenaAiError,
        'overLimits': t.robotArenaOverLimits,
        'wins': t.robotArenaWins('{model}'),
        'draw': t.robotArenaDraw,
        'byHealth': t.robotArenaByHealth('{seconds}'),
        'byKnockout': t.robotArenaByKnockout('{seconds}'),
        'noWinner': t.robotArenaNoWinner('{seconds}'),
        'stats': t.robotArenaStats('{damage}', '{hits}'),
        'error': t.robotArenaError,
      },
    }).replaceAll('<', r'\u003c');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final arena = RobotArenaServer._(server, prefix, config);
    server.listen((request) => unawaited(arena._serve(request)));
    return arena;
  }

  Uri get url => Uri(
    scheme: 'http',
    host: '127.0.0.1',
    port: _server.port,
    path: '/$_prefix/$_page',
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
      final segments = request.uri.pathSegments;
      final path = segments.skip(1).toList();
      final type = switch (path.lastOrNull?.split('.').last) {
        'html' => ContentType.html,
        'js' => ContentType('text', 'javascript', charset: 'utf-8'),
        'css' => ContentType('text', 'css', charset: 'utf-8'),
        _ => null,
      };
      if (request.method != 'GET' ||
          request.headers.value(HttpHeaders.hostHeader) != url.authority ||
          segments.firstOrNull != _prefix ||
          type == null ||
          !_folders.contains(path.first) ||
          !path.every(_segment.hasMatch)) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final name = path.join('/');
      final data = await rootBundle.load('assets/$name');
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      response.headers.contentType = type;
      response.add(
        name == _page
            ? utf8.encode(
                utf8
                    .decode(bytes)
                    .replaceFirst(_configSlot, 'id="arena-config">$_config'),
              )
            : bytes,
      );
    } catch (_) {
      response.statusCode = HttpStatus.notFound;
    } finally {
      try {
        await response.close();
      } on IOException {
        // The page can be closed while its files are still loading.
      }
    }
  }
}
