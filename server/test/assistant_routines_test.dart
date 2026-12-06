import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/assistant_routines.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

const settings = {
  'title': 'Morning news',
  'prompt': 'Summarize local news from the last 24 hours.',
  'hour': 8,
  'minute': 0,
  'timeZone': 'Europe/Amsterdam',
  'enabled': true,
};

void main() {
  test('daily and weekly schedules stay on local time across DST', () {
    final daily = RoutineSettings.fromJson(settings);
    final saturday = DateTime.utc(2026, 3, 28, 7);
    final sunday = DateTime.utc(2026, 3, 29, 6);
    expect(daily.nextAfter(saturday), sunday.millisecondsSinceEpoch);

    final weekly = RoutineSettings.fromJson({'weekday': 7, ...settings});
    expect(weekly.nextAfter(saturday), sunday.millisecondsSinceEpoch);
    expect(weekly.nextAfter(sunday),
        DateTime.utc(2026, 4, 5, 6).millisecondsSinceEpoch);

    final overlap =
        RoutineSettings.fromJson({...settings, 'hour': 2, 'minute': 30});
    final before = DateTime.utc(2026, 10, 25);
    final occurrence = DateTime.fromMillisecondsSinceEpoch(
        overlap.nextAfter(before)!,
        isUtc: true);
    expect(overlap.nextAfter(occurrence),
        DateTime.utc(2026, 10, 26, 1, 30).millisecondsSinceEpoch);
  });

  test('claims one due occurrence durably and never replays it after restart',
      () async {
    final dir = await Directory.systemTemp.createTemp('luma_routine_store');
    addTearDown(() => dir.delete(recursive: true));
    final routines = await AssistantRoutineStore.open(dir.path);
    final before = DateTime.utc(2026, 5, 1, 5);
    final due = DateTime.utc(2026, 5, 1, 6);
    final original = (await routines.create(
        'alice', RoutineSettings.fromJson(settings), before))!;
    expect(await routines.claimDue(due, (_) => false), isNull);
    final claims = await Future.wait([
      routines.claimDue(due, (_) => true),
      routines.claimDue(due, (_) => true),
    ]);
    expect(claims.whereType<AssistantRoutine>().single.id, original.id);

    final reopened = await AssistantRoutineStore.open(dir.path);
    expect(await reopened.claimDue(due, (_) => true), isNull);
    final saved = reopened.forUser('alice').single;
    expect(saved.runs.single['error'], 'interrupted');
    expect(saved.runs.single['scheduledAtMs'], due.millisecondsSinceEpoch);
    expect(
        saved.nextRunAtMs, DateTime.utc(2026, 5, 2, 6).millisecondsSinceEpoch);

    final recoveredAt = DateTime.utc(2026, 5, 5, 9);
    final catchUp = (await reopened.claimDue(recoveredAt, (_) => true))!;
    await reopened.finish(catchUp, recoveredAt, text: 'Today’s result');
    expect(await reopened.claimDue(recoveredAt, (_) => true), isNull);
    expect(
      reopened.forUser('alice').single.nextRunAtMs,
      DateTime.utc(2026, 5, 6, 6).millisecondsSinceEpoch,
    );
  });

  test('normal routes gate pending accounts and keep routines account scoped',
      () async {
    final dir = await Directory.systemTemp.createTemp('luma_routine_api');
    addTearDown(() => dir.delete(recursive: true));
    final accounts = await Store.open(dir.path);
    final api = Api(
      accounts,
      ServerConfig.fromEnvironment({'LUMA_DATA_DIR': dir.path}),
      Mailer(MailConfig.fromEnvironment(const {})),
      await FamilyStore.open(dir.path),
      await ChatStore.open(dir.path),
      await AiUsageStore.open(dir.path),
      await SubwayStore.open(dir.path),
      await RecipeStore.open(dir.path),
      await AiModelCatalogStore.open(dir.path),
      await AiBenchmarkStore.open(dir.path),
    );
    final now = DateTime.now();
    void seed(String id, {String status = 'active'}) {
      accounts.usersById[id] = StoredUser(
        id: id,
        email: '$id@example.com',
        authHash: '',
        authSalt: '',
        kdfSalt: '',
        kdfIterations: 200000,
        quotaBytes: 1024,
        createdAtMs: now.millisecondsSinceEpoch,
        status: status,
      );
      final hash =
          sha256.convert(utf8.encode('routine-test-token-$id')).toString();
      accounts.sessionsByTokenHash[hash] = StoredSession(
        tokenHash: hash,
        userId: id,
        createdAtMs: now.millisecondsSinceEpoch,
        expiresAtMs: now.add(const Duration(days: 60)).millisecondsSinceEpoch,
      );
    }

    seed('alice');
    seed('bob');
    seed('pending', status: 'pending');
    final handler = api.handler;
    Future<Response> send(String method,
        {String? user, String? id, Object? body}) async {
      return await handler(Request(
        method,
        Uri.parse(
            'http://localhost/api/v1/ai/routines${id == null ? '' : '/$id'}'),
        headers: {
          if (user != null) 'Authorization': 'Bearer routine-test-token-$user'
        },
        body: body == null ? null : jsonEncode(body),
      ));
    }

    expect((await send('GET')).statusCode, 401);
    expect(
        (await send('POST', user: 'pending', body: settings)).statusCode, 403);
    expect(
        (await send('POST',
                user: 'alice', body: {...settings, 'timeZone': 'invalid'}))
            .statusCode,
        400);
    final created = await send('POST', user: 'alice', body: settings);
    expect(created.statusCode, 201);
    final routine = jsonDecode(await created.readAsString()) as Map;
    final id = routine['id'] as String;

    final bob = await send('GET', user: 'bob');
    expect((jsonDecode(await bob.readAsString()) as Map)['routines'], isEmpty);
    expect((await send('PUT', user: 'bob', id: id, body: settings)).statusCode,
        404);
    expect((await send('DELETE', user: 'bob', id: id)).statusCode, 404);

    final due =
        DateTime.fromMillisecondsSinceEpoch(routine['nextRunAtMs'] as int);
    await api.runDueAssistantRoutines(now: due);
    final alice =
        jsonDecode(await (await send('GET', user: 'alice')).readAsString())
            as Map;
    expect(alice['timeZones'], contains('Europe/Amsterdam'));
    expect(alice['routines'].single['runs'].single,
        containsPair('error', 'assistant_unavailable'));

    final paused = await send('PUT',
        user: 'alice', id: id, body: {...settings, 'enabled': false});
    expect(paused.statusCode, 200);
    expect((jsonDecode(await paused.readAsString()) as Map)['nextRunAtMs'],
        isNull);
    expect((await send('DELETE', user: 'alice', id: id)).statusCode, 204);
  });
}
