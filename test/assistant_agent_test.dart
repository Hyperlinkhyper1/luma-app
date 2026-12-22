import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/agent/agent_config.dart';
import 'package:luma/features/chat/agent/agent_prompts.dart';
import 'package:luma/features/chat/agent/assistant_agent.dart';
import 'package:luma/features/chat/agent/screen_reader.dart';
import 'package:luma/features/chat/ai_key_store.dart';
import 'package:luma/features/chat/ai_tools.dart';
import 'package:luma/features/chat/chat_controller.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/live/reply_speaker.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/features/plugins/installed/calendar/calendar_repository.dart';
import 'package:luma/l10n/current_l.dart';
import 'package:luma/settings/settings_controller.dart';

class _Keys implements AiKeyStore {
  @override
  Future<String?> readKey(String providerId) async => 'test';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tools implements AiToolRegistry {
  final ran = <String>[];
  @override
  List<AiToolDefinition> get schemas => const [];
  @override
  List<AiToolDefinition> get readOnlySchemas => const [
    AiToolDefinition(name: 'search_notes', description: '', parameters: {}),
  ];
  @override
  Future<Map<String, dynamic>> executeReadOnly(
    String name,
    Map<String, dynamic> input,
  ) async {
    ran.add(name);
    return {'status': 'ok'};
  }

  @override
  Future<Map<String, dynamic>> Function(String, Map<String, dynamic>)
  createBackgroundExecutor() => executeReadOnly;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client extends AiClient {
  final requests = <List<AiTurn>>[];
  final offered = <List<String>>[];
  String reply = 'NOTHING';
  AiError? error;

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
    requests.add(history);
    offered.add([for (final tool in tools) tool.name]);
    if (error case final error?) throw error;
    return AiChatResult(text: reply);
  }
}

class _Store implements AgentStore {
  _Store(this.config);
  AgentConfig config;
  @override
  Future<AgentConfig> load() async => config;
  @override
  Future<void> save(AgentConfig value) async => config = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ScreenWindow _window(
  String title, {
  String program = 'chrome',
  bool isLuma = false,
}) => ScreenWindow(
  handle: title.hashCode,
  title: title,
  program: program,
  isLuma: isLuma,
);

class _Screen implements ScreenReader {
  ScreenWindow? front = _window('Invoice – Docs');
  List<ScreenWindow> others = const [];
  Duration away = Duration.zero;
  int shade = 100;
  final captures = <({String title, bool wholeScreen})>[];

  @override
  ScreenWindow? foreground() => front;
  @override
  List<ScreenWindow> visible() => [?front, ...others];
  @override
  List<ScreenWindow> visibleForPrivacy() => visible();
  @override
  ScreenWindow? lastUsed() => visible().where((w) => !w.isLuma).firstOrNull;
  @override
  Duration idle() => away;
  @override
  Future<ScreenShot?> capture(
    ScreenWindow window, {
    bool wholeScreen = false,
  }) async {
    captures.add((title: window.title, wholeScreen: wholeScreen));
    return ScreenShot(
      jpeg: Uint8List.fromList([1, 2, shade]),
      signature: Uint8List(256)..fillRange(0, 256, shade),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ChatDatabase db;
  late ChatRepository chats;
  late SettingsController settings;
  late _Client client;
  late _Tools tools;
  late _Screen screen;
  late _Store store;
  late DateTime now;
  AssistantAgent? agent;

  Future<AssistantAgent> start(
    AgentConfig config, {
    Stream<List<EventRecord>>? events,
  }) async {
    store = _Store(config);
    final created = agent = AssistantAgent(
      chats: chats,
      settings: settings,
      createController: (keys) => ChatController(
        repository: chats,
        keyStore: keys!,
        tools: tools,
        settings: settings,
        clientOverride: client,
      ),
      loadKeys: () async => _Keys(),
      store: store,
      screen: screen,
      speaker: SilentReplySpeaker(),
      events: events == null ? null : () => events,
      clock: () => now,
    );
    await created.init();
    return created;
  }

  setUp(() async {
    db = ChatDatabase(NativeDatabase.memory());
    chats = ChatRepository(
      db,
      vault: ChatVault(loadKey: () async => Uint8List(32)),
    );
    settings = await SettingsController.load();
    settings.setAiProviderId('openai');
    settings.setAdminPlan('nova');
    client = _Client();
    tools = _Tools();
    screen = _Screen();
    now = DateTime(2026, 12, 16, 14);
  });

  tearDown(() async {
    agent?.dispose();
    agent = null;
    settings.dispose();
    await db.close();
  });

  const watching = AgentConfig(
    enabled: true,
    watching: true,
    watchExplained: true,
  );

  test('does nothing at all until it is switched on', () async {
    final agent = await start(
      const AgentConfig(
        watching: true,
        tasks: [AgentTask(id: 'a', prompt: 'x', everyMinutes: 15)],
      ),
    );
    await agent.tick();
    expect(client.requests, isEmpty);
    expect(screen.captures, isEmpty);

    agent.setEnabled(true);
    agent.allowed = false;
    await agent.tick();
    expect(client.requests, isEmpty, reason: '"No AI" wins');
  });

  test('watching needs the explanation first, and an island', () async {
    final agent = await start(const AgentConfig(enabled: true, island: false));
    agent.setWatching(true);
    expect(agent.watching, isFalse);

    agent.explainWatching();
    agent.setWatching(true);
    expect(agent.watching, isTrue);
    expect(agent.config.island, isTrue);

    agent.setIsland(false);
    expect(agent.watching, isFalse);
  });

  group('watching', () {
    test('tells what is worth telling and offers questions', () async {
      final agent = await start(watching);
      client.reply =
          '```json\n{"say": "The total is off by €10.", '
          '"questions": ["Which line is wrong?"]}\n```';
      await agent.tick();

      expect(client.requests.single.single.images, hasLength(1));
      expect(client.offered.single, isEmpty, reason: 'looking has no tools');
      expect(agent.notice?.text, 'The total is off by €10.');
      expect(agent.notice?.title, 'Chrome');
      expect(agent.suggestions, ['Which line is wrong?']);
      expect(store.config.updates.single.kind, AgentUpdateKind.screen);
      expect(agent.checksToday, 1);
      expect(jsonEncode(store.config.toJson()), isNot(contains('AQJk')));
    });

    test('waits its turn and skips a screen that did not change', () async {
      final agent = await start(watching);
      await agent.tick();
      await agent.tick();
      expect(screen.captures, hasLength(1));

      now = now.add(const Duration(minutes: 5));
      await agent.tick();
      expect(screen.captures, hasLength(2));
      expect(client.requests, hasLength(1));

      now = now.add(const Duration(minutes: 5));
      screen.shade = 160;
      await agent.tick();
      expect(client.requests, hasLength(2));
    });

    test('never pictures hidden, protected or luma windows', () async {
      final agent = await start(watching);
      for (final window in [
        _window('My vault - Bitwarden'),
        _window('New tab', program: 'KeePassXC'),
        _window('Administrator', program: ''),
        _window('luma', program: 'luma', isLuma: true),
      ]) {
        screen.front = window;
        await agent.tick();
      }
      expect(screen.captures, isEmpty);
      expect(client.requests, isEmpty);

      screen.front = _window('My vault - Bitwarden');
      await agent.ask('What is this?', look: true);
      expect(screen.captures, isEmpty, reason: 'not when asked either');
      expect(agent.replyFailed, isTrue);
    });

    test('a hidden or luma window anywhere stops the whole screen', () async {
      final agent = await start(watching.copyWith(wholeScreen: true));
      screen.others = [_window('Online bank')];
      await agent.tick();
      expect(screen.captures, isEmpty);

      screen.others = [_window('luma', program: 'luma', isLuma: true)];
      await agent.tick();
      expect(screen.captures.single.wholeScreen, isFalse);

      now = now.add(const Duration(minutes: 5));
      screen.others = const [];
      await agent.tick();
      expect(screen.captures.last.wholeScreen, isTrue);
    });

    test('stops when away, paused, or out of checks for the day', () async {
      final agent = await start(watching.copyWith(checksPerDay: 1));
      screen.away = const Duration(minutes: 4);
      await agent.tick();
      screen.away = Duration.zero;
      agent.snooze(const Duration(hours: 1));
      expect(agent.pause, AgentPause.snoozed);
      await agent.tick();
      expect(screen.captures, isEmpty);

      now = now.add(const Duration(hours: 1, minutes: 1));
      await agent.tick();
      expect(client.requests, hasLength(1));
      expect(agent.pause, AgentPause.dailyLimit);

      now = now.add(const Duration(minutes: 10));
      screen.shade = 200;
      await agent.tick();
      expect(client.requests, hasLength(1));

      now = now.add(const Duration(days: 1));
      await agent.tick();
      expect(client.requests, hasLength(2));
    });

    test('rests after the AI limit is reached', () async {
      final agent = await start(watching);
      client.error = AiRateLimitError('limit');
      await agent.tick();
      expect(agent.pause, AgentPause.problem);
      expect(agent.problem, 'limit');

      client.error = null;
      now = now.add(const Duration(minutes: 30));
      screen.shade = 200;
      await agent.tick();
      expect(client.requests, hasLength(1));

      now = now.add(const Duration(minutes: 31));
      await agent.tick();
      expect(client.requests, hasLength(2));
      expect(agent.problem, isNull);
    });

    test('needs a plan with files', () async {
      settings.setAdminPlan('core');
      final agent = await start(watching);
      await agent.tick();
      expect(client.requests, isEmpty);
      expect(agent.problem, currentL.agentScreenNeedsPlan);
    });
  });

  test('tasks report news once, with reading tools only', () async {
    final agent = await start(const AgentConfig(enabled: true));
    agent.addTask('Say when the trailer is out', 60);
    client.reply = 'NOTHING.';
    await agent.tick();
    expect(client.offered.single, ['search_notes']);
    expect(agent.notice, isNull);

    await agent.tick();
    expect(client.requests, hasLength(1), reason: 'not due yet');

    now = now.add(const Duration(hours: 1));
    client.reply = 'The trailer came out today.';
    await agent.tick();
    expect(agent.notice?.text, 'The trailer came out today.');
    expect(agent.config.tasks.single.lastFinding, 'The trailer came out today.');

    now = now.add(const Duration(hours: 1));
    await agent.tick();
    expect(
      client.requests.last.single.text,
      contains('You last told them: The trailer came out today.'),
    );
  });

  test('announces an event once, without asking a model', () async {
    final start0 = now.add(const Duration(minutes: 9));
    final agent = await start(
      const AgentConfig(enabled: true),
      events: Stream.value([
        EventRecord(
          id: 1,
          title: 'Dentist',
          description: null,
          location: null,
          start: start0,
          end: start0.add(const Duration(hours: 1)),
          allDay: false,
          color: 0xFF57D9A3,
          recurrence: Recurrence.none,
          recurrenceEnd: null,
          reminderMinutes: null,
          createdAt: now,
        ),
      ]),
    );
    await pumpEventQueue();
    await agent.tick();
    expect(agent.notice?.title, 'Dentist');
    agent.dismissNotice();
    await agent.tick();
    expect(agent.notice, isNull);
    expect(client.requests, isEmpty);
  });

  group('asking', () {
    test('sends the screen along without keeping it', () async {
      final agent = await start(
        const AgentConfig(enabled: true, watchExplained: true),
      );
      client.reply = 'An invoice.';
      await agent.ask('What is this?', look: true);

      expect(agent.reply, 'An invoice.');
      expect(agent.busy, isFalse);
      final asked = client.requests.single.last;
      expect(asked.text, 'What is this?');
      expect(asked.images.single.data, base64Encode([1, 2, 100]));
      final saved = await chats.loadMessages(agent.conversationId!);
      expect([for (final m in saved) m.content], [
        'What is this?',
        'An invoice.',
      ]);
      expect(saved.first.metadataJson, isNull);

      await agent.ask('And now?');
      expect(client.requests.last.expand((turn) => turn.images), isEmpty);
    });

    test('refuses screen capture until watchExplained consent is recorded', () async {
      final agent = await start(
        const AgentConfig(enabled: true, watching: true, watchExplained: false),
      );
      expect(agent.watching, isFalse);
      await agent.tick();
      expect(screen.captures, isEmpty);

      await agent.ask('What is on my screen?', look: true);
      expect(screen.captures, isEmpty);
      expect(agent.replyFailed, isTrue);
    });

    test('an answered update joins the conversation', () async {
      final agent = await start(const AgentConfig(enabled: true));
      agent.addTask('Trailer', 60);
      client.reply = 'It is out.';
      await agent.tick();
      client.reply = 'Here you go.';
      await agent.ask('Show me');

      final saved = await chats.loadMessages(agent.conversationId!);
      expect(saved.map((m) => m.role), ['assistant', 'user', 'assistant']);
      expect(saved.first.content, 'Trailer\n\nIt is out.');
      expect(agent.notice, isNull);
      expect(
        (await chats.loadConversation(agent.conversationId!))?.title,
        'Show me',
      );
    });

    test('a long silence starts a new conversation', () async {
      final agent = await start(const AgentConfig(enabled: true));
      client.reply = 'Hi';
      await agent.ask('Hello');
      final first = agent.conversationId;
      now = now.add(const Duration(hours: 1));
      await agent.ask('Still here');
      expect(agent.conversationId, first);
      now = now.add(const Duration(hours: 9));
      await agent.ask('Good morning');
      expect(agent.conversationId, isNot(first));
    });
  });

  test('reads only well-formed looks and findings', () {
    expect(AgentLook.parse('I cannot help').say, isNull);
    expect(AgentLook.parse('{"say": 4, "questions": "x"}').questions, isEmpty);
    expect(
      AgentLook.parse('{"say": "", "questions": ["a","b","c","d"]}').questions,
      hasLength(3),
    );
    expect(agentFinding('**NOTHING**'), isNull);
    expect(agentFinding('Nothing'), isNull);
    expect(agentFinding('Nothing left in stock.'), isNotNull);
  });

  test('settings survive a round trip, and a broken file means off', () {
    final config = watching.copyWith(
      tasks: [
        AgentTask(id: 'a', prompt: 'x', everyMinutes: 15, lastRun: now),
      ],
      hiddenWords: ['secret'],
      islandX: 0.2,
    );
    expect(
      jsonEncode(
        AgentConfig.fromJson(
          jsonDecode(jsonEncode(config.toJson())) as Map<String, dynamic>,
        ).toJson(),
      ),
      jsonEncode(config.toJson()),
    );
    expect(const AgentConfig().enabled, isFalse);
    expect(const AgentConfig().watching, isFalse);
  });

  test('shotOf refuses a black picture', () {
    expect(shotOf(Uint8List(64 * 64 * 4), 64, 64), isNull);
    final grey = Uint8List(64 * 64 * 4)..fillRange(0, 64 * 64 * 4, 120);
    final shot = shotOf(grey, 64, 64)!;
    expect(shot.signature.toSet(), {120});
    expect(shot.jpeg.take(2), [0xFF, 0xD8]);
  });

  test('reads a real window on Windows', () {
    final reader = WindowsScreenReader();
    expect(reader.idle(), greaterThanOrEqualTo(Duration.zero));
    for (final window in reader.visible()) {
      expect(window.title, isNotEmpty);
    }
  }, skip: !Platform.isWindows);
}
