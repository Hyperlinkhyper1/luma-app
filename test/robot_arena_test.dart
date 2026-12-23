import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/robot_arena/robot_arena_page.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/robot_arena/robot_arena_server.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

String _page(String robot) =>
    '<html><script type="application/json" id="robot-battles-robot">'
    '$robot</script></html>';

AiBenchmark _entry(int i) => AiBenchmark(
  id: 'robot_battles_$i',
  kind: 'robot_battles',
  model: 'Model $i',
  description: '',
  sizeBytes: 0,
  sha256: '',
);

void main() {
  test('reads a robot out of its page', () {
    final robot = ArenaRobot.fromPage(
      'M',
      _page(r'{"parts":[{"id":"a"}],"aiSource":"a \u003c b"}'),
    );
    expect(robot!.spec['aiSource'], 'a < b');
    expect(ArenaRobot.fromPage('M', _page('{"parts":[]}')), isNull);
    expect(ArenaRobot.fromPage('M', _page('nope')), isNull);
    expect(ArenaRobot.fromPage('M', '<html></html>'), isNull);
  });

  test('serves the arena, its robots and nothing else', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await HttpOverrides.runZoned(() async {
      final server = await RobotArenaServer.start(
        const [
          ArenaRobot(
            model: '</script><b>x',
            spec: {
              'parts': [1],
            },
          ),
        ],
        RobotArenaFloor.pit,
        lookupL(const Locale('en')),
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
      final config = RegExp(
        r'id="arena-config">(.*?)</script>',
      ).firstMatch(html)![1]!;
      final decoded = jsonDecode(config) as Map;
      expect(decoded['hazard'], 'pit');
      expect(decoded['robots'][0]['model'], '</script><b>x');
      expect(decoded['labels']['wins'], '{model} wins!');

      // Every module the page pulls in has to be bundled and allowed.
      final seen = <Uri>{};
      Future<void> follow(Uri url) async {
        if (!seen.add(url)) return;
        final (status, source, _) = await get(url);
        expect(status, 200, reason: url.path);
        for (final m in RegExp(
          r'''^(?:import|\})[^'"\n]*from\s*['"](\.[^'"]+)['"]''',
          multiLine: true,
        ).allMatches(source)) {
          await follow(url.resolve(m[1]!));
        }
      }

      await follow(server.url.resolve('app.js'));
      expect(
        seen.map((u) => u.pathSegments.last),
        containsAll(['ai_worker.js', 'match.js', 'three.module.min.js']),
      );
      for (final path in [
        '/robot_battles/app.js',
        '${server.url.resolve('../').path}wiki_site/site.zip',
        '${server.url.resolve('../').path}robot_battles/%2e%2e/x.js',
      ]) {
        expect((await get(server.url.replace(path: path))).$1, 404);
      }
    }, createHttpClient: (context) => _RealHttp().createHttpClient(context));
  });

  testWidgets('two to six models can be picked, and no more', (tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: RobotArenaPage(
          contestants: [for (var i = 0; i < 8; i++) _entry(i)],
          loadScene: (b) async {
            asked.add(b.id);
            throw StateError('offline');
          },
        ),
      ),
    );
    FilledButton fight() =>
        tester.widget(find.byWidgetPredicate((w) => w is FilledButton));

    await tester.tap(find.text('Model 0'));
    await tester.pump();
    expect(fight().onPressed, isNull);
    for (var i = 1; i < 8; i++) {
      await tester.tap(find.text('Model $i'));
      await tester.pump();
    }
    expect(find.text('Robots: 6 of 6'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(6));

    await tester.tap(find.text('Fight'));
    await tester.pumpAndSettle();
    expect(asked, hasLength(6));
    expect(find.text('offline'), findsOneWidget);
    expect(fight().onPressed, isNotNull);

    tester.view.physicalSize = const Size(360, 740);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

class _RealHttp extends HttpOverrides {}
