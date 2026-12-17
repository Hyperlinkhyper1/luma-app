import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/game_tools/cs2_overlays/cs2_bomb_timer_service.dart';

Map<String, dynamic> _state(
  String? bomb, {
  String token = 'secret-token-1234',
  String? phase = 'live',
  String? team,
  Map<String, dynamic>? added,
  Map<String, dynamic>? previously,
}) => {
  'provider': {'name': 'Counter-Strike 2', 'appid': 730},
  if (phase != null) 'round': {'phase': phase, 'bomb': ?bomb},
  if (team != null) 'player': {'team': team},
  'auth': {'token': token},
  'added': ?added,
  'previously': ?previously,
};

void main() {
  group('Cs2BombTracker', () {
    test(
      'reports a plant, then the defuse, then the next round clearing it',
      () {
        final tracker = Cs2BombTracker();
        expect(tracker.update(_state(null)), isNull);
        expect(tracker.update(_state('planted')), Cs2BombEvent.planted);
        expect(tracker.update(_state('planted')), isNull);
        expect(tracker.update(_state('defused')), Cs2BombEvent.defused);
        expect(
          tracker.update(_state(null, phase: 'freezetime')),
          Cs2BombEvent.cleared,
        );
        expect(tracker.update(_state(null)), isNull);
      },
    );

    test('reports an explosion', () {
      final tracker = Cs2BombTracker()..update(_state(null));
      tracker.update(_state('planted'));
      expect(tracker.update(_state('exploded')), Cs2BombEvent.exploded);
    });

    test(
      'ignores a bomb that was already planted before luma was listening',
      () {
        final tracker = Cs2BombTracker();
        expect(tracker.update(_state('planted')), isNull);
        expect(tracker.update(_state('defused')), Cs2BombEvent.defused);
      },
    );

    test('still counts a first update that is itself the plant', () {
      expect(
        Cs2BombTracker().update(
          _state(
            'planted',
            added: {
              'round': {'bomb': true},
            },
          ),
        ),
        Cs2BombEvent.planted,
      );
      expect(
        Cs2BombTracker().update(_state('planted', added: {'round': true})),
        Cs2BombEvent.planted,
      );
      expect(
        Cs2BombTracker().update(
          _state(
            'planted',
            previously: {
              'round': {'bomb': null},
            },
          ),
        ),
        Cs2BombEvent.planted,
      );
    });

    test('an absent round between two planted posts preserves the fuse', () {
      final tracker = Cs2BombTracker()..update(_state(null));
      expect(tracker.update(_state('planted')), Cs2BombEvent.planted);
      expect(tracker.update(_state(null, phase: null)), isNull);
      expect(tracker.update(_state('planted')), isNull);
      expect(tracker.update(_state(null, phase: 'over')), Cs2BombEvent.cleared);
    });

    test(
      'a heartbeat without a round does not establish a pre-plant state',
      () {
        final tracker = Cs2BombTracker();
        expect(tracker.update(_state(null, phase: null)), isNull);
        expect(tracker.update(_state('planted')), isNull);
      },
    );

    test(
      'a repeated pre-planted round can start after the previous round ends',
      () {
        final tracker = Cs2BombTracker()..update(_state(null, team: 'T'));
        expect(
          tracker.update(_state('planted', team: 'T')),
          Cs2BombEvent.planted,
        );
        expect(
          tracker.update(_state('planted', phase: 'over', team: 'T')),
          Cs2BombEvent.cleared,
        );
        expect(
          tracker.update(_state('planted', team: 'CT')),
          Cs2BombEvent.planted,
        );
      },
    );

    test('a round state without a bomb on the first update says nothing', () {
      expect(
        Cs2BombTracker().update({
          'round': {'phase': 'freezetime'},
        }),
        isNull,
      );
    });
  });

  test('urgency follows the 10 s no-kit and 5 s kit defuse times', () {
    expect(cs2BombUrgency(const Duration(seconds: 40)), Cs2BombUrgency.anyone);
    expect(cs2BombUrgency(const Duration(seconds: 10)), Cs2BombUrgency.anyone);
    expect(
      cs2BombUrgency(const Duration(milliseconds: 9999)),
      Cs2BombUrgency.kitOnly,
    );
    expect(cs2BombUrgency(const Duration(seconds: 5)), Cs2BombUrgency.kitOnly);
    expect(
      cs2BombUrgency(const Duration(milliseconds: 4999)),
      Cs2BombUrgency.tooLate,
    );
  });

  test('the config points CS2 at loopback with the token and round data', () {
    final config = cs2GsiConfig(token: 'abc123', port: 47821);
    expect(config, contains('"uri"\t\t"http://127.0.0.1:47821"'));
    expect(config, contains('"token"\t"abc123"'));
    expect(config, contains('"round"\t\t"1"'));
    expect(config, contains('"buffer"\t"0.0"'));
    expect(config, contains('"throttle"\t"0.0"'));
    expect(config.split('{').length, config.split('}').length);
  });

  group('Cs2BombTimerOptions', () {
    test('survive a JSON round trip', () {
      const options = Cs2BombTimerOptions(
        token: 'testtesttesttest',
        fuseMs: 40250,
        overlayX: 100,
        overlayY: -20,
      );
      final back = Cs2BombTimerOptions.fromJson(
        jsonDecode(jsonEncode(options.toJson())) as Map<String, Object?>,
      );
      expect(back.token, options.token);
      expect(back.fuseMs, 40250);
      expect(back.overlayX, 100);
      expect(back.overlayY, -20);
    });

    test('replace a missing token and clamp the fuse', () {
      final back = Cs2BombTimerOptions.fromJson({'fuseSeconds': 1});
      expect(back.token, hasLength(32));
      expect(back.fuseMs, 10000);
      expect(back.overlayX, isNull);
    });

    test('read the whole-second fuse older versions saved', () {
      final back = Cs2BombTimerOptions.fromJson({'fuseSeconds': 45});
      expect(back.fuseMs, 45000);
    });
  });

  group('fuse and countdown text', () {
    test('parse seconds to the millisecond', () {
      expect(parseCs2Fuse('39.85'), 39850);
      expect(parseCs2Fuse('40,125'), 40125);
      expect(parseCs2Fuse('40'), 40000);
      expect(parseCs2Fuse('2'), 10000);
      expect(parseCs2Fuse(''), isNull);
    });

    test('format the fuse without needless decimals', () {
      expect(formatCs2Fuse(40000), '40');
      expect(formatCs2Fuse(39850), '39.85');
      expect(formatCs2Fuse(40125), '40.125');
    });

    test('show the countdown with one decimal, rounded up', () {
      expect(formatCs2Countdown(const Duration(milliseconds: 39850)), '39.9');
      expect(formatCs2Countdown(const Duration(milliseconds: 9800)), '9.8');
      expect(formatCs2Countdown(const Duration(milliseconds: 40)), '0.1');
      expect(formatCs2Countdown(Duration.zero), '0.0');
    });
  });

  group('Cs2GsiListener', () {
    test('turns authenticated posts into events and drops the rest', () async {
      final listener = Cs2GsiListener(token: 'secret-token-1234', port: 0);
      final events = <Cs2BombEvent>[];
      listener.events.listen(events.add);
      await listener.start();
      addTearDown(listener.dispose);

      Future<int> post(Map<String, dynamic> body) async {
        final client = HttpClient();
        try {
          final request = await client.post(
            InternetAddress.loopbackIPv4.address,
            listener.boundPort!,
            '/',
          );
          request.headers.contentType = ContentType.json;
          request.write(jsonEncode(body));
          final response = await request.close();
          await response.drain<void>();
          return response.statusCode;
        } finally {
          client.close();
        }
      }

      expect(await post(_state(null, team: 'T')), 200);
      expect(listener.lastUpdate, isNotNull);
      expect(await post(_state('planted', token: 'wrong')), 200);
      expect(events, isEmpty);
      expect(await post(_state('planted', team: 'T')), 200);
      expect(await post(_state(null, phase: null)), 200);
      expect(await post(_state('planted', team: 'T')), 200);
      expect(await post(_state('defused', phase: 'over', team: 'T')), 200);
      expect(await post(_state(null, phase: 'freezetime', team: 'CT')), 200);
      expect(await post(_state('planted', team: 'CT')), 200);
      await Future<void>.delayed(Duration.zero);
      expect(events, [
        Cs2BombEvent.planted,
        Cs2BombEvent.defused,
        Cs2BombEvent.cleared,
        Cs2BombEvent.planted,
      ]);
    });

    test('calls onUpdate for heartbeats too', () {
      var updates = 0;
      final listener = Cs2GsiListener(
        token: 'secret-token-1234',
        onUpdate: () => updates++,
      );
      listener.handle(_state(null));
      listener.handle(_state(null));
      listener.handle(_state(null, token: 'nope'));
      expect(updates, 2);
    });

    test('rejects oversized POST bodies with 413', () async {
      final listener = Cs2GsiListener(token: 'secret-token-1234', port: 0);
      await listener.start();
      addTearDown(listener.stop);

      final client = HttpClient();
      addTearDown(client.close);
      final req = await client.postUrl(
        Uri.parse('http://127.0.0.1:${listener.boundPort}/'),
      );
      req.write('a' * (Cs2GsiListener.maxBodyBytes + 1024));
      final res = await req.close();
      await res.drain<void>();
      expect(res.statusCode, HttpStatus.requestEntityTooLarge);
    });
  });

  group('restart detection', () {
    final installedAt = DateTime.utc(2026, 11, 29, 18, 32, 33);

    test('asks for a restart when the game started before the config', () {
      expect(
        cs2NeedsRestart(
          gameStarted: DateTime.utc(2026, 11, 29, 18, 7, 46),
          configWritten: installedAt,
        ),
        isTrue,
      );
    });

    test('is quiet when the game started after the config', () {
      expect(
        cs2NeedsRestart(
          gameStarted: installedAt.add(const Duration(minutes: 1)),
          configWritten: installedAt,
        ),
        isFalse,
      );
    });

    test('is quiet when the game is closed or there is no config', () {
      expect(
        cs2NeedsRestart(gameStarted: null, configWritten: installedAt),
        isFalse,
      );
      expect(
        cs2NeedsRestart(gameStarted: installedAt, configWritten: null),
        isFalse,
      );
    });

    test('compares a local file time with the probe\'s UTC start time', () {
      final started = parseCs2StartTime('2026-11-29T18:07:46.1234567Z\r\n');
      expect(started, isNotNull);
      expect(
        cs2NeedsRestart(
          gameStarted: started,
          configWritten: installedAt.toLocal(),
        ),
        isTrue,
      );
    });

    test('reads no start time from empty probe output', () {
      expect(parseCs2StartTime(''), isNull);
      expect(parseCs2StartTime('\r\n'), isNull);
    });
  });
}
