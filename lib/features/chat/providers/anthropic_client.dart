import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../l10n/current_l.dart';
import 'ai_client.dart';
import 'chat_event_stream.dart';

class _RawResponse {
  const _RawResponse({
    required this.text,
    required this.toolUses,
    required this.rawContent,
    this.usage,
  });
  final String text;
  final List<Map<String, dynamic>> toolUses;
  final List<Map<String, dynamic>> rawContent;
  final AiTokenUsage? usage;
}

/// Talks to Anthropic's Messages API directly from the device using the
/// user's own API key — never proxied through any luma server.
class AnthropicClient implements AiClient {
  AnthropicClient({this.model = defaultModel});

  static const _baseUrl = 'https://api.anthropic.com/v1/messages';
  static const _apiVersion = '2023-06-01';

  /// Used when the user hasn't picked a model on the API screen.
  static const defaultModel = 'claude-opus-5-5';

  /// Current models think before answering, and that thinking counts
  /// against this cap, so it has to leave room for both.
  static const _maxOutputTokens = 16000;
  static const _maxToolHops = 24;

  /// Models that accept the server-side fallback for refused requests.
  static const _fallbackModels = {
    'claude-fable-5-2',
    'claude-fable-5-1',
    'claude-opus-5-5',
    'claude-opus-5',
    'claude-sonnet-5-5',
  };

  final String model;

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
    final messages = <Map<String, dynamic>>[
      for (final t in history)
        {
          'role': t.role,
          'content': [
            {'type': 'text', 'text': t.promptText},
            for (final image in t.images)
              {
                'type': 'image',
                'source': {
                  'type': 'base64',
                  'media_type': image.mimeType,
                  'data': image.data,
                },
              },
          ],
        },
    ];
    final toolSchemas = [
      for (final t in tools)
        {
          'name': t.name,
          'description': t.description,
          'input_schema': t.parameters,
        },
    ];

    var hops = 0;
    String? metadataJson;
    AiTokenUsage? usage;
    while (true) {
      final res = await _send(
        apiKey: apiKey,
        messages: messages,
        systemPrompt: systemPrompt,
        tools: toolSchemas,
        onText: onText,
      );
      usage = addAiUsage(usage, res.usage);

      if (res.toolUses.isEmpty) {
        final text = res.text.isEmpty ? currentL.aiClientNoReply : res.text;
        return AiChatResult(
          text: text,
          metadataJson: metadataJson,
          usage: usage,
        );
      }

      hops++;
      if (hops > _maxToolHops) {
        return AiChatResult(
          text: res.text.isEmpty ? currentL.aiClientTooManySteps : res.text,
          metadataJson: metadataJson,
          usage: usage,
        );
      }

      messages.add({'role': 'assistant', 'content': res.rawContent});
      if (res.text.isNotEmpty) onCommentary?.call(res.text);
      onText?.call('');
      final toolResults = <Map<String, dynamic>>[];
      for (final toolUse in res.toolUses) {
        final name = toolUse['name'] as String;
        final input = (toolUse['input'] as Map?)?.cast<String, dynamic>() ?? {};
        final result = await executeTool(name, input);
        metadataJson ??= metadataFor(name, result);
        toolResults.add({
          'type': 'tool_result',
          'tool_use_id': toolUse['id'],
          'content': jsonEncode(result),
        });
      }
      messages.add({'role': 'user', 'content': toolResults});
    }
  }

  Future<_RawResponse> _send({
    required String apiKey,
    required List<Map<String, dynamic>> messages,
    required String systemPrompt,
    required List<Map<String, dynamic>> tools,
    required AiTextProgress? onText,
  }) async {
    final fallback = _fallbackModels.contains(model);
    final body = <String, dynamic>{
      'model': model,
      'max_tokens': _maxOutputTokens,
      if (fallback) 'fallbacks': 'default',
      'messages': messages,
      if (systemPrompt.isNotEmpty) 'system': systemPrompt,
      if (tools.isNotEmpty) 'tools': tools,
      if (onText != null) 'stream': true,
    };

    final client = http.Client();
    const timeout = Duration(minutes: 3);
    try {
      final request = http.Request('POST', Uri.parse(_baseUrl))
        ..headers.addAll({
          'x-api-key': apiKey,
          'anthropic-version': _apiVersion,
          if (fallback) 'anthropic-beta': 'server-side-fallback-2026-07-01',
          'content-type': 'application/json',
        })
        ..body = jsonEncode(body);
      final res = await client.send(request).timeout(timeout);
      final bytes = res.stream.timeout(timeout);
      if (res.statusCode == 200 &&
          res.headers['content-type']?.startsWith('text/event-stream') ==
              true) {
        return _parseResponse(await _readStream(bytes, onText));
      }
      final responseBody = await bytes.transform(utf8.decoder).join();
      if (res.statusCode == 401) {
        throw AiAuthError(currentL.aiClientKeyRejected('Anthropic'));
      }
      if (res.statusCode == 429) {
        throw AiRateLimitError(currentL.aiClientRateLimited);
      }
      if (res.statusCode != 200) {
        String message = currentL.aiClientApiError('Anthropic', res.statusCode);
        try {
          final decoded = jsonDecode(responseBody);
          if (decoded case {'error': {'message': final String detail}}) {
            message = detail;
          }
        } on FormatException {
          // Keep the generic message above.
        }
        throw AiApiError(message);
      }
      return _parseResponse(jsonDecode(responseBody) as Map<String, dynamic>);
    } on http.ClientException catch (e) {
      throw AiNetworkError(currentL.aiClientUnreachable('Anthropic', '$e'));
    } on TimeoutException catch (e) {
      throw AiNetworkError(currentL.aiClientUnreachable('Anthropic', '$e'));
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> _readStream(
    Stream<List<int>> bytes,
    AiTextProgress? onText,
  ) async {
    final content = <Map<String, dynamic>>[];
    final toolInput = <int, StringBuffer>{};
    final usage = <String, dynamic>{};
    String? servedModel;

    void publishText() {
      onText?.call(_visibleText(content).trimLeft());
    }

    await for (final data in chatEventData(bytes)) {
      final event = jsonDecode(data) as Map<String, dynamic>;
      switch (event['type']) {
        case 'message_start':
          final message = event['message'] as Map<String, dynamic>;
          servedModel = message['model'] as String?;
          if (message['usage'] case final Map<String, dynamic> counts) {
            usage.addAll(counts);
          }
        case 'content_block_start':
          final block = event['content_block'] as Map<String, dynamic>;
          content.add(block);
          if (block['type'] == 'text' &&
              (block['text'] as String? ?? '').isNotEmpty) {
            publishText();
          }
        case 'content_block_delta':
          final index = event['index'] as int;
          final block = content[index];
          final delta = event['delta'] as Map<String, dynamic>;
          switch (delta['type']) {
            case 'text_delta':
              block['text'] = '${block['text'] ?? ''}${delta['text']}';
              publishText();
            case 'input_json_delta':
              toolInput
                  .putIfAbsent(index, StringBuffer.new)
                  .write(delta['partial_json']);
            case 'thinking_delta':
              block['thinking'] =
                  '${block['thinking'] ?? ''}${delta['thinking']}';
            case 'signature_delta':
              block['signature'] = delta['signature'];
            case 'citations_delta':
              final citations =
                  block.putIfAbsent('citations', () => []) as List;
              citations.add(delta['citation']);
          }
        case 'content_block_stop':
          final index = event['index'] as int;
          final input = toolInput.remove(index);
          if (input != null && input.isNotEmpty) {
            content[index]['input'] = jsonDecode(input.toString());
          }
        case 'message_delta':
          if (event['usage'] case final Map<String, dynamic> counts) {
            usage.addAll(counts);
          }
        case 'error':
          final error = event['error'] as Map<String, dynamic>?;
          throw AiApiError(
            error?['message'] as String? ??
                currentL.aiClientApiError('Anthropic', 502),
          );
        case 'message_stop':
          return {'model': servedModel, 'content': content, 'usage': usage};
      }
    }
    throw http.ClientException('The response stream ended early.');
  }

  _RawResponse _parseResponse(Map<String, dynamic> decoded) {
    final content = (decoded['content'] as List).cast<Map<String, dynamic>>();
    return _RawResponse(
      text: _visibleText(content).trim(),
      toolUses: content.where((block) => block['type'] == 'tool_use').toList(),
      rawContent: content,
      usage: _usageFrom(decoded),
    );
  }

  static String _visibleText(List<Map<String, dynamic>> content) => content
      .where((block) => block['type'] == 'text')
      .map((block) => block['text'] as String? ?? '')
      .join('\n');

  AiTokenUsage? _usageFrom(Map<String, dynamic> decoded) {
    final usage = decoded['usage'];
    if (usage is! Map) return null;
    int count(String key) => (usage[key] as num?)?.toInt() ?? 0;
    final reported = decoded['model'];
    return AiTokenUsage(
      model: reported is String && reported.isNotEmpty ? reported : model,
      inputTokens: count('input_tokens'),
      outputTokens: count('output_tokens'),
      cacheReadTokens: count('cache_read_input_tokens'),
      cacheWriteTokens: count('cache_creation_input_tokens'),
    );
  }
}
