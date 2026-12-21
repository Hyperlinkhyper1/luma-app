import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_image.dart';
import 'package:luma_sync_server/ai_mode_routing.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_model_refresh.dart';
import 'package:luma_sync_server/ai_model_sources.dart';
import 'package:test/test.dart';

void main() {
  test('fetch admits standalone models from every vendor to the leaderboard',
      () async {
    final fetcher = AiCatalogFetcher(
        client: _Client(jsonEncode({
      'data': [
        for (final id in [
          'openai/model',
          'inclusionai/ling-3.0-flash-vl',
          'new-vendor/model',
          'new-vendor/model:free',
          '~new-vendor/model-latest',
          'typesafe/jev-router',
        ])
          {
            'id': id,
            if (id == 'typesafe/jev-router')
              'architecture': {'tokenizer': 'Router'},
            'pricing': {'prompt': '0.000000021', 'completion': '0.0000000616'}
          },
      ],
    })));
    addTearDown(fetcher.close);
    final result = await fetcher.fetchOpenRouter();
    expect(result.result.ok, isTrue);
    expect(result.models.map((model) => model.id), [
      'openai/model',
      'inclusionai/ling-3.0-flash-vl',
      'new-vendor/model',
    ]);
    expect(result.result.applied, 3);
    expect(result.routingModels.map((model) => model.id), [
      'openai/model',
      'inclusionai/ling-3.0-flash-vl',
      'new-vendor/model',
      'new-vendor/model:free',
      '~new-vendor/model-latest',
      'typesafe/jev-router',
    ]);
    expect(result.routingModels[1].inputPricePerM, closeTo(0.021, 1e-9));
  });

  test('a picture-only model takes reference images without joining the roster',
      () async {
    final dir = await Directory.systemTemp.createTemp('luma_image_inputs');
    addTearDown(() => dir.delete(recursive: true));
    const muse = AiModeRoute(AiUpstream.openrouter, 'meta/muse-image-2');
    const recraft = AiModeRoute(AiUpstream.openrouter, 'recraft/recraft-v2');
    bool takesImages(AiModelCatalogStore store, AiModeRoute route) =>
        aiImageSupportsInput(route,
            inputModalities: aiImageInputModalities(store, route));

    final store = await AiModelCatalogStore.open(dir.path);
    expect(takesImages(store, muse), isFalse);

    final fetcher = AiCatalogFetcher(
        client: _Client(jsonEncode({
      'data': [
        {
          'id': muse.model,
          'architecture': {
            'input_modalities': ['text', 'image'],
            'output_modalities': ['image'],
          },
        },
        {
          'id': recraft.model,
          'architecture': {
            'input_modalities': ['text'],
            'output_modalities': ['image'],
          },
        },
      ],
    })));
    addTearDown(fetcher.close);
    await store.updateImageInputs(await fetcher.fetchOpenRouterImageInputs());
    await store.updateImageInputs(const {});

    final reopened = await AiModelCatalogStore.open(dir.path);
    for (final s in [store, reopened]) {
      expect(takesImages(s, muse), isTrue);
      expect(takesImages(s, recraft), isFalse);
      expect(s.routingModels, isEmpty);
      expect(s.toJson(), isNot(contains('imageInputs')));
    }
  });

  test('refresh keeps previous leaderboard models and their last scores',
      () async {
    final dir = await Directory.systemTemp.createTemp('luma_model_refresh');
    addTearDown(() => dir.delete(recursive: true));
    final store = await AiModelCatalogStore.open(dir.path);

    Map<String, Object> entry(String id, [Map<String, num>? scores]) => {
          'id': id,
          if (scores != null) 'benchmarks': {'artificial_analysis': scores},
        };

    Future<AiRefreshStatus> refresh(List<Map<String, Object>> entries) async {
      final fetcher =
          AiCatalogFetcher(client: _Client(jsonEncode({'data': entries})));
      try {
        return await refreshAiCatalog(store, fetcher: fetcher);
      } finally {
        fetcher.close();
      }
    }

    final initial = await refresh([
      entry('anthropic/older', {
        'intelligence_index': 42,
        'coding_index': 61,
        'agentic_index': 30,
      }),
      entry('openai/delisted', {'intelligence_index': 38}),
      entry('openai/current', {'intelligence_index': 48, 'coding_index': 72}),
    ]);
    expect(initial.error, isNull);
    expect(store.byId('anthropic/older')?.llmStatsIndex, 42);
    await store.upsertModels([
      parseOpenRouterModel(
        entry('cohere/previously-listed', {'intelligence_index': 24}),
        nowMs: 1,
      )!,
    ]);

    final updated = await refresh([
      entry('anthropic/older'),
      entry('openai/current', {'intelligence_index': 52}),
      entry('openai/new'),
      entry('cohere/new'),
    ]);
    expect(updated.error, isNull);
    expect(updated.modelsAdded, ['openai/new', 'cohere/new']);
    expect(updated.modelsAfter, 6);

    final reopened = await AiModelCatalogStore.open(dir.path);
    final older = reopened.byId('anthropic/older');
    expect(older?.llmStatsIndex, 42);
    expect(older?.codingIndex, 61);
    expect(older?.agentIndex, 30);
    expect(reopened.byId('openai/delisted')?.llmStatsIndex, 38);
    expect(reopened.routingModelById('openai/delisted'), isNull);
    expect(reopened.byId('openai/current')?.llmStatsIndex, 52);
    expect(reopened.byId('openai/current')?.codingIndex, 72);
    expect(reopened.byId('openai/new')?.llmStatsIndex, isNull);
    expect(reopened.byId('cohere/previously-listed')?.llmStatsIndex, 24);
    expect(reopened.byId('cohere/new')?.vendorName, 'Cohere');
  });
}

class _Client implements HttpClient {
  _Client(this.body);
  final String body;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _Request(body);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Request implements HttpClientRequest {
  _Request(this.body);
  final String body;
  @override
  HttpHeaders get headers => _Headers();
  @override
  Future<HttpClientResponse> close() async => _Response(body);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Headers implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.body);
  final String body;
  @override
  int get statusCode => 200;
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream.value(utf8.encode(body)).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
