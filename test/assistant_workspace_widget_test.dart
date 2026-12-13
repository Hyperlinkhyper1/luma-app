import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/assistant_compose_mode.dart';
import 'package:luma/features/chat/chat_page.dart';
import 'package:luma/features/chat/chat_scope.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/widgets/assistant_artifacts_view.dart';
import 'package:luma/features/chat/widgets/assistant_mode_switch.dart';
import 'package:luma/features/chat/widgets/assistant_projects_view.dart';
import 'package:luma/features/chat/widgets/chat_input_bar.dart';
import 'package:luma/features/chat/widgets/compose_mode_menu.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:luma/theme/theme_style.dart';

class _Sync extends ChangeNotifier implements SyncService {
  @override
  String? get email => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ChatDatabase db;
  late ChatRepository repository;
  late SettingsController settings;
  setUp(() async {
    db = ChatDatabase(NativeDatabase.memory());
    repository = ChatRepository(db);
    settings = await SettingsController.load();
  });
  tearDown(() async {
    settings.dispose();
    await db.close();
  });
  Widget host(Widget body, {ThemeData? theme}) => SettingsScope(
    controller: settings,
    child: ChatScope(
      repository: repository,
      child: MaterialApp(
        theme: theme ?? LumaTheme.dark,
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Scaffold(body: body),
      ),
    ),
  );

  testWidgets('the sidebar switch swaps the chat list for the assistant', (
    tester,
  ) async {
    final sync = _Sync();
    addTearDown(sync.dispose);
    var view = 'chat';
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 264,
          child: StatefulBuilder(
            builder: (context, setState) => AssistantSidebar(
              activeConversationId: null,
              syncService: sync,
              onSelect: (_) {},
              onCollapse: () {},
              onOpenPlugin: (_) {},
              onProjects: () {},
              onOpenProject: (_) {},
              onArtifacts: () {},
              onRoutines: () {},
              selectedView: view,
              onAssistantModeChanged: (mode) => setState(
                () => view = switch (mode) {
                  AssistantMode.chat => 'chat',
                  AssistantMode.assistant => 'assistant',
                  AssistantMode.code => 'code',
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assistant'));
    await tester.pumpAndSettle();
    expect(view, 'assistant');
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Code'));
    await tester.pumpAndSettle();
    expect(view, 'code');
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    expect(view, 'chat');
    expect(find.byType(TextField), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
    'reference sidebar order, navigation and content search at 320px',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late int chat;
      late int project;
      await tester.runAsync(() async {
        project = await repository.createProject('Launch plan');
        chat = await repository.createConversation(
          title: 'Found by contents',
          projectId: project,
        );
        await repository.addMessage(chat, 'user', 'needle');
        await repository.createConversation(title: 'Loose chat');
      });
      var projects = 0;
      var artifacts = 0;
      var routines = 0;
      int? selected;
      int? openedProject;
      final sync = _Sync();
      addTearDown(sync.dispose);
      await tester.pumpWidget(
        host(
          AssistantSidebar(
            activeConversationId: null,
            syncService: sync,
            onSelect: (id) => selected = id,
            onCollapse: () {},
            onOpenPlugin: (_) {},
            onProjects: () => projects++,
            onOpenProject: (id) => openedProject = id,
            onArtifacts: () => artifacts++,
            onRoutines: () => routines++,
            selectedView: 'chat',
            onAssistantModeChanged: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final searchY = tester.getTopLeft(find.byType(TextField)).dy;
      expect(searchY, lessThan(tester.getTopLeft(find.text('New')).dy));
      expect(
        tester.getTopLeft(find.text('New')).dy,
        lessThan(tester.getTopLeft(find.text('Projects').first).dy),
      );
      expect(find.text('Found by contents'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Launch plan')).dy,
        lessThan(tester.getTopLeft(find.text('Loose chat')).dy),
      );
      await tester.tap(find.text('Projects').first);
      await tester.tap(find.text('Artifacts'));
      expect(projects, 1);
      expect(artifacts, 1);
      expect(find.text('Routines'), findsNothing);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Routines'));
      expect(routines, 1);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Launch plan'));
      expect(openedProject, project);
      await tester.enterText(find.byType(TextField), 'needle');
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      });
      await tester.pumpAndSettle();
      expect(find.text('Found by contents'), findsOneWidget);
      await tester.tap(find.text('Found by contents'));
      expect(selected, chat);
      expect(tester.takeException(), isNull);
      await tester.runAsync(db.close);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('chat menu copies a text transcript as Markdown', (tester) async {
    final sync = _Sync();
    addTearDown(sync.dispose);
    await tester.runAsync(() async {
      final id = await repository.createConversation(title: 'Project [plan]');
      await repository.addMessage(id, 'user', 'Write an outline.');
      await repository.addMessage(
        id,
        'assistant',
        '- **First step**',
        metadataJson: '{"internal":"hidden"}',
      );
      await repository.addMessage(id, 'error', 'Provider diagnostic');
    });
    final messenger = tester.binding.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      host(
        AssistantSidebar(
          activeConversationId: null,
          syncService: sync,
          onSelect: (_) {},
          onCollapse: () {},
          onOpenPlugin: (_) {},
          onProjects: () {},
          onOpenProject: (_) {},
          onArtifacts: () {},
          onRoutines: () {},
          selectedView: 'chat',
          onAssistantModeChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Project [plan]'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy chat as Markdown'));
    await tester.pumpAndSettle();
    expect(
      copied,
      '# Project \\[plan\\]\n\n'
      '## You\n\nWrite an outline.\n\n'
      '## Assistant\n\n- **First step**\n\n',
    );
    expect(find.text('Chat copied as Markdown'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('project screen shows only its chats and memory on a phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late int project;
    await tester.runAsync(() async {
      project = await repository.createProject('My project');
      await repository.rememberProjectFact(project, 'A private project fact');
      final chat = await repository.createConversation(
        title: 'Project chat',
        projectId: project,
      );
      await repository.addMessage(chat, 'user', 'Hi');
      final main = await repository.createConversation(title: 'Main chat');
      await repository.addArtifact(
        conversationId: chat,
        name: 'project-report.pdf',
        path: 'missing/project-report.pdf',
        mimeType: 'application/pdf',
      );
      await repository.addArtifact(
        conversationId: main,
        name: 'main-notes.txt',
        path: 'missing/main-notes.txt',
        mimeType: 'text/plain',
      );
    });
    await tester.pumpWidget(
      host(
        AssistantProjectsView(
          repository: repository,
          projectId: project,
          onOpenProject: (_) {},
          onOpenChat: (_) {},
          onNewChat: (_) {},
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    });
    await tester.pumpAndSettle();
    expect(find.text('Project chat'), findsOneWidget);
    expect(find.text('Main chat'), findsNothing);
    expect(find.text('A private project fact'), findsOneWidget);
    expect(find.text('project-report.pdf'), findsNothing);
    await tester.tap(find.text('Artifacts · 1'));
    await tester.pumpAndSettle();
    expect(find.text('project-report.pdf'), findsOneWidget);
    expect(find.text('main-notes.txt'), findsNothing);
    expect(find.text('Project chat'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.runAsync(db.close);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('themed artifact library filters and opens actions at 320px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await repository.addArtifact(
        name: 'report.csv',
        path: '${Directory.systemTemp.path}/missing.csv',
        mimeType: 'text/csv',
        createdAt: DateTime(2026, 11, 3),
      );
      await repository.addArtifact(
        name: 'diagram.svg',
        path: '${Directory.systemTemp.path}/missing.svg',
        mimeType: 'image/svg+xml',
        createdAt: DateTime(2026, 11, 4),
      );
    });
    final theme = LumaTheme.from(Brightness.dark, null, LumaThemeStyle.coffee);
    await tester.pumpWidget(
      host(
        AssistantArtifactsView(repository: repository, onOpenChat: (_) {}),
        theme: theme,
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    });
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.text('Artifacts')).style?.fontFamily,
      theme.textTheme.headlineMedium?.fontFamily,
    );
    expect(find.text('Start with a template'), findsNothing);
    expect(find.text('Create'), findsNothing);
    final accent = theme.extension<LumaPalette>()!.accent;
    expect(tester.widget<Text>(find.text('All')).style?.color, accent);
    expect(find.text('report.csv'), findsOneWidget);
    expect(find.text('diagram.svg'), findsOneWidget);
    await tester.ensureVisible(find.text('Images'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Images'));
    await tester.pumpAndSettle();
    expect(find.text('diagram.svg'), findsOneWidget);
    expect(find.text('report.csv'), findsNothing);
    await tester.ensureVisible(find.text('Spreadsheets'));
    await tester.tap(find.text('Spreadsheets'));
    await tester.pumpAndSettle();
    expect(find.text('diagram.svg'), findsNothing);
    expect(find.text('report.csv'), findsOneWidget);
    await tester.tap(find.byTooltip('Grid view'));
    await tester.pumpAndSettle();
    expect(find.text('report.csv'), findsOneWidget);
    await tester.tap(find.byTooltip('List view'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'diagram');
    await tester.pumpAndSettle();
    expect(find.text('No results'), findsOneWidget);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    expect(find.text('report.csv'), findsOneWidget);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('Save a copy'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.runAsync(db.close);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('artifact library offers Create and templates when allowed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final created = <(String, String?)>[];
    await tester.pumpWidget(
      host(
        AssistantArtifactsView(
          repository: repository,
          onOpenChat: (_) {},
          onCreate: (type, prompt) => created.add((type, prompt)),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    });
    await tester.pumpAndSettle();
    expect(find.text('Start with a template'), findsOneWidget);
    await tester.tap(find.text('Monthly budget'));
    await tester.pumpAndSettle();
    expect(created.single.$1, 'xlsx');
    expect(created.single.$2, contains('budget'));
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Word document'));
    await tester.pumpAndSettle();
    expect(created.last, ('docx', null));
    await tester.tap(find.byTooltip('Hide templates'));
    await tester.pumpAndSettle();
    expect(find.text('Start with a template'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.runAsync(db.close);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'plus menu gates Free and offers Orbit artifact types without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? picked;
      Widget composer(bool paid) => ChatInputBar(
        onSend: (_) {},
        sending: false,
        enabled: true,
        caption: '',
        leading: ComposeModeButton(
          mode: AssistantComposeMode.chat,
          onChanged: (_) {},
          filesAllowed: paid,
          modesAllowed: false,
          onUpload: () {},
          onArtifactTypeChanged: (type) => picked = type,
          availability: () async =>
              const ComposeModeAvailability(research: false, picture: false),
        ),
        modelSelector: const Text('Aurora 1.0'),
      );
      await tester.pumpWidget(host(composer(false)));
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      final locked = tester.widget<SubmenuButton>(
        find.ancestor(
          of: find.text('Artifact generation'),
          matching: find.byType(SubmenuButton),
        ),
      );
      // Pictures are on every plan (header + row); file types stay behind Orbit.
      expect(locked.menuChildren, hasLength(2));
      expect(find.text('Requires Orbit or Nova'), findsOneWidget);
      expect(
        find.text('Pictures only · files need Orbit or Nova'),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(310, 650));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(composer(true)));
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Artifact generation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CSV spreadsheet'));
      await tester.pumpAndSettle();
      expect(picked, 'csv');
      expect(tester.takeException(), isNull);
      await tester.runAsync(db.close);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
