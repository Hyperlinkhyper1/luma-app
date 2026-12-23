import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/app/widgets.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_page.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_scope.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_source.dart';
import 'package:luma/features/plugins/installed/ai_usage/antigravity_scanner.dart';
import 'package:luma/features/plugins/installed/ai_usage/claude_code_scanner.dart';
import 'package:luma/features/plugins/installed/ai_usage/codex_cli_scanner.dart';
import 'package:luma/features/plugins/installed/ai_usage/data/ai_usage_database.dart';
import 'package:luma/features/plugins/installed/ai_usage/freebuff_scanner.dart';
import 'package:luma/features/plugins/installed/ai_usage/opencode_scanner.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:luma/theme/theme_style.dart';
import 'package:luma/l10n/app_localizations.dart';

/// `scheduleRefresh` starts a real `Timer` that eventually calls
/// `path_provider`, unmocked here. Under flutter_test's FakeAsync clock that
/// platform-channel wait doesn't resolve and the test hangs (see the same
/// workaround in the Steam tools tests).
class _NoScheduleStorageGuard extends StorageGuardService {
  @override
  void scheduleRefresh() {}
}

/// Stub scanners: none of them may touch the real home directory from a
/// widget test — this machine has real `~/.codex/sessions` and friends, and
/// a real scan under FakeAsync never settles. Only the Claude stub reports
/// found. It seeds usage across sources and date ranges.
class _FoundClaudeScanner extends ClaudeCodeScanner {
  const _FoundClaudeScanner();

  @override
  Future<ClaudeCodeScanResult> scan(AiUsageDatabase db) async {
    final now = DateTime.now().toUtc();
    await db.batch((batch) {
      batch.insertAll(db.aiUsageTurns, [
        AiUsageTurnsCompanion.insert(
          sessionId: 'sess-1',
          timestamp: now,
          model: 'claude-sonnet-4-6',
          source: AiUsageSource.claudeCode,
          inputTokens: const Value(1250),
        ),
        AiUsageTurnsCompanion.insert(
          sessionId: 'luma:chat:1',
          timestamp: now,
          model: 'openrouter/deepseek/deepseek-v4-pro',
          source: AiUsageSource.luma,
          inputTokens: const Value(3000),
          servingProvider: const Value('Novita'),
        ),
        AiUsageTurnsCompanion.insert(
          sessionId: 'older-codex-session',
          timestamp: now.subtract(const Duration(days: 2)),
          model: 'gpt-6-astra',
          source: AiUsageSource.codexCli,
          inputTokens: const Value(500),
        ),
        AiUsageTurnsCompanion.insert(
          sessionId: 'small-mistral-session',
          timestamp: now,
          model: 'openrouter/mistralai/mistral-medium',
          source: AiUsageSource.luma,
          servingProvider: const Value('Mistral'),
          inputTokens: const Value(100),
        ),
      ]);
    });
    return const ClaudeCodeScanResult(
      projectsDirFound: true,
      filesScanned: 1,
      filesNew: 1,
      turnsAdded: 4,
    );
  }
}

class _CacheHeavyClaudeScanner extends ClaudeCodeScanner {
  const _CacheHeavyClaudeScanner();

  @override
  Future<ClaudeCodeScanResult> scan(AiUsageDatabase db) async {
    await db.into(db.aiUsageTurns).insert(
      AiUsageTurnsCompanion.insert(
        sessionId: 'cache-heavy',
        timestamp: DateTime.now().toUtc(),
        model: 'claude-sonnet-4-6',
        source: AiUsageSource.claudeCode,
        inputTokens: const Value(1200),
        outputTokens: const Value(300),
        cacheCreationTokens: const Value(50000),
        cacheReadTokens: const Value(200000),
      ),
    );
    return const ClaudeCodeScanResult(
      projectsDirFound: true,
      filesScanned: 1,
      filesNew: 1,
      turnsAdded: 1,
    );
  }
}

class _UnavailableCodexScanner extends CodexCliScanner {
  const _UnavailableCodexScanner();
  @override
  Future<CodexCliScanResult> scan(AiUsageDatabase db) async =>
      CodexCliScanResult.unavailable;
}

class _UnavailableAntigravityScanner extends AntigravityScanner {
  const _UnavailableAntigravityScanner();
  @override
  Future<AntigravityScanResult> scan(AiUsageDatabase db) async =>
      AntigravityScanResult.unavailable;
}

class _UnavailableOpencodeScanner extends OpencodeScanner {
  const _UnavailableOpencodeScanner();
  @override
  Future<OpencodeScanResult> scan(AiUsageDatabase db) async =>
      OpencodeScanResult.unavailable;
}

class _UnavailableFreebuffScanner extends FreebuffScanner {
  const _UnavailableFreebuffScanner();
  @override
  Future<FreebuffScanResult> scan(AiUsageDatabase db) async =>
      FreebuffScanResult.unavailable;
}

/// Regression test: the rescan + settings buttons in the AI Usage top bar
/// must sit flush against the right content edge.
///
/// The top bar's Row has two flex children (the range tabs and the Spacer
/// between the status text and the buttons). While the tabs were only
/// `Flexible`, the Row split the free width in half; the tabs' Wrap used
/// less than its share and the unused remainder surfaced as dead space
/// *after* the gear button, leaving both buttons visibly short of the
/// window's right edge. The tabs must be Expanded (tight) instead.
///
/// The assertion targets the [IconButton] render boxes (not the Tooltips,
/// which are inset by the buttons' internal padding): with the buttons'
/// symmetric padding, their layout slots ending at the content edge is what
/// "flush right" means for a trailing icon pair.
void main() {
  // The scan consults the app-wide storage cap, which only main.dart sets.
  setUpAll(() => StorageGuardService.instance = _NoScheduleStorageGuard());

  testWidgets('dashboard widens the usage chart and right-aligns its actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Scans and dashboard loads run on a worker isolate, which needs a
    // database it can open from there: a file, not an in-memory one.
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('luma-topbar-'),
    ))!;
    final db = AiUsageDatabase(
      NativeDatabase.createInBackground(File('${dir.path}/usage.sqlite')),
    );
    addTearDown(() => tester.runAsync(() => dir.delete(recursive: true)));
    final repo = AiUsageRepository(
      db,
      claudeScanner: const _FoundClaudeScanner(),
      codexScanner: const _UnavailableCodexScanner(),
      antigravityScanner: const _UnavailableAntigravityScanner(),
      opencodeScanner: const _UnavailableOpencodeScanner(),
      freebuffScanner: const _UnavailableFreebuffScanner(),
    );
    /// Lets isolate work finish: real time for the worker, then a pump so
    /// the continuations queued in the test's fake-async zone run too.
    Future<void> settleReal(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.from(Brightness.dark, null, LumaThemeStyle.standard),
        home: Scaffold(
          body: AiUsageScope(
            repository: repo,
            child: const AiUsageDashboardTab(),
          ),
        ),
      ),
    );
    // First frame: loading spinner. The post-frame callback then kicks off
    // the (stubbed) scan and the dashboard load, both on a real isolate, so
    // give them real time rather than fake-clock pumps.
    final gearFinder = find.byTooltip('Usage display settings');
    await settleReal(() => gearFinder.evaluate().isNotEmpty);
    expect(gearFinder, findsOneWidget, reason: 'dashboard body should be up');
    await settleReal(
      () => find.byTooltip('Anthropic · 1,250 tokens').evaluate().isNotEmpty,
    );
    final pies = find.byType(PieChart);
    expect(pies, findsNWidgets(2));
    expect(find.text('Companies'), findsOneWidget);
    expect(find.text('Providers'), findsNothing);
    expect(find.byTooltip('Anthropic · 1,250 tokens'), findsOneWidget);
    // Mistral's 100 tokens are under 5% of the 4,850 company tokens, so
    // the Companies pie folds it into "Other" instead of naming it.
    expect(find.byTooltip('Other · 100 tokens'), findsOneWidget);
    expect(find.byTooltip('Mistral · 100 tokens'), findsNothing);
    expect(find.text('Claude Code'), findsOneWidget);
    expect(find.text('OpenRouter'), findsOneWidget);
    expect(find.text('Codex CLI'), findsNothing);
    expect(find.text('Luma'), findsNothing);

    // The page adds its own 24px trailing padding; the buttons must stop at
    // the content edge inside it.
    final pageRight = tester.getRect(find.byType(AiUsageDashboardTab)).right;
    const trailingPadding = 24.0;
    final contentRight = pageRight - trailingPadding;

    final gearRect = tester.getRect(
      find.ancestor(of: gearFinder, matching: find.byType(IconButton)),
    );
    expect(
      gearRect.right,
      moreOrLessEquals(contentRight, epsilon: 0.5),
      reason:
          'the settings button must end at the right content edge ($contentRight), '
          'not ${gearRect.right.toStringAsFixed(1)} — dead space after it means the '
          'top bar Row is splitting flex width with the range tabs again',
    );

    final refreshRect = tester.getRect(
      find.ancestor(
        of: find.byTooltip('Rescan local AI usage logs'),
        matching: find.byType(IconButton),
      ),
    );
    expect(
      refreshRect.right,
      moreOrLessEquals(gearRect.left, epsilon: 0.5),
      reason: 'the rescan button sits immediately left of the settings button',
    );

    await tester.tap(gearFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(pies, findsNWidgets(2));
    expect(find.text('Companies'), findsNWidgets(2));

    await tester.tap(find.text('7d'));
    final timeline = find.text('Usage over time');
    await settleReal(() => timeline.evaluate().isNotEmpty);
    expect(timeline, findsOneWidget);
    expect(find.text('Codex CLI'), findsOneWidget);

    Rect cardRect(Finder chart) => tester.getRect(
      find.ancestor(of: chart, matching: find.byType(LumaCard)),
    );

    final models = cardRect(pies.first);
    final companies = cardRect(pies.last);
    final usage = cardRect(timeline);
    expect(companies.top, models.top);
    expect(usage.top, models.top);
    expect(usage.right, moreOrLessEquals(contentRight, epsilon: 0.5));
    expect(usage.width, moreOrLessEquals(2 * models.width + 16, epsilon: 0.5));

    tester.view.physicalSize = const Size(1100, 800);
    await tester.pumpAndSettle();
    final mediumModels = cardRect(pies.first);
    final mediumCompanies = cardRect(pies.last);
    final mediumUsage = cardRect(timeline);
    expect(mediumCompanies.top, mediumModels.top);
    expect(mediumUsage.top, greaterThan(mediumCompanies.bottom));
    expect(mediumUsage.left, mediumModels.left);
    expect(mediumUsage.right, mediumCompanies.right);

    tester.view.physicalSize = const Size(800, 800);
    await tester.pumpAndSettle();
    final narrowModels = cardRect(pies.first);
    final narrowCompanies = cardRect(pies.last);
    final narrowUsage = cardRect(timeline);
    expect(narrowCompanies.top, greaterThan(narrowModels.bottom));
    expect(narrowUsage.top, greaterThan(narrowCompanies.bottom));
    expect(narrowUsage.width, narrowModels.width);

    await tester.tap(find.text('Codex CLI'));
    await settleReal(
      () => find.byTooltip('Anthropic · 1,250 tokens').evaluate().isEmpty,
    );
    expect(find.byTooltip('Anthropic · 1,250 tokens'), findsNothing);
    await tester.tap(find.text('Today'));
    await settleReal(() => find.text('Codex CLI').evaluate().isEmpty);
    expect(find.text('Codex CLI'), findsNothing);
    expect(find.byTooltip('Anthropic · 1,250 tokens'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    // Closing while a scan is still on the worker would wait forever, and
    // the close itself also only completes with pumps.
    await settleReal(() => !repo.scanning);
    var closed = false;
    unawaited(db.close().then((_) => closed = true));
    await settleReal(() => closed);
    repo.dispose();
  });

  testWidgets('Total tokens summary chip sums input and output tokens only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('luma-summary-chip-'),
    ))!;
    final db = AiUsageDatabase(
      NativeDatabase.createInBackground(File('${dir.path}/usage.sqlite')),
    );
    addTearDown(() => tester.runAsync(() => dir.delete(recursive: true)));
    final repo = AiUsageRepository(
      db,
      claudeScanner: const _CacheHeavyClaudeScanner(),
      codexScanner: const _UnavailableCodexScanner(),
      antigravityScanner: const _UnavailableAntigravityScanner(),
      opencodeScanner: const _UnavailableOpencodeScanner(),
      freebuffScanner: const _UnavailableFreebuffScanner(),
    );
    Future<void> settleReal(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.from(Brightness.dark, null, LumaThemeStyle.standard),
        home: Scaffold(
          body: AiUsageScope(
            repository: repo,
            child: const AiUsageDashboardTab(),
          ),
        ),
      ),
    );

    final totalLabel = find.text('Total tokens: ');
    await settleReal(() => totalLabel.evaluate().isNotEmpty);
    expect(totalLabel, findsOneWidget);

    final totalChip = find.ancestor(
      of: totalLabel,
      matching: find.byType(Tooltip),
    );
    expect(
      find.descendant(of: totalChip, matching: find.text('1.5K')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: totalChip, matching: find.text('51.5K')),
      findsNothing,
    );
    expect(
      find.descendant(of: totalChip, matching: find.text('251.5K')),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    await settleReal(() => !repo.scanning);
    var closed = false;
    unawaited(db.close().then((_) => closed = true));
    await settleReal(() => closed);
    repo.dispose();
  });
}
