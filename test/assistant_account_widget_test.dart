import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/account/assistant_agents_view.dart';
import 'package:luma/features/chat/account/assistant_data_controls.dart';
import 'package:luma/features/chat/account/assistant_memory_map.dart';
import 'package:luma/features/chat/account/assistant_panels.dart';
import 'package:luma/features/chat/account/assistant_settings_view.dart';
import 'package:luma/features/chat/chat_scope.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/memory/assistant_memory_repository.dart';
import 'package:luma/features/chat/memory/assistant_memory_scope.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_workbench_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_workbench_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

import 'test_vault.dart';

Widget _host(AssistantMemoryRepository memory, Widget child) =>
    AssistantMemoryScope(
      repository: memory,
      child: MaterialApp(
        theme: LumaTheme.dark,
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Scaffold(body: child),
      ),
    );

void main() {
  late Directory directory;
  late AssistantMemoryRepository memory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('luma_assistant_ui_');
    memory = AssistantMemoryRepository(
      vault: testVault(),
      supportDirectoryProvider: () async => directory,
    );
    await memory.ready;
  });

  tearDown(() async {
    memory.dispose();
    // A write the repository started inside the widget test's fake-async
    // zone never finishes and can keep the JSON file open on Windows.
    try {
      await directory.delete(recursive: true);
    } on FileSystemException catch (_) {}
  });

  testWidgets('settings side bar switches between Chat, Memory and User', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(memory, const AssistantSettingsView()));
    expect(find.text('Response language'), findsOneWidget);

    await tester.runAsync(() => tester.tap(find.text('Mono')));
    await tester.pump();
    expect(memory.font, ChatFont.mono);

    await tester.tap(find.text('Memory').first);
    await tester.pump();
    expect(find.text('Nothing remembered yet'), findsOneWidget);

    await tester.runAsync(
      () => memory.rememberFacts(
        section: MemorySection.topics,
        title: 'Hardware',
        description: "The user's PC hardware",
        heading: "Ayden's PC has",
        facts: ['AMD Radeon RX 9060 XT', 'AMD Ryzen 5 7500X3D', '16 GB RAM'],
      ),
    );
    await tester.pump();
    expect(find.text('Topics'), findsOneWidget);
    expect(find.text('Hardware'), findsOneWidget);
    expect(find.text("The user's PC hardware"), findsOneWidget);
    await tester.tap(find.text('Hardware'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "Ayden's PC has\n- AMD Radeon RX 9060 XT\n- AMD Ryzen 5 7500X3D\n- 16 GB RAM",
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('User').first);
    await tester.pump();
    final name = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'Your name or nickname',
    );
    await tester.enterText(name, 'Ayden');
    await tester.pump();
    await tester.runAsync(() => tester.tap(find.text('Save')));
    await tester.pump();
    expect(memory.profile.callMe, 'Ayden');
    expect(memory.promptContext(), contains('Call them: Ayden'));
  });

  testWidgets(
    'settings search opens data controls and restores chats on phone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final db = ChatDatabase(NativeDatabase.memory());
      final repo = ChatRepository(db);
      addTearDown(db.close);
      await tester.runAsync(
        () => repo.createConversation(title: 'Project plan'),
      );
      var opened = false;
      await tester.pumpWidget(
        ChatScope(
          repository: repo,
          child: _host(
            memory,
            AssistantSettingsView(onOpenChat: (_) => opened = true),
          ),
        ),
      );

      final search = find.byKey(const ValueKey('assistant-settings-search'));
      await tester.enterText(search, 'no-such-setting');
      await tester.pumpAndSettle();
      expect(find.text('No matching settings'), findsOneWidget);
      await tester.enterText(search, 'export');
      await tester.pumpAndSettle();
      final dataScroll = find.descendant(
        of: find.byType(AssistantDataControls),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Export chats'),
        150,
        scrollable: dataScroll,
      );
      expect(find.text('Export chats'), findsOneWidget);
      final archiveAll = find.text('Archive all chats');
      await tester.scrollUntilVisible(archiveAll, -150, scrollable: dataScroll);
      await tester.tap(archiveAll);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Archive all active chats?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        await tester.runAsync(() => repo.watchConversations().first),
        hasLength(1),
      );
      await tester.tap(archiveAll);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(archiveAll.last);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(
        await tester.runAsync(() => repo.watchConversations().first),
        isEmpty,
      );
      await tester.scrollUntilVisible(
        find.text('Archived chats'),
        -150,
        scrollable: dataScroll,
      );
      await tester.tap(find.text('Archived chats'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Project plan'));
      await tester.pumpAndSettle();
      expect(opened, isTrue);
      await tester.tap(find.text('Archived chats'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Restore chat'));
      await tester.pumpAndSettle();
      expect(find.text('No archived chats'), findsOneWidget);
      expect(
        await tester.runAsync(() => repo.watchConversations().first),
        hasLength(1),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('advanced view opens the memory as a mind map', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.runAsync(
      () => memory.rememberFacts(
        section: MemorySection.topics,
        title: 'Hardware',
        description: "The user's PC hardware",
        heading: "Ayden's PC has",
        facts: ['AMD Radeon RX 9060 XT', '16 GB RAM'],
      ),
    );
    await tester.pumpWidget(_host(memory, const AssistantSettingsView()));
    await tester.tap(find.text('Memory').first);
    await tester.pump();

    await tester.tap(find.text('Advanced view'));
    await tester.pumpAndSettle();
    expect(find.text('Memory map'), findsOneWidget);
    expect(find.text('1 memory · 2 facts'), findsOneWidget);
    final graph = find.descendant(
      of: find.byType(AssistantMemoryMapView),
      matching: find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.size == Size.infinite,
      ),
    );
    late Offset graphOffset;
    late double graphScale;
    late Offset root;
    expect(
      graph,
      paints
        ..something((method, args) {
          if (method != #translate) return false;
          graphOffset = Offset(args[0] as double, args[1] as double);
          return true;
        })
        ..something((method, args) {
          if (method != #scale) return false;
          graphScale = args[0] as double;
          return true;
        })
        ..something((method, args) {
          if (method != #drawCircle) return false;
          root = args[0] as Offset;
          return true;
        }),
    );
    final rootPosition =
        tester.getTopLeft(graph) + graphOffset + root * graphScale;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    final selectionRing = paints
      ..something(
        (method, args) =>
            method == #drawCircle &&
            (args[2] as Paint).style == PaintingStyle.stroke,
      );
    expect(graph, isNot(selectionRing));
    await mouse.addPointer(location: tester.getTopLeft(graph));
    await mouse.moveTo(rootPosition);
    await tester.pump();
    expect(graph, isNot(selectionRing));
    await mouse.removePointer();

    await tester.tapAt(rootPosition);
    await tester.pump();
    expect(graph, selectionRing);
    await tester.tapAt(rootPosition);
    await tester.pump();
    expect(graph, isNot(selectionRing));

    final legendChip = find.descendant(
      of: find.byType(AssistantMemoryMapView),
      matching: find.text('Hardware'),
    );
    expect(legendChip, findsOneWidget);
    await tester.tap(legendChip);
    await tester.pump();

    await tester.tap(find.byTooltip('Show all labels'));
    await tester.pump();
    await tester.drag(
      find.byType(AssistantMemoryMapView),
      const Offset(120, 40),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Fit to screen'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('account menu opens the agents panel', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        memory,
        Align(
          alignment: Alignment.bottomLeft,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                final box = context.findRenderObject()! as RenderBox;
                showAssistantAccountMenu(
                  context,
                  footerRect: box.localToGlobal(Offset.zero) & box.size,
                  email: 'me@example.com',
                  onOpenPlugin: (_) {},
                );
              },
              child: const Text('Ayden'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Ayden'));
    await tester.pumpAndSettle();
    expect(find.text('Usage'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('me@example.com'), findsOneWidget);

    await tester.tap(find.text('Agents'));
    await tester.pumpAndSettle();
    expect(find.byType(AssistantAgentsView), findsOneWidget);
    expect(find.text('No agents yet'), findsOneWidget);
  });

  testWidgets('agents panel lists the AI Tools and Data agents', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Built inside runAsync so its load runs on the real clock — created in
    // the fake-async zone, `ready` would never complete.
    late final AiWorkbenchRepository workbench;
    await tester.runAsync(() async {
      workbench = AiWorkbenchRepository(
        supportDirectoryProvider: () async => directory,
      );
      await workbench.ready;
      await workbench.saveAgent(
        name: 'Code reviewer',
        description: 'Reviews Flutter changes.',
        instructions: 'Find bugs.',
        outputFormat: '',
        libraryEntryIds: const [],
        preferredModel: 'gpt-5.6-terra',
      );
    });

    await tester.pumpWidget(
      _host(
        memory,
        AiWorkbenchScope(
          repository: workbench,
          child: AssistantAgentsView(onOpenPlugin: (_) {}),
        ),
      ),
    );
    expect(find.text('Code reviewer'), findsOneWidget);
    expect(find.text('Reviews Flutter changes.'), findsOneWidget);
    expect(find.text('Coming soon'), findsOneWidget);
    workbench.dispose();
  });
}
