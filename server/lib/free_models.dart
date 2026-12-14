import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'ai_mode_routing.dart';
import 'util.dart';

/// What a provider's own page says about its free models, for the keys whose
/// model list doesn't mark them. Ids are lowercase.
class FreeModelOffer {
  const FreeModelOffer({
    required this.free,
    this.paid = const {},
    this.checkedAtMs = 0,
  });

  final Set<String> free;

  /// Models the page names as paid-only. Empty for a page that only lists
  /// the free ones.
  final Set<String> paid;
  final int checkedAtMs;

  static FreeModelOffer? fromJson(Object? json) {
    if (json is! Map || json['free'] is! List) return null;
    Set<String> ids(Object? v) =>
        v is List ? v.whereType<String>().toSet() : const {};
    return FreeModelOffer(
      free: ids(json['free']),
      paid: ids(json['paid']),
      checkedAtMs: (json['checkedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, Object?> toJson() => {
        'checkedAtMs': checkedAtMs,
        'free': free.toList()..sort(),
        'paid': paid.toList()..sort(),
      };
}

/// The public page each provider publishes its free offer on. The other keys
/// need none: OpenRouter lists prices, Command Code marks free ids itself,
/// and the rest are free (or not) as a whole.
const kFreeModelPages = {
  AiUpstream.google: 'https://ai.google.dev/gemini-api/docs/pricing.md.txt',
  AiUpstream.openai: 'https://help.openai.com/en/articles/10306912',
  AiUpstream.zai: 'https://docs.z.ai/guides/overview/pricing.md',
  AiUpstream.cloudflare:
      'https://developers.cloudflare.com/workers-ai/platform/pricing/index.md',
};

/// Reads [page] as [upstream]'s free offer. Null when it doesn't look like
/// the page it should be, so a redesign or an error page never empties a
/// list.
FreeModelOffer? parseFreeModelPage(AiUpstream upstream, String page) =>
    switch (upstream) {
      AiUpstream.google => _parseGoogle(page),
      AiUpstream.openai => _parseOpenAi(page),
      AiUpstream.zai => _parseZai(page),
      AiUpstream.cloudflare => _parseCloudflare(page),
      _ => null,
    };

/// One `## ` section per model (or few), each linking its ids to
/// `/docs/models/<id>`. The first table is the Standard tier; its rows read
/// feature, free tier, paid tier.
FreeModelOffer? _parseGoogle(String page) {
  final free = <String>{};
  final paid = <String>{};
  final link = RegExp(r'\[`([\w.-]+)`\]\([^)]*/models/');
  String? freeTier(String section, String row) =>
      RegExp('^\\s*\\*\\s+$row price[^\\n]*\\n\\s*\\*\\s+([^\\n]+)',
              multiLine: true)
          .firstMatch(section)
          ?.group(1)
          ?.toLowerCase();
  for (final section in page.split(RegExp(r'^## ', multiLine: true)).skip(1)) {
    final ids = {
      for (final m in link.allMatches(section.split('Free Tier').first))
        m[1]!.toLowerCase()
    };
    final input = freeTier(section, 'Input');
    if (ids.isEmpty || input == null) continue;
    final isFree = input.startsWith('free of charge') &&
        !(freeTier(section, 'Output') ?? '').startsWith('not available');
    (isFree ? free : paid).addAll(ids);
  }
  if (free.length + paid.length < 5) return null;
  return FreeModelOffer(free: free, paid: paid.difference(free));
}

final _openAiDate = RegExp(r'-\d{4}-\d{2}-\d{2}$');

/// The help article's "What models are included in this offer?" lists.
FreeModelOffer? _parseOpenAi(String page) {
  final start = page.indexOf('models are included in this offer');
  if (start < 0) return null;
  final body = page.substring(start);
  final heading = RegExp(r'<h[1-6][ >]').firstMatch(body);
  final section = heading == null ? body : body.substring(0, heading.start);
  final free = <String>{};
  for (final m
      in RegExp(r'<li[^>]*>\s*(?:<p[^>]*>)?([^<]+)').allMatches(section)) {
    final text = m[1]!.trim().toLowerCase();
    if (text.contains('deprecated') || text.contains('shut down')) continue;
    if (!RegExp(r'^(gpt|chatgpt|codex|o\d)[\w.-]*$').hasMatch(text)) continue;
    free.add(text.replaceFirst(_openAiDate, ''));
  }
  return free.length < 3 ? null : FreeModelOffer(free: free);
}

/// Price tables with an Input and an Output column; a free model says "Free"
/// in both. Rows may sit in a blockquote.
FreeModelOffer? _parseZai(String page) {
  final free = <String>{};
  final paid = <String>{};
  var input = -1, output = -1;
  for (final raw in const LineSplitter().convert(page)) {
    final line = raw.replaceFirst(RegExp(r'^[>\s]+'), '');
    if (!line.startsWith('|')) {
      input = output = -1;
      continue;
    }
    final cells = [
      for (final c in line.split('|').skip(1)) c.trim().toLowerCase()
    ];
    if (cells.first == 'model') {
      input = cells.indexOf('input');
      output = cells.indexOf('output');
      continue;
    }
    if (input < 0 || output < 0 || cells.length <= output) continue;
    if (!RegExp(r'^[a-z][\w.-]*$').hasMatch(cells.first)) continue;
    (cells[input] == 'free' && cells[output] == 'free' ? free : paid)
        .add(cells.first);
  }
  if (free.length + paid.length < 5) return null;
  return FreeModelOffer(free: free, paid: paid.difference(free));
}

/// The daily free Neurons cover every priced model but the ones a note says
/// "require a paid billing method".
FreeModelOffer? _parseCloudflare(String page) {
  final id = RegExp(r'@cf/[\w.-]+/[\w.-]+');
  Set<String> idsIn(String s) =>
      {for (final m in id.allMatches(s)) m[0]!.toLowerCase()};
  final note =
      RegExp(r'^.*models require a paid.*$', multiLine: true).firstMatch(page);
  if (note == null) return null;
  final paid = {
    for (final m in RegExp(r'`([^`]+)`').allMatches(note[0]!)) ...idsIn(m[1]!)
  };
  final free = {
    for (final m in RegExp(r'^\|\s*(@cf/\S+)', multiLine: true).allMatches(page))
      ...idsIn(m[1]!)
  }.difference(paid);
  if (paid.isEmpty || free.isEmpty) return null;
  return FreeModelOffer(free: free, paid: paid);
}

/// What [offer] says about [modelId], or null when the page leaves it open
/// and the built-in rule should decide.
bool? freeModelOfferSays(
    AiUpstream upstream, FreeModelOffer offer, String modelId) {
  final id = modelId.toLowerCase();
  if (offer.free.contains(id)) return true;
  if (offer.paid.contains(id)) return false;
  switch (upstream) {
    case AiUpstream.google:
      // The page names no Gemma ids and no moving aliases.
      if (!id.startsWith('gemini-') || id.endsWith('-latest')) return null;
      // A dated or numbered snapshot goes by its model. Any other Gemini id
      // missing from the page is retired, or new and not priced yet.
      final base = id.replaceFirst(
          RegExp(r'(-preview)?-(\d{2}-\d{4}|\d{2}-\d{2}|\d{3})$'), '');
      return offer.free.contains(base) || offer.free.contains('$base-preview');
    case AiUpstream.openai:
      return offer.free.contains(id.replaceFirst(_openAiDate, ''));
    case AiUpstream.zai:
      return false;
    default:
      return null;
  }
}

/// The free offers read from [kFreeModelPages], refreshed once a day and kept
/// in the data directory. A page that can't be read keeps its last good
/// offer and is tried again an hour later.
class FreeModelStore {
  FreeModelStore(String dataDir, {Future<String> Function(String url)? fetch})
      : _path = '$dataDir/free_models.json',
        _fetch = fetch ?? _fetchPage {
    try {
      final decoded = jsonDecode(File(_path).readAsStringSync());
      if (decoded is Map) {
        for (final upstream in kFreeModelPages.keys) {
          final offer = FreeModelOffer.fromJson(decoded[upstream.name]);
          if (offer != null) _offers[upstream] = offer;
        }
      }
    } on FileSystemException {
      return;
    } on FormatException {
      return;
    }
  }

  static const refreshEvery = Duration(hours: 24);

  final String _path;
  final Future<String> Function(String url) _fetch;
  final _offers = <AiUpstream, FreeModelOffer>{};
  Timer? _timer;
  bool _running = false;

  FreeModelOffer? offerFor(AiUpstream upstream) => _offers[upstream];

  void start() {
    stop();
    unawaited(refreshDue());
    _timer =
        Timer.periodic(const Duration(hours: 1), (_) => unawaited(refreshDue()));
  }

  void stop() => _timer?.cancel();

  /// Reads every page whose offer is a day old or missing. Never throws.
  Future<void> refreshDue({DateTime? now}) async {
    if (_running) return;
    _running = true;
    try {
      final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
      var changed = false;
      for (final MapEntry(key: upstream, value: url)
          in kFreeModelPages.entries) {
        final before = _offers[upstream];
        if (before != null &&
            nowMs - before.checkedAtMs < refreshEvery.inMilliseconds) {
          continue;
        }
        try {
          final read = parseFreeModelPage(upstream, await _fetch(url));
          if (read == null) throw const FormatException('unexpected page');
          _offers[upstream] = FreeModelOffer(
              free: read.free, paid: read.paid, checkedAtMs: nowMs);
          changed = true;
          final added = read.free.difference(before?.free ?? const {});
          final gone = (before?.free ?? const <String>{}).difference(read.free);
          stdout.writeln('[luma] free models on ${upstream.label}: '
              '${read.free.length}'
              '${before != null && added.isNotEmpty ? ', new: ${added.join(', ')}' : ''}'
              '${gone.isNotEmpty ? ', gone: ${gone.join(', ')}' : ''}');
        } catch (e) {
          stderr.writeln('[luma] could not read the free models of '
              '${upstream.label}, keeping the last list: $e');
        }
      }
      if (changed) {
        await atomicWriteString(
            _path,
            jsonEncode({
              for (final e in _offers.entries) e.key.name: e.value.toJson(),
            }));
      }
    } catch (e) {
      stderr.writeln('[luma] could not save the free models: $e');
    } finally {
      _running = false;
    }
  }

  static Future<String> _fetchPage(String url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = 'Mozilla/5.0 (compatible; pricing-check/1.0)';
    try {
      return await () async {
        final response = await (await client.getUrl(Uri.parse(url))).close();
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException('HTTP ${response.statusCode}');
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response) {
          bytes.add(chunk);
          if (bytes.length > 4 * 1024 * 1024) {
            throw const HttpException('page too large');
          }
        }
        return utf8.decode(bytes.takeBytes(), allowMalformed: true);
      }()
          .timeout(const Duration(seconds: 30));
    } finally {
      client.close(force: true);
    }
  }
}
