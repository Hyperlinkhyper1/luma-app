part of 'api.dart';

/// Set on a stream's metadata when it ended without the provider's own token
/// count: how many bytes of answer had come in by then.
const _kStreamedBytesKey = 'luma_streamed_bytes';

/// The bytes of model output in one stream chunk: text, thinking and tool
/// calls, whatever the provider names them.
int _streamedBytes(Object? node) => switch (node) {
      String text => utf8.encode(text).length,
      List items => items.fold(0, (sum, item) => sum + _streamedBytes(item)),
      Map fields => fields.entries.fold(
          0,
          (sum, e) => const {'role', 'type', 'id', 'format', 'signature'}
                  .contains(e.key)
              ? sum
              : sum + _streamedBytes(e.value)),
      _ => 0,
    };

extension _AiChatStreaming on Api {
  Future<_AiChatReply> _openAiChatReply(
    AiModeRoute route,
    Map<String, dynamic> upstreamBody, {
    required bool stream,
    required Duration timeout,
    String categories = kOpenRouterCategories,
  }) async {
    final body = {
      ...upstreamBody,
      if (stream) ...{
        'stream': true,
        'stream_options': {'include_usage': true},
      },
    };
    final (client, response) = await _openAiPostWithRetry(
      Uri.parse(route.upstream.endpoint),
      _aiUpstreamHeaders(route, categories: categories),
      jsonEncode(body),
      timeout,
    );
    final bytes = response.timeout(timeout);
    if (stream &&
        response.statusCode == 200 &&
        response.headers.contentType?.mimeType == 'text/event-stream') {
      return _AiChatReply.streaming(bytes, client);
    }
    try {
      return _AiChatReply.json(
        response.statusCode,
        await bytes.transform(utf8.decoder).join(),
      );
    } finally {
      client.close(force: true);
    }
  }
}

class _AiChatReply {
  const _AiChatReply.json(this.status, String body)
      : _body = body,
        _bytes = null,
        _client = null;

  const _AiChatReply.streaming(Stream<List<int>> bytes, HttpClient client)
      : status = 200,
        _body = null,
        _bytes = bytes,
        _client = client;

  final int status;
  final String? _body;
  final Stream<List<int>>? _bytes;
  final HttpClient? _client;

  Future<Response> toResponse({
    Future<void> Function(String)? onComplete,
  }) async {
    if (_body case final body?) {
      await onComplete?.call(body);
      return Response(status,
          body: body, headers: {'Content-Type': 'application/json'});
    }
    // The body is consumed after the authenticated handler returns. Bind
    // metering to its zone so the request's usage tracking flag follows it.
    final complete =
        onComplete == null ? null : Zone.current.bindUnaryCallback(onComplete);
    return Response.ok(_relay(complete), headers: {
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-cache, no-transform',
    }, context: {
      'shelf.io.buffer_output': false,
    });
  }

  Stream<List<int>> _relay(Future<void> Function(String)? onComplete) async* {
    final metadata = <String, dynamic>{};
    var done = false;
    var failed = false;
    var ended = false;
    var streamed = 0;
    try {
      await for (final line
          in _bytes!.transform(utf8.decoder).transform(const LineSplitter())) {
        if (line.startsWith('data:')) {
          final data = line.substring(5).trim();
          if (data == '[DONE]') {
            done = true;
            break;
          }
          try {
            final chunk = jsonDecode(data);
            if (chunk is Map) {
              for (final key in ['model', 'provider', 'usage']) {
                if (chunk[key] != null) metadata[key] = chunk[key];
              }
              if (chunk['error'] != null) failed = true;
              if (chunk['choices'] case final List choices) {
                for (final choice in choices) {
                  if (choice is! Map || choice['delta'] is! Map) continue;
                  final delta = choice['delta'] as Map;
                  // OpenRouter repeats the thinking in `reasoning_details`.
                  streamed += _streamedBytes({
                    for (final e in delta.entries)
                      if (e.key != 'reasoning_details' ||
                          delta['reasoning'] == null)
                        e.key: e.value,
                  });
                }
              }
            }
          } on FormatException {
            // Forward the event as received even if it has no usable metadata.
          }
        }
        yield utf8.encode('$line\n');
      }
      ended = true;
    } catch (_) {
      failed = true;
      rethrow;
    } finally {
      _client!.close(force: true);
      // A provider that failed before answering isn't the user's to pay for;
      // a client that hung up is, even before the first word.
      final hungUp = !ended && !failed;
      if (metadata['usage'] == null && (hungUp || streamed > 0)) {
        metadata[_kStreamedBytesKey] = streamed;
      }
      await onComplete?.call(jsonEncode(metadata));
    }
    if (done) yield utf8.encode('data: [DONE]\n\n');
  }
}
