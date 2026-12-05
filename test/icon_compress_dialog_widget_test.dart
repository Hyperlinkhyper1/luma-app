import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:luma/app/png_icon.dart';
import 'package:luma/features/converter/tools/icon_compress_dialog.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

Uint8List _noisyPng(int width, int height) {
  final rnd = Random(3);
  final image = img.Image(width: width, height: height, numChannels: 4);
  for (final px in image) {
    px
      ..r = rnd.nextInt(256)
      ..g = rnd.nextInt(256)
      ..b = rnd.nextInt(256)
      ..a = 255;
  }
  return img.encodePng(image, level: 1);
}

void main() {
  testWidgets('a too-big picture is shrunk and handed back on Use', (
    tester,
  ) async {
    final source = _noisyPng(900, 700);
    expect(source.length, greaterThan(kMaxIconPngBytes));

    Uint8List? picked;
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showIconCompressDialog(
                  context,
                  source: source,
                  maxBytes: kMaxIconPngBytes,
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();
    expect(find.text('Shrink this picture'), findsOneWidget);
    expect(find.text('Finding settings that fit…'), findsOneWidget);

    final use = find.widgetWithText(ElevatedButton, 'Use this picture');
    bool enabled() => tester.widget<ElevatedButton>(use).onPressed != null;
    expect(enabled(), isFalse);

    await tester.runAsync(() async {
      for (var i = 0; i < 200 && !enabled(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    expect(enabled(), isTrue);
    expect(find.text('Crop to a square'), findsOneWidget);

    await tester.tap(use);
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(picked, isNotNull);
    expect(checkPngIcon(picked!), isNull);
  });
}
