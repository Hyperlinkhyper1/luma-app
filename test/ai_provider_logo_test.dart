import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/providers/ai_providers.dart';
import 'package:luma/features/chat/widgets/ai_provider_logo.dart';
import 'package:luma/theme/luma_theme.dart';

/// Saves a picture in the folder AI_LOGO_PICTURES names, when it is set.
void main() {
  testWidgets('every AI provider has a logo that draws', (tester) async {
    final key = GlobalKey();
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: ColoredBox(
                color: const Color(0xFF16131C),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final p in kAiProviders)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: AiProviderLogo(provider: p, size: 64),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      for (final image in tester.widgetList<Image>(find.byType(Image))) {
        await precacheImage(image.image, key.currentContext!);
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await tester.pump();
    });
    expect(tester.takeException(), isNull);
    final folder = Platform.environment['AI_LOGO_PICTURES'];
    if (folder == null) return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/logos.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
