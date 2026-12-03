import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/office/assistant_workbench.dart';
import 'package:luma/features/chat/widgets/assistant_file_panel.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

/// A 1x1 PNG, so the panel has a real picture to decode.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ChatDatabase db;
  late ChatRepository repo;
  late Directory directory;
  late AssistantWorkbench workbench;

  setUp(() async {
    db = ChatDatabase(NativeDatabase.memory());
    repo = ChatRepository(db);
    directory = await Directory.systemTemp.createTemp('luma_picture_');
    workbench = AssistantWorkbench(repo, directory: () async => directory);
  });

  tearDown(() async {
    workbench.dispose();
    await db.close();
    await directory.delete(recursive: true);
  });

  /// Stores a picture reply in [chat] the way picture mode does.
  Future<String> drawn(int chat, String name) async {
    final file = File('${directory.path}${Platform.pathSeparator}$name.png');
    await file.writeAsBytes(_png);
    await repo.addArtifact(
      conversationId: chat,
      name: '$name.png',
      path: file.path,
      mimeType: 'image/png',
    );
    await repo.addMessage(chat, 'user', 'draw $name');
    await repo.addMessage(
      chat,
      'assistant',
      '',
      metadataJson: jsonEncode({'imagePath': file.path}),
    );
    return file.path;
  }

  group('workbench', () {
    test(
      'a picture turn opens the panel on the chat versions and adds the new one',
      () async {
        final chat = await repo.createConversation();
        final first = await drawn(chat, 'fox');
        final job = await workbench.startPicture(
          conversationId: chat,
          prompt: 'give it a hat',
          editing: true,
        );
        expect(workbench.hasFile, isTrue);
        expect(workbench.file, isNull);
        final studio = workbench.picture!;
        expect(studio.versions, [first]);
        expect(studio.drawing?.prompt, 'give it a hat');

        final second = await drawn(chat, 'fox_hat');
        workbench.finishPicture(job, second);
        expect(studio.drawing, isNull);
        expect(studio.versions, [first, second]);
        expect(studio.selectedPath, second);
        expect(studio.justDrawn, second);
        expect(studio.beforeOf(1), isA<FileImage>());
        expect(studio.beforeOf(0), isNull);

        workbench.selectPictureVersion(0);
        expect(studio.selectedPath, first);
        expect(studio.justDrawn, isNull);
      },
    );

    test('an uploaded picture is what the edit is compared with', () async {
      final chat = await repo.createConversation();
      final upload = Uint8List.fromList(_png);
      final job = await workbench.startPicture(
        conversationId: chat,
        prompt: 'make it blue',
        editing: true,
        reference: upload,
      );
      final path = await drawn(chat, 'blue');
      workbench.finishPicture(job, path);
      expect(workbench.picture!.beforeOf(0), isA<MemoryImage>());
    });

    test('a failed picture keeps the panel open with the reason', () async {
      final chat = await repo.createConversation();
      final job = await workbench.startPicture(
        conversationId: chat,
        prompt: 'a castle',
        editing: false,
      );
      workbench.failPicture(job, 'Weekly limit reached');
      expect(workbench.picture!.drawing, isNull);
      expect(workbench.picture!.error, 'Weekly limit reached');
    });

    test(
      'closing the panel mid-drawing keeps it closed when the picture lands',
      () async {
        final chat = await repo.createConversation();
        final job = await workbench.startPicture(
          conversationId: chat,
          prompt: 'a castle',
          editing: false,
        );
        workbench.close();
        workbench.finishPicture(job, await drawn(chat, 'castle'));
        expect(workbench.hasFile, isFalse);
      },
    );

    test('opening a drawn picture shows it among its versions', () async {
      final chat = await repo.createConversation();
      final first = await drawn(chat, 'one');
      final second = await drawn(chat, 'two');
      await workbench.openPath(first);
      expect(workbench.picture?.versions, [first, second]);
      expect(workbench.picture?.selectedPath, first);

      await workbench.execute(chat, AssistantWorkbench.createTool, {
        'type': 'docx',
        'name': 'report',
      });
      expect(workbench.picture, isNull);
      expect(workbench.file?.name, 'report.docx');
    });
  });

  group('panel', () {
    Future<void> pumpPanel(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: Scaffold(
            body: AssistantFilePanel(workbench: workbench, onClose: () {}),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets(
      'shows the picture being edited, then the new version with a compare',
      (tester) async {
        late int job;
        late String second;
        await tester.runAsync(() async {
          final chat = await repo.createConversation();
          await drawn(chat, 'fox');
          job = await workbench.startPicture(
            conversationId: chat,
            prompt: 'give it a hat',
            editing: true,
            pro: true,
          );
          second = await drawn(chat, 'fox_hat');
        });
        await pumpPanel(tester);
        expect(find.text('Picture'), findsOneWidget);
        expect(find.text('give it a hat'), findsOneWidget);
        expect(
          find.textContaining('Editing with Luma Picture Pro'),
          findsOneWidget,
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        workbench.finishPicture(job, second);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1500));
        expect(find.text('give it a hat'), findsNothing);
        expect(find.text('Version 2 of 2'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        await tester.tap(find.byTooltip('Compare with before'));
        await tester.pump();
        expect(find.text('Before'), findsOneWidget);
        expect(find.text('After'), findsOneWidget);

        await tester.tap(find.text('1'));
        await tester.pump();
        expect(find.text('Version 1 of 2'), findsOneWidget);
        expect(find.byTooltip('Compare with before'), findsNothing);
      },
    );

    testWidgets('a first picture develops on a blank canvas', (tester) async {
      await tester.runAsync(() async {
        final chat = await repo.createConversation();
        await workbench.startPicture(
          conversationId: chat,
          prompt: 'a lighthouse at dusk',
          editing: false,
        );
      });
      await pumpPanel(tester);
      expect(find.textContaining('Drawing with Luma Picture'), findsOneWidget);
      expect(find.text('a lighthouse at dusk'), findsOneWidget);
      workbench.close();
      await tester.pump();
    });
  });
}
