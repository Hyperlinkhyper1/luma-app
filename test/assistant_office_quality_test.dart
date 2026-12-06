import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/ai_key_store.dart';
import 'package:luma/features/chat/ai_tools.dart';
import 'package:luma/features/chat/assistant_effort.dart';
import 'package:luma/features/chat/chat_controller.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/office/assistant_workbench.dart';
import 'package:luma/features/chat/office/office_document.dart';
import 'package:luma/features/chat/office/office_quality.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/features/chat/providers/openai_compatible_client.dart';
import 'package:luma/settings/settings_controller.dart';

class _Keys implements AiKeyStore {
  @override
  Future<String?> readKey(String providerId) async => 'test';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tools implements AiToolRegistry {
  @override
  List<AiToolDefinition> get schemas => const [];
  @override
  List<AiToolDefinition> get localAssistantSchemas => schemas;
  @override
  Future<Map<String, dynamic>> execute(
    String name,
    Map<String, dynamic> input,
  ) async => {'status': 'ok'};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Creates the file and stops, the way weaker models often do. Fills it
/// only when [fillsWhenNudged] and the last turn names the empty file.
class _LazyClient extends AiClient {
  _LazyClient({required this.fillsWhenNudged});
  final bool fillsWhenNudged;
  final histories = <List<AiTurn>>[];
  int? fileId;

  @override
  Future<AiChatResult> chat({
    required String apiKey,
    required List<AiTurn> history,
    required String systemPrompt,
    required List<AiToolDefinition> tools,
    required AiToolExecutor executeTool,
    required AiToolMetadata metadataFor,
    AiTextProgress? onText,
    AiTextProgress? onCommentary,
  }) async {
    histories.add(history);
    if (fileId == null) {
      final created = await executeTool(AssistantWorkbench.createTool, {
        'type': 'pptx',
        'name': 'deck',
      });
      fileId = created['file_id'] as int;
      return const AiChatResult(text: 'Your deck is ready!');
    }
    if (fillsWhenNudged && history.last.text.contains('still empty')) {
      await executeTool(AssistantWorkbench.editTool, {
        'file_id': fileId,
        'action': 'append',
        'content': '# Plan\n## 2027\n---\n# Goals\n- Grow',
      });
      return const AiChatResult(text: 'The deck has two slides.');
    }
    return const AiChatResult(text: 'Done.');
  }
}

/// Writes a poem on the first turn, then on every later turn edits block 1
/// straight from the contents the system prompt carries, without reading.
class _FollowUpClient extends AiClient {
  final prompts = <String>[];
  int? fileId;

  @override
  Future<AiChatResult> chat({
    required String apiKey,
    required List<AiTurn> history,
    required String systemPrompt,
    required List<AiToolDefinition> tools,
    required AiToolExecutor executeTool,
    required AiToolMetadata metadataFor,
    AiTextProgress? onText,
    AiTextProgress? onCommentary,
  }) async {
    prompts.add(systemPrompt);
    if (fileId == null) {
      final created = await executeTool(AssistantWorkbench.createTool, {
        'type': 'docx',
        'name': 'poem',
      });
      fileId = created['file_id'] as int;
      await executeTool(AssistantWorkbench.editTool, {
        'file_id': fileId,
        'action': 'append',
        'content': '# Poem\n\nOne line. Two lines.',
      });
      return const AiChatResult(text: 'Written.');
    }
    await executeTool(AssistantWorkbench.editTool, {
      'file_id': fileId,
      'action': 'replace',
      'index': 1,
      'content': 'One line.\n\nTwo lines.',
    });
    return const AiChatResult(text: 'Each sentence has its own line now.');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('content normalization', () {
    test('strips an outer code fence', () {
      expect(
        normalizeOfficeContent('```markdown\n# Title\n\nText\n```'),
        '# Title\n\nText',
      );
      expect(normalizeOfficeContent('```\n- a\n- b\n```'), '- a\n- b');
    });

    test('turns literal \\n into line breaks only when there are none', () {
      expect(normalizeOfficeContent(r'# A\n\nBody'), '# A\n\nBody');
      expect(
        normalizeOfficeContent('Use "\\n" in code\nnext'),
        'Use "\\n" in code\nnext',
      );
    });
  });

  group('slide parsing', () {
    test('a second title without --- starts a new slide', () {
      final slides = parseSlideMarkdown('# One\n- a\n# Two\n- b\n- c');
      expect(slides.map((s) => s.title), ['One', 'Two']);
      expect(slides[1].bullets.length, 2);
    });

    test('deeper headings become bold bullets', () {
      final slide = parseSlideMarkdown('# T\n### Why it matters\n- x').single;
      expect(slide.bullets.first.text, '**Why it matters**');
    });

    test('a transition after a body starts the next slide', () {
      final slides = parseSlideMarkdown(
        '# A\n- x\n<!-- transition: fade 1s -->\n# B\n- y',
      );
      expect(slides.length, 2);
      expect(slides[0].transition, isNull);
      expect(slides[1].transition?.type, 'fade');
    });
  });

  group('quality warnings', () {
    test('flags ragged tables and heading jumps in Word', () {
      final doc = OfficeDocument(OfficeKind.docx);
      final focus = doc.edit(
        action: 'append',
        content: '# Report\n### Detail\n| A | B |\n|---|---|\n| 1 |',
      );
      final warnings = officeQualityWarnings(doc, focus);
      expect(warnings, contains(contains('different numbers of columns')));
      expect(warnings, contains(contains('jumps from a level-1')));
    });

    test('flags overcrowded slides', () {
      final doc = OfficeDocument(OfficeKind.pptx);
      final focus = doc.edit(
        action: 'append',
        content: '# Busy\n${List.generate(9, (i) => '- point $i').join('\n')}',
      );
      expect(
        officeQualityWarnings(doc, focus),
        contains(contains('9 bullets')),
      );
    });

    test('flags wrapping and literal markup on the affected slides', () {
      final doc = OfficeDocument(OfficeKind.pptx);
      final longSubtitle = List.filled(14, 'supporting').join(' ');
      final line = List.filled(18, 'details').join(' ');
      final focus = doc.edit(
        action: 'append',
        content:
            '# Project status\n## $longSubtitle\n'
            '${List.filled(6, '- $line').join('\n')}\n---\n'
            '# Chart\n- ![A chart](chart.png)',
      );
      expect(
        officeQualityWarnings(doc, focus),
        containsAll([
          contains('subtitle of slide 0'),
          contains('Slide 0 may overflow'),
          contains('Slide 1 contains markup'),
        ]),
      );
    });

    test('checks supported column layouts for fit and structure', () {
      final doc = OfficeDocument(OfficeKind.pptx);
      final line = List.filled(18, 'details').join(' ');
      final focus = doc.edit(
        action: 'append',
        content:
            '<!-- layout: columns -->\n# Current and proposed\n'
            '- Current\n${List.filled(5, '  - $line').join('\n')}\n'
            '- Proposed\n  - Short item\n---\n'
            '<!-- layout: columns -->\n# A missing column\n'
            '- One heading\n  - An item',
      );
      expect(
        officeQualityWarnings(doc, focus),
        containsAll([
          contains('column on slide 0 may overflow'),
          contains('Slide 1 needs exactly two top-level heading bullets'),
        ]),
      );
    });

    test('deck review distinguishes repeated titles from staged builds', () {
      final doc = OfficeDocument(OfficeKind.pptx);
      expect(powerPointDeckWarnings(doc), contains(contains('no slides')));
      doc.edit(
        action: 'append',
        content:
            '# Next steps\n- Check the data\n---\n'
            '# Next steps\n- Check the data\n- Confirm the deadline\n---\n'
            '# Results\n- Second place\n---\n'
            '# **Next steps**\n- Send the complete report',
      );
      expect(powerPointDeckWarnings(doc), [
        contains('Slide 3 repeats the title of slide 1'),
      ]);
    });

    test('flags text numbers and formulas over empty cells in Excel', () {
      final doc = OfficeDocument(OfficeKind.xlsx);
      final focus = doc.writeCells(
        sheetName: 'Budget',
        cell: 'A1',
        values: [
          ['Item', 'Cost'],
          ['Rent', r'$1,250'],
          ['Total', '=SUM(D2:D9)'],
          ['Share', '=(B2/B3'],
        ],
      );
      final warnings = officeQualityWarnings(doc, focus);
      expect(warnings, contains(contains('B2')));
      expect(warnings, contains(contains('only refers to empty cells')));
      expect(warnings, contains(contains('do not balance')));
    });

    test('a clean edit has no warnings', () {
      final sheet = OfficeDocument(OfficeKind.xlsx);
      expect(
        officeQualityWarnings(
          sheet,
          sheet.writeCells(
            sheetName: 'S',
            cell: 'A1',
            values: [
              ['Item', 'Cost (EUR)'],
              ['Rent', '1250'],
              ['Total', '=SUM(B2:B2)'],
            ],
          ),
        ),
        isEmpty,
      );
      final deck = OfficeDocument(OfficeKind.pptx);
      expect(
        officeQualityWarnings(
          deck,
          deck.edit(
            action: 'append',
            content: '# Cover\n## Sub\n---\n# A\n- b',
          ),
        ),
        isEmpty,
      );
    });
  });

  group('workbench tolerance', () {
    late ChatDatabase db;
    late ChatRepository repo;
    late Directory directory;
    late AssistantWorkbench workbench;

    setUp(() async {
      db = ChatDatabase(NativeDatabase.memory());
      repo = ChatRepository(db);
      directory = await Directory.systemTemp.createTemp('luma_quality_');
      workbench = AssistantWorkbench(repo, directory: () async => directory);
    });

    tearDown(() async {
      workbench.dispose();
      await db.close();
      await directory.delete(recursive: true);
    });

    test(
      'accepts string indices, stringified rows and fenced content',
      () async {
        final chat = await repo.createConversation();
        final doc = await workbench.execute(
          chat,
          AssistantWorkbench.createTool,
          {'type': 'docx', 'name': 'd'},
        );
        final id = doc['file_id'];
        final fenced = await workbench
            .execute(chat, AssistantWorkbench.editTool, {
              'file_id': '$id',
              'action': 'append',
              'content': '```markdown\n# Title\n\nBody\n```',
            });
        expect(fenced['status'], 'saved');
        expect(workbench.session!.document.blocks.length, 2);
        final replaced = await workbench.execute(
          chat,
          AssistantWorkbench.editTool,
          {'file_id': id, 'action': 'replace', 'index': '1', 'content': 'New'},
        );
        expect(replaced['status'], 'saved');
        expect(workbench.session!.document.blocks[1].text, 'New');

        final sheet = await workbench.execute(
          chat,
          AssistantWorkbench.createTool,
          {'type': 'xlsx', 'name': 's'},
        );
        final written = await workbench.execute(
          chat,
          AssistantWorkbench.editTool,
          {
            'file_id': sheet['file_id'],
            'action': 'write',
            'sheet': 'Data',
            'rows': jsonEncode([
              ['A', 'B'],
              [1, 2],
            ]),
          },
        );
        expect(written['status'], 'saved');
        expect(workbench.session!.document.sheets.single.rows[1], ['1', '2']);
        final flat = await workbench.execute(
          chat,
          AssistantWorkbench.editTool,
          {
            'file_id': sheet['file_id'],
            'action': 'write',
            'sheet': 'Data',
            'cell': 'A3',
            'rows': ['x', 'y'],
          },
        );
        expect(flat['status'], 'saved');
        expect(workbench.session!.document.sheets.single.rows[2], ['x', 'y']);
      },
    );

    test('format guidance goes out once per turn', () async {
      final chat = await repo.createConversation();
      workbench.modelActive = true;
      final created = await workbench.execute(
        chat,
        AssistantWorkbench.createTool,
        {'type': 'docx', 'name': 'd'},
      );
      expect(created['authoring_guidance'], isNotNull);
      final outline = await workbench.execute(
        chat,
        AssistantWorkbench.readTool,
        {'file_id': created['file_id']},
      );
      expect(outline.containsKey('authoring_guidance'), isFalse);

      workbench.modelActive = false;
      workbench.modelActive = true;
      workbench.guidanceInPrompt({OfficeKind.pptx});
      final deck = await workbench.execute(
        chat,
        AssistantWorkbench.createTool,
        {'type': 'pptx', 'name': 'p'},
      );
      expect(deck.containsKey('authoring_guidance'), isFalse);
      final again = await workbench.execute(
        chat,
        AssistantWorkbench.readTool,
        {'file_id': created['file_id']},
      );
      expect(again['authoring_guidance'], isNotNull, reason: 'new turn');
    });

    test('an edit with problems is saved and returns warnings', () async {
      final chat = await repo.createConversation();
      final deck = await workbench.execute(
        chat,
        AssistantWorkbench.createTool,
        {'type': 'pptx', 'name': 'p'},
      );
      final result = await workbench.execute(
        chat,
        AssistantWorkbench.editTool,
        {
          'file_id': deck['file_id'],
          'action': 'append',
          'content': '# Busy\n${List.generate(10, (i) => '- p$i').join('\n')}',
        },
      );
      expect(result['status'], 'saved');
      expect(result['warnings'], isNotEmpty);
      expect(result['next_step'], contains('fix these'));
    });

    test('a bad index type is invalid instead of crashing the turn', () async {
      final chat = await repo.createConversation();
      final doc = await workbench.execute(chat, AssistantWorkbench.createTool, {
        'type': 'docx',
        'name': 'd',
      });
      final result = await workbench.execute(
        chat,
        AssistantWorkbench.editTool,
        {
          'file_id': doc['file_id'],
          'action': 'insert',
          'index': 'first',
          'content': 'x',
        },
      );
      expect(result['status'], 'invalid');
    });
  });

  group('tool call arguments', () {
    test('valid, empty and garbled arguments', () {
      expect(OpenAiCompatibleClient.decodeToolArguments('{"a":1}'), {'a': 1});
      expect(OpenAiCompatibleClient.decodeToolArguments(''), isEmpty);
      expect(OpenAiCompatibleClient.decodeToolArguments(null), isEmpty);
      expect(
        OpenAiCompatibleClient.decodeToolArguments('{"content": "# Ti'),
        isNull,
      );
      expect(OpenAiCompatibleClient.decodeToolArguments('[1]'), isNull);
    });

    test('a cut-off call asks for smaller pieces', () {
      expect(
        OpenAiCompatibleClient.unreadableToolCallResult(
          cutOff: true,
        )['message'],
        contains('smaller pieces'),
      );
      expect(
        OpenAiCompatibleClient.unreadableToolCallResult(
          cutOff: false,
        )['status'],
        'invalid',
      );
    });
  });

  test('document turns get a 4096-token budget at low and medium', () {
    expect(
      AssistantEffort.medium.outputTokensFor(authoringFiles: true),
      AssistantEffort.authoringOutputTokens,
    );
    expect(AssistantEffort.medium.outputTokensFor(authoringFiles: false), 1024);
    expect(AssistantEffort.max.outputTokensFor(authoringFiles: true), 16384);
  });

  group('unfinished file nudge', () {
    test('names a missing requested file', () {
      expect(
        ChatController.unfinishedFileNudge(
          artifactType: 'xlsx',
          generated: const [],
          partCountOf: (_) => null,
        ),
        contains('create_office_file'),
      );
    });

    test('names an empty Office file and stays quiet when it has content', () {
      final generated = [
        {'file_id': 7, 'name': 'deck.pptx'},
      ];
      expect(
        ChatController.unfinishedFileNudge(
          artifactType: 'pptx',
          generated: generated,
          partCountOf: (_) => 0,
        ),
        contains('file_id 7'),
      );
      expect(
        ChatController.unfinishedFileNudge(
          artifactType: 'pptx',
          generated: generated,
          partCountOf: (_) => 3,
        ),
        isNull,
      );
    });

    test('an edit of an existing file of the requested type counts', () {
      expect(
        ChatController.unfinishedFileNudge(
          artifactType: 'docx',
          generated: const [],
          edited: const [
            {'file_id': 4, 'name': 'poem.docx'},
          ],
          partCountOf: (_) => 2,
        ),
        isNull,
      );
    });
  });

  group('controller', () {
    late ChatDatabase db;
    late ChatRepository repo;
    late Directory directory;
    late AssistantWorkbench workbench;

    setUp(() async {
      db = ChatDatabase(NativeDatabase.memory());
      repo = ChatRepository(db);
      directory = await Directory.systemTemp.createTemp('luma_quality_');
      workbench = AssistantWorkbench(repo, directory: () async => directory);
    });

    tearDown(() async {
      workbench.dispose();
      await db.close();
      await directory.delete(recursive: true);
    });

    Future<ChatController> controllerFor(
      AiClient client, {
      String provider = 'google',
    }) async {
      final settings = await SettingsController.load();
      addTearDown(settings.dispose);
      settings.setAiProviderId(provider);
      settings.setAdminPlan('nova');
      return ChatController(
        repository: repo,
        keyStore: _Keys(),
        tools: _Tools(),
        settings: settings,
        clientOverride: client,
        workbench: workbench,
      );
    }

    test('an empty file gets one follow-up that fills it', () async {
      final client = _LazyClient(fillsWhenNudged: true);
      final controller = await controllerFor(client);
      final chat = await repo.createConversation();

      await controller.sendMessage(chat, 'Make a deck', artifactType: 'pptx');

      expect(client.histories.length, 2);
      expect(client.histories.last.last.text, contains('still empty'));
      expect(workbench.session!.document.slides.length, 2);
      final reply = (await repo.loadMessages(chat)).last;
      expect(reply.role, 'assistant');
      expect(reply.content, 'The deck has two slides.');
    });

    test('a file still empty after the follow-up says so', () async {
      final client = _LazyClient(fillsWhenNudged: false);
      final controller = await controllerFor(client);
      final chat = await repo.createConversation();

      await controller.sendMessage(chat, 'Make a deck', artifactType: 'pptx');

      expect(client.histories.length, 2);
      final reply = (await repo.loadMessages(chat)).last;
      expect(reply.role, 'assistant');
      expect(reply.content, contains('Done.'));
      expect(reply.content, contains('stopped before the file was finished'));
    });

    test(
      'a follow-up with the file chip still on edits the file in place',
      () async {
        final client = _FollowUpClient();
        final controller = await controllerFor(client);
        final chat = await repo.createConversation();

        await controller.sendMessage(chat, 'A poem', artifactType: 'docx');
        await controller.sendMessage(
          chat,
          'Put each sentence on its own line',
          artifactType: 'docx',
        );

        expect(client.prompts.length, 2);
        final followUp = client.prompts.last;
        expect(followUp, contains('"poem.docx" (file_id ${client.fileId})'));
        expect(followUp, contains('One line. Two lines.'));
        expect(followUp, contains('edit the current file in place'));
        expect(followUp, isNot(contains('start it with create_office_file')));

        final artifacts = (await repo.watchArtifacts().first)
            .where((a) => a.conversationId == chat)
            .toList();
        expect(artifacts.length, 1);
        final document = workbench.session!.document;
        expect(document.readPart(1), 'One line.');
        expect(document.readPart(2), 'Two lines.');
        final reply = (await repo.loadMessages(chat)).last;
        expect(reply.role, 'assistant');
        expect(reply.content, 'Each sentence has its own line now.');
        final links = jsonDecode(reply.metadataJson!)['artifacts'] as List;
        expect(links.single['name'], 'poem.docx');
      },
    );

    test('the on-device model declines Office files up front', () async {
      final client = _LazyClient(fillsWhenNudged: true);
      final controller = await controllerFor(client, provider: 'local');
      final chat = await repo.createConversation();

      await controller.sendMessage(chat, 'Make a deck', artifactType: 'pptx');

      expect(client.histories, isEmpty);
      final reply = (await repo.loadMessages(chat)).last;
      expect(reply.role, 'error');
      expect(reply.content, contains('on-device model'));
    });
  });
}
