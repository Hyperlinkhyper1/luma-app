import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/finance_repository.dart';
import 'package:luma/finance/finance_scope.dart';
import 'package:luma/finance/ui/debts_tab.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:luma/l10n/app_localizations.dart';

const out = r'C:\Users\ayden\AppData\Local\Temp\claude\s\070607718159\scratchpad';
const fonts = r'C:/Users/ayden/flutter/bin/cache/artifacts/material_fonts';

Future<void> load(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File('$fonts/$f').readAsBytesSync())));
  }
  await l.load();
}

void main() {
  for (final (name, filled, size) in [
    ('empty', false, const Size(1600, 820)),
    ('filled', true, const Size(1600, 820)),
    ('phone', true, const Size(390, 900)),
  ]) {
    testWidgets('render $name', (tester) async {
      await tester.runAsync(() async {
        await load('Roboto', ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf', 'roboto-black.ttf']);
        await load('MaterialIcons', ['materialicons-regular.otf']);
      });
      final db = AppDatabase(NativeDatabase.memory());
      final repo = FinanceRepository(db);
      StorageGuardService.instance = StorageGuardService();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (filled) {
        await tester.runAsync(() async {
          final now = DateTime.now();
          final id = await repo.createDebt(DebtsCompanion.insert(name: 'DUO studieschuld', direction: DebtDirection.owe, principalCents: 2500000, interestBps: const Value(256), monthlyPaymentCents: const Value(35000), startDate: DateTime(2022)));
          final d = (await db.select(db.debts).get()).firstWhere((x) => x.id == id);
          await repo.addDebtPayment(debt: d, amountCents: 400000, date: now, bookInLedger: false);
          await repo.createDebt(DebtsCompanion.insert(name: 'Laptop afbetaling', direction: DebtDirection.owe, principalCents: 120000, monthlyPaymentCents: const Value(10000), startDate: DateTime(2025)));
          await repo.createDebt(DebtsCompanion.insert(name: 'Sam', direction: DebtDirection.owed, principalCents: 4500, startDate: now));
          final s = await repo.createDebt(DebtsCompanion.insert(name: 'Concertkaartjes Lisa', direction: DebtDirection.owed, principalCents: 6000, startDate: now));
          final sd = (await db.select(db.debts).get()).firstWhere((x) => x.id == s);
          await repo.addDebtPayment(debt: sd, amountCents: 6000, date: now, bookInLedger: false);
        });
      }
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('nl'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark.copyWith(textTheme: LumaTheme.dark.textTheme.apply(fontFamily: 'Roboto')),
        home: DefaultTextStyle(style: const TextStyle(fontFamily: 'Roboto'), child: Scaffold(body: FinanceScope(repository: repo, child: const DebtsTab()))),
      )));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      }
      await tester.runAsync(() async {
        final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final img = await b.toImage();
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out\debts_$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });
  }
}
