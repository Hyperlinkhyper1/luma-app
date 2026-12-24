import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/chess_analysis/chess_analysis_page.dart';
import 'package:luma/features/plugins/installed/chess_analysis/chess_analysis_repository.dart';
import 'package:luma/features/plugins/installed/chess_analysis/chess_analysis_scope.dart';
import 'package:luma/features/plugins/installed/chess_analysis/chess_analysis_store.dart';
import 'package:luma/features/plugins/installed/chess_analysis/engine/process_uci_transport.dart';
import 'package:luma/features/plugins/installed/chess_analysis/engine/uci_engine.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

final out = Directory(Platform.environment['SHOT']!);
ChessAnalysisRepository repo() => ChessAnalysisRepository(
  store: ChessAnalysisStore(directory: () async => out),
  launchEngine: () async => UciEngine.start(await ProcessUciTransport.start('node', ['assets/chess_analysis/engine/stockfish-19-lite-single.js'])),
);
void main() {
  test('live', () async {
 HttpOverrides.global = null;
    final r = repo();
    final sw = Stopwatch()..start();
    await r.open('https://www.chess.com/game/live/188409266312?username=hikaru');
    print('${r.problem} ${r.isComplete} ${sw.elapsed} w ${r.accuracy(white: true)} b ${r.accuracy(white: false)}');
    print([for (var i = 0; i < r.reviews.length; i++) '${r.game!.sans[i]}:${r.reviews[i].grade.name}'].join(' '));
    await r.open('https://www.chess.com/game/daily/1033338800');
    print('${r.problem} ${r.isComplete} ${sw.elapsed} w ${r.accuracy(white: true)} b ${r.accuracy(white: false)}');
  }, timeout: const Timeout(Duration(minutes: 4)));
  for (final (n, size, dark, at) in [('wide', const Size(1280, 800), true, 60), ('light', const Size(1100, 760), false, 59), ('phone', const Size(390, 1200), true, 35)]) {
    testWidgets(n, (t) async {
      t.view..physicalSize = size..devicePixelRatio = 1;
      final r = repo();
      await t.runAsync(() async {
        final root = Platform.environment['FLUTTER_ROOT']!;
        for (final (f, p) in [('MaterialIcons', 'MaterialIcons-Regular.otf'), ('Shot', 'Roboto-Regular.ttf')]) {
          final b = await File('$root/bin/cache/artifacts/material_fonts/$p').readAsBytes();
          await (FontLoader(f)..addFont(Future.value(ByteData.sublistView(b)))).load();
        }
        await r.loadRecent();
        await r.openRecent(r.recent.firstWhere((e) => e.game.black == 'Hikaru'));
      });
      r.goTo(at);
      final base = dark ? LumaTheme.dark : LumaTheme.light;
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(debugShowCheckedModeBanner: false,
        theme: base.copyWith(textTheme: base.textTheme.apply(fontFamily: 'Shot')),
        localizationsDelegates: L.localizationsDelegates, supportedLocales: L.supportedLocales,
        home: Scaffold(body: DefaultTextStyle.merge(style: const TextStyle(fontFamily: 'Shot'), child: ChessAnalysisScope(repository: r, child: const ChessAnalysisPage()))))));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        final d = await img.toByteData(format: ui.ImageByteFormat.png);
        await File('${out.path}/$n.png').writeAsBytes(d!.buffer.asUint8List());
      });
    });
  }
}
