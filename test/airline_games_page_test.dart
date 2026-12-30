import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_api.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_scope.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/airline_game/airline_games_page.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/airline_game/airline_match_page.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

/// Leaves pictures of the pages in this folder when it is set.
final _pictures = Platform.environment['AIRLINE_PICTURES'];

class _Repo extends AiBenchmarkRepository {
  _Repo(this.answer, {this.ready = true})
    : super.withManifest(AiBenchmarkManifest.empty);

  final Map<String, dynamic> answer;
  final bool ready;

  @override
  bool get canRefresh => ready;

  @override
  Future<T> arenaBoard<T>(Future<T> Function(AiBenchmarkApi api) call) async =>
      answer as T;
}

Map<String, dynamic> _match(int seed) {
  final random = Random(seed);
  final ends = [61.5, 0.0, 42.1, 18.4, 39.0];
  return {
    'id': 'm$seed',
    'ruleset': 'price_war',
    'rulesetLabel': 'Price war',
    'startedAtMs': DateTime(2026, 12, 31).millisecondsSinceEpoch,
    'status': 'done',
    'standing': [
      for (final (i, e) in ends.indexed)
        {
          'airline': 'A$i',
          'label': i == 1 ? 'a-very-long-model-name-5.5 (xhigh)' : 'model-$i',
          'equity': e * 1e6,
          'died': e == 0 ? 31 : null,
        },
    ],
    'values': [
      for (final e in ends)
        [
          for (var q = 0; q < 20; q++)
            if (e == 0 && q > 10)
              null
            else
              22 + (e - 22) * q / 19 + random.nextDouble() * 3,
        ],
    ],
  };
}

Future<void> _pump(WidgetTester tester, Widget page, _Repo repo) async {
  if (_pictures != null) {
    await tester.runAsync(() async {
      final font = File('C:/Windows/Fonts/segoeui.ttf').readAsBytesSync();
      for (final family in ['Roboto', 'Segoe UI']) {
        await (FontLoader(
          family,
        )..addFont(Future.value(ByteData.sublistView(font)))).load();
      }
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
  }
  addTearDown(repo.dispose);
  await tester.pumpWidget(
    RepaintBoundary(
      child: AiBenchmarkScope(
        repository: repo,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: page,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _shoot(WidgetTester tester, String name) async {
  if (_pictures == null) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    final image = await boundary.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_pictures/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  final data = {
    'matches': [_match(1), _match(2)],
    'board': [
      for (final (i, skill) in [22.4, 3.1, -6.0, -39.0].indexed)
        {
          'label': 'model-$i',
          'matches': 2,
          'wins': i == 0 ? 2 : 0,
          'survived': 2 - (i ~/ 3),
          'average': (40 + skill) * 1e6,
          'skill': skill * 1e6,
        },
    ],
  };

  testWidgets('shows every match with its standing, best first', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester, const AirlineGamesPage(), _Repo(data));
    expect(find.text('Fixed rules'), findsNWidgets(2));
    expect(find.text('bankrupt'), findsNWidgets(2));
    expect(find.text('+22.4m'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('model-0').first).dy,
      lessThan(tester.getTopLeft(find.text('model-2').first).dy),
    );
    await _shoot(tester, 'games');

    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _shoot(tester, 'games_phone');
  });

  testWidgets('without an account or matches it says so', (tester) async {
    await _pump(
      tester,
      const AirlineGamesPage(),
      _Repo(const {}, ready: false),
    );
    expect(find.textContaining('Sign in'), findsOneWidget);
    await _pump(
      tester,
      const AirlineGamesPage(key: ValueKey(2)),
      _Repo(const {'matches': <Object>[], 'board': <Object>[]}),
    );
    expect(find.text('No matches yet'), findsOneWidget);
  });

  testWidgets('the picker fits a window and a phone', (tester) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(
      tester,
      AirlineMatchPage(
        contestants: [
          for (final name in [
            'Claude Opus 5.5',
            'GPT-6 with a really long name (extra high)',
            'Gemini 4 Pro',
          ])
            AiBenchmark(
              id: name,
              kind: 'airline_algorithm',
              model: name,
              description: '',
              sizeBytes: 0,
              sha256: '',
            ),
        ],
        loadScene: (_) async => throw StateError('offline'),
      ),
      _Repo(const {}),
    );
    await tester.tap(find.text('Claude Opus 5.5'));
    await tester.tap(find.text('The Saver'));
    await tester.pumpAndSettle();
    await _shoot(tester, 'picker');
    tester.view.physicalSize = const Size(360, 740);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _shoot(tester, 'picker_phone');
  });
}
