import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:luma/features/chat/ai_key_store.dart';
import 'package:luma/features/chat/ai_tools.dart';
import 'package:luma/features/chat/assistant_compose_mode.dart';
import 'package:luma/features/chat/assistant_files.dart';
import 'package:luma/features/chat/chat_controller.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/file_convert_tool.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/features/converter/file_conversion.dart';
import 'package:luma/features/converter/media/ffmpeg_service.dart';
import 'package:luma/settings/settings_controller.dart';

// Compare with the separate server package without adding it to the app dependencies.
// ignore: avoid_relative_lib_imports
import '../server/lib/assistant_files.dart' as server;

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

class _Client extends AiClient {
  List<AiTurn> turns = [];
  List<AiToolDefinition> schemas = [];
  Future<void> Function(AiToolExecutor)? action;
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
    schemas = tools;
    await action?.call(executeTool);
    onText?.call('Done');
    return const AiChatResult(text: 'Done');
  }
}

Uint8List _png() {
  final image = img.Image(width: 4, height: 3, numChannels: 4);
  img.fill(image, color: img.ColorRgba8(200, 30, 30, 128));
  return img.encodePng(image);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('luma_convert_file_');
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });

  group('FileConversion', () {
    test('knows each tool\'s inputs and never offers the source format', () {
      expect(FileConversion.kindOf('song.WAV'), ConversionKind.audio);
      expect(FileConversion.kindOf('clip.mkv'), ConversionKind.video);
      expect(
        FileConversion.kindOf('house.litematic'),
        ConversionKind.schematic,
      );
      expect(FileConversion.kindOf('photo.jpeg'), ConversionKind.picture);
      expect(FileConversion.kindOf('notes.txt'), isNull);

      expect(FileConversion.targetsFor('song.wav'), isNot(contains('wav')));
      expect(FileConversion.targetsFor('song.wav'), contains('mp3'));
      expect(FileConversion.targetsFor('photo.jpeg'), isNot(contains('jpg')));
      expect(FileConversion.targetsFor('logo.svg'), isNot(contains('svg')));
      expect(FileConversion.targetsFor('house.schem'), contains('litematic'));
      // A video can also lose its picture and become any audio format.
      expect(
        FileConversion.targetsFor('clip.mp4'),
        containsAll(['webm', 'm4a', 'mp3', 'wav']),
      );
      expect(FileConversion.hasQualityChoice('clip.mp4', 'mp3'), isTrue);
      expect(FileConversion.hasQualityChoice('clip.mp4', 'webm'), isFalse);
    });

    test('converts a picture in Dart, with no ffmpeg', () async {
      final input = File('${directory.path}/red.png')..writeAsBytesSync(_png());
      final output = '${directory.path}/red.jpg';
      final result = await FileConversion.convert(
        sourceName: 'red.png',
        target: 'jpeg',
        inputPath: input.path,
        outputPath: output,
      );
      expect(result.extension, 'jpg');
      final decoded = img.decodeJpg(File(output).readAsBytesSync());
      expect(decoded?.width, 4);
      expect(decoded?.height, 3);
    });

    test('refuses a target the file cannot become', () async {
      expect(
        () => FileConversion.convert(
          sourceName: 'song.wav',
          target: 'png',
          inputPath: 'unused',
          outputPath: '${directory.path}/x.png',
        ),
        throwsFormatException,
      );
    });
  });

  group('attachments', () {
    test(
      'audio, video and schematics stay on disk and out of the prompt',
      () async {
        final file = File('${directory.path}/My Song.flac')
          ..writeAsBytesSync(List.filled(2048, 7));
        final attachment = await AssistantAttachment.fromFile(file);
        expect(attachment.isLocalFile, isTrue);
        expect(attachment.isImage, isFalse);
        expect(attachment.text, isNull);
        expect(attachment.base64Data, isNull);
        expect(attachment.sizeBytes, 2048);
        attachment.validate();

        final prompt = attachment.promptText;
        expect(prompt, contains('name="My Song.flac"'));
        expect(prompt, contains('format="flac"'));
        expect(prompt, contains('convert_file'));
        expect(prompt, contains('mp3'));
        expect(prompt, isNot(contains(directory.path)));

        final restored = AssistantAttachment.fromJson(
          jsonDecode(jsonEncode(attachment.toJson())) as Map<String, dynamic>,
        );
        expect(restored.isLocalFile, isTrue);
        expect(restored.localPath, attachment.localPath);
      },
    );

    test(
      'a picture over 4 MB becomes a local file instead of failing',
      () async {
        final file = File('${directory.path}/big.png')
          ..writeAsBytesSync(Uint8List(4 * 1024 * 1024 + 1));
        final attachment = await AssistantAttachment.fromFile(file);
        expect(attachment.isLocalFile, isTrue);
        expect(attachment.isConvertible, isTrue);
      },
    );

    test(
      'small pictures are still sent as images, with their path kept',
      () async {
        final file = File('${directory.path}/red.png')
          ..writeAsBytesSync(_png());
        final attachment = await AssistantAttachment.fromFile(file);
        expect(attachment.isImage, isTrue);
        expect(attachment.localPath, isNotNull);
        expect(attachment.asLocalFile().isLocalFile, isTrue);
        expect(attachment.promptText, isNot(contains(directory.path)));
      },
    );
  });

  group('convert_file', () {
    late ChatDatabase db;
    late ChatRepository repo;
    late AssistantArtifactStore store;

    setUp(() {
      db = ChatDatabase(NativeDatabase.memory());
      repo = ChatRepository(db);
      store = AssistantArtifactStore(
        repo,
        directory: () async => Directory('${directory.path}/artifacts'),
      );
    });
    tearDown(() => db.close());

    test(
      'converts a picture attachment from its bytes when the original is gone',
      () async {
        final chat = await repo.createConversation();
        final converter = AssistantFileConverter(store);
        final result = await converter.execute(
          chat,
          {'file_name': 'red.png', 'target_format': 'bmp'},
          [
            AssistantAttachment(
              name: 'red.png',
              mimeType: 'image/png',
              base64Data: base64Encode(_png()),
              localPath: '${directory.path}/moved-away.png',
            ),
          ],
        );
        expect(result['status'], 'created');
        expect(result['name'], 'red.bmp');
        final artifact = result['artifact'] as Map<String, dynamic>;
        expect(File(artifact['path'] as String).readAsBytesSync().take(2), [
          0x42,
          0x4D,
        ]);
        expect((await repo.watchArtifacts().first).single.name, 'red.bmp');
      },
    );

    test('explains a wrong name, a wrong format and a vanished file', () async {
      final chat = await repo.createConversation();
      final converter = AssistantFileConverter(store);
      final wav = AssistantAttachment(
        name: 'song.wav',
        mimeType: AssistantAttachment.localFileMimeType,
        localPath: '${directory.path}/song.wav',
      );
      final wrongName = await converter.execute(
        chat,
        {'file_name': 'other.wav', 'target_format': 'mp3'},
        [wav],
      );
      expect(wrongName['status'], 'needs_info');
      expect(wrongName['message'], contains('song.wav'));

      final wrongFormat = await converter.execute(
        chat,
        {'file_name': 'song.wav', 'target_format': 'png'},
        [wav],
      );
      expect(wrongFormat['status'], 'invalid');

      final gone = await converter.execute(
        chat,
        {'file_name': 'song.wav', 'target_format': 'mp3'},
        [wav],
      );
      expect(gone['status'], 'unavailable');
      expect(await repo.watchArtifacts().first, isEmpty);
    });

    test(
      'a missing ffmpeg is reported and leaves no half-written file',
      () async {
        final chat = await repo.createConversation();
        File('${directory.path}/song.wav').writeAsBytesSync([1, 2, 3]);
        final converter = AssistantFileConverter(
          store,
          convert:
              ({
                required sourceName,
                required target,
                required outputPath,
                inputPath,
                bytes,
                quality = 1,
              }) async {
                File(outputPath).writeAsBytesSync([0]);
                throw const FfmpegException('ffmpeg was not found.');
              },
        );
        final result = await converter.execute(
          chat,
          {'file_name': 'song.wav', 'target_format': 'mp3'},
          [
            AssistantAttachment(
              name: 'song.wav',
              mimeType: AssistantAttachment.localFileMimeType,
              localPath: '${directory.path}/song.wav',
            ),
          ],
        );
        expect(result['status'], 'unavailable');
        expect(Directory('${directory.path}/artifacts').listSync(), isEmpty);
      },
    );

    test('the server treats it as a file tool', () {
      final body = <String, dynamic>{
        'tools': [
          {
            'function': {'name': 'convert_file'},
          },
        ],
      };
      expect(server.assistantRequestUsesFiles(body), isTrue);
      server.stripAssistantFileTools(body);
      expect(body.containsKey('tools'), isFalse);
    });
  });

  group('chat controller', () {
    late ChatDatabase db;
    late ChatRepository repo;
    late SettingsController settings;
    late _Client client;
    late ChatController controller;
    final calls =
        <({String source, String target, String? input, int quality})>[];

    setUp(() async {
      calls.clear();
      db = ChatDatabase(NativeDatabase.memory());
      repo = ChatRepository(db);
      settings = await SettingsController.load();
      settings.setAiProviderId('openai');
      settings.setAdminPlan('orbit');
      client = _Client();
      controller = ChatController(
        repository: repo,
        keyStore: _Keys(),
        tools: _Tools(),
        settings: settings,
        clientOverride: client,
        artifactStore: AssistantArtifactStore(
          repo,
          directory: () async => Directory('${directory.path}/artifacts'),
        ),
        convertFile:
            ({
              required sourceName,
              required target,
              required outputPath,
              inputPath,
              bytes,
              quality = 1,
            }) async {
              calls.add((
                source: sourceName,
                target: target,
                input: inputPath,
                quality: quality,
              ));
              File(outputPath).writeAsBytesSync([9, 9, 9]);
              return const ConversionResult(
                extension: 'mp3',
                mimeType: 'audio/mpeg',
              );
            },
      );
    });
    tearDown(() async {
      controller.dispose();
      settings.dispose();
      await db.close();
    });

    test(
      'offers convert_file only once a convertible file is attached',
      () async {
        final chat = await repo.createConversation();
        await controller.sendMessage(chat, 'hello');
        expect(client.schemas.any((t) => t.name == 'convert_file'), isFalse);

        final file = File('${directory.path}/voice memo.wav')
          ..writeAsBytesSync(List.filled(64, 1));
        final attachment = await AssistantAttachment.fromFile(file);
        Map<String, dynamic>? result;
        client.action = (execute) async {
          result = await execute('convert_file', {
            'file_name': 'voice memo.wav',
            'target_format': 'mp3',
            'quality': 'high',
          });
        };
        await controller.sendMessage(
          chat,
          'make this an mp3',
          attachments: [attachment],
        );

        expect(client.schemas.any((t) => t.name == 'convert_file'), isTrue);
        final sent = client.turns.map((t) => t.text).join('\n');
        expect(sent, contains('voice memo.wav'));
        expect(sent, isNot(contains(directory.path)));

        expect(calls.single.source, 'voice memo.wav');
        expect(calls.single.input, file.absolute.path);
        expect(calls.single.quality, 2);
        expect(result?['status'], 'created');
        expect(result?['name'], 'voice memo.mp3');
        expect(jsonEncode(result), isNot(contains(directory.path)));

        final artifacts = await repo.watchArtifacts().first;
        expect(artifacts.single.name, 'voice memo.mp3');
        final reply = (await repo.loadMessages(chat)).last;
        expect(reply.metadataJson, contains('voice memo.mp3'));

        // The file is still in the chat, so a later turn can convert it again.
        client.action = null;
        await controller.sendMessage(chat, 'and as ogg?');
        expect(client.schemas.any((t) => t.name == 'convert_file'), isTrue);
      },
    );

    test('plan mode does not offer it', () async {
      settings.setAdminPlan('nova');
      final chat = await repo.createConversation();
      final file = File('${directory.path}/a.wav')..writeAsBytesSync([1]);
      await controller.sendMessage(
        chat,
        'plan',
        mode: AssistantComposeMode.plan,
        attachments: [await AssistantAttachment.fromFile(file)],
      );
      expect(client.schemas.any((t) => t.name == 'convert_file'), isFalse);
    });
  });
}
