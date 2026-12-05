import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ai_mode_routing.dart';

/// One Azure AI Foundry model the Add benchmark dialog lists. A deployed
/// one's [id] is the deployment's name, which is what a run sends as its
/// `model`; [model] is the model behind it where Azure said. A catalogue
/// model that isn't deployed yet keeps the catalogue's id, the name the
/// operator would give its deployment.
class AzureFoundryModel {
  const AzureFoundryModel(this.id, {this.model, this.deployed = true});

  final String id;
  final String? model;
  final bool deployed;
}

final _notTextOutput = RegExp(
    r'embed|whisper|tts|speech|voice|audio|realtime|transcri|dall-e|image|'
    r'sora|video|flux|stable-diffusion|rerank|moderation|content-safety|'
    r'prompt-guard|(^|[^a-z])ocr|document-ai|document-intelligence',
    caseSensitive: false);

final _completionOnly = RegExp(r'^(davinci|babbage|curie|ada)\b|turbo-instruct',
    caseSensitive: false);

/// Whether a model named [name] answers in text through chat completions:
/// not an embedding, image, video, speech, transcription, realtime, rerank,
/// moderation or document model, and not one of the old completions-only
/// ones. Azure's deployment list carries no capabilities, so its entries
/// are judged by name alone.
bool azureModelOutputsText(String name) =>
    !_notTextOutput.hasMatch(name) && !_completionOnly.hasMatch(name);

/// OpenAI models that only the Responses API serves. A catalogue entry
/// without capabilities is judged by these names too.
bool _responsesOnly(String id) =>
    RegExp(r'codex|computer-use|deep-research', caseSensitive: false)
        .hasMatch(id) ||
    (isOpenAiModelName(id) &&
        RegExp(r'-pro($|-)', caseSensitive: false).hasMatch(id));

final _snapshot = RegExp(r'-(\d{4}-\d{2}-\d{2}|\d{8}|\d{6}|\d{4})$');

/// [id] without a dated snapshot suffix: `gpt-4.1-2025-04-14` →
/// `gpt-4.1`, `gpt-35-turbo-0125` → `gpt-35-turbo`.
String azureUndatedModelName(String id) => id.replaceFirst(_snapshot, '');

bool? _flag(Map caps, List<String> keys) {
  for (final k in keys) {
    final v = caps[k];
    if (v is bool) return v;
    if (v is String && (v == 'true' || v == 'false')) return v == 'true';
  }
  return null;
}

DateTime? _when(Object? v) {
  if (v is num) {
    final n = v.toInt();
    return DateTime.fromMillisecondsSinceEpoch(n > 100000000000 ? n : n * 1000,
        isUtc: true);
  }
  if (v is String) {
    final n = int.tryParse(v.trim());
    return n != null ? _when(n) : DateTime.tryParse(v.trim());
  }
  return null;
}

bool _gone(Map d, DateTime now) {
  final status = d['status'];
  if (status is String &&
      const {'failed', 'deleted', 'canceled', 'cancelled'}
          .contains(status.toLowerCase())) {
    return true;
  }
  final life = d['lifecycle_status'] ?? d['lifecycleStatus'];
  if (life is String &&
      const {'retired', 'deprecated'}.contains(life.toLowerCase())) {
    return true;
  }
  final dep = d['deprecation'];
  final at = _when(dep is Map ? dep['inference'] : dep);
  return at != null && at.isBefore(now);
}

bool _catalogEntryChats(Map d, String id) {
  if (!azureModelOutputsText(id)) return false;
  final caps = d['capabilities'];
  if (caps is Map) {
    if (_flag(caps, const ['inference']) == false) return false;
    final chat =
        _flag(caps, const ['chat_completion', 'chatCompletion', 'chat']);
    if (chat != null) return chat;
    if (_flag(caps, const ['embeddings']) == true) return false;
  }
  return !_responsesOnly(id);
}

/// The text-output chat models in an Azure AI Foundry model list
/// (`GET /openai/v1/models`, or the classic `/openai/models`): entries in
/// `data` (or `value`), each with an `id` and, on Azure, `capabilities`,
/// `lifecycle_status` and `deprecation` (inference retirement, in epoch
/// seconds). Only models with chat completions are kept; where an entry
/// has no capabilities its name decides. Retired models and ones past
/// their inference deprecation date go, and a dated snapshot goes when its
/// undated alias is listed too. Anything that isn't that shape gives an
/// empty list.
List<String> azureFoundryCatalogFrom(Object? decoded, {DateTime? now}) {
  final at = now ?? DateTime.now();
  final data = decoded is Map
      ? decoded['data'] ?? decoded['value']
      : decoded is List
          ? decoded
          : null;
  if (data is! List) return const [];
  final byLower = <String, String>{};
  for (final d in data) {
    if (d is! Map) continue;
    final id = d['id'] ?? d['name'];
    if (id is! String || !isValidAiModelId(id)) continue;
    if (_gone(d, at) || !_catalogEntryChats(d, id)) continue;
    byLower.putIfAbsent(id.toLowerCase(), () => id);
  }
  final out = [
    for (final e in byLower.entries)
      if (azureUndatedModelName(e.key) == e.key ||
          !byLower.containsKey(azureUndatedModelName(e.key)))
        e.value,
  ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return out;
}

/// The dialog's Azure list: every deployment (`(name, model)`), then each
/// catalogue model none of them already serves, marked not deployed. A
/// deployment hides the catalogue entry of its own name, of its model, and
/// of that model's other snapshots.
List<AzureFoundryModel> azureFoundryPickerModels(
    List<(String, String?)> deployments, List<String> catalog) {
  final taken = <String>{};
  final out = <AzureFoundryModel>[];
  for (final (id, model) in deployments) {
    out.add(AzureFoundryModel(id, model: model));
    final served = (model ?? id).toLowerCase();
    taken
      ..add(id.toLowerCase())
      ..add(served)
      ..add(azureUndatedModelName(served));
  }
  for (final id in catalog) {
    final lower = id.toLowerCase();
    if (taken.contains(lower) || taken.contains(azureUndatedModelName(lower))) {
      continue;
    }
    taken.add(lower);
    out.add(AzureFoundryModel(id, deployed: false));
  }
  return out;
}

/// The OpenRouter catalogue id an Azure model is priced by, for
/// OpenAI-named ones (Azure spells GPT-3.5 `gpt-35`). Null otherwise.
String? azureOpenRouterPriceId(String name) => isOpenAiModelName(name)
    ? 'openai/${name.toLowerCase().replaceFirst('gpt-35', 'gpt-3.5')}'
    : null;

/// A readable failure for a run Azure refused because [deployment] isn't
/// deployed on the resource (`DeploymentNotFound`, or a 404 saying the
/// model doesn't exist). Null for any other error.
String? azureDeploymentNotFoundReason(
    String deployment, int status, String body) {
  final missing = RegExp(
              r'DeploymentNotFound|deployment for this resource does not exist',
              caseSensitive: false)
          .hasMatch(body) ||
      (status == HttpStatus.notFound &&
          RegExp(r'model_not_found|does not exist', caseSensitive: false)
              .hasMatch(body));
  if (!missing) return null;
  return 'HTTP $status: Azure has no deployment named "$deployment". Deploy '
      'it in the Foundry portal first (Models → Deploy, deployment name '
      '"$deployment"), then start the run again. A trial subscription may '
      'have no quota for this model, and a new deployment can take a few '
      'minutes to answer.';
}

final _catalogCache = <String, (DateTime, List<String>)>{};
final _catalogFailedAt = <String, DateTime>{};

/// The text-output models an Azure AI Foundry resource at [base] (its
/// OpenAI v1 base) offers, read with [auth] from `{base}/models`, falling
/// back to the classic `/openai/models` route. Cached for 15 minutes; a
/// failed fetch keeps the last good list and isn't retried for two
/// minutes, so a slow or broken resource never holds up the dashboard.
Future<List<String>> fetchAzureFoundryCatalog(
    String base, MapEntry<String, String> auth) async {
  final cached = _catalogCache[base];
  final now = DateTime.now();
  if (cached != null &&
      now.difference(cached.$1) < const Duration(minutes: 15)) {
    return cached.$2;
  }
  final failed = _catalogFailedAt[base];
  if (failed != null && now.difference(failed) < const Duration(minutes: 2)) {
    return cached?.$2 ?? const [];
  }
  final origin = base.endsWith('/openai/v1')
      ? base.substring(0, base.length - '/openai/v1'.length)
      : base;
  final urls = [
    '$base/models',
    '$origin/openai/models?api-version=2024-10-21',
  ];
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    for (final url in urls) {
      try {
        final req = await client.getUrl(Uri.parse(url));
        req.headers.set(auth.key, auth.value);
        final res = await req.close().timeout(const Duration(seconds: 8));
        final body = await res
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 8));
        if (res.statusCode != HttpStatus.ok) continue;
        final ids = azureFoundryCatalogFrom(jsonDecode(body));
        if (ids.isEmpty) continue;
        _catalogCache[base] = (DateTime.now(), ids);
        _catalogFailedAt.remove(base);
        return ids;
      } catch (_) {
        continue;
      }
    }
    _catalogFailedAt[base] = DateTime.now();
    return cached?.$2 ?? const [];
  } finally {
    client.close(force: true);
  }
}
