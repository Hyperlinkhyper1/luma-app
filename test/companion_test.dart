import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/agent/agent_config.dart';
import 'package:luma/features/chat/agent/assistant_agent.dart';
import 'package:luma/features/chat/ai_key_store.dart';
import 'package:luma/features/chat/ai_tools.dart';
import 'package:luma/features/chat/chat_controller.dart';
import 'package:luma/features/chat/companion/companion.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/live/reply_speaker.dart';
import 'package:luma/features/chat/memory/assistant_memory_repository.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/l10n/app_localizations_en.dart';
import 'package:luma/settings/settings_controller.dart';

import 'test_vault.dart';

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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client extends AiClient {
  final histories = <List<AiTurn>>[];
  final prompts = <String>[];
  final offered = <List<String>>[];
  Map<String, dynamic>? plan;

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
    histories.add([...history]);
    prompts.add(systemPrompt);
    offered.add([for (final tool in tools) tool.name]);
    if (plan case final plan?) await executeTool(Companion.toolName, plan);
    return const AiChatResult(text: 'Nice to know!');
  }
}

class _CompanionStore implements CompanionStore {
  String? state;
  bool broken = false;
  @override
  Future<String?> load() async =>
      broken ? throw const PrivateChatUnavailable() : state;
  @override
  Future<void> save(String value) async => state = value;
}

class _AgentStore implements AgentStore {
  AgentConfig config = const AgentConfig(enabled: true);
  @override
  Future<AgentConfig> load() async => config;
  @override
  Future<void> save(AgentConfig value) async => config = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final t = LEn();
  late Directory dir;
  late AssistantMemoryRepository memory;
  late _CompanionStore store;
  late DateTime now;

  Future<Companion> start() async {
    final companion = Companion(memory: memory, store: store, clock: () => now);
    await companion.init();
    return companion;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('luma_companion');
    memory = AssistantMemoryRepository(
      vault: testVault(),
      supportDirectoryProvider: () async => dir,
    );
    await memory.ready;
    store = _CompanionStore();
    now = DateTime(2026, 12, 22, 14);
  });
  tearDown(() async {
    memory.dispose();
    await dir.delete(recursive: true);
  });

  test('asks one new thing a day, and never the same twice', () async {
    final companion = await start();
    expect(companion.opener!.topic, CompanionTopic.name);

    companion.skip(companion.opener!);
    expect(companion.opener!.topic, CompanionTopic.occupation);
    companion.answered(companion.opener!);
    expect(companion.opener, isNull);

    now = now.add(const Duration(days: 1));
    final later = await start();
    expect(later.opener!.topic, CompanionTopic.interests);
    later.notNow();
    expect(later.opener, isNull);
    now = DateTime(2026, 12, 24, 7);
    expect(later.opener, isNotNull);
  });

  test('skips what the profile already says', () async {
    await memory.setProfile(
      const AssistantUserProfile(callMe: 'Sam', occupation: 'Student'),
    );
    expect((await start()).opener!.topic, CompanionTopic.interests);
  });

  test('is quiet when switched off, without memory, or unreadable', () async {
    final companion = await start();
    companion.setEnabled(false);
    expect(companion.opener, isNull);
    expect((await start()).enabled, isFalse);

    companion.setEnabled(true);
    await memory.setMemoryEnabled(false);
    expect(companion.opener, isNull);
    await memory.setMemoryEnabled(true);
    expect(companion.opener, isNotNull);

    store.broken = true;
    expect((await start()).opener, isNull);
  });

  test('comes back to things when they are due, by day', () async {
    final companion = await start();
    expect(
      companion.execute({
        'question': 'How did the exam go?',
        'when': '2026-12-23T23:30',
        'known': ['learning', 'nonsense'],
      })['status'],
      'planned',
    );
    expect(companion.checkIns.single.due, DateTime(2026, 12, 24, 9));
    expect(companion.opener!.topic, CompanionTopic.name);

    now = DateTime(2026, 12, 24, 10);
    expect(companion.opener!.text(t), 'How did the exam go?');
    expect(companion.takeAnnouncement(), isTrue);
    expect(companion.takeAnnouncement(), isFalse);

    now = DateTime(2027, 2);
    expect(companion.opener!.checkIn, isNull, reason: 'too long ago');
  });

  test('refuses plans that make no sense', () async {
    final companion = await start();
    for (final input in [
      <String, dynamic>{},
      {'question': 'x'},
      {'question': 'x', 'when': '2020-01-01T10:00'},
      {'question': 'x', 'when': '2030-01-01T10:00'},
      {'question': 'x' * 300, 'when': '2026-12-25T10:00'},
      {'question': 7, 'when': 7, 'known': 7},
    ]) {
      expect(companion.execute(input)['status'], 'invalid', reason: '$input');
    }
    for (var i = 0; i < Companion.maxCheckIns + 3; i++) {
      companion.execute({'question': 'q$i', 'when': '2026-12-25T10:00'});
    }
    expect(companion.checkIns, hasLength(Companion.maxCheckIns));
  });

  group('on the Assistant tab', () {
    late ChatDatabase db;
    late ChatRepository chats;
    late SettingsController settings;
    late _Client client;
    late _AgentStore config;
    late Companion companion;
    late AssistantAgent agent;
    late ChatController controller;

    Future<void> open({ChatVault? vault}) async {
      db = ChatDatabase(NativeDatabase.memory());
      chats = ChatRepository(
        db,
        vault: vault ?? ChatVault(loadKey: () async => Uint8List(32)),
      );
      settings = await SettingsController.load();
      settings.setAiProviderId('openai');
      settings.setAdminPlan('nova');
      client = _Client();
      config = _AgentStore();
      companion = Companion(memory: memory, store: store, clock: () => now);
      agent = AssistantAgent(
        chats: chats,
        settings: settings,
        createController: (keys) => controller = ChatController(
          repository: chats,
          keyStore: keys!,
          tools: _Tools(),
          settings: settings,
          memory: memory,
          companion: companion,
          clientOverride: client,
        ),
        loadKeys: () async => _Keys(),
        store: config,
        speaker: SilentReplySpeaker(),
        companion: companion,
        clock: () => now,
      );
      await agent.init();
      addTearDown(() async {
        agent.dispose();
        settings.dispose();
        await db.close();
      });
    }

    test('an answer follows the question, in a private conversation', () async {
      await open();
      final opener = agent.opener!;
      expect(client.histories, isEmpty, reason: 'asking costs nothing');

      await agent.ask('Call me Sam', answering: opener);
      final turn = client.histories.single.single;
      expect(turn.text, 'Call me Sam');
      expect(turn.context, contains(t.companionAskName));
      expect(client.prompts.single, contains('get to know them'));
      expect(client.offered.single, contains(Companion.toolName));
      expect(agent.opener, isNull);
      expect(await chats.isPrivate(agent.conversationId!), isTrue);
      expect(await chats.watchConversations().first, isEmpty);
    });

    test('an ordinary chat stays an ordinary chat', () async {
      await open();
      await agent.ask('Hi');
      final id = await chats.createConversation();
      await controller.sendMessage(id, 'Hello');
      expect(client.prompts.last, isNot(contains('get to know them')));
      expect(client.offered.last, isNot(contains(Companion.toolName)));
    });

    test('a check-in is announced without giving it away', () async {
      await open();
      client.plan = {
        'question': 'How was the interview?',
        'when': '2026-12-23T18:00',
      };
      await agent.ask('I have an interview tomorrow');
      client.plan = null;
      final id = agent.conversationId;

      now = DateTime(2026, 12, 23, 18, 1);
      await agent.tick();
      expect(agent.notice!.kind, AgentUpdateKind.checkIn);
      expect(agent.notice!.text, isNot(contains('interview')));
      expect('${config.config.toJson()}', isNot(contains('interview')));

      agent.restConversation();
      expect(agent.conversationId, isNull);
      final opener = agent.opener!;
      expect(opener.text(t), 'How was the interview?');
      await agent.ask('Great!', answering: opener);
      expect(agent.conversationId, isNot(id));
      final turn = client.histories.last.single;
      expect(turn.text, 'Great!');
      expect(turn.context, contains('How was the interview?'));
      expect(agent.notice, isNull);
      expect(companion.checkIns, isEmpty);
    });

    test('says so when it cannot be kept private, and sends nothing', () async {
      await open(vault: ChatVault(loadKey: () async => throw StateError('x')));
      await agent.ask('Something private');
      expect(agent.askProblem, contains('secure storage'));
      expect(client.histories, isEmpty);
      expect(await db.select(db.chatMessages).get(), isEmpty);
    });

    test('deleting the conversations forgets the plans too', () async {
      await open();
      client.plan = {'question': 'And?', 'when': '2026-12-25T10:00'};
      await agent.ask('Hi');
      expect(companion.checkIns, hasLength(1));
      await agent.deleteConversations();
      expect(agent.conversationId, isNull);
      expect(companion.checkIns, isEmpty);
      expect(await db.select(db.chatMessages).get(), isEmpty);
    });
  });
}
