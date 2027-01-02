import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/ai_detector/ai_detector_page.dart';
import 'package:luma/features/plugins/installed/calculator/calculator_page.dart';
import 'package:luma/features/plugins/installed/file_tree/file_tree_page.dart';
import 'package:luma/features/plugins/installed/file_viewer/file_viewer_page.dart';
import 'package:luma/features/plugins/installed/machine_learning/machine_learning_page.dart';
import 'package:luma/features/plugins/installed/media_downloader/media_downloader_page.dart';
import 'package:luma/features/plugins/installed/nfc_tag_editor/nfc_tag_editor_page.dart';
import 'package:luma/features/plugins/installed/small_games/card_games_page.dart';
import 'package:luma/features/plugins/installed/small_games/small_games_page.dart';
import 'package:luma/features/plugins/installed/wifi_speed_test/wifi_speed_test_page.dart';
import 'package:luma/features/plugins/installed/wifi_speed_test/wifi_speed_test_repository.dart';
import 'package:luma/features/plugins/installed/wifi_speed_test/wifi_speed_test_scope.dart';
import 'package:luma/features/plugins/installed/worth_counter/worth_counter_page.dart';
import 'package:luma/family/family_repository.dart';
import 'package:luma/family/family_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/sync/sync_scope.dart';
import 'package:luma/theme/luma_theme.dart';

import 'support/phone_plugin_pages.dart';
import 'phone_vertical_text_audit_test.dart'
    show VerticalTextHit, inspectVerticalText, loadRealRoboto;

class _QuietStorageGuard extends StorageGuardService {
  @override
  void scheduleRefresh() {}
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    StorageGuardService.instance = _QuietStorageGuard();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tempDir = Directory.systemTemp.createTempSync('luma_plugins_audit');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => tempDir.path,
        );
    for (final name in [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers.global/events',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
    await loadRealRoboto();
  });

  tearDownAll(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  for (final locale in const [Locale('en'), Locale('nl')]) {
    testWidgets('real-Roboto audit plugins at 360px (${locale.languageCode})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final hits = <VerticalTextHit>[];
      final overflows = <String>[];
      final others = <String>[];
      var current = '';
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        final msg = details.exceptionAsString();
        if (msg.contains('overflowed') || msg.contains('unbounded')) {
          overflows.add('$current: ${msg.split('\n').first}');
        } else if (!msg.contains('MissingPluginException')) {
          others.add('$current: ${msg.split('\n').first}');
        }
      };

      final settings = (await tester.runAsync(SettingsController.load))!;
      addTearDown(settings.dispose);
      final sync = SyncService(collections: const []);
      addTearDown(sync.dispose);
      final family = FamilyRepository(sync);
      addTearDown(family.dispose);
      final wifiRepo = WifiSpeedTestRepository();
      addTearDown(wifiRepo.dispose);

      final baseTheme = LumaTheme.dark;
      final robotoTheme = baseTheme.copyWith(
        textTheme: baseTheme.textTheme.apply(fontFamily: 'Roboto'),
      );

      Future<void> check(String name, Widget page) async {
        current = name;
        await tester.pumpWidget(
          SettingsScope(
            controller: settings,
            child: SyncScope(
              service: sync,
              child: FamilyScope(
                repository: family,
                child: WifiSpeedTestScope(
                  repository: wifiRepo,
                  child: MaterialApp(
                    locale: locale,
                    localizationsDelegates: L.localizationsDelegates,
                    supportedLocales: L.supportedLocales,
                    theme: robotoTheme,
                    home: Scaffold(body: page),
                  ),
                ),
              ),
            ),
          ),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
        hits.addAll(inspectVerticalText(tester, name));
      }

      final pages = await phonePluginPages(tester, sync);
      for (final MapEntry(key: name, value: page) in pages.entries) {
        await check(name, page());
      }
      await check('CalculatorPage', const CalculatorPage());
      await check('FileTreePage', const FileTreePage());
      await check('FileViewerPage', const FileViewerPage());
      await check('MachineLearningPage', const MachineLearningPage());
      await check('MediaDownloaderPage', const MediaDownloaderPage());
      await check('NfcTagEditorPage', const NfcTagEditorPage());
      await check('SmallGamesPage', const SmallGamesPage());
      await check('CardGamesPage', CardGamesPage(onBack: () {}));
      await check('WifiSpeedTestPage', const WifiSpeedTestPage());
      await check('WorthCounterPage', const WorthCounterPage());
      await check('AiDetectorPage', const AiDetectorPage());

      // ignore: avoid_print
      print(
        '\n=== PLUGINS AUDIT (${locale.languageCode}, 360x800): ${hits.length} hits, ${overflows.length} overflows ===',
      );
      for (final h in hits) {
        // ignore: avoid_print
        print('  $h');
      }
      for (final o in overflows.toSet()) {
        // ignore: avoid_print
        print('  OVERFLOW: $o');
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      FlutterError.onError = origOnError;
      expect(others, isEmpty);
      expect(hits, isEmpty);
      expect(overflows, isEmpty);
    });
  }
}
