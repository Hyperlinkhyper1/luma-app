import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/airline_game/airline_match_page.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/airline_game/airline_match_server.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

AiBenchmark _entry(int i) => AiBenchmark(
  id: 'airline_algorithm_$i',
  kind: 'airline_algorithm',
  model: 'Model $i',
  description: '',
  sizeBytes: 0,
  sha256: '',
);

void main() {
  test('reads an algorithm out of its report', () {
    expect(
      AirlineAgent.sourceIn(
        '<script type="text/plain" id="airline-strategy" data-name="A">\n'
        'function decide(s) { return {}; }</script>',
      ),
      'function decide(s) { return {}; }',
    );
    expect(
      AirlineAgent.sourceIn('<script id="airline-strategy"> </script>'),
      isNull,
    );
    expect(AirlineAgent.sourceIn('<html></html>'), isNull);
  });

  test('the rulesets are the ones the engine knows', () {
    final world = File(
      'assets/airline_game/engine/world.js',
    ).readAsStringSync();
    final rulesets = world.substring(world.indexOf('export const RULESETS'));
    for (final r in AirlineRuleset.values) {
      expect(rulesets, matches('\\b${r.id}\\b'));
    }
  });

  test('serves the match, its algorithms and nothing else', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await HttpOverrides.runZoned(() async {
      final server = await AirlineMatchServer.start(
        agents: const [
          AirlineAgent.model(label: '</script><b>x', source: 'function a(){}'),
          AirlineAgent.house(label: 'The Saver', house: 'cautious'),
        ],
        ruleset: AirlineRuleset.priceWar,
        luck: 12,
        t: lookupL(const Locale('nl')),
      );
      addTearDown(server.close);
      final client = HttpClient();
      addTearDown(client.close);
      Future<(int, String, String?)> get(Uri url) async {
        final response = await (await client.getUrl(url)).close();
        return (
          response.statusCode,
          await utf8.decodeStream(response),
          response.headers.value('content-security-policy'),
        );
      }

      final (status, html, csp) = await get(server.url);
      expect(status, 200);
      expect(csp, contains("connect-src 'none'"));
      final config =
          jsonDecode(
                RegExp(
                  r'id="match-config">(.*?)</script>',
                ).firstMatch(html)![1]!,
              )
              as Map;
      expect(config['ruleset'], 'price_war');
      expect(config['luck'], '12');
      expect(config['players'][0]['label'], '</script><b>x');
      expect(config['players'][1], {'label': 'The Saver', 'house': 'cautious'});
      expect(config['labels']['again'], contains('{done}'));

      final seen = <Uri>{};
      Future<void> follow(Uri url) async {
        if (!seen.add(url)) return;
        final (status, source, _) = await get(url);
        expect(status, 200, reason: url.path);
        for (final m in RegExp(
          r'''^(?:import|export|\})[^'"\n]*from\s*['"](\.[^'"]+)['"]''',
          multiLine: true,
        ).allMatches(source)) {
          await follow(url.resolve(m[1]!));
        }
      }

      await follow(server.url.resolve('app.js'));
      await follow(server.url.resolve('style.css'));
      expect(
        seen.map((u) => u.pathSegments.last),
        containsAll(['game.js', 'strategy.js', 'report.js', 'analysis.js']),
      );
      for (final path in [
        '/airline_game/app.js',
        '${server.url.resolve('../').path}robot_battles/index.html',
        '${server.url.resolve('../').path}airline_game/%2e%2e/x.js',
      ]) {
        expect((await get(server.url.replace(path: path))).$1, 404);
      }
    }, createHttpClient: (context) => _RealHttp().createHttpClient(context));
  });

  testWidgets('exactly four can be picked, house strategies too', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: AirlineMatchPage(
          contestants: [for (var i = 0; i < 3; i++) _entry(i)],
          loadScene: (b) async {
            asked.add(b.id);
            throw StateError('offline');
          },
        ),
      ),
    );
    FilledButton start() =>
        tester.widget(find.byWidgetPredicate((w) => w is FilledButton));
    for (final name in ['Model 0', 'Model 1', 'The Saver']) {
      await tester.tap(find.text(name));
      await tester.pump();
    }
    expect(start().onPressed, isNull);
    await tester.tap(find.text('The Expander'));
    await tester.pump();
    await tester.tap(find.text('Model 2'));
    await tester.pump();
    expect(find.text('Algorithms: 4 of 4'), findsOneWidget);

    await tester.tap(find.text('Start match'));
    await tester.pumpAndSettle();
    expect(asked, ['airline_algorithm_0', 'airline_algorithm_1']);
    expect(find.text('offline'), findsOneWidget);
    expect(start().onPressed, isNotNull);

    tester.view.physicalSize = const Size(360, 740);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

class _RealHttp extends HttpOverrides {}
