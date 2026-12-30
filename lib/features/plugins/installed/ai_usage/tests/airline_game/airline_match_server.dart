import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;

import '../../../../../../l10n/app_localizations.dart';

/// The engine's rulesets, by its own names for them (`RULESETS` in
/// `assets/airline_game/engine/world.js`).
enum AirlineRuleset {
  standard('standard'),
  crisis('crisis'),
  priceWar('price_war'),
  tightCredit('tight_credit');

  const AirlineRuleset(this.id);

  final String id;

  String label(L t) => switch (this) {
    standard => t.airlineRulesStandard,
    crisis => t.airlineRulesCrisis,
    priceWar => t.airlineRulesPriceWar,
    tightCredit => t.airlineRulesTightCredit,
  };
}

/// Who runs one airline: a model's algorithm, or one of the engine's own
/// (`HOUSE` in `house.js`).
class AirlineAgent {
  const AirlineAgent.model({required this.label, required String this.source})
    : house = null;
  const AirlineAgent.house({required this.label, required String this.house})
    : source = null;

  final String label;
  final String? source;
  final String? house;

  /// The algorithm in a model's report [page], or null when it holds none.
  static String? sourceIn(String page) {
    final source = RegExp(
      r'''<script\b[^>]*\bid\s*=\s*["']airline-strategy["'][^>]*>([\s\S]*?)</script>''',
      caseSensitive: false,
    ).firstMatch(page)?[1]?.trim();
    return source == null || source.isEmpty ? null : source;
  }

  Map<String, String> toJson() => {
    'label': label,
    'source': ?source,
    'house': ?house,
  };
}

/// Serves the bundled match page with four algorithms on a short-lived
/// loopback address.
///
/// The algorithms are code models wrote. The page runs each in a Worker, and
/// [_csp] leaves it, and them, no way to reach any network.
class AirlineMatchServer {
  AirlineMatchServer._(this._server, this._prefix, this._config);

  static const _csp =
      "default-src 'none'; script-src 'self' blob:; "
      "style-src 'self' 'unsafe-inline'; img-src data:; worker-src blob:; "
      "connect-src 'none'; base-uri 'none'; form-action 'none'; "
      "frame-ancestors 'none'";
  static const _page = 'airline_game/index.html';
  static const _configSlot = 'id="match-config">{}';
  static final _segment = RegExp(r'^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*$');

  final HttpServer _server;
  final String _prefix;
  final String _config;

  static Future<AirlineMatchServer> start({
    required List<AirlineAgent> agents,
    required AirlineRuleset ruleset,
    required int luck,
    required L t,
  }) async {
    final random = Random.secure();
    final prefix = List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final config = jsonEncode({
      'lang': t.localeName,
      'ruleset': ruleset.id,
      'rulesetLabel': ruleset.label(t),
      'luck': '$luck',
      'lucks': 40,
      'markets': 20,
      'players': [for (final a in agents) a.toJson()],
      'labels': {
        'year': t.airlineYear('{month}', '{year}'),
        'planes': t.airlinePlanes('{count}'),
        'worth': t.airlineWorth,
        'bankrupt': t.airlineBankrupt,
        'playing': t.airlinePlaying,
        'again': t.airlineAgain('{done}', '{total}'),
        'failed': t.airlineFailed,
      },
    }).replaceAll('<', r'\u003c');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final match = AirlineMatchServer._(server, prefix, config);
    server.listen((request) => unawaited(match._serve(request)));
    return match;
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
          path.first != 'airline_game' ||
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
                    .replaceFirst(_configSlot, 'id="match-config">$_config'),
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
