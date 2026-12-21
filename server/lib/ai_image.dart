import 'dart:convert';
import 'dart:io';

import 'ai_mode_routing.dart';
import 'ai_model_catalog.dart';
import 'util.dart';

/// The two picture models the operator assigns on the Assistant tab: a
/// cheaper standard one and a pricier pro one. Each is its own model
/// selector, so it gets its own price guard and "if possible" model.
const kAiImageSelector = 'picture';
const kAiImageProSelector = 'picture_pro';
const kAiImageSelectors = [kAiImageSelector, kAiImageProSelector];

bool isAiImageSelector(String selector) => kAiImageSelectors.contains(selector);

/// The selector a picture request draws with: `tier: "pro"` picks the pro
/// model, anything else the standard one.
String aiImageSelectorForTier(Object? tier) =>
    tier == 'pro' ? kAiImageProSelector : kAiImageSelector;

/// Share of the weekly usage allowance one standard picture costs, per plan.
/// Plans missing here (the free plan) pay the `core` share. Pictures only
/// ever draw on the weekly allowance, never the five-hour one.
const Map<String, double> kAiImageWeeklyPercent = {
  'core': 1.5,
  'orbit': 1.5,
  'nova': 1.5,
};

/// The same for the pro picture model.
const Map<String, double> kAiImageProWeeklyPercent = {
  'core': 3,
  'orbit': 3,
  'nova': 3,
};

double aiImageWeeklyPercentForPlan(String? planId,
    {String selector = kAiImageSelector}) {
  final table = selector == kAiImageProSelector
      ? kAiImageProWeeklyPercent
      : kAiImageWeeklyPercent;
  return table[planId] ?? table['core']!;
}

/// `1.5` → "1.5", `3.0` → "3".
String formatAiImagePercent(double pct) =>
    pct == pct.roundToDouble() ? pct.toInt().toString() : pct.toString();

/// Longest prompt forwarded to the image model.
const kAiImageMaxPromptChars = 4000;

class AiImageInput {
  const AiImageInput({required this.mimeType, required this.data});
  final String mimeType;
  final String data;

  String get dataUrl => 'data:$mimeType;base64,$data';
}

List<AiImageInput> parseAiImageInputs(Object? raw) {
  if (raw == null) return const [];
  if (raw is! List || raw.length > 3) {
    throw const FormatException('Choose up to three reference images.');
  }
  return [
    for (final item in raw) _parseAiImageInput(item),
  ];
}

AiImageInput _parseAiImageInput(Object? raw) {
  if (raw is! Map ||
      !const ['image/png', 'image/jpeg', 'image/webp']
          .contains(raw['mimeType']) ||
      raw['data'] is! String) {
    throw const FormatException('Use PNG, JPEG or WebP reference images.');
  }
  final data = raw['data'] as String;
  if (data.isEmpty ||
      data.length > 5600000 ||
      base64Decode(data).length > 4 * 1024 * 1024) {
    throw const FormatException(
        'Each reference image must be smaller than 4 MB.');
  }
  return AiImageInput(mimeType: raw['mimeType'] as String, data: data);
}

bool aiImageUsesGemini(AiModeRoute route) =>
    route.upstream == AiUpstream.google && route.model.startsWith('gemini-');

/// What [route]'s model takes as input: from OpenRouter's picture model list,
/// or from the general catalogue for a model that list doesn't carry.
List<String>? aiImageInputModalities(
    AiModelCatalogStore catalog, AiModeRoute route) {
  final ids = [route.model, '${route.upstream.name}/${route.model}'];
  for (final id in ids) {
    final inputs = catalog.imageInputsOf(id);
    if (inputs != null) return inputs;
  }
  for (final id in ids) {
    final model = catalog.routingModelById(id);
    if (model != null) return model.inputModalities;
  }
  return null;
}

bool aiImageSupportsInput(AiModeRoute? route, {List<String>? inputModalities}) {
  if (route == null) return false;
  if (route.upstream == AiUpstream.google && !aiImageUsesGemini(route)) {
    return false;
  }
  if (inputModalities != null && inputModalities.isNotEmpty) {
    return inputModalities.contains('image');
  }
  return aiImageUsesGemini(route) ||
      (route.upstream == AiUpstream.openrouter &&
          route.model.startsWith('google/gemini-'));
}

/// Fixes a picture route whose model id doesn't belong to its provider.
/// Google AI Studio only knows bare ids (`gemini-2.5-flash-image`); a
/// slashed id such as `google/gemini-…` or `openai/gpt-…` is an OpenRouter
/// id, and sending it to Google falls through to Imagen's `:predict` and a
/// 404. Such a route draws through OpenRouter when it has a key; without
/// one, a `google/` or `models/` prefix is dropped so Google can still try.
AiModeRoute canonicalAiImageRoute(
    AiModeRoute route, Set<AiUpstream> configured) {
  if (route.upstream != AiUpstream.google) return route;
  var model = route.model;
  if (model.startsWith('models/')) model = model.substring('models/'.length);
  if (model.contains('/') && configured.contains(AiUpstream.openrouter)) {
    return AiModeRoute(AiUpstream.openrouter, model,
        reasoningEffort: route.reasoningEffort);
  }
  if (model.startsWith('google/')) model = model.substring('google/'.length);
  return model == route.model
      ? route
      : AiModeRoute(AiUpstream.google, model,
          reasoningEffort: route.reasoningEffort);
}

/// True for a route [canonicalAiImageRoute] left on Google with an id only
/// OpenRouter serves (no OpenRouter key to move it to). Sending it to
/// Google would just come back as a confusing `:predict` 404.
bool aiImageNeedsOpenRouter(AiModeRoute route) =>
    route.upstream == AiUpstream.google && route.model.contains('/');

/// The upstreams that can draw. Mistral has no image model behind the
/// OpenAI-shape API, so it is left out of the dashboard's picker.
const kAiImageUpstreams = [AiUpstream.google, AiUpstream.openrouter];

/// What the picture mode runs on when the operator hasn't picked a model.
const kDefaultAiImageModels = {
  AiUpstream.google: 'imagen-4.0-generate-001',
  AiUpstream.openrouter: 'google/gemini-2.5-flash-image',
};

/// The pro picture model's defaults.
const kDefaultAiImageProModels = {
  AiUpstream.google: 'imagen-4.0-ultra-generate-001',
  AiUpstream.openrouter: 'google/gemini-3-pro-image-preview',
};

Map<AiUpstream, String> aiImageDefaultModels(String selector) =>
    selector == kAiImageProSelector
        ? kDefaultAiImageProModels
        : kDefaultAiImageModels;

/// Google serves Imagen on the OpenAI-compat images endpoint and Gemini
/// through generateContent. OpenRouter uses its unified images endpoint.
Uri aiImageEndpoint(AiUpstream upstream, {String? model}) => switch (upstream) {
      AiUpstream.google when model != null && model.startsWith('gemini-') =>
        Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
      AiUpstream.google => Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/openai/images/generations'),
      AiUpstream.openrouter => Uri.parse('https://openrouter.ai/api/v1/images'),
      _ => Uri.parse(upstream.endpoint),
    };

Map<String, dynamic> aiImageRequestBody(AiModeRoute route, String prompt,
    {List<AiImageInput> images = const []}) {
  if (aiImageUsesGemini(route)) {
    return {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt},
            for (final image in images)
              {
                'inlineData': {'mimeType': image.mimeType, 'data': image.data}
              },
          ],
        },
      ],
      'generationConfig': {
        'responseModalities': ['TEXT', 'IMAGE']
      },
    };
  }
  return switch (route.upstream) {
    AiUpstream.google => {
        'model': route.model,
        'prompt': prompt,
        'n': 1,
        'response_format': 'b64_json',
      },
    _ => {
        'model': route.model,
        'prompt': prompt,
        'n': 1,
        if (images.isNotEmpty)
          'input_references': [
            for (final image in images)
              {
                'type': 'image_url',
                'image_url': {'url': image.dataUrl}
              },
          ],
      },
  };
}

/// One generated picture, still base64 so it can go straight back out as
/// JSON.
class AiImageResult {
  const AiImageResult(
      {required this.base64, required this.mimeType, this.text});

  final String base64;
  final String mimeType;

  /// Any caption the model wrote alongside the picture.
  final String? text;
}

/// Reads a picture from Gemini's inline parts, an images endpoint's
/// `data[].b64_json`, or a chat completion's image data URL.
AiImageResult? parseAiImageResponse(String body) {
  Object? decoded;
  try {
    decoded = jsonDecode(body);
  } catch (_) {
    return null;
  }
  if (decoded is! Map) return null;

  final candidates = decoded['candidates'];
  if (candidates is List) {
    for (final candidate in candidates) {
      final content = candidate is Map ? candidate['content'] : null;
      final parts = content is Map ? content['parts'] : null;
      if (parts is! List) continue;
      final text = parts
          .whereType<Map>()
          .where((part) => part['thought'] != true && part['text'] is String)
          .map((part) => part['text'] as String)
          .join('\n')
          .trim();
      for (final part in parts.whereType<Map>()) {
        if (part['thought'] == true) continue;
        final inline = part['inlineData'] ?? part['inline_data'];
        if (inline is! Map) continue;
        final data = inline['data'];
        final mime = inline['mimeType'] ?? inline['mime_type'];
        if (data is String &&
            data.isNotEmpty &&
            mime is String &&
            mime.startsWith('image/')) {
          return AiImageResult(
              base64: data, mimeType: mime, text: text.isEmpty ? null : text);
        }
      }
    }
  }

  final data = decoded['data'];
  if (data is List) {
    for (final item in data) {
      if (item is Map && item['b64_json'] is String) {
        final b64 = (item['b64_json'] as String).trim();
        if (b64.isEmpty) continue;
        final mediaType = item['media_type'];
        return AiImageResult(
            base64: b64,
            mimeType: mediaType is String && mediaType.startsWith('image/')
                ? mediaType
                : _sniffMime(b64));
      }
    }
  }

  final choices = decoded['choices'];
  if (choices is List && choices.isNotEmpty && choices.first is Map) {
    final message = (choices.first as Map)['message'];
    if (message is Map) {
      final content = message['content'];
      final text = content is String && content.trim().isNotEmpty
          ? content.trim()
          : null;
      final images = message['images'];
      if (images is List) {
        for (final image in images) {
          final url = image is Map && image['image_url'] is Map
              ? (image['image_url'] as Map)['url']
              : null;
          if (url is! String) continue;
          final match = RegExp(r'^data:(image/[a-zA-Z0-9.+-]+);base64,(.+)$',
                  dotAll: true)
              .firstMatch(url);
          if (match == null) continue;
          return AiImageResult(
              base64: match.group(2)!.trim(),
              mimeType: match.group(1)!,
              text: text);
        }
      }
    }
  }
  return null;
}

String _sniffMime(String b64) {
  if (b64.startsWith('/9j/')) return 'image/jpeg';
  if (b64.startsWith('UklGR')) return 'image/webp';
  return 'image/png';
}

/// Keeps the operator's picture-model choices in `ai_image.json`: the
/// standard model under `route` (its original key) and the pro one under
/// `pro`.
class AiImageConfigStore {
  AiImageConfigStore(String dataDir) : _file = File('$dataDir/ai_image.json') {
    try {
      if (_file.existsSync()) {
        final decoded = jsonDecode(_file.readAsStringSync());
        if (decoded is Map) {
          for (final selector in kAiImageSelectors) {
            final route = AiModeRoute.fromJson(decoded[_keyOf(selector)]);
            if (route != null && kAiImageUpstreams.contains(route.upstream)) {
              _routes[selector] = route;
            }
          }
        }
      }
    } catch (e) {
      stderr.writeln('[luma] could not read ${_file.path}: $e');
    }
  }

  final File _file;
  final Map<String, AiModeRoute> _routes = {};

  static String _keyOf(String selector) =>
      selector == kAiImageProSelector ? 'pro' : 'route';

  /// The operator's stored pick for [selector], whether or not its upstream
  /// has a key.
  AiModeRoute? stored([String selector = kAiImageSelector]) =>
      _routes[selector];

  /// The route [selector]'s pictures are drawn with: the stored pick when
  /// its upstream has a key, otherwise the default of the first configured
  /// upstream that can draw.
  AiModeRoute? resolve(Set<AiUpstream> configured,
      [String selector = kAiImageSelector]) {
    final chosen = _routes[selector];
    if (chosen != null && configured.contains(chosen.upstream)) {
      return canonicalAiImageRoute(chosen, configured);
    }
    for (final upstream in kAiImageUpstreams) {
      if (configured.contains(upstream)) {
        return AiModeRoute(upstream, aiImageDefaultModels(selector)[upstream]!);
      }
    }
    return null;
  }

  Future<void> save(AiModeRoute? route,
      [String selector = kAiImageSelector]) async {
    if (route == null) {
      _routes.remove(selector);
    } else {
      _routes[selector] = route;
    }
    await atomicWriteString(
        _file.path,
        jsonEncode({
          for (final e in _routes.entries) _keyOf(e.key): e.value.toJson(),
        }));
  }
}
