import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/key_art_view.dart';
import 'package:luma/theme/luma_theme.dart';

/// A picture of eight hard black and white stripes.
Future<File> _stripes(Directory directory) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (var i = 0; i < 8; i++) {
    canvas.drawRect(
      Rect.fromLTWH(i * 80, 0, 80, 360),
      Paint()..color = i.isEven ? Colors.white : Colors.black,
    );
  }
  final image = await recorder.endRecording().toImage(640, 360);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return File('${directory.path}/art.png')
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('luma-backdrop'));
  tearDown(() => directory.deleteSync(recursive: true));

  /// The biggest step in brightness between neighbours along the middle row.
  Future<int> sharpest(WidgetTester tester, {required bool blurred}) async {
    final file = (await tester.runAsync(() => _stripes(directory)))!;
    final key = GlobalKey();
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        home: RepaintBoundary(
          key: key,
          child: KeyArtBackdrop(file: file, seed: 'a', blurred: blurred),
        ),
      ),
    );
    final picture = find.descendant(
      of: find.byType(KeyArtBackdrop),
      matching: find.byType(RawImage),
    );
    for (var i = 0; i < 100 && picture.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(picture, findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    return (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = (await image.toByteData())!;
      image.dispose();
      int red(int x) => data.getUint8((180 * 640 + x) * 4);
      var most = 0;
      for (var x = 1; x < 640; x++) {
        final step = (red(x) - red(x - 1)).abs();
        if (step > most) most = step;
      }
      return most;
    }))!;
  }

  testWidgets('the art behind other pages has no edges left', (tester) async {
    expect(await sharpest(tester, blurred: true), lessThan(4));
  });

  testWidgets('the art on Home stays sharp', (tester) async {
    expect(await sharpest(tester, blurred: false), greaterThan(40));
  });

  testWidgets('art that arrives under a cover is there at once, and the next '
      'one still fades', (tester) async {
    final first = (await tester.runAsync(() => _stripes(directory)))!;
    final second = first.copySync('${directory.path}/other.png');
    var covered = true;
    Widget app(File file) => MaterialApp(
      theme: LumaTheme.dark,
      home: KeyArtBackdrop(file: file, seed: 'a', covered: () => covered),
    );
    final pictures = find.descendant(
      of: find.byType(KeyArtBackdrop),
      matching: find.byType(RawImage),
    );
    Future<void> waitFor(int count) async {
      for (var i = 0; i < 100 && pictures.evaluate().length < count; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(pictures, findsNWidgets(count));
    }

    await tester.pumpWidget(app(first));
    await waitFor(1);
    expect(find.byType(KeyArtPlaceholder), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);

    covered = false;
    await tester.pumpWidget(app(second));
    await waitFor(2);
    await tester.pump(const Duration(milliseconds: 200));
    expect(pictures, findsNWidgets(2), reason: 'the old one is still leaving');
    await tester.pumpAndSettle();
    expect(pictures, findsOneWidget);
  });
}
