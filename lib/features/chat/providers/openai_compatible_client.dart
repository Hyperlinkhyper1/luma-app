import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../l10n/current_l.dart';
import '../../../sync/server_access.dart';
import 'ai_client.dart';
import 'chat_event_stream.dart';

/// Shared implementation for providers that speak the OpenAI-style
/// `/chat/completions` wire format (OpenAI itself, Mistral's La Plateforme,
/// and others that copy the same shape). Only the base URL and default model
/// differ between them — see [OpenAiClient] / [MistralClient].
class OpenAiCompatibleClient implements AiClient {
  OpenAiCompatibleClient({
    required this.baseUrl,
    required this.defaultModel,
    required this.providerLabel,
    this.maxOutputTokens = 1024,
    this.reasoningEffort,
    this.disableResponseStorage = false,
    this.viaLumaServer = false,
    this.maxTokensField = 'max_tokens',
    this.extraHeaders = const {},
    this.timeout = const Duration(seconds: 120),
    this.extraBody = const {},
  });

  final String baseUrl;
  final String defaultModel;

  /// Used only in error messages, e.g. "OpenAI rejected the API key.".
  final String providerLabel;
  final int maxOutputTokens;

  /// Sent as `reasoning_effort` ("low"/"medium"/"high") on every request,
  /// for providers/models that support a thinking-effort knob (currently
  /// only Gemini, via [GoogleClient]'s Pulsar mode). Omitted from the
  /// request body entirely when null, so providers that don't recognize
  /// the field never see it.
  final String? reasoningEffort;

  /// Sends the OpenAI Chat Completions `store` flag explicitly. This is a
  /// request-level storage control; provider-level Zero Data Retention still
  /// has to be enabled for the API organization.
  final bool disableResponseStorage;

  /// True for the subclasses that route through the luma server's shared-key
  /// proxy ([MistralProxyClient], [GoogleProxyClient]) rather than straight
  /// to the provider. Those requests only leave the device once the account
  /// is approved — see [GatedServerClient].
  final bool viaLumaServer;

  /// The request field the output cap goes in. OpenAI's reasoning models
  /// only accept `max_completion_tokens`; everyone else takes `max_tokens`.
  final String maxTokensField;

  /// Added to every request, e.g. OpenRouter's app-attribution header.
  final Map<String, String> extraHeaders;

  /// Reasoning models can think for a while before the first token, so a
  /// short timeout turns a slow answer into a failure.
  final Duration timeout;

  /// Added to every request body, e.g. the luma server's `luma_effort`.
  final Map<String, Object> extraBody;

  static const _maxToolHops = 24;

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
      if (systemPrompt.isNotEmpty) {'role': 'system', 'content': systemPrompt},
      for (final t in history)
        {
          'role': t.role,
          'content': t.images.isEmpty
              ? t.promptText
              : [
                  {'type': 'text', 'text': t.promptText},
                  for (final image in t.images)
                    {
                      'type': 'image_url',
                      'image_url': {
                        'url': 'data:${image.mimeType};base64,${image.data}',
                      },
                    },
                ],
        },
    ];
    final toolSchemas = [
      for (final t in tools)
        {
          'type': 'function',
          'function': {
            'name': t.name,
            'description': t.description,
            'parameters': t.parameters,
          },
        },
    ];

    var hops = 0;
    String? metadataJson;
    AiTokenUsage? usage;
    while (true) {
      final response = await _send(apiKey, messages, toolSchemas, onText);
      usage = addAiUsage(usage, _usageFrom(response));
      final choices = response['choices'] as List;
      final choice = choices.first as Map<String, dynamic>;
      final message = choice['message'] as Map<String, dynamic>;
      final cutOff = choice['finish_reason'] == 'length';
      final toolCalls =
          (message['tool_calls'] as List?)?.cast<Map<String, dynamic>>() ??
          const [];

      if (toolCalls.isEmpty) {
        final text = (message['content'] as String?)?.trim() ?? '';
        return AiChatResult(
          text: text.isEmpty ? currentL.aiClientNoReply : text,
          metadataJson: metadataJson,
          usage: usage,
        );
      }

      hops++;
      if (hops > _maxToolHops) {
        return AiChatResult(
          text: currentL.aiClientTooManySteps,
          metadataJson: metadataJson,
          usage: usage,
        );
      }

      messages.add({
        'role': 'assistant',
        'content': message['content'],
        'tool_calls': toolCalls,
        if (message['reasoning_details'] case final List details)
          'reasoning_details': details,
      });
      if (message['content'] case final String text
          when text.trim().isNotEmpty) {
        onCommentary?.call(text.trim());
      }
      onText?.call('');
      for (final call in toolCalls) {
        final fn = call['function'] as Map<String, dynamic>;
        final name = fn['name'] as String;
        final args = decodeToolArguments(fn['arguments']);
        final result = args == null
            ? unreadableToolCallResult(cutOff: cutOff)
            : await executeTool(name, args);
        metadataJson ??= metadataFor(name, result);
        messages.add({
          'role': 'tool',
          'tool_call_id': call['id'],
          'content': jsonEncode(result),
        });
      }
    }
  }

  /// Extracts a human-readable error message from an error response body —
  /// either the OpenAI shape `{"error": {"message": ...}}`, the sync
  /// server's `{"error": code, "message": ...}`, or Google's OpenAI-compat
  /// endpoint, which wraps that same object shape in a top-level JSON
  /// array (`[{"error": {...}}]`) — easy to miss since every other
  /// provider here returns a bare object.
  static String? _messageFromBody(String body) {
    try {
      final decoded = jsonDecode(body);
      final obj = decoded is List && decoded.isNotEmpty
          ? decoded.first
          : decoded;
      if (obj is Map) {
        final err = obj['error'];
        if (err is Map && err['message'] is String) {
          return err['message'] as String;
        }
        if (obj['message'] is String) return obj['message'] as String;
      }
    } catch (_) {}
    return null;
  }

  /// A tool call's arguments as a map, or null when they are not a JSON
  /// object. Running the tool with `{}` instead used to answer a cut-off
  /// or garbled call with an unrelated "file_id is required", which weaker
  /// models then retried the same way.
  @visibleForTesting
  static Map<String, dynamic>? decodeToolArguments(Object? raw) {
    if (raw == null) return {};
    if (raw is Map) return raw.cast<String, dynamic>();
    if (raw is! String) return null;
    if (raw.trim().isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  /// What the model is told instead of running a call whose arguments could
  /// not be read. A reply that hit the output limit mid-call is the usual
  /// cause, and the fix is a smaller call, not the same one again.
  @visibleForTesting
  static Map<String, dynamic> unreadableToolCallResult({
    required bool cutOff,
  }) => {
    'status': 'invalid',
    'message': cutOff
        ? 'This tool call was cut off at the output limit before its '
              'arguments were complete, so nothing was run. Send the same '
              'change in smaller pieces, such as one section, two or three '
              'slides, or about 30 rows per call.'
        : 'The tool arguments were not a valid JSON object, so nothing was '
              'run. Call the tool again with valid JSON, escaping quotes and '
              'newlines inside strings.',
  };

  Future<Map<String, dynamic>> _send(
    String apiKey,
    List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>> tools,
    AiTextProgress? onText,
  ) async {
    final body = <String, dynamic>{
      'model': defaultModel,
      'messages': messages,
      maxTokensField: maxOutputTokens,
      if (tools.isNotEmpty) 'tools': tools,
      if (reasoningEffort != null) 'reasoning_effort': reasoningEffort,
      if (disableResponseStorage) 'store': false,
      ...extraBody,
      if (onText != null) 'stream': true,
      if (onText != null && !viaLumaServer)
        'stream_options': {'include_usage': true},
    };

    final client = viaLumaServer ? GatedServerClient() : http.Client();
    try {
      final request = http.Request('POST', Uri.parse(baseUrl))
        ..headers.addAll({
          'Authorization': 'Bearer $apiKey',
          'Content-Type': 'application/json',
          ...extraHeaders,
        })
        ..body = jsonEncode(body);
      final res = await client.send(request).timeout(timeout);
      final bytes = res.stream.timeout(timeout);
      if (res.statusCode == 200 &&
          res.headers['content-type']?.startsWith('text/event-stream') ==
              true) {
        return await _readStream(bytes, onText);
      }
      final responseBody = await bytes.transform(utf8.decoder).join();
      if (res.statusCode == 401) {
        throw AiAuthError(currentL.aiClientKeyRejected(providerLabel));
      }
      if (res.statusCode == 429) {
        throw AiRateLimitError(
          _messageFromBody(responseBody) ?? currentL.aiClientRateLimited,
        );
      }
      if (res.statusCode != 200) {
        throw AiApiError(
          _messageFromBody(responseBody) ??
              currentL.aiClientApiError(providerLabel, res.statusCode),
        );
      }
      return jsonDecode(responseBody) as Map<String, dynamic>;
    } on ServerAccessDeniedException catch (e) {
      throw AiAuthError(e.message);
    } on http.ClientException catch (e) {
      throw AiNetworkError(currentL.aiClientUnreachable(providerLabel, '$e'));
    } on TimeoutException catch (e) {
      throw AiNetworkError(currentL.aiClientUnreachable(providerLabel, '$e'));
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> _readStream(
    Stream<List<int>> bytes,
    AiTextProgress? onText,
  ) async {
    final text = StringBuffer();
    final calls = <int, Map<String, dynamic>>{};
    final reasoning = <Object?>[];
    final response = <String, dynamic>{};
    var finished = false;
    String? finishReason;
    await for (final data in chatEventData(bytes)) {
      if (data == '[DONE]') {
        finished = true;
        break;
      }
      final chunk = jsonDecode(data) as Map<String, dynamic>;
      if (chunk['error'] != null) {
        throw AiApiError(
          _messageFromBody(data) ??
              currentL.aiClientApiError(providerLabel, 502),
        );
      }
      if (chunk['model'] case final String model) response['model'] = model;
      if (chunk['provider'] case final String provider
          when provider.trim().isNotEmpty) {
        response['provider'] = provider;
      }
      if (chunk['usage'] case final Map usage) response['usage'] = usage;
      final choices = chunk['choices'] as List?;
      if (choices == null || choices.isEmpty) continue;
      final choice = choices.first as Map<String, dynamic>;
      if (choice['finish_reason'] case final String reason) {
        if (reason == 'error') {
          throw AiApiError(currentL.aiClientApiError(providerLabel, 502));
        }
        finishReason = reason;
        finished = true;
      }
      final delta = choice['delta'] as Map<String, dynamic>?;
      if (delta == null) continue;
      final content = _visibleText(delta['content']);
      if (content.isNotEmpty) {
        text.write(content);
        onText?.call(text.toString().trimLeft());
      }
      if (delta['reasoning_details'] case final List details) {
        reasoning.addAll(details);
      }
      if (delta['tool_calls'] case final List toolDeltas) {
        for (final (position, raw) in toolDeltas.indexed) {
          final fragment = raw as Map<String, dynamic>;
          // Gemini can send complete tool calls without an index.
          final index =
              fragment['index'] as int? ??
              (fragment['id'] != null ? calls.length : position);
          final call = calls.putIfAbsent(index, () => {});
          for (final key in fragment.keys) {
            if (key != 'index' && key != 'function' && fragment[key] != null) {
              call[key] = fragment[key];
            }
          }
          if (fragment['function'] case final Map fn) {
            final function =
                call.putIfAbsent('function', () => <String, dynamic>{})
                    as Map<String, dynamic>;
            if (fn['name'] case final String name) function['name'] = name;
            if (fn['arguments'] case final String args) {
              function['arguments'] = '${function['arguments'] ?? ''}$args';
            } else if (fn['arguments'] case final Map args) {
              function['arguments'] = args;
            }
          }
        }
      }
    }
    if (!finished) {
      throw http.ClientException('The response stream ended early.');
    }

    final indexes = calls.keys.toList()..sort();
    return {
      ...response,
      'choices': [
        {
          'finish_reason': ?finishReason,
          'message': {
            'content': text.isEmpty ? null : text.toString(),
            if (indexes.isNotEmpty)
              'tool_calls': [for (final i in indexes) calls[i]],
            if (reasoning.isNotEmpty) 'reasoning_details': reasoning,
          },
        },
      ],
    };
  }

  static String _visibleText(Object? content) => switch (content) {
    String text => text,
    List parts =>
      parts
          .whereType<Map>()
          .where((part) => part['type'] == 'text')
          .map((part) => part['text'] as String? ?? '')
          .join(),
    _ => '',
  };

  /// Reads the OpenAI-shape `usage` block. Cached input is reported inside
  /// `prompt_tokens` there, so it is split back out; and Gemini leaves its
  /// thinking tokens out of `completion_tokens` while still counting them in
  /// `total_tokens`, so any remainder of the total is billed as output.
  ///
  /// The luma server's proxies return the provider's body unchanged, so this
  /// works the same for server-key chats — except that what they were sent
  /// is a mode name, which is why the response's own `model` wins over
  /// [defaultModel].
  AiTokenUsage? _usageFrom(Map<String, dynamic> response) {
    final usage = response['usage'];
    if (usage is! Map) return null;
    int count(Object? value) => (value as num?)?.toInt() ?? 0;
    final prompt = count(usage['prompt_tokens']);
    var completion = count(usage['completion_tokens']);
    final total = count(usage['total_tokens']);
    final details = usage['prompt_tokens_details'];
    final cached = details is Map ? count(details['cached_tokens']) : 0;
    if (total > prompt + completion) completion = total - prompt;
    final model = response['model'];
    final cost = usage['cost'];
    final provider = response['provider'];
    return AiTokenUsage(
      model: model is String && model.isNotEmpty ? model : defaultModel,
      inputTokens: (prompt - cached).clamp(0, prompt),
      outputTokens: completion,
      cacheReadTokens: cached.clamp(0, prompt),
      reportedCost: cost is num && cost.isFinite && cost >= 0
          ? cost.toDouble()
          : null,
      servingProvider: provider is String && provider.trim().isNotEmpty
          ? provider.trim()
          : null,
    );
  }
}
