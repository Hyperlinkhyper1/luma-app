import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/finance_repository.dart';
import 'package:luma/finance/import/bank_selection_dialog.dart';
import 'package:luma/finance/import/dutch_bank_parser.dart';
import 'package:luma/finance/import/import_models.dart';
import 'package:luma/finance/import/import_review_dialog.dart';
import 'package:luma/finance/import/statement_model_api.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/sync/server_access.dart';
import 'package:luma/theme/luma_theme.dart';

import 'support/bank_statements.dart';
import 'package:luma/l10n/app_localizations.dart';

void main() {
  late AppDatabase db;
  late FinanceRepository repo;

  setUp(() {
    StorageGuardService.instance = _ImportTestStorageGuard();
    db = AppDatabase(NativeDatabase.memory());
    repo = FinanceRepository(db);
  });
  tearDown(() async {
    StorageGuardService.instance.dispose();
    await db.close();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
    }
  }

  testWidgets('confirmed import match keeps a recurring payment counted once', (
    tester,
  ) async {
    await tester.runAsync(
      () => repo.createRecurring(
        RecurringRulesCompanion.insert(
          name: 'Salary',
          kind: TxnKind.income,
          amountCents: 200000,
          cadence: Cadence.monthly,
          nextDue: DateTime(2026, 10, 5),
        ),
      ),
    );
    await tester.runAsync(() => repo.applyDue(DateTime(2026, 10, 5)));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: Scaffold(
          body: ImportReviewDialog(
            repo: repo,
            entries: [
              ParsedBankEntry(
                date: DateTime(2026, 10, 6),
                amountCents: 200000,
                isIncome: true,
                description: 'Bank salary',
              ),
            ],
            pots: const [],
            categories: const [],
            merchants: const [],
          ),
        ),
      ),
    );
    await settle(tester);
    expect(find.text('Possible matches'), findsOneWidget);
    await tester.ensureVisible(find.text('Salary'));
    await tester.tap(find.text('Salary'));
    await tester.pump();
    expect(find.text('Match & next'), findsOneWidget);
    await tester.tap(find.text('Match & next'));
    await settle(tester);
    expect(await tester.runAsync(repo.currentMainCents), 200000);
    expect(
      (await tester.runAsync(() => repo.watchTransactions().first))!,
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('statement import books confident entries before pot review', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final travel = (await tester.runAsync(
      () => repo.createPot(name: 'Travel', colorValue: 0, iconCodepoint: 0),
    ))!;
    final groceries = (await tester.runAsync(
      () => repo.createPot(name: 'Groceries', colorValue: 0, iconCodepoint: 0),
    ))!;
    final pots = (await tester.runAsync(repo.allPots))!;
    final date = DateTime(2026, 12, 1);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: Scaffold(
          body: ImportReviewDialog(
            repo: repo,
            automatic: true,
            entries: [
              ParsedBankEntry(
                date: date,
                description: 'ACME reimbursement',
                isIncome: true,
                amountCents: 500,
              ),
              ParsedBankEntry(
                date: date,
                description: 'Travel refund',
                isIncome: true,
                amountCents: 2000,
              ),
              ParsedBankEntry(
                date: date,
                description: 'Example supermarket',
                categorySuggestion: 'Groceries',
                isIncome: false,
                amountCents: 1200,
              ),
            ],
            pots: pots,
            merchants: const [],
            categories: const [],
          ),
        ),
      ),
    );
    expect(
      await tester.runAsync(() => repo.watchTransactions().first),
      isEmpty,
    );
    await tester.tap(find.text('Import transactions'));
    await settle(tester);

    expect(find.text('ACME reimbursement'), findsOneWidget);
    expect(find.text('2 saved · 0 skipped'), findsOneWidget);
    final automatic = (await tester.runAsync(
      () => repo.watchTransactions().first,
    ))!;
    expect(
      {for (final row in automatic) row.note: (row.kind, row.potId)},
      {
        'Travel refund': (TxnKind.income, travel),
        'Example supermarket': (TxnKind.expense, groceries),
      },
    );
    await tester.tap(find.text('To main balance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Travel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add & next'));
    await settle(tester);

    expect(find.text('Import complete'), findsOneWidget);
    expect(find.text('3 saved · 0 skipped'), findsOneWidget);
    final saved = (await tester.runAsync(
      () => repo.watchTransactions().first,
    ))!;
    expect(saved.firstWhere((row) => row.amountCents == 500).potId, travel);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opted-in model assigns 75% and asks about 74%', (tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ServerAccessGate.instance.setApproved(true);
    addTearDown(() => ServerAccessGate.instance.setApproved(false));

    final travel = (await tester.runAsync(
      () => repo.createPot(name: 'Travel', colorValue: 0, iconCodepoint: 0),
    ))!;
    final pots = (await tester.runAsync(repo.allPots))!;
    final entries = [
      ParsedBankEntry(
        date: DateTime(2026, 12, 1),
        description: 'ACME refund',
        isIncome: true,
        amountCents: 500,
        iban: 'NL91ABNA0417164300',
      ),
      ParsedBankEntry(
        date: DateTime(2026, 12, 1),
        description: 'Example purchase',
        isIncome: false,
        amountCents: 2000,
      ),
    ];
    var posts = 0;
    final api = StatementModelApi(
      'https://luma.test',
      'test-session',
      client: MockClient((request) async {
        if (request.method == 'GET') {
          expect(request.body, isEmpty);
          return http.Response('{"enabled":true}', 200);
        }
        posts++;
        expect(request.url.path, '/api/v1/finance/import-model');
        expect(jsonDecode(request.body), {
          'pots': ['Travel'],
          'rows': [
            {'note': 'ACME refund', 'income': true},
            {'note': 'Example purchase', 'income': false},
          ],
        });
        return http.Response(
          jsonEncode({
            'decisions': [
              {'row': 0, 'pot': 0, 'confidence': 75},
              {'row': 1, 'pot': 0, 'confidence': 74},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: Scaffold(
          body: ImportReviewDialog(
            repo: repo,
            automatic: true,
            modelApi: api,
            entries: entries,
            pots: pots,
            merchants: const [],
            categories: const [],
          ),
        ),
      ),
    );
    await settle(tester);
    expect(posts, 0);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      false,
    );
    await tester.tap(find.text('Use the decision model'));
    await tester.pump();
    await tester.tap(find.text('Import transactions'));
    await settle(tester);

    expect(posts, 1);
    expect(find.text('Example purchase'), findsOneWidget);
    final rows = (await tester.runAsync(() => repo.watchTransactions().first))!;
    expect(rows.single.note, 'ACME refund');
    expect(rows.single.potId, travel);
  });

  for (final pots in [
    ['j'],
    <String>[],
  ]) {
    testWidgets('the model books all 100 entries with pots $pots', (
      tester,
    ) async {
      ServerAccessGate.instance.setApproved(true);
      addTearDown(() => ServerAccessGate.instance.setApproved(false));
      for (final name in pots) {
        await tester.runAsync(
          () => repo.createPot(name: name, colorValue: 0, iconCodepoint: 0),
        );
      }
      final api = StatementModelApi(
        'https://luma.test',
        'test-session',
        client: MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response('{"enabled":true}', 200);
          }
          final rows = jsonDecode(request.body)['rows'] as List;
          return http.Response(
            jsonEncode({
              'decisions': [
                for (var i = 0; i < rows.length; i++)
                  {'row': i, 'pot': null, 'confidence': 90},
              ],
              'complete': true,
            }),
            200,
          );
        }),
      );
      addTearDown(api.close);
      final stored = (await tester.runAsync(repo.allPots))!;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: Scaffold(
            body: ImportReviewDialog(
              repo: repo,
              automatic: true,
              modelApi: api,
              entries: [
                for (var i = 0; i < 100; i++)
                  ParsedBankEntry(
                    date: DateTime(2026, 12, 1 + i % 5),
                    description: 'Payment to J de Vries $i',
                    isIncome: i % 10 == 0,
                    amountCents: 250,
                  ),
              ],
              pots: stored,
              merchants: const [],
              categories: const [],
            ),
          ),
        ),
      );
      await settle(tester);
      await tester.tap(find.text('Use the decision model'));
      await tester.pump();
      await tester.tap(find.text('Import transactions'));
      await settle(tester);

      expect(find.text('100 saved · 0 skipped'), findsOneWidget);
      final rows = (await tester.runAsync(
        () => repo.watchTransactions().first,
      ))!;
      expect(rows, hasLength(100));
      expect(rows.every((row) => row.potId == null), isTrue);
      expect(
        (await tester.runAsync(repo.allPots))!,
        hasLength(pots.length),
      );
    });
  }

  testWidgets('local rules still book when the model fails', (tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ServerAccessGate.instance.setApproved(true);
    addTearDown(() => ServerAccessGate.instance.setApproved(false));

    final travel = (await tester.runAsync(
      () => repo.createPot(name: 'Travel', colorValue: 0, iconCodepoint: 0),
    ))!;
    final pots = (await tester.runAsync(repo.allPots))!;
    final entries = [
      ParsedBankEntry(
        date: DateTime(2026, 12, 1),
        description: 'Travel purchase',
        isIncome: false,
        amountCents: 2000,
      ),
      ParsedBankEntry(
        date: DateTime(2026, 12, 1),
        description: 'Example purchase',
        isIncome: false,
        amountCents: 900,
      ),
    ];
    final sent = <Object?>[];
    final api = StatementModelApi(
      'https://luma.test',
      'test-session',
      client: MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response('{"enabled":true}', 200);
        }
        sent.add(jsonDecode(request.body)['rows']);
        return http.Response('{"error":"model_unavailable"}', 503);
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: Scaffold(
          body: ImportReviewDialog(
            repo: repo,
            automatic: true,
            modelApi: api,
            entries: entries,
            pots: pots,
            merchants: const [],
            categories: const [],
          ),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Use the decision model'));
    await tester.pump();
    await tester.tap(find.text('Import transactions'));
    await settle(tester);

    expect(sent, [
      [
        {'note': 'Example purchase', 'income': false},
      ],
    ]);
    expect(find.text('1 saved · 0 skipped'), findsOneWidget);
    expect(
      find.text(
        'The decision model could not finish. Please review the remaining '
        'transactions.',
      ),
      findsOneWidget,
    );
    expect(find.text('Example purchase'), findsOneWidget);
    final rows = (await tester.runAsync(() => repo.watchTransactions().first))!;
    expect(rows.single.note, 'Travel purchase');
    expect(rows.single.potId, travel);
  });

  testWidgets('all seven banks are reachable in the 320px picker', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showImportFlow(
                context,
                repo: repo,
                pots: [],
                categories: [],
                merchants: [],
              ),
              child: const Text('Import'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    for (final bank in supportedBanks) {
      await tester.scrollUntilVisible(
        find.text(bank.name),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(bank.name), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      await tester.runAsync(() => repo.watchTransactions().first),
      isEmpty,
    );
  });

  for (final fixture in bankStatements.entries) {
    testWidgets(
      '${fixture.key} selected file reaches review and saves exact transactions',
      (tester) async {
        final size = fixture.key == 'bunq'
            ? const Size(320, 720)
            : const Size(1000, 800);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final temp = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('luma-bank-ui-'),
        ))!;
        addTearDown(() => temp.delete(recursive: true));
        final bank = supportedBanks.singleWhere((b) => b.id == fixture.key);
        final file = File(
          '${temp.path}/statement.${bank.allowedExtensions.first}',
        );
        await tester.runAsync(() => file.writeAsString(fixture.value));
        const pickerChannel = MethodChannel(
          'miguelruivo.flutter.plugins.filepicker',
        );
        var picks = 0;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          pickerChannel,
          (call) async {
            expect(call.method, 'custom');
            expect(
              (call.arguments as Map)['allowedExtensions'],
              bank.allowedExtensions,
            );
            picks++;
            return [
              {
                'name': file.uri.pathSegments.last,
                'path': file.path,
                'size': fixture.value.length,
              },
            ];
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            pickerChannel,
            null,
          ),
        );
        final entries = DutchBankParser.parseText(fixture.key, fixture.value);
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: L.localizationsDelegates,
            supportedLocales: L.supportedLocales,
            theme: LumaTheme.dark,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showImportFlow(
                    context,
                    repo: repo,
                    pots: [],
                    categories: [],
                    merchants: [],
                  ),
                  child: const Text('Review'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Review'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(bank.name),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text(bank.name));
        await tester.pumpAndSettle();
        await tester.tap(find.text(bank.name));
        await settle(tester);
        expect(picks, 1);
        expect(find.text('Import transactions'), findsOneWidget);
        expect(
          await tester.runAsync(() => repo.watchTransactions().first),
          isEmpty,
        );
        await tester.tap(find.text('Import transactions'));
        await settle(tester);
        expect(find.text('Review entry'), findsOneWidget);
        expect(find.text('Income'), findsOneWidget);
        expect(find.text('Example Employer'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Add & next'));
        await settle(tester);
        expect(find.text('Expense'), findsOneWidget);
        expect(find.text('Café Example'), findsOneWidget);
        await tester.tap(find.text('Add & next'));
        await settle(tester);
        final saved = (await tester.runAsync(
          () => repo.watchTransactions().first,
        ))!;
        expect(saved, hasLength(2));
        for (var i = 0; i < saved.length; i++) {
          expect(saved[i].date, entries[i].date);
          expect(saved[i].note, entries[i].description);
          expect(saved[i].amountCents, entries[i].amountCents);
          expect(
            saved[i].kind,
            entries[i].isIncome ? TxnKind.income : TxnKind.expense,
          );
        }
        expect(saved[0].potId, isNull);
        final pots = (await tester.runAsync(repo.allPots))!;
        expect(pots.single.name, 'Main');
        expect(saved[1].potId, pots.single.id);
        expect(find.text('Review entry'), findsNothing);
        expect(find.text('Import complete'), findsOneWidget);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}

class _ImportTestStorageGuard extends StorageGuardService {
  @override
  void scheduleRefresh() {}
}
