import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../l10n/current_l.dart';
import '../../../sync/server_access.dart';
import 'voice_input.dart';

/// Sends a recording to the luma server's voice typing endpoint, which
/// runs it through the server's own Whisper or, when that is busy,
/// OpenRouter. Like everything that talks to a luma server it goes through
/// [GatedServerClient].
class TranscribeApi {
  TranscribeApi(String baseUrl, {this.token, http.Client? client})
    : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
      _client = GatedServerClient(inner: client);

  final String baseUrl;
  final String? token;
  final http.Client _client;

  /// The text of [clip]; empty when nothing was said.
  Future<String> transcribe(VoiceClip clip) async {
    final uri = Uri.parse(
      '$baseUrl/api/v1/ai/transcribe',
    ).replace(queryParameters: {'format': clip.format});
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/octet-stream',
              if (token case final value?) 'Authorization': 'Bearer $value',
            },
            body: clip.bytes,
          )
          .timeout(const Duration(minutes: 3));
    } on ServerAccessDeniedException {
      throw VoiceInputException(currentL.assistantVoiceSignIn, code: 'signin');
    } catch (_) {
      throw VoiceInputException(
        currentL.assistantVoiceOffline,
        code: 'offline',
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      decoded = null;
    }
    if (response.statusCode != 200) {
      final message = decoded is Map ? decoded['message'] : null;
      final code = decoded is Map ? decoded['error'] : null;
      throw VoiceInputException(
        message is String && message.isNotEmpty
            ? message
            : currentL.assistantVoiceFailed(response.statusCode),
        code: code is String ? code : null,
      );
    }
    final text = decoded is Map ? decoded['text'] : null;
    if (text is! String) {
      throw VoiceInputException(currentL.assistantVoiceFailed(200));
    }
    return text.trim();
  }

  void close() => _client.close();
}
