import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/chat_turn_activity.dart';
import 'package:luma/features/chat/chat_usage.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/features/chat/widgets/chat_activity_timeline.dart';
import 'package:luma/features/chat/widgets/chat_bubble.dart';
import 'package:luma/features/chat/widgets/chat_input_bar.dart';
import 'package:luma/features/chat/widgets/chat_markdown.dart';
import 'package:luma/features/chat/widgets/chat_message_list.dart';
import 'package:luma/features/chat/widgets/chat_moon.dart';
import 'package:luma/features/chat/widgets/chat_usage_meter.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

Widget _host(Widget child) => MaterialApp(
  theme: LumaTheme.dark,
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('wide transcript aligns messages and activity to its gutters', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final messages = StreamController<List<ChatMessageRecord>>();
    final draft = ValueNotifier('');
    const remember = ChatToolActivity('remember', ChatToolState.completed);
    final activity = ValueNotifier<List<ChatTurnActivity>>([remember]);
    addTearDown(messages.close);
    addTearDown(draft.dispose);
    addTearDown(activity.dispose);

    await tester.pumpWidget(
      _host(
        ChatMessageList(
          stream: messages.stream,
          onOpenQrPlugin: () {},
          thinking: true,
          draft: draft,
          turnActivity: activity,
        ),
      ),
    );
    final prompt = ChatMessageRecord(
      id: 1,
      conversationId: 1,
      role: 'user',
      content: 'My PC has a 9060 XT.',
      createdAt: DateTime(2026),
    );
    messages.add([prompt]);
    await tester.pump();

    final userBubble = find.byKey(ValueKey(prompt.id));
    final moon = find.byType(ChatMoon);
    final tool = find.byIcon(Icons.build_outlined);
    const laneLeft = (1600 - chatColumnWidth) / 2;
    expect(tester.getTopRight(userBubble).dx, laneLeft + chatColumnWidth);
    expect(tester.getTopLeft(moon).dx, laneLeft);
    final activityLeft = tester.getTopLeft(tool).dx;
    expect(activityLeft, closeTo(laneLeft, 2));

    const replyText = 'I’ll remember that.';
    final reply = find.text(replyText, findRichText: true);
    draft.value = replyText;
    await tester.pump();
    expect(tester.getTopLeft(tool).dx, activityLeft);
    expect(tester.getTopLeft(reply).dx, laneLeft);

    messages.add([
      prompt,
      ChatMessageRecord(
        id: 2,
        conversationId: 1,
        role: 'assistant',
        content: replyText,
        createdAt: DateTime(2026),
        metadataJson: jsonEncode({
          'activity': [remember.toJson()],
        }),
      ),
    ]);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(tool).dx, activityLeft);
    expect(tester.getTopLeft(reply).dx, laneLeft);
  });

  testWidgets('tool activity stays in order when the reply is saved', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(340, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final messages = StreamController<List<ChatMessageRecord>>();
    final activity = ValueNotifier<List<ChatTurnActivity>>(const []);
    addTearDown(messages.close);
    addTearDown(activity.dispose);

    await tester.pumpWidget(
      _host(
        ChatMessageList(
          stream: messages.stream,
          onOpenQrPlugin: () {},
          thinking: true,
          turnActivity: activity,
        ),
      ),
    );
    final prompt = ChatMessageRecord(
      id: 1,
      conversationId: 1,
      role: 'user',
      content: 'Find my notes about the weekend and make a plan.',
      createdAt: DateTime(2026),
    );
    messages.add([prompt]);
    await tester.pump();
    expect(find.text('Thinking…'), findsOneWidget);

    const commentary = ChatCommentary('I’ll check the notes first.');
    activity.value = [
      commentary,
      const ChatToolActivity('search_notes', ChatToolState.running),
    ];
    await tester.pump();
    expect(find.text('Thinking…'), findsNothing);
    expect(find.text('Search notes'), findsOneWidget);
    expect(find.byType(ChatWorkingDots), findsOneWidget);

    activity.value = [
      commentary,
      const ChatToolActivity('search_notes', ChatToolState.completed),
      const ChatToolActivity('create_note', ChatToolState.needsInfo),
    ];
    messages.add([
      prompt,
      ChatMessageRecord(
        id: 2,
        conversationId: 1,
        role: 'assistant',
        content: 'Which day should I plan for?',
        createdAt: DateTime(2026),
        metadataJson: jsonEncode({
          'activity': [for (final entry in activity.value) entry.toJson()],
        }),
      ),
    ]);
    await tester.pumpAndSettle();
    final summary = find.text('Searched notes');
    expect(summary, findsOneWidget);
    expect(find.text('Search notes'), findsNothing);
    expect(find.byIcon(Icons.info_outline), findsOneWidget);
    await tester.tap(summary);
    await tester.pumpAndSettle();
    final update = find.text('I’ll check the notes first.', findRichText: true);
    final tool = find.text('Search notes');
    final reply = find.text('Which day should I plan for?', findRichText: true);
    expect(update, findsOneWidget);
    expect(tool, findsOneWidget);
    expect(find.text('Write a note · More information needed'), findsOneWidget);
    expect(tester.getTopLeft(update).dy, lessThan(tester.getTopLeft(tool).dy));
    expect(tester.getTopLeft(tool).dy, lessThan(tester.getTopLeft(reply).dy));
    expect(find.byType(ChatWorkingDots), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('consecutive tool calls fold into one line that opens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final started = DateTime.now().subtract(const Duration(seconds: 75));
    final entries = ValueNotifier<List<ChatTurnActivity>>([
      const ChatCommentary('Looking into it.'),
      const ChatToolActivity(
        'search_notes',
        ChatToolState.completed,
        detail: 'weekend',
      ),
      ChatToolActivity(
        'edit_office_file',
        ChatToolState.running,
        detail: 'plan.docx',
        startedAt: started,
      ),
    ]);
    addTearDown(entries.dispose);
    await tester.pumpWidget(
      _host(
        ValueListenableBuilder(
          valueListenable: entries,
          builder: (context, value, _) => ChatActivityTimeline(entries: value),
        ),
      ),
    );
    expect(find.text('Edit a file'), findsOneWidget);
    expect(find.text('plan.docx'), findsOneWidget);
    expect(find.text('1m 15s'), findsOneWidget);
    expect(find.byType(ChatWorkingDots), findsOneWidget);
    expect(find.text('weekend'), findsNothing);

    entries.value = [
      const ChatCommentary('Looking into it.'),
      const ChatToolActivity(
        'search_notes',
        ChatToolState.completed,
        detail: 'weekend',
      ),
      const ChatToolActivity(
        'edit_office_file',
        ChatToolState.completed,
        detail: 'plan.docx',
      ),
      const ChatToolActivity(
        'edit_office_file',
        ChatToolState.completed,
        detail: 'plan.docx',
      ),
      const ChatToolActivity(
        'edit_office_file',
        ChatToolState.completed,
        detail: 'notes.xlsx',
      ),
      const ChatCommentary('Now the summary.'),
      const ChatToolActivity('web_search', ChatToolState.completed),
    ];
    await tester.pumpAndSettle();
    final summary = find.text('Searched notes, edited 2 files');
    expect(summary, findsOneWidget);
    expect(find.byType(ChatWorkingDots), findsNothing);
    expect(find.text('Search the web'), findsOneWidget);
    expect(find.text('plan.docx'), findsNothing);

    await tester.tap(summary);
    await tester.pumpAndSettle();
    expect(find.text('weekend'), findsOneWidget);
    expect(find.text('plan.docx'), findsNWidgets(2));
    expect(find.text('notes.xlsx'), findsOneWidget);

    await tester.tap(summary);
    await tester.pumpAndSettle();
    expect(find.text('weekend'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('tool detail prefers a readable result name over raw input', () {
    expect(
      ChatToolActivity.detailOf({'query': ' weekend plans '}),
      'weekend plans',
    );
    expect(
      ChatToolActivity.detailOf({'file_id': 3}, {'name': 'plan.docx'}),
      'plan.docx',
    );
    expect(ChatToolActivity.detailOf({'title': 'One\nTwo'}), 'One');
    expect(ChatToolActivity.detailOf({'content': 'body'}), isNull);
    expect(ChatToolActivity.detailOf({'query': 'x' * 200})!.length, 80);
    final roundTrip =
        ChatTurnActivity.fromMetadata(
              jsonEncode({
                'activity': [
                  const ChatToolActivity(
                    'search_notes',
                    ChatToolState.completed,
                    detail: 'weekend',
                  ).toJson(),
                ],
              }),
            ).single
            as ChatToolActivity;
    expect(roundTrip.detail, 'weekend');
  });

  testWidgets('desktop composer puts the model picker below the input', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _host(
        ChatInputBar(
          onSend: (_) {},
          sending: false,
          enabled: true,
          caption: '',
          minLines: 2,
          leading: const Icon(Icons.add),
          footerLeading: const Icon(Icons.attach_file_rounded),
          modelSelector: const Text('Model'),
        ),
      ),
    );
    final send = tester.getRect(find.byType(IconButton));
    final picker = tester.getRect(find.text('Model'));
    final input = tester.getRect(find.byType(TextField));
    final plus = tester.getRect(find.byIcon(Icons.add));
    final clip = tester.getRect(find.byIcon(Icons.attach_file_rounded));
    final box = tester.getRect(
      find
          .ancestor(of: find.byType(TextField), matching: find.byType(Row))
          .first,
    );
    expect(send.right, greaterThan(1160));
    expect(send.height, closeTo(send.width, 0.5));
    expect(send.bottom, closeTo(box.bottom, 0.5));
    expect(box.height, greaterThan(input.height));
    expect(input.center.dy, closeTo(box.center.dy, 0.5));
    expect(picker.top, greaterThan(input.bottom));
    expect(picker.right, greaterThan(1160));
    expect(plus.top, greaterThan(box.bottom));
    expect(plus.center.dy, closeTo(clip.center.dy, 0.5));
    expect(plus.left, closeTo(clip.right, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('composer sends on Enter and keeps Shift+Enter as a newline', (
    tester,
  ) async {
    final sent = <String>[];
    await tester.pumpWidget(
      _host(
        ChatInputBar(
          onSend: sent.add,
          sending: false,
          enabled: true,
          caption: 'usage caption',
          modelSelector: const Text('Model'),
        ),
      ),
    );

    final field = find.byType(TextField);
    await tester.enterText(field, 'helloxworld');
    final controller = tester.widget<TextField>(field).controller!;
    controller.selection = const TextSelection(baseOffset: 5, extentOffset: 6);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(controller.text, 'hello\nworld');
    expect(controller.selection, const TextSelection.collapsed(offset: 6));
    expect(sent, isEmpty);

    for (final modifier in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.metaLeft,
    ]) {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(modifier);
      expect(sent, isEmpty);
      expect(controller.text, 'hello\nworld');
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    await tester.pump();
    expect(sent, ['hello\nworld']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(find.text('usage caption'), findsOneWidget);
    expect(find.text('Model'), findsOneWidget);
  });

  testWidgets(
    'Shift+Enter keeps the new line visible in a long composer draft',
    (tester) async {
      final sent = <String>[];
      await tester.pumpWidget(
        _host(
          ChatInputBar(
            onSend: sent.add,
            sending: false,
            enabled: true,
            caption: '',
            modelSelector: const SizedBox(),
          ),
        ),
      );

      final field = find.byType(TextField);
      final draft = List.filled(
        tester.widget<TextField>(field).maxLines!,
        'line',
      ).join('\n');
      await tester.enterText(field, draft);
      await tester.pumpAndSettle();
      final scroll = tester
          .state<ScrollableState>(
            find.descendant(of: field, matching: find.byType(Scrollable)),
          )
          .position;

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(field).controller!.text, '$draft\n');
      expect(sent, isEmpty);
      expect(scroll.maxScrollExtent, greaterThan(0));
      expect(scroll.pixels, closeTo(scroll.maxScrollExtent, 0.1));
    },
  );

  testWidgets(
    'desktop text-input actions leave sending to the keyboard shortcut',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final sent = <String>[];
      await tester.pumpWidget(
        _host(
          ChatInputBar(
            onSend: sent.add,
            sending: false,
            enabled: true,
            caption: '',
            modelSelector: const SizedBox(),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'from keyboard');
      expect(
        tester.widget<TextField>(find.byType(TextField)).textInputAction,
        TextInputAction.newline,
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(sent, isEmpty);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'from keyboard',
      );
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('send button clears the composer after submitting', (
    tester,
  ) async {
    final sent = <String>[];
    await tester.pumpWidget(
      _host(
        ChatInputBar(
          onSend: sent.add,
          sending: false,
          enabled: true,
          caption: '',
          modelSelector: const SizedBox(),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'send with button');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pump();
    expect(sent, ['send with button']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('composer reports when the user starts a new message', (
    tester,
  ) async {
    var started = 0;
    await tester.pumpWidget(
      _host(
        ChatInputBar(
          onSend: (_) {},
          onStartTyping: () => started++,
          sending: false,
          enabled: true,
          caption: '',
          modelSelector: const SizedBox(),
        ),
      ),
    );
    expect(started, 0);

    await tester.enterText(find.byType(TextField), 'h');
    await tester.enterText(find.byType(TextField), 'hi');
    expect(started, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'next');
    expect(started, 2);
  });

  testWidgets('blocked composer shows the out-of-messages hint', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ChatInputBar(
          onSend: (_) {},
          sending: false,
          enabled: false,
          caption: '',
          modelSelector: const SizedBox(),
        ),
      ),
    );
    expect(find.text("You're out of messages for now"), findsOneWidget);
  });

  testWidgets('markdown renders code blocks, lists and keeps line breaks', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const SingleChildScrollView(
          child: ChatMarkdown(
            source:
                '## Title\nfirst line\nsecond line\n\n- one\n- **two**\n\n'
                '```dart\nprint(1);\n```',
          ),
        ),
      ),
    );

    expect(find.text('dart'), findsOneWidget);
    expect(find.text('print(1);'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.textContaining('first line\nsecond line'), findsOneWidget);
    expect(find.text('•'), findsNWidgets(2));
  });

  testWidgets('user turns are bubbles; assistant turns show a copy action', (
    tester,
  ) async {
    ChatMessageRecord message(int id, String role, String content) =>
        ChatMessageRecord(
          id: id,
          conversationId: 1,
          role: role,
          content: content,
          createdAt: DateTime(2026),
        );

    await tester.pumpWidget(
      _host(
        Column(
          children: [
            ChatBubble(
              message: message(1, 'user', 'hi there'),
              onOpenQrPlugin: () {},
            ),
            ChatBubble(
              message: message(2, 'assistant', 'hello **friend**'),
              onOpenQrPlugin: () {},
              isLast: true,
            ),
          ],
        ),
      ),
    );

    expect(find.text('hi there'), findsOneWidget);
    expect(find.byIcon(Icons.content_copy_rounded), findsNWidgets(2));
    expect(find.byTooltip('Copy'), findsNWidgets(2));
  });

  testWidgets('a long wrapped prompt can be expanded and collapsed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final content = List.filled(24, 'A wrapped prompt').join(' ');
    await tester.pumpWidget(
      _host(
        SingleChildScrollView(
          child: ChatBubble(
            message: ChatMessageRecord(
              id: 1,
              conversationId: 1,
              role: 'user',
              content: content,
              createdAt: DateTime(2026),
            ),
            onOpenQrPlugin: () {},
          ),
        ),
      ),
    );

    final preview = find.byWidgetPredicate(
      (widget) => widget is Text && widget.data == content,
    );
    final fullPrompt = find.byWidgetPredicate(
      (widget) => widget is SelectableText && widget.data == content,
    );
    expect(tester.widget<Text>(preview).overflow, TextOverflow.ellipsis);
    expect(fullPrompt, findsNothing);

    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(fullPrompt, findsOneWidget);
    expect(preview, findsNothing);

    await tester.ensureVisible(find.text('Show less'));
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget);
    expect(fullPrompt, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('touch actions branch saved turns and edit text-only prompts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ChatMessageRecord message(
      int id,
      String role,
      String content, {
      String? metadata,
    }) => ChatMessageRecord(
      id: id,
      conversationId: 1,
      role: role,
      content: content,
      createdAt: DateTime(2026),
      metadataJson: metadata,
    );
    final branched = <int>[];
    final edited = <int>[];
    await tester.pumpWidget(
      _host(
        Theme(
          data: LumaTheme.dark.copyWith(platform: TargetPlatform.android),
          child: ChatMessageList(
            stream: Stream.value([
              message(1, 'user', 'Write a summary.'),
              message(2, 'assistant', 'A first summary'),
              message(
                3,
                'user',
                'Summarize this file.',
                metadata: jsonEncode({
                  'attachments': [
                    {'name': 'notes.txt', 'mimeType': 'text/plain'},
                  ],
                }),
              ),
              message(4, 'error', 'Could not load a reply'),
            ]),
            onOpenQrPlugin: () {},
            onBranch: (message) => branched.add(message.id),
            onEdit: (message) => edited.add(message.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final branch = find.byTooltip('Branch in new chat');
    final edit = find.byTooltip('Edit in new chat');
    expect(branch, findsNWidgets(3));
    expect(edit, findsOneWidget);
    await tester.tap(branch.at(1));
    await tester.tap(edit);
    expect(branched, [2]);
    expect(edited, [1]);
  });

  testWidgets('an edited prompt opens as a draft until it is sent', (
    tester,
  ) async {
    final sent = <String>[];
    await tester.pumpWidget(
      _host(
        ChatInputBar(
          initialText: 'An earlier prompt',
          onSend: sent.add,
          sending: false,
          enabled: true,
          caption: '',
          modelSelector: const SizedBox.shrink(),
        ),
      ),
    );

    final field = find.byType(TextField);
    expect(
      tester.widget<TextField>(field).controller?.text,
      'An earlier prompt',
    );
    expect(sent, isEmpty);
    await tester.enterText(field, 'My revised prompt');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(sent, ['My revised prompt']);
  });

  group('reply usage', () {
    ChatMessageRecord assistant(int id, String? metadataJson) =>
        ChatMessageRecord(
          id: id,
          conversationId: 1,
          role: 'assistant',
          content: 'reply',
          createdAt: DateTime(2026),
          metadataJson: metadataJson,
        );

    test('is stored next to existing metadata and read back', () {
      final json = chatMetadataWithUsage(
        '{"qrUrl":"https://luma.test/qr"}',
        const AiTokenUsage(
          model: 'm',
          inputTokens: 900,
          cacheReadTokens: 100,
          outputTokens: 24,
        ),
      );
      expect(jsonDecode(json!)['qrUrl'], 'https://luma.test/qr');

      final usage = ChatReplyUsage.latest([
        assistant(
          1,
          chatMetadataWithUsage(null, const AiTokenUsage(model: 'old')),
        ),
        assistant(2, json),
        assistant(3, null),
      ])!;
      expect(usage.model, 'm');
      expect(usage.inputTokens, 1000);
      expect(usage.contextTokens, 1024);
    });

    test('is absent when no reply carries it', () {
      expect(ChatReplyUsage.latest([assistant(1, null)]), isNull);
      expect(chatMetadataWithUsage('{"a":1}', null), '{"a":1}');
    });

    test('compact token counts read like the Claude app', () {
      expect(compactTokens(512), '512');
      expect(compactTokens(1016), '1.0k');
      expect(compactTokens(179800), '180k');
      expect(compactTokens(1048576), '1.0M');
      expect(compactTokens(2000000), '2M');
    });
  });

  testWidgets('usage meter opens a panel with context, limits and last reply', (
    tester,
  ) async {
    var openedBreakdown = false;
    await tester.pumpWidget(
      _host(
        Center(
          child: ChatUsageMeter(
            contextWindow: 8192,
            lastReply: const ChatReplyUsage(
              model: 'Qwen',
              inputTokens: 1000,
              outputTokens: 24,
            ),
            limits: const [
              ChatUsageLimit(
                label: '5-hour limit',
                detail: '13%',
                fraction: 0.13,
              ),
            ],
            limitsTitle: 'Usage limits · Luma AI',
            onOpenBreakdown: () => openedBreakdown = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Usage'));
    await tester.pumpAndSettle();

    expect(find.text('Context window'), findsOneWidget);
    expect(find.text('1.0k / 8.2k (13%)'), findsNothing);
    expect(find.text('Usage limits · Luma AI'), findsOneWidget);
    expect(find.text('5-hour limit'), findsOneWidget);
    expect(find.text('1.0k in · 24 out'), findsNothing);
    await tester.tap(find.text('Context window'));
    await tester.pumpAndSettle();
    expect(find.text('1.0k / 8.2k (13%)'), findsOneWidget);
    expect(find.text('1.0k in · 24 out'), findsOneWidget);

    await tester.tap(find.text('See detailed breakdown'));
    await tester.pumpAndSettle();
    expect(openedBreakdown, isTrue);
    expect(find.text('Context window'), findsNothing);
  });

  testWidgets('the moon mark paints, resting and animating', (tester) async {
    await tester.pumpWidget(
      _host(const Row(children: [ChatMoon(), ChatMoon(animating: true)])),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ChatMoon), findsNWidgets(2));
  });

  testWidgets(
    'a streamed reply replaces the moon as it is written, then steps aside',
    (tester) async {
      ChatMessageRecord message(int id, String role, String content) =>
          ChatMessageRecord(
            id: id,
            conversationId: 1,
            role: role,
            content: content,
            createdAt: DateTime(2026),
          );
      final messages = StreamController<List<ChatMessageRecord>>();
      final draft = ValueNotifier('');
      addTearDown(messages.close);
      addTearDown(draft.dispose);

      await tester.pumpWidget(
        _host(
          ChatMessageList(
            stream: messages.stream,
            onOpenQrPlugin: () {},
            thinking: true,
            draft: draft,
          ),
        ),
      );
      messages.add([message(1, 'user', 'hi')]);
      await tester.pump();
      expect(find.byType(ChatMoon), findsOneWidget);

      draft.value = 'Hello the';
      await tester.pump();
      expect(find.byType(ChatMoon), findsNothing);
      expect(find.textContaining('Hello the', findRichText: true), findsOne);

      draft.value = 'Hello there';
      await tester.pump();
      expect(find.textContaining('Hello there', findRichText: true), findsOne);

      messages.add([
        message(1, 'user', 'hi'),
        message(2, 'assistant', 'Hello there'),
      ]);
      await tester.pump();
      expect(find.textContaining('Hello there', findRichText: true), findsOne);
    },
  );
}
