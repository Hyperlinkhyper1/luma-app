part of 'api.dart';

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
            }
          } on FormatException {
            // Forward the event as received even if it has no usable metadata.
          }
        }
        yield utf8.encode('$line\n');
      }
    } finally {
      _client!.close(force: true);
      await onComplete?.call(jsonEncode(metadata));
    }
    if (done) yield utf8.encode('data: [DONE]\n\n');
  }
}
