import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'openrouter_attribution.dart';
import 'util.dart';

/// Voice typing for the Assistant's composer: the app records what the user
/// says and the server turns it into text.
///
/// The server's own Whisper worker (openai/whisper-large-v3-turbo, in the
/// `whisper` container) answers whenever it can. When it is switched off,
/// still loading the model, already busy, or the machine is short on CPU or
/// memory, the clip goes to OpenRouter's transcription API instead, on the
/// model picked on the admin dashboard's Assistant tab.

/// The longest clip the app may send. The composer stops recording here.
const int kTranscribeMaxSeconds = 300;

/// A five-minute 16 kHz mono 16-bit WAV is ~9.6 MB; leave headroom for the
/// header and slightly richer formats.
const int kTranscribeMaxBytes = 12 * 1024 * 1024;

/// In server mode, how many recordings may wait for the local worker at
/// once (the one being transcribed included) before more are refused.
const int kTranscribeMaxQueue = 6;

const String kDefaultTranscribeFallbackModel = 'openai/whisper-large-v3';

/// The model the local worker runs. The worker loads faster-whisper's
/// CTranslate2 conversion of it; this is what the dashboard shows.
const String kLocalWhisperModel = 'openai/whisper-large-v3-turbo';

const Set<String> kTranscribeFormats = {
  'wav',
  'mp3',
  'm4a',
  'ogg',
  'webm',
  'flac',
  'aac',
};

const String kTranscribeUrl = 'https://openrouter.ai/api/v1/audio/transcriptions';

/// Who transcribes, set on the Assistant tab's transcription card.
enum TranscribeMode {
  /// The server's Whisper when it can, OpenRouter when it is busy,
  /// loading, or the machine is short on CPU or memory.
  auto('Auto — server first, provider when busy'),

  /// Always the OpenRouter model; the local worker is never used.
  provider('Provider — always the OpenRouter model'),

  /// Always the server's Whisper. Recordings wait their turn while it is
  /// busy instead of going to OpenRouter.
  server('Server — always local Whisper');

  const TranscribeMode(this.label);
  final String label;

  static TranscribeMode? parse(Object? name) {
    for (final m in values) {
      if (m.name == name) return m;
    }
    return null;
  }
}

/// The Assistant tab's transcription card.
class TranscribeConfig {
  const TranscribeConfig({
    this.enabled = true,
    this.mode = TranscribeMode.auto,
    this.fallbackModel = kDefaultTranscribeFallbackModel,
    this.maxLoadPerCore = 0.85,
    this.minFreeMemoryMb = 1500,
  });

  /// Whether the composer offers voice typing at all.
  final bool enabled;

  final TranscribeMode mode;

  /// The OpenRouter transcription model: the only one in provider mode,
  /// the fallback in auto mode.
  final String fallbackModel;

  /// In auto mode, above this 1-minute load average per CPU core the
  /// machine counts as too busy, and clips go to OpenRouter.
  final double maxLoadPerCore;

  /// In auto mode, below this much available memory the machine counts as
  /// too full.
  final int minFreeMemoryMb;

  factory TranscribeConfig.fromJson(Object? json) {
    if (json is! Map) return const TranscribeConfig();
    const d = TranscribeConfig();
    final model = json['fallbackModel'];
    final load = json['maxLoadPerCore'];
    final memory = json['minFreeMemoryMb'];
    return TranscribeConfig(
      enabled: json['enabled'] is bool ? json['enabled'] as bool : d.enabled,
      mode: TranscribeMode.parse(json['mode']) ?? d.mode,
      fallbackModel: model is String && model.trim().isNotEmpty
          ? model.trim()
          : d.fallbackModel,
      maxLoadPerCore: load is num
          ? load.toDouble().clamp(0.1, 8.0)
          : d.maxLoadPerCore,
      minFreeMemoryMb:
          memory is num ? memory.toInt().clamp(0, 65536) : d.minFreeMemoryMb,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'mode': mode.name,
        'fallbackModel': fallbackModel,
        'maxLoadPerCore': maxLoadPerCore,
        'minFreeMemoryMb': minFreeMemoryMb,
      };
}

/// [TranscribeConfig] in `ai_transcribe.json`.
class TranscribeConfigStore {
  TranscribeConfigStore(String dataDir)
      : _file = File('$dataDir/ai_transcribe.json') {
    try {
      if (_file.existsSync()) {
        _config =
            TranscribeConfig.fromJson(jsonDecode(_file.readAsStringSync()));
      }
    } catch (e) {
      stderr.writeln('[luma] could not read ${_file.path}: $e');
    }
  }

  final File _file;
  TranscribeConfig _config = const TranscribeConfig();

  TranscribeConfig get config => _config;

  Future<void> save(TranscribeConfig config) async {
    _config = config;
    await atomicWriteString(_file.path, jsonEncode(config.toJson()));
  }
}

/// How loaded the machine is right now.
class HostLoad {
  const HostLoad({this.loadPerCore, this.availableMemoryMb});

  /// The 1-minute load average divided by the core count.
  final double? loadPerCore;
  final int? availableMemoryMb;

  /// Reads `/proc`, which inside a container still shows the whole host.
  /// Null fields on a machine without it (Windows, during development).
  static HostLoad read() {
    double? perCore;
    int? memoryMb;
    try {
      final first = File('/proc/loadavg').readAsStringSync().split(' ').first;
      final load = double.parse(first);
      perCore = load / Platform.numberOfProcessors;
    } catch (_) {}
    try {
      for (final line in File('/proc/meminfo').readAsLinesSync()) {
        if (line.startsWith('MemAvailable:')) {
          final kb = int.parse(RegExp(r'\d+').firstMatch(line)!.group(0)!);
          memoryMb = kb ~/ 1024;
          break;
        }
      }
    } catch (_) {}
    return HostLoad(loadPerCore: perCore, availableMemoryMb: memoryMb);
  }
}

/// What the local worker said about itself.
class WhisperHealth {
  const WhisperHealth({
    required this.reachable,
    this.ready = false,
    this.busy = false,
    this.error,
  });

  const WhisperHealth.unreachable() : this(reachable: false);

  final bool reachable;

  /// The model is loaded and can take a clip.
  final bool ready;

  /// It is transcribing someone else's clip right now.
  final bool busy;

  /// Why loading the model failed, when it did.
  final String? error;

  factory WhisperHealth.fromJson(Object? json) {
    if (json is! Map) return const WhisperHealth(reachable: true);
    return WhisperHealth(
      reachable: true,
      ready: json['ready'] == true,
      busy: json['busy'] == true,
      error: json['error'] is String ? json['error'] as String : null,
    );
  }
}

/// Who answers one clip, and why when it isn't the local worker.
class TranscribeDecision {
  const TranscribeDecision.local() : useLocal = true, reason = null;
  const TranscribeDecision.fallback(this.reason) : useLocal = false;

  final bool useLocal;

  /// `provider_mode`, `no_worker`, `unreachable`, `loading`, `busy`, `cpu`
  /// or `memory`.
  final String? reason;
}

/// Provider mode always picks OpenRouter and server mode always the local
/// worker (which then queues). Auto picks the local worker unless one of
/// the configured limits says the machine can't take the clip right now.
TranscribeDecision decideTranscriber({
  required TranscribeConfig config,
  required bool workerConfigured,
  required WhisperHealth health,
  required HostLoad load,
  required int inFlight,
}) {
  switch (config.mode) {
    case TranscribeMode.provider:
      return const TranscribeDecision.fallback('provider_mode');
    case TranscribeMode.server:
      return const TranscribeDecision.local();
    case TranscribeMode.auto:
      break;
  }
  if (!workerConfigured) return const TranscribeDecision.fallback('no_worker');
  if (!health.reachable) {
    return const TranscribeDecision.fallback('unreachable');
  }
  if (!health.ready) return const TranscribeDecision.fallback('loading');
  if (health.busy || inFlight > 0) {
    return const TranscribeDecision.fallback('busy');
  }
  final perCore = load.loadPerCore;
  if (perCore != null && perCore > config.maxLoadPerCore) {
    return const TranscribeDecision.fallback('cpu');
  }
  final memory = load.availableMemoryMb;
  if (memory != null && memory < config.minFreeMemoryMb) {
    return const TranscribeDecision.fallback('memory');
  }
  return const TranscribeDecision.local();
}

/// The dashboard's wording for a [TranscribeDecision.reason].
String transcribeReasonLabel(String? reason) => switch (reason) {
      'provider_mode' => 'provider mode',
      'no_worker' => 'no worker configured (LUMA_WHISPER_URL)',
      'unreachable' => 'worker unreachable',
      'loading' => 'model still loading',
      'busy' => 'worker busy',
      'cpu' => 'CPU too busy',
      'memory' => 'memory too low',
      'failed' => 'worker failed',
      null => '—',
      _ => reason,
    };

/// How long a WAV clip runs, from its header, or null when [bytes] is not
/// a PCM WAV file this can read.
double? wavDurationSeconds(Uint8List bytes) {
  if (bytes.length < 44) return null;
  String tag(int at) => String.fromCharCodes(bytes.sublist(at, at + 4));
  if (tag(0) != 'RIFF' || tag(8) != 'WAVE') return null;
  final view = ByteData.sublistView(bytes);
  var offset = 12;
  int? byteRate;
  while (offset + 8 <= bytes.length) {
    final id = tag(offset);
    final size = view.getUint32(offset + 4, Endian.little);
    final body = offset + 8;
    if (id == 'fmt ' && body + 12 <= bytes.length) {
      byteRate = view.getUint32(body + 8, Endian.little);
    } else if (id == 'data') {
      if (byteRate == null || byteRate == 0) return null;
      // Streams that never patch the header leave the size at 0 or ~4 GB.
      final available = bytes.length - body;
      final length = size == 0 || size > available ? available : size;
      return length / byteRate;
    }
    offset = body + size + (size.isOdd ? 1 : 0);
  }
  return null;
}

/// The server's own Whisper worker (`server/whisper/`), reached over the
/// compose network.
class LocalWhisperClient {
  LocalWhisperClient(String baseUrl)
      : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), '');

  final String baseUrl;

  Future<WhisperHealth> health() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final req = await client.getUrl(Uri.parse('$baseUrl/health'));
      final res = await req.close().timeout(const Duration(seconds: 3));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != HttpStatus.ok) {
        return const WhisperHealth(reachable: true);
      }
      return WhisperHealth.fromJson(jsonDecode(body));
    } catch (_) {
      return const WhisperHealth.unreachable();
    } finally {
      client.close(force: true);
    }
  }

  /// The text of [audio]. Throws when the worker refuses (it answers 429
  /// when it is already busy) or fails.
  Future<String> transcribe(
    Uint8List audio, {
    required String format,
    String? language,
    required Duration timeout,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final uri = Uri.parse('$baseUrl/transcribe').replace(queryParameters: {
        'format': format,
        if (language != null) 'language': language,
      });
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType('application', 'octet-stream');
      req.contentLength = audio.length;
      req.add(audio);
      final res = await req.close().timeout(timeout);
      final body = await res.transform(utf8.decoder).join().timeout(timeout);
      if (res.statusCode != HttpStatus.ok) {
        throw HttpException('worker answered ${res.statusCode}: $body');
      }
      final decoded = jsonDecode(body);
      final text = decoded is Map ? decoded['text'] : null;
      if (text is! String) throw const FormatException('no text');
      return text.trim();
    } finally {
      client.close(force: true);
    }
  }
}

/// One OpenRouter transcription: the text and the raw response, whose
/// `usage` block is logged like any other call on the operator's key.
class RemoteTranscript {
  const RemoteTranscript(this.text, this.responseBody);
  final String text;
  final String responseBody;
}

class TranscribeUpstreamException implements Exception {
  const TranscribeUpstreamException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => 'OpenRouter answered $status: $message';
}

/// Sends [audio] to OpenRouter's speech-to-text endpoint.
Future<RemoteTranscript> openRouterTranscribe(
  Uint8List audio, {
  required String apiKey,
  required String model,
  required String format,
  String? language,
  Duration timeout = const Duration(seconds: 90),
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.postUrl(Uri.parse(kTranscribeUrl));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
    req.headers.contentType = ContentType.json;
    openRouterAttributionHeaders(categories: kOpenRouterAudioCategories)
        .forEach(req.headers.set);
    req.add(utf8.encode(jsonEncode({
      'model': model,
      'input_audio': {'data': base64Encode(audio), 'format': format},
      if (language != null) 'language': language,
      'temperature': 0,
    })));
    final res = await req.close().timeout(timeout);
    final body = await res.transform(utf8.decoder).join().timeout(timeout);
    if (res.statusCode != HttpStatus.ok) {
      var message = body;
      try {
        final decoded = jsonDecode(body);
        final error = decoded is Map ? decoded['error'] : null;
        if (error is Map && error['message'] is String) {
          message = error['message'] as String;
        }
      } catch (_) {}
      throw TranscribeUpstreamException(
          res.statusCode, message.length > 300 ? message.substring(0, 300) : message);
    }
    final decoded = jsonDecode(body);
    final text = decoded is Map ? decoded['text'] : null;
    if (text is! String) throw const FormatException('no text');
    return RemoteTranscript(text.trim(), body);
  } finally {
    client.close(force: true);
  }
}

/// Live counters for the dashboard card. In memory; a restart zeroes them.
class TranscribeStats {
  int local = 0;
  int fallback = 0;
  int failed = 0;
  String? lastFallbackReason;
  DateTime? lastFallbackAt;

  void recordFallback(String? reason) {
    fallback++;
    lastFallbackReason = reason;
    lastFallbackAt = DateTime.now();
  }
}
