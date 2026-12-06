import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/chat/routines/assistant_routines_api.dart';
import 'package:luma/sync/server_access.dart';
import 'package:luma/sync/sync_service.dart';

class _Sync extends Fake implements SyncService {
  @override
  bool serverReady = true;

  @override
  String authToken = 'test-token';

  @override
  String serverUrl = 'https://sync.example.test/luma/';
}

void main() {
  final routine = {
    'id': 'local-news',
    'title': 'Morning news',
    'prompt': 'Summarize local news in Delft.',
    'hour': 8,
    'minute': 0,
    'timeZone': 'Europe/Amsterdam',
    'weekday': null,
    'enabled': true,
    'searchQuery': 'Delft local news',
    'searchPastDay': true,
    'nextRunAtMs': DateTime.utc(2026, 12, 6, 7).millisecondsSinceEpoch,
    'runs': [
      {
        'scheduledAtMs': DateTime.utc(2026, 12, 5, 7).millisecondsSinceEpoch,
        'completedAtMs': DateTime.utc(
          2026,
          12,
          5,
          7,
          0,
          5,
        ).millisecondsSinceEpoch,
        'text': 'Local news briefing',
      },
    ],
  };
  final snapshot = jsonEncode({
    'routines': [routine],
    'timeZones': ['Europe/Amsterdam'],
    'webSearchAvailable': true,
  });
  setUp(() => ServerAccessGate.instance.setApproved(true));
  tearDown(() => ServerAccessGate.instance.setApproved(false));

  test(
    'reads results and writes schedule changes through the server prefix',
    () async {
      final methods = <String>[];
      final api = AssistantRoutinesApi(
        syncService: _Sync(),
        createClient: () => MockClient((request) async {
          methods.add(request.method);
          expect(request.headers['authorization'], 'Bearer test-token');
          const path = '/luma/api/v1/ai/routines';
          switch (request.method) {
            case 'GET':
              expect(request.url.path, path);
              return http.Response(snapshot, 200);
            case 'PUT':
              expect(request.url.path, '$path/local-news');
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              expect(body['enabled'], isFalse);
              expect(body['searchPastDay'], isTrue);
              expect(body['timeZone'], 'Europe/Amsterdam');
              return http.Response(
                jsonEncode({...routine, 'enabled': false}),
                200,
              );
            case 'DELETE':
              expect(request.url.path, '$path/local-news');
              return http.Response('', 204);
            default:
              fail('Unexpected method ${request.method}');
          }
        }),
      );

      final loaded = await api.list();
      expect(loaded.webSearchAvailable, isTrue);
      expect(loaded.timeZones, ['Europe/Amsterdam']);
      final news = loaded.routines.single;
      expect(news.runs.single.text, 'Local news briefing');
      expect(news.nextRunAt, DateTime.utc(2026, 12, 6, 7));
      final paused = await api.save(
        id: news.id,
        title: news.title,
        prompt: news.prompt,
        hour: news.hour,
        minute: news.minute,
        timeZone: news.timeZone,
        enabled: false,
        searchQuery: news.searchQuery,
        searchPastDay: news.searchPastDay,
      );
      expect(paused.enabled, isFalse);
      await api.delete(news.id);
      expect(methods, ['GET', 'PUT', 'DELETE']);
    },
  );

  test(
    'blocks stale sessions and discards results after an account switch',
    () async {
      final sync = _Sync()..serverReady = false;
      final sent = Completer<void>();
      final response = Completer<http.Response>();
      final api = AssistantRoutinesApi(
        syncService: sync,
        createClient: () => MockClient((_) {
          sent.complete();
          return response.future;
        }),
      );
      await expectLater(api.list(), throwsA(isA<AssistantRoutinesException>()));
      expect(sent.isCompleted, isFalse);

      sync.serverReady = true;
      final pending = api.list();
      final rejected = expectLater(
        pending,
        throwsA(isA<AssistantRoutinesException>()),
      );
      await sent.future;
      sync.authToken = 'different-account-token';
      response.complete(http.Response(snapshot, 200));
      await rejected;
      await expectLater(
        api.delete('local-news'),
        throwsA(isA<AssistantRoutinesException>()),
      );
    },
  );
}
