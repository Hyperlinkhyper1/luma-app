import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_vendor_style.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_scope.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/model_banner.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/pagoda_test_page.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:luma/l10n/app_localizations.dart';

AiBenchmark _benchmark(String id, String model) => AiBenchmark(
  id: id,
  kind: 'pagoda',
  model: model,
  description: 'A benchmark scene',
  sizeBytes: 10,
  sha256: 'x',
  hasPreview: false,
);

void main() {
  group('pagodaVendorKey', () {
    test('Step 5 is StepFun', () {
      expect(pagodaVendorKey('Step 5'), 'stepfun');
      expect(pagodaVendorKey('Step 5 Preview'), 'stepfun');
    });

    test('Fable is Anthropic', () {
      expect(pagodaVendorKey('Fable 5.1 (Low)'), 'anthropic');
      expect(pagodaVendorKey('Fable 5 (Medium)'), 'anthropic');
      expect(pagodaVendorKey('FABLE 5.1 (HIGH)'), 'anthropic');
    });

    test('Mimo matches regardless of capitalisation', () {
      expect(pagodaVendorKey('MiMo V2.5'), 'xiaomi');
      expect(pagodaVendorKey('Mimo v2.5 Pro'), 'xiaomi');
    });

    test('Seed is ByteDance', () {
      expect(pagodaVendorKey('Seed 2.1 Pro'), 'seed');
    });

    test('hy4 is Tencent Hunyuan', () {
      expect(pagodaVendorKey('hy4'), 'tencent');
      expect(pagodaVendorName('HY4 Turbo'), 'Tencent Hunyuan');
    });

    test('unknown models get the fallback cube', () {
      expect(pagodaVendorKey('Totally Unknown 9'), isNull);
    });
  });

  testWidgets('reported benchmark models use branded cards and bundled logos', (
    tester,
  ) async {
    const models = {
      'GLM 5.3 Flash (Low)': 'z-ai',
      'hy4': 'tencent',
      'Laguna XS 2.1': 'poolside',
      'Solar Mini 4': 'upstage',
      'Apodex 1.1 Mini (free)': 'apodex',
      'North Mini Code (free) (Xhigh)': 'cohere',
      'cohere-command-a': 'cohere',
      'Command A': 'cohere',
      'command-r-plus': 'cohere',
      'Ling 3.1 Flash': 'inclusionai',
      'Dots3-Note Preview': 'dots-studio',
      'Nova Micro 1.0': 'amazon',
      'Mercury 2.5': 'inception',
      'Granite 4.0 Micro (Xhigh)': 'ibm-granite',
      'Beam (Low)': 'reflection',
      'Particle-1 (Low)': 'particle-ai',
      'Nex-N2.6 (Xhigh)': 'nex-agi',
      'ERNIE-5.5-Flash-Preview (Medium)': 'baidu',
      'Inkling 2 Mini (Xhigh)': 'thinkingmachines',
      'DaisyRose 27B (Low)': 'radixark',
      'Amazon Ergo (Low)': 'amazon',
      'Flint 1.1 (free)': 'recursive',
      'Step 5': 'stepfun',
      'Phi-4-mini-instruct (Low)': 'microsoft',
      'Phi-4-mini-reasoning (Xhigh)': 'microsoft',
    };

    for (final entry in models.entries) {
      final model = entry.key;
      final key = entry.value;
      final color = vendorColor(key);
      expect(pagodaVendorKey(model), key, reason: model);
      expect(color, isNot(kVendorColorFallback), reason: model);
      expect(pagodaVendorName(model), isNot(model));

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          home: Scaffold(
            body: ModelButton(
              model: model,
              description: 'A benchmark scene',
              onTap: () {},
              isSelected: false,
            ),
          ),
        ),
      );
      final arrow = tester.widget<Icon>(
        find.byIcon(Icons.arrow_forward_rounded),
      );
      expect(arrow.color, color, reason: model);
      if (key == 'thinkingmachines') {
        final logo = tester.widget<Image>(find.byType(Image));
        expect(logo.image, isA<AssetImage>());
        expect((logo.image as AssetImage).assetName, endsWith('/$key.png'));
        await tester.runAsync(
          () => precacheImage(logo.image, tester.element(find.byType(Image))),
        );
      } else {
        final logo = tester.widget<SvgPicture>(find.byType(SvgPicture));
        final loader = logo.bytesLoader as SvgAssetLoader;
        expect(loader.assetName, endsWith('/$key.svg'));
        await tester.runAsync(() => loader.loadBytes(null));
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: model);
    }
  });

  test(
    'explicit vendor aliases use the same branding as older model names',
    () {
      expect(pagodaVendorKey('Custom title', vendor: 'hy4'), 'tencent');
      expect(pagodaVendorKey('Custom title', vendor: 'laguna'), 'poolside');
      expect(
        pagodaBrandStops('Custom title', vendor: 'laguna'),
        pagodaBrandStops('Laguna XS 2.1'),
      );
      expect(pagodaVendorName('Beam (Low)', vendor: 'anthropic'), 'Anthropic');
    },
  );

  group('pagodaVendorName', () {
    test('never echoes the model name for a known vendor', () {
      expect(pagodaVendorName('Step 5'), 'StepFun');
      expect(pagodaVendorName('Fable 5.1 (Low)'), 'Anthropic');
      expect(pagodaVendorName('Fable 5.1 (High)'), 'Anthropic');
      expect(pagodaVendorName('Mimo v2.5 Pro'), 'Xiaomi');
      expect(pagodaVendorName('Seed 2.1 Pro'), 'ByteDance');
    });
  });

  group('ModelBannerGrid', () {
    Widget app(List<AiBenchmark> models, {void Function(AiBenchmark)? onPick}) {
      return AiBenchmarkScope(
        repository: AiBenchmarkRepository.withManifest(
          AiBenchmarkManifest(
            benchmarks: models,
            fallbackPreviews: const {},
            refreshedAt: null,
          ),
        ),
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ModelBannerGrid(
                models: models,
                fallbackIcon: Icons.temple_buddhist_rounded,
                onPick: onPick ?? (_) {},
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('missing artwork renders the branded placeholder', (
      tester,
    ) async {
      await tester.pumpWidget(
        app([
          _benchmark('pagoda_fable51_low', 'Fable 5.1 (Low)'),
          _benchmark('pagoda_seed21_pro', 'Seed 2.1 Pro'),
          _benchmark('pagoda_hy4', 'hy4'),
        ]),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Fable 5.1 (Low)'), findsOneWidget);
      expect(find.text('by Anthropic'), findsOneWidget);
      expect(find.text('by ByteDance'), findsOneWidget);
      expect(find.byIcon(Icons.temple_buddhist_rounded), findsNWidgets(3));
    });

    testWidgets('tapping a banner picks that model', (tester) async {
      AiBenchmark? picked;
      await tester.pumpWidget(
        app([
          _benchmark('pagoda_fable51_low', 'Fable 5.1 (Low)'),
        ], onPick: (b) => picked = b),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Fable 5.1 (Low)'));
      await tester.pumpAndSettle();
      expect(picked?.id, 'pagoda_fable51_low');
    });

    testWidgets('uses four banner columns on wide desktop layouts', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        app([
          _benchmark('model_1', 'Model 1'),
          _benchmark('model_2', 'Model 2'),
          _benchmark('model_3', 'Model 3'),
          _benchmark('model_4', 'Model 4'),
        ]),
      );
      await tester.pumpAndSettle();

      final banners = find.byType(ModelBanner);
      expect(banners, findsNWidgets(4));
      expect({
        for (var i = 0; i < 4; i++) tester.getTopLeft(banners.at(i)).dx,
      }, hasLength(4));
    });
  });
}
