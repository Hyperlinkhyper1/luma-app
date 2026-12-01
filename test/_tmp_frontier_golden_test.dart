import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_catalog_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_catalog_scope.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_leaderboard_insights.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_model.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:luma/theme/theme_style.dart';

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    final f = File(p);
    if (f.existsSync()) {
      loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
  }
  await loader.load();
}

void main() {
  testWidgets('frontier preview', (tester) async {
    await tester.runAsync(() async {
      await _font('Roboto', [
        'C:/Windows/Fonts/segoeui.ttf',
        'C:/Windows/Fonts/seguisb.ttf',
        'C:/Windows/Fonts/segoeuib.ttf',
      ]);
      await _font('MaterialIcons', [
        'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      ]);
    });

    const vendors = [
      ('anthropic', 'Anthropic', 'Claude'),
      ('openai', 'OpenAI', 'GPT'),
      ('google', 'Google', 'Gemini'),
      ('deepseek', 'DeepSeek', 'DeepSeek'),
      ('qwen', 'Qwen', 'Qwen'),
      ('mistralai', 'Mistral', 'Mistral'),
      ('meta-llama', 'Meta', 'Llama'),
      ('x-ai', 'xAI', 'Grok'),
    ];
    final rnd = math.Random(7);
    final models = <AiModel>[];
    for (var i = 0; i < 40; i++) {
      final f = i / 39;
      final cost = 0.03 * math.pow(20 / 0.03, f);
      final score = (3 + 55 * math.pow(f, 0.8) + rnd.nextDouble() * 14 - 7)
          .clamp(3.0, 65.0);
      final v = vendors[i % vendors.length];
      models.add(AiModel(
        id: '${v.$1}/m$i',
        slug: 'm$i',
        name: '${v.$3} ${i + 1}',
        vendor: v.$1,
        vendorName: v.$2,
        llmStatsIndex: score.toDouble(),
        inputPricePerM: cost.toDouble(),
        outputPricePerM: cost.toDouble(),
      ));
    }
    final catalog =
        AiCatalog(models: models, news: const [], refreshedAt: null);

    tester.view.physicalSize = const Size(1500, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.from(Brightness.dark, null, LumaThemeStyle.standard),
        home: Scaffold(
          body: AiCatalogScope(
            repository: AiCatalogRepository.withCatalog(catalog),
            child: const AiLeaderboardInsightsView(),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.0);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('C:/Users/ayden/Downloads/luma-app/frontier_preview.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
