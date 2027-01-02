import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/account/account_page.dart';
import 'package:luma/account/family_page.dart';
import 'package:luma/account/plan_selection_page.dart';
import 'package:luma/app/bottom_nav.dart';
import 'package:luma/app/plugin_tab_bar.dart';
import 'package:luma/app/window_title_bar.dart';
import 'package:luma/family/family_repository.dart';
import 'package:luma/family/family_scope.dart';
import 'package:luma/features/converter/converter_page.dart';
import 'package:luma/features/home/home_page.dart';
import 'package:luma/features/home/home_repository.dart';
import 'package:luma/features/home/home_scope.dart';
import 'package:luma/features/notes/notes_page.dart';
import 'package:luma/features/notes/notes_repository.dart';
import 'package:luma/features/passwords/data/password_database.dart';
import 'package:luma/features/passwords/password_crypto.dart';
import 'package:luma/features/passwords/password_repository.dart';
import 'package:luma/features/passwords/password_scope.dart';
import 'package:luma/features/passwords/passwords_page.dart';
import 'package:luma/features/plugins/data/plugin_database.dart';
import 'package:luma/features/plugins/plugin_catalog_service.dart';
import 'package:luma/features/plugins/plugin_repository.dart';
import 'package:luma/features/plugins/plugin_scope.dart';
import 'package:luma/features/plugins/plugins_page.dart';
import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/finance_page.dart';
import 'package:luma/finance/finance_repository.dart';
import 'package:luma/finance/finance_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/p2p/peer_sync_controller.dart';
import 'package:luma/p2p/peer_sync_scope.dart';
import 'package:luma/pet/pet_repository.dart';
import 'package:luma/pet/pet_scope.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_page.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/storage/storage_guard_scope.dart';
import 'package:luma/sync/sync_api.dart';
import 'package:luma/sync/sync_scope.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';

class VerticalTextHit {
  const VerticalTextHit({
    required this.screen,
    required this.text,
    required this.width,
    required this.maxWidth,
    required this.lines,
    required this.reason,
  });

  final String screen;
  final String text;
  final double width;
  final double maxWidth;
  final List<String> lines;
  final String reason;

  @override
  String toString() =>
      '[$screen] ($reason) width=${width.toStringAsFixed(1)} (max=${maxWidth.toStringAsFixed(1)}) '
      'lines=${lines.length} "${text.replaceAll('\n', r'\n')}" => $lines';
}

final _wordChar = RegExp(r'[A-Za-z0-9\u00C0-\u024F]');

Future<void> loadRealRoboto() async {
  final loader = FontLoader('Roboto');
  const base = r'C:\Users\ayden\flutter\bin\cache\artifacts\material_fonts';
  for (final name in [
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
    'roboto-black.ttf',
  ]) {
    final f = File('$base\\$name');
    if (f.existsSync()) {
      final bytes = await f.readAsBytes();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
  }
  await loader.load();
}

/// Walks all visible [RenderParagraph]s in the render tree (skipping offstage
/// and inactive [RenderIndexedStack] children) and detects text crushed into
/// narrow/vertical letter-by-letter wrapping.
List<VerticalTextHit> inspectVerticalText(WidgetTester tester, String screen) {
  final hits = <VerticalTextHit>[];
  final root = tester.binding.rootElement?.renderObject;
  if (root == null) return hits;

  void visit(RenderObject node) {
    if (node is RenderOffstage && node.offstage) return;
    if (node is RenderOpacity && node.opacity == 0) return;
    if (node is RenderSliverOpacity && node.opacity == 0) return;
    if (node is RenderIndexedStack) {
      final idx = node.index;
      if (idx == null) return;
      var cur = node.firstChild;
      var i = 0;
      while (cur != null) {
        if (i == idx) {
          visit(cur);
          break;
        }
        cur = node.childAfter(cur);
        i++;
      }
      return;
    }
    if (node is RenderParagraph) {
      _checkParagraph(node, screen, hits);
    }
    node.visitChildren(visit);
  }

  visit(root);
  return hits;
}

void _checkParagraph(
  RenderParagraph rp,
  String screen,
  List<VerticalTextHit> hits,
) {
  if (!rp.hasSize || rp.size.width <= 0 || rp.size.height <= 0) return;
  final plain = rp.text.toPlainText();
  final trimmed = plain.trim();
  if (trimmed.length < 4) return;

  final tp = TextPainter(
    text: rp.text,
    textAlign: rp.textAlign,
    textDirection: rp.textDirection,
    textScaler: rp.textScaler,
    maxLines: rp.maxLines,
    ellipsis: rp.overflow == TextOverflow.ellipsis ? '\u2026' : null,
    locale: rp.locale,
    strutStyle: rp.strutStyle,
    textWidthBasis: rp.textWidthBasis,
    textHeightBehavior: rp.textHeightBehavior,
  )..layout(minWidth: rp.constraints.minWidth, maxWidth: rp.constraints.maxWidth);

  final List<LineMetrics> metrics = tp.computeLineMetrics();
  if (metrics.length < 2) {
    tp.dispose();
    return;
  }

  final visualLines = <String>[];
  var offset = 0;
  var guard = 0;
  while (offset < plain.length && guard < 200) {
    guard++;
    final range = tp.getLineBoundary(TextPosition(offset: offset));
    if (range.end <= offset) {
      offset++;
      continue;
    }
    visualLines.add(plain.substring(range.start, range.end));
    offset = range.end;
  }
  tp.dispose();

  if (visualLines.length < 2) return;

  final explicitLines = plain.split('\n').length;
  if (visualLines.length <= explicitLines) return;

  var midWordBreak = false;
  for (var i = 0; i < visualLines.length - 1; i++) {
    final a = visualLines[i].replaceAll('\r', '');
    final b = visualLines[i + 1].replaceAll('\r', '');
    if (a.isEmpty || b.isEmpty || a.endsWith('\n')) continue;
    final last = a[a.length - 1];
    final first = b[0];
    if (_wordChar.hasMatch(last) && _wordChar.hasMatch(first)) {
      var wStart = a.length - 1;
      while (wStart > 0 && !RegExp(r'\s').hasMatch(a[wStart - 1])) {
        wStart--;
      }
      var wEnd = 0;
      while (wEnd < b.length && !RegExp(r'\s').hasMatch(b[wEnd])) {
        wEnd++;
      }
      final token = a.substring(wStart) + b.substring(0, wEnd);
      final looksLikeUrlOrEmail = token.contains('@') ||
          token.contains('://') ||
          token.contains('/') ||
          token.length > 24;
      if (!looksLikeUrlOrEmail) {
        midWordBreak = true;
        break;
      }
    }
  }

  final nonEmptyLines =
      visualLines.map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final totalChars = nonEmptyLines.fold<int>(0, (s, l) => s + l.length);
  final avgChars = nonEmptyLines.isEmpty ? 99.0 : totalChars / nonEmptyLines.length;
  final ultraNarrow =
      nonEmptyLines.length >= 3 && (avgChars <= 5.0 || rp.size.width < 55);

  if (midWordBreak || ultraNarrow) {
    hits.add(VerticalTextHit(
      screen: screen,
      text: trimmed,
      width: rp.size.width,
      maxWidth: rp.constraints.maxWidth,
      lines: nonEmptyLines.take(12).toList(),
      reason: [
        if (midWordBreak) 'mid-word-break',
        if (ultraNarrow) 'narrow(${avgChars.toStringAsFixed(1)}ch/ln)',
      ].join('+'),
    ));
  }
}

class _FakeSync extends SyncService {
  _FakeSync() : super(collections: const []);

  @override
  bool get signedIn => true;
  @override
  bool get serverReady => true;
  @override
  bool get requiresReauth => false;
  @override
  bool get waitingForReapproval => false;
  @override
  String? get email => 'user@example.com';
  @override
  String get authToken => 'test-token';
  @override
  RemoteAccount get account => const RemoteAccount(
        email: 'user@example.com',
        usedBytes: 4 * 1024 * 1024,
        quotaBytes: 30 * 1024 * 1024,
        collections: {},
        linkedProviders: ['google', 'github'],
      );
}

class _NoScheduleStorageGuard extends StorageGuardService {
  @override
  void scheduleRefresh() {}
}

class _FakeCatalogService extends PluginCatalogService {
  @override
  Future<List<PluginCatalogEntry>> fetchCatalog() async => [
        const PluginCatalogEntry(
          id: 'errand-manager',
          name: 'Errand Manager',
          description: 'Keep track of daily tasks, recurring chores, and custom categories.',
          icon: 'checklist',
          category: 'productivity',
          version: '1.2.0',
          tags: ['productivity', 'everyday'],
        ),
        const PluginCatalogEntry(
          id: 'cloud-files',
          name: 'Cloud Files',
          description: 'Store and share encrypted files across all of your synced devices.',
          icon: 'cloud',
          category: 'cloud',
          version: '2.0.0',
          tags: ['cloud', 'storage'],
          requiresAccount: true,
        ),
      ];
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    StorageGuardService.instance = _NoScheduleStorageGuard();
    tempDir = Directory.systemTemp.createTempSync('luma_phone_audit');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tempDir.path,
    );
    await loadRealRoboto();
  });

  tearDownAll(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<void> settle(WidgetTester tester, [int steps = 10]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
  }

  for (final locale in const [Locale('en'), Locale('nl')]) {
    testWidgets('real-Roboto audit core pages at 360px (${locale.languageCode})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final allHits = <VerticalTextHit>[];
      final overflows = <String>[];
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        final msg = details.exceptionAsString();
        if (msg.contains('overflowed')) {
          overflows.add(msg.split('\n').first);
        } else {
          origOnError?.call(details);
        }
      };

      final settings = (await tester.runAsync(SettingsController.load))!;
      settings.setAdminPlan('nova');
      addTearDown(settings.dispose);

      final financeDb = AppDatabase(NativeDatabase.memory());
      final financeRepo = FinanceRepository(financeDb);
      addTearDown(financeDb.close);

      final pwDb = PasswordDatabase(NativeDatabase.memory());
      final pwCrypto = PasswordCrypto.forTesting(Uint8List(32));
      final pwRepo = PasswordRepository(pwDb, pwCrypto);
      addTearDown(pwDb.close);

      final pluginDb = PluginDatabase(NativeDatabase.memory());
      final pluginRepo = PluginRepository(pluginDb, _FakeCatalogService());
      addTearDown(pluginDb.close);

      final sync = _FakeSync();
      addTearDown(sync.dispose);
      final peerSync = PeerSyncController(sync: sync);
      final family = FamilyRepository(sync);
      addTearDown(family.dispose);
      final pet = PetRepository();
      final homeRepo = HomeRepository();
      final storageGuard = _NoScheduleStorageGuard();

      await tester.runAsync(() async {
        final now = DateTime.now();
        final cats = await financeRepo.allCategories();
        await financeRepo.setCategoryBudgets({cats[0].id: 20000});
        final potId = await financeRepo.createPot(
          name: 'Vacation Fund',
          colorValue: 0xFF2196F3,
          iconCodepoint: 0xe0b0,
        );
        await financeRepo.setPotGoal(
          potId,
          goalCents: 150000,
          goalDate: DateTime(now.year + 1, now.month, 1),
        );
        await financeRepo.allocateToPot(potId, 40000);
        await financeRepo.addTransaction(
          kind: TxnKind.income,
          amountCents: 300000,
          date: now,
        );
        await financeRepo.addTransaction(
          kind: TxnKind.expense,
          amountCents: 18000,
          date: now,
          categoryId: cats[0].id,
          note: 'Supermarket groceries',
        );
        await financeRepo.createRecurring(
          RecurringRulesCompanion.insert(
            name: 'Monthly apartment rent',
            kind: TxnKind.expense,
            amountCents: 120000,
            cadence: Cadence.monthly,
            nextDue: now.add(const Duration(days: 5)),
          ),
        );
        await financeRepo.createDebt(
          DebtsCompanion.insert(
            name: 'Student loan with a longer title',
            direction: DebtDirection.owe,
            principalCents: 2500000,
            interestBps: const Value(256),
            monthlyPaymentCents: const Value(25000),
            startDate: DateTime(2022),
          ),
        );
        await financeRepo.upsertHolding(
          HoldingsCompanion.insert(
            ticker: 'AAPL',
            name: 'Apple Inc.',
            shares: 3,
            avgCostCents: 15000,
            lastPriceCents: const Value(22000),
            lastPriceAt: Value(now),
          ),
        );
        await pwRepo.add(
          const PasswordDraft(
            service: 'Example Banking Portal',
            email: 'user@example.com',
            username: 'username123',
            password: 'password123',
          ),
        );
        await NotesRepository.instance.importData([
          Note(
            id: 'n1',
            title: 'Weekly grocery shopping list',
            content: '[ ] Apples\n[x] Coffee beans\nBread and butter',
            updatedAt: DateTime(2026, 5, 1),
          ).toJson(),
        ]);
      });

      final baseTheme = LumaTheme.dark;
      final robotoTheme = baseTheme.copyWith(
        textTheme: baseTheme.textTheme.apply(fontFamily: 'Roboto'),
      );

      Widget wrap(Widget child) => SettingsScope(
            controller: settings,
            child: SyncScope(
              service: sync,
              child: PeerSyncScope(
                controller: peerSync,
                child: FamilyScope(
                  repository: family,
                  child: StorageGuardScope(
                    service: storageGuard,
                    child: PetScope(
                      repository: pet,
                      child: HomeScope(
                        repository: homeRepo,
                        child: FinanceScope(
                          repository: financeRepo,
                          child: PasswordScope(
                            repository: pwRepo,
                            child: PluginScope(
                              repository: pluginRepo,
                              child: MaterialApp(
                                locale: locale,
                                localizationsDelegates: [
                                  ...L.localizationsDelegates,
                                  FlutterQuillLocalizations.delegate,
                                ],
                                supportedLocales: L.supportedLocales,
                                theme: robotoTheme,
                                home: Scaffold(
                                  body: child,
                                  bottomNavigationBar: BottomNav(
                                    selectedIndex: 0,
                                    onSelect: (_) {},
                                    onSelectPlugin: (_) {},
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

      // 1. Shell chrome + HomePage
      await tester.pumpWidget(wrap(Column(
        children: [
          WindowTitleBar(
            title: 'Password Manager',
            showWindowControls: false,
            tabs: PluginTabBar(
              tabs: const [
                ShellTabItem(id: '1', title: 'Home', icon: Icons.home),
                ShellTabItem(id: '2', title: 'Finance', icon: Icons.wallet),
              ],
              activeTabId: '1',
              onSelect: (_) {},
              onClose: (_) {},
              onAdd: () {},
            ),
          ),
          Expanded(child: HomePage(onNavigate: (_) {})),
        ],
      )));
      await settle(tester);
      allHits.addAll(inspectVerticalText(tester, 'HomePage'));

      // 2. ConverterPage
      await tester.pumpWidget(wrap(const ConverterPage()));
      await settle(tester, 4);
      allHits.addAll(inspectVerticalText(tester, 'ConverterPage'));

      // 3. FinancePage (all 7 tabs)
      await tester.pumpWidget(wrap(const FinancePage()));
      await settle(tester);
      final t = lookupL(locale);
      final financeTabs = [
        t.commonOverview,
        t.financeTabTransactions,
        t.financeTabPots,
        t.financeTabRecurring,
        t.financeTabDebts,
        t.financeTabStocks,
        t.financeTabReports,
      ];
      for (final tab in financeTabs) {
        final f = find.text(tab).first;
        await tester.ensureVisible(f);
        await tester.tap(f);
        await settle(tester, 6);
        allHits.addAll(inspectVerticalText(tester, 'Finance:$tab'));
      }

      // 4. PasswordsPage (vault + breach)
      await tester.pumpWidget(wrap(const PasswordsPage()));
      await settle(tester);
      allHits.addAll(inspectVerticalText(tester, 'Passwords:Vault'));
      await tester.tap(find.text(t.breachTab).first);
      await settle(tester);
      allHits.addAll(inspectVerticalText(tester, 'Passwords:Breach'));

      // 5. NotesPage
      await tester.pumpWidget(wrap(const NotesPage()));
      await settle(tester, 6);
      allHits.addAll(inspectVerticalText(tester, 'NotesPage'));

      // 6. PluginsPage
      await tester.pumpWidget(wrap(PluginsPage(
        onOpenPlugin: (_) {},
        catalogService: _FakeCatalogService(),
      )));
      await settle(tester, 6);
      allHits.addAll(inspectVerticalText(tester, 'PluginsPage'));

      // 7. SettingsPage (all categories)
      await tester.pumpWidget(wrap(const SettingsPage()));
      await settle(tester, 6);
      allHits.addAll(inspectVerticalText(tester, 'Settings:appearance'));
      for (final label in [
        t.settingsGeneral,
        t.settingsAiAssistant,
        t.settingsUsage,
        t.petSettingsTitle,
        t.settingsAbout,
      ]) {
        await tester.tap(find.byKey(const ValueKey('settings-category-picker')));
        await settle(tester, 4);
        await tester.tap(find.text(label).last);
        await settle(tester, 6);
        allHits.addAll(inspectVerticalText(tester, 'Settings:$label'));
      }

      // 8. AccountPage (all 6 sections)
      await tester.pumpWidget(wrap(AccountPage(onOpenFamily: () {})));
      await settle(tester, 6);
      for (final label in [
        t.accountTabProfile,
        t.accountNavSync,
        t.accountStorageTitle,
        t.accountPlanTitle,
        t.familyTitle,
        t.accountTabStats,
      ]) {
        final tab = find.text(label).first;
        await tester.ensureVisible(tab);
        await tester.tap(tab);
        await settle(tester, 6);
        allHits.addAll(inspectVerticalText(tester, 'Account:$label'));
      }

      // 9. FamilyPage & PlanSelectionPage
      await tester.pumpWidget(wrap(FamilyPage(onBack: () {})));
      await settle(tester, 4);
      allHits.addAll(inspectVerticalText(tester, 'FamilyPage'));

      await tester.pumpWidget(wrap(const PlanSelectionPage()));
      await settle(tester, 4);
      allHits.addAll(inspectVerticalText(tester, 'PlanSelectionPage'));

      // ignore: avoid_print
      print('\n=== REAL-ROBOTO VERTICAL TEXT AUDIT (${locale.languageCode}, 360x800): ${allHits.length} hits, ${overflows.length} overflows ===');
      for (final h in allHits) {
        // ignore: avoid_print
        print('  $h');
      }
      for (final o in overflows.toSet()) {
        // ignore: avoid_print
        print('  OVERFLOW: $o');
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      FlutterError.onError = origOnError;
      expect(allHits, isEmpty);
      expect(overflows, isEmpty);
    });
  }
}
