import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:luma/features/chat/ai_key_store.dart';
import 'package:luma/features/chat/ai_tools.dart';
import 'package:luma/features/chat/assistant_files.dart';
import 'package:luma/features/chat/chat_controller.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/features/chat/providers/openai_client.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/sync/sync_service.dart';

class _Keys implements AiKeyStore {
  @override
  Future<String?> readKey(String providerId) async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends ChangeNotifier implements SyncService {
  Map<String, bool>? modes = {};
  @override
  Future<AiServerStatus?> aiStatus() async => modes == null
      ? null
      : AiServerStatus.fromJson({'imageInputModes': modes});
  @override
  bool get serverReady => true;
  @override
  String? get serverUrl => 'https://luma.example';
  @override
  String? get authToken => 'test';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tools implements AiToolRegistry {
  @override
  List<AiToolDefinition> get schemas => const [];
  @override
  List<AiToolDefinition> get localAssistantSchemas => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client extends AiClient {
  List<AiTurn> turns = [];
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
    turns = history;
    return const AiChatResult(text: 'Done');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ChatDatabase db;
  late ChatRepository repo;
  late SettingsController settings;
  late _Sync sync;
  late _Client client;
  late ChatController controller;
  late AssistantAttachment picture;
  late int chat;

  setUp(() async {
    db = ChatDatabase(NativeDatabase.memory());
    repo = ChatRepository(db);
    settings = await SettingsController.load();
    settings.setAdminPlan('nova');
    settings.setAiProviderId('google');
    settings.setAiMode('normal');
    sync = _Sync();
    client = _Client();
    controller = ChatController(
      repository: repo,
      keyStore: _Keys(),
      tools: _Tools(),
      settings: settings,
      syncService: sync,
      clientOverride: client,
    );
    picture = AssistantAttachment(
      name: 'luma-paste-1.png',
      mimeType: 'image/png',
      base64Data: base64Encode(img.encodePng(img.Image(width: 2, height: 2))),
      localPath: 'luma-paste-1.png',
    );
    chat = await repo.createConversation();
  });

  tearDown(() async {
    controller.dispose();
    sync.dispose();
    settings.dispose();
    await db.close();
  });

  int used(String mode) => settings.modelUsage['google:$mode'] ?? 0;

  test('a blind mode hands a picture to one that can see it', () async {
    sync.modes = {'normal': false, 'smarter': true, 'smartest': true};
    final before = used('smarter');
    await controller.sendMessage(
      chat,
      'what does it say',
      attachments: [picture],
    );
    expect(client.turns.last.images, hasLength(1));
    expect(used('smarter'), before + 1);

    await controller.sendMessage(chat, 'and the second line?');
    expect(client.turns.expand((t) => t.images), hasLength(1));
    expect(used('smarter'), before + 2);
  });

  test('a turn without pictures stays on the selected mode', () async {
    sync.modes = {'normal': false, 'smarter': true};
    final before = used('normal');
    await controller.sendMessage(chat, 'hello');
    expect(used('normal'), before + 1);
  });

  test('an unread status still sends the picture', () async {
    sync.modes = null;
    await controller.sendMessage(chat, 'read this', attachments: [picture]);
    expect(client.turns.last.images, hasLength(1));
  });

  test('with no mode that sees, the model is told why', () async {
    sync.modes = {'normal': false};
    await controller.sendMessage(chat, 'read this', attachments: [picture]);
    expect(client.turns.last.images, isEmpty);
    expect(client.turns.last.text, contains('model menu'));
  });

  test('own Gemini and OpenRouter keys can take pictures', () async {
    settings.setAiProviderId('gemini');
    expect(await controller.supportsImageInput(), isTrue);
    expect(openRouterModelSeesImages(null), isTrue);
    expect(openRouterModelSeesImages('anthropic/claude-sonnet-5'), isTrue);
    expect(openRouterModelSeesImages('openai/gpt-oss-120b'), isFalse);
    expect(openRouterModelSeesImages('deepseek/deepseek-v3.2'), isFalse);
  });

  test('a picture over 4 MB is scaled down instead of left out', () async {
    final directory = await Directory.systemTemp.createTemp('luma_big_');
    addTearDown(() => directory.delete(recursive: true));
    final random = Random(1);
    final noise = img.Image(width: 2800, height: 600);
    for (final pixel in noise) {
      pixel.setRgb(
        random.nextInt(256),
        random.nextInt(256),
        random.nextInt(256),
      );
    }
    final file = File('${directory.path}/big.png')
      ..writeAsBytesSync(img.encodePng(noise));
    expect(file.lengthSync(), greaterThan(4 * 1024 * 1024));
    final attachment = await AssistantAttachment.fromFile(file);
    expect(attachment.isImage, isTrue);
    expect(attachment.mimeType, 'image/jpeg');
    attachment.validate();
  });
}
