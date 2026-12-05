import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/widgets/assistant_drop_zone.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

Widget _app(Widget child) => MaterialApp(
  theme: LumaTheme.dark,
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: Scaffold(body: child),
);

DropEventDetails _at() =>
    DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero);

void main() {
  testWidgets(
    'a hovering drag shows the drop panel and a drop hands over files',
    (tester) async {
      final dropped = <List<File>>[];
      await tester.pumpWidget(
        _app(
          AssistantDropZone(
            enabled: true,
            onFiles: dropped.add,
            child: const Text('chat'),
          ),
        ),
      );
      final target = tester.widget<DropTarget>(find.byType(DropTarget));
      expect(target.enable, isTrue);
      expect(find.text('Drop files to attach'), findsNothing);

      target.onDragEntered!(_at());
      await tester.pump();
      expect(find.text('Drop files to attach'), findsOneWidget);
      expect(find.text('chat'), findsOneWidget);

      target.onDragExited!(_at());
      await tester.pump();
      expect(find.text('Drop files to attach'), findsNothing);

      target.onDragEntered!(_at());
      await tester.pump();
      target.onDragDone!(
        DropDoneDetails(
          files: [
            DropItemFile('C:/music/song.wav'),
            DropItemDirectory('C:/music/album', const []),
            DropItemFile('C:/maps/house.litematic'),
          ],
          localPosition: Offset.zero,
          globalPosition: Offset.zero,
        ),
      );
      await tester.pump();
      expect(find.text('Drop files to attach'), findsNothing);
      expect(dropped.single.map((f) => f.path), [
        'C:/music/song.wav',
        'C:/maps/house.litematic',
      ]);
    },
  );

  testWidgets('a disabled zone shows nothing and turns the target off', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        AssistantDropZone(
          enabled: false,
          onFiles: (_) => fail('nothing should be dropped'),
          child: const Text('chat'),
        ),
      ),
    );
    final target = tester.widget<DropTarget>(find.byType(DropTarget));
    expect(target.enable, isFalse);
    target.onDragEntered!(_at());
    await tester.pump();
    expect(find.text('Drop files to attach'), findsNothing);
  });
}
