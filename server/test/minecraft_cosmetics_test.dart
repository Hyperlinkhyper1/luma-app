import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/lumina_prices.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/minecraft_cosmetics.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

const _alex = '11111111-2222-4333-8444-555555555555';
const _sam = '99999999-2222-4333-8444-555555555555';
const _moustache = {
  'face': {'id': 'moustache', 'variant': 'black'},
};
const _halo = {
  'hat': {'id': 'halo', 'variant': 'gold'},
};

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('mc_cosmetics'));
  tearDown(() async => dir.delete(recursive: true));

  group('store', () {
    late DateTime now;
    MinecraftCosmetics open({List<int> secret = const [1, 2, 3]}) =>
        MinecraftCosmetics(dir.path,
            secret: secret,
            joined: (name, _) async => cleanMinecraftId(_alex),
            now: () => now);
    setUp(() => now = DateTime.utc(2026, 12, 23));

    test('a pass is good for its account until it runs out', () {
      final cosmetics = open();
      final pass = cosmetics.issuePass('u1').token;
      expect(cosmetics.passOwner(pass), 'u1');
      expect(open().passOwner(pass), 'u1');
      expect(open(secret: [9]).passOwner(pass), isNull);
      for (final forged in ['', 'x', 'a.b', '$pass.x', 'A$pass', '${pass}A']) {
        expect(cosmetics.passOwner(forged), isNull, reason: forged);
      }
      now = now.add(MinecraftCosmetics.passLife);
      expect(cosmetics.passOwner(pass), isNull);
    });

    test('a pass is no proof of a Minecraft account, nor the other way round',
        () async {
      final cosmetics = open();
      final wearer = (await cosmetics.prove(
          'u1', 'Alex', cosmetics.challenge('u1')))!;
      expect(cosmetics.wearerOf('u1', wearer.token), cleanMinecraftId(_alex));
      expect(cosmetics.wearerOf('u2', wearer.token), isNull);
      expect(cosmetics.passOwner(wearer.token), isNull);
      expect(cosmetics.wearerOf('u1', cosmetics.issuePass('u1').token), isNull);
    });

    test('a challenge works once, soon, and for who asked', () async {
      final cosmetics = open();
      expect(await cosmetics.prove('u1', 'Alex', 'made-up'), isNull);
      expect(await cosmetics.prove('u2', 'Alex', cosmetics.challenge('u1')),
          isNull);
      final used = cosmetics.challenge('u1');
      expect(await cosmetics.prove('u1', 'Alex', used), isNotNull);
      expect(await cosmetics.prove('u1', 'Alex', used), isNull);
      final late = cosmetics.challenge('u1');
      now = now.add(const Duration(minutes: 3));
      expect(await cosmetics.prove('u1', 'Alex', late), isNull);
    });

    test('only what changed is sent, and it survives a restart', () async {
      final cosmetics = open();
      final id = cleanMinecraftId(_alex)!;
      expect(cosmetics.changedSince({_alex: 0, _sam: 0}), isEmpty);
      await cosmetics.wear('u1', id, _moustache);
      final first = cosmetics.changedSince({_alex: 0, _sam: 0});
      expect(first.keys, [_alex]);
      expect(first[_alex]!['worn'], _moustache);
      final revision = first[_alex]!['revision'] as int;
      expect(open().changedSince({_alex: revision}), isEmpty);
      await cosmetics.wear('u1', id, _halo);
      expect(open().changedSince({_alex: revision})[_alex]!['worn'], _halo);
      await cosmetics.wear('u1', id, const {});
      expect(open().changedSince({_alex: revision}),
          {_alex: {'revision': 0, 'worn': {}}});
    });

    test('forgets old outfits, deleted accounts and an eleventh player',
        () async {
      final cosmetics = open();
      String id(int i) => i.toRadixString(16).padLeft(32, '0');
      for (var i = 0; i < 11; i++) {
        await cosmetics.wear('u1', id(i), _halo);
      }
      expect(cosmetics.changedSince({id(0): 0}), isEmpty);
      expect(cosmetics.changedSince({id(1): 0, id(10): 0}), hasLength(2));
      now = now.add(MinecraftCosmetics.keptFor + const Duration(days: 1));
      await cosmetics.wear('u2', id(20), _halo);
      expect(cosmetics.changedSince({id(10): 0}), isEmpty);
      await cosmetics.deleteUser('u2');
      expect(open().changedSince({id(20): 0}), isEmpty);
    });

    test('keeps only known places with plain ids', () {
      expect(cleanWornCosmetics('hat'), isNull);
      expect(
          cleanWornCosmetics({
            ..._halo,
            'nose': {'id': 'halo', 'variant': ''},
            'cape': {'id': '../cape', 'variant': ''},
            'top': {'id': 'hoodie', 'variant': 'a b'},
            'pet': 'ghost',
          }),
          _halo);
    });
  });

  test('passes on which hand gloves are on, and nothing else', () {
    for (final hand in ['left', 'right']) {
      final gloves = {
        'gloves': {'id': 'mittens', 'variant': 'red', 'hand': hand},
      };
      expect(cleanWornCosmetics(gloves), gloves);
    }
    expect(
        cleanWornCosmetics({
          'gloves': {'id': 'mittens', 'variant': 'red', 'hand': 'third'},
          'hat': {'id': 'halo', 'variant': '', 'hand': 'left'},
        }),
        {
          'hat': {'id': 'halo', 'variant': ''},
          'gloves': {'id': 'mittens', 'variant': 'red'},
        });
  });

  test('passes on a valid face height offset, and nothing else', () {
    for (final offset in [-2.0, -0.5, 1.5, 3.0]) {
      final face = {
        'face': {'id': 'round_glasses', 'variant': 'gold', 'offset': offset},
      };
      expect(cleanWornCosmetics(face), face);
    }
    expect(
        cleanWornCosmetics({
          'face': {'id': 'round_glasses', 'variant': 'gold', 'offset': 1.234},
        }),
        {
          'face': {'id': 'round_glasses', 'variant': 'gold', 'offset': 1.23},
        });
    for (final bad in [0, 0.001, -0.001, 3.1, -3.5, double.nan, double.infinity, '1']) {
      expect(
          cleanWornCosmetics({
            'face': {'id': 'round_glasses', 'variant': 'gold', 'offset': bad},
          }),
          {
            'face': {'id': 'round_glasses', 'variant': 'gold'},
          },
          reason: '$bad');
    }
    expect(
        cleanWornCosmetics({
          'hat': {'id': 'halo', 'variant': 'gold', 'offset': 1.0},
        }),
        _halo);
  });

  group('endpoints', () {
    late Store store;
    late Handler handler;
    late Api api;
    late Map<String, String?> mojang;
    late bool mojangDown;

    setUp(() async {
      mojang = {};
      mojangDown = false;
      store = await Store.open(dir.path);
      final config = ServerConfig(
        port: 0,
        dataDir: dir.path,
        allowRegistration: true,
        maxBlobBytes: 1024 * 1024,
        tokenTtl: const Duration(days: 30),
        corsOrigin: '*',
        trustProxy: false,
        verificationTtl: const Duration(hours: 24),
        maxVerificationEmailsPerHour: 50,
        approvalMode: ApprovalMode.open,
        adminKey: 'test-admin-key',
        mistralApiKey: null,
        googleApiKey: null,
        itadApiKey: null,
        groceriesUrl: '',
        groceriesAdminKey: null,
        artificialAnalysisKey: null,
        repoPath: null,
        wikiDir: null,
        publicUrl: 'https://sync.example.com',
        oauthProviders: const {},
      );
      api = Api(
        store,
        config,
        Mailer(MailConfig.fromEnvironment(const {})),
        await FamilyStore.open(dir.path),
        await ChatStore.open(dir.path),
        await AiUsageStore.open(dir.path),
        await SubwayStore.open(dir.path),
        await RecipeStore.open(dir.path),
        await AiModelCatalogStore.open(dir.path),
        await AiBenchmarkStore.open(dir.path),
        minecraftJoined: (name, challenge) async {
          if (mojangDown) throw const MojangUnreachable();
          return cleanMinecraftId(mojang['$name $challenge']);
        },
      );
      handler = api.handler;
    });

    Future<(int, Map<String, dynamic>)> post(
        String path, Object json, String? token) async {
      final response = await handler(Request(
        'POST',
        Uri.parse('http://localhost/api/v1/$path'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode(json),
      ));
      return (
        response.statusCode,
        jsonDecode(await response.readAsString()) as Map<String, dynamic>
      );
    }

    Future<String> register(String email) async {
      final (status, body) = await post(
          'auth/register',
          {
            'email': email,
            'authKey': base64Encode(Uint8List.fromList(
                c.sha256.convert(utf8.encode('key:$email')).bytes)),
            'kdfSalt': base64Encode(List.filled(16, 7)),
            'kdfIterations': 210000,
          },
          null);
      expect(status, 201, reason: '$body');
      return body['token'] as String;
    }

    Future<String> passFor(String account) async =>
        (await post('minecraft/cosmetics/pass', {}, account)).$2['pass']
            as String;

    Future<String> prove(String pass, String name, String id) async {
      final challenge =
          (await post('minecraft/cosmetics/challenge', {}, pass)).$2['challenge'];
      mojang['$name $challenge'] = id;
      final (status, body) = await post('minecraft/cosmetics/prove',
          {'name': name, 'challenge': challenge}, pass);
      expect(status, 200, reason: '$body');
      return body['wearer'] as String;
    }

    test('one player sees what the other bought and put on', () async {
      final alex = await register('alex@example.com');
      await post('lumina/buy', {'item': 'moustache', 'price': 100}, alex);
      final alexPass = await passFor(alex);
      final wearer = await prove(alexPass, 'Alex', _alex);
      final shiftedMoustache = {
        'face': {'id': 'moustache', 'variant': 'black', 'offset': 1.5},
      };
      final (status, worn) = await post('minecraft/cosmetics/wear',
          {'wearer': wearer, 'worn': {...shiftedMoustache, ..._halo}},
          alexPass);
      expect(status, 200);
      expect(worn['worn'], shiftedMoustache,
          reason: 'the halo was never bought');

      final samPass = await passFor(await register('sam@example.com'));
      final (_, seen) = await post('minecraft/cosmetics/lookup',
          {'players': {_alex: 0, _sam: 0}}, samPass);
      expect((seen['players'] as Map).keys, [_alex]);
      expect(seen['players'][_alex]['worn'], shiftedMoustache);
      expect(jsonEncode(seen), isNot(contains('alex@')));

      expect(
          (await post('minecraft/cosmetics/wear',
                  {'wearer': wearer, 'worn': {}}, samPass))
              .$1,
          403,
          reason: 'the proof belongs to the other account');
    });

    group('emotes', () {
      late HttpServer server;
      setUp(() async => server =
          await shelf_io.serve(handler, InternetAddress.loopbackIPv4, 0));
      tearDown(() async => server.close(force: true));

      /// A game of [name], what it heard so far, and its proof.
      Future<(WebSocket, List<Object?>)> join(String name, String id,
          {String? buys}) async {
        final account = await register('$name@example.com');
        if (buys != null) {
          final (_, wallet) = await post(
              'lumina/buy', {'item': buys, 'price': kLuminaPrices[buys]!}, account);
          expect(wallet['owned'], [buys]);
        }
        final pass = await passFor(account);
        final socket = await WebSocket.connect(
            'ws://127.0.0.1:${server.port}/api/v1/minecraft/cosmetics/live',
            headers: {
              'Authorization': 'Bearer $pass',
              'X-Luma-Wearer': await prove(pass, name, id),
            });
        addTearDown(socket.close);
        final heard = <Object?>[];
        socket.listen((message) => heard.add(jsonDecode(message as String)));
        return (socket, heard);
      }

      Future<void> until(bool Function() done) async {
        for (var i = 0; i < 100 && !done(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(done(), isTrue);
      }

      final alexId = cleanMinecraftId(_alex)!;
      const kim = '77777777-2222-4333-8444-555555555555';

      test('reach who is around, and end when the game is gone', () async {
        final (alex, alexHeard) = await join('Alex', _alex, buys: 'wave');
        final (_, samHeard) = await join('Sam', _sam);
        final (_, kimHeard) = await join('Kim', kim);
        alex.add(jsonEncode({
          'emote': 'wave',
          'at': 0.5,
          'to': [_sam, _alex],
        }));
        await until(() => samHeard.isNotEmpty);
        expect(samHeard, [
          {'player': alexId, 'emote': 'wave', 'at': 0.5},
        ]);
        alex.add(jsonEncode({'stop': true}));
        await until(() => samHeard.length == 2);
        expect(samHeard.last, {'player': alexId, 'stop': true});

        alex.add(jsonEncode({
          'emote': 'wave',
          'at': 0,
          'to': [_sam],
        }));
        await until(() => samHeard.length == 3);
        await alex.close();
        await until(() => samHeard.length == 4);
        expect(samHeard.last, {'player': alexId, 'stop': true});
        expect(kimHeard, isEmpty);
        expect(alexHeard, isEmpty);
        expect(api.minecraftEmotes.connected, 2);
      });

      test('that were not bought go nowhere, and nonsense ends it', () async {
        final (alex, _) = await join('Alex', _alex, buys: 'wave');
        final (_, samHeard) = await join('Sam', _sam);
        alex.add(jsonEncode({
          'emote': 'sit',
          'at': 0,
          'to': [_sam],
        }));
        alex.add(jsonEncode({
          'emote': 'wave',
          'at': 1,
          'to': [_sam],
        }));
        await until(() => samHeard.isNotEmpty);
        expect((samHeard.single as Map)['emote'], 'wave');
        alex.add('not json');
        await until(() => api.minecraftEmotes.connected == 1);
      });

      test('need the proof, and an account that is still let in', () async {
        final (alex, _) = await join('Alex', _alex, buys: 'wave');
        final (_, samHeard) = await join('Sam', _sam);
        final pass = await passFor(await register('eve@example.com'));
        for (final wearer in [null, pass]) {
          await expectLater(
              WebSocket.connect(
                  'ws://127.0.0.1:${server.port}/api/v1/minecraft/cosmetics/live',
                  headers: {
                    'Authorization': 'Bearer $pass',
                    if (wearer != null) 'X-Luma-Wearer': wearer,
                  }),
              throwsA(isA<WebSocketException>()));
        }
        store.usersById.values
            .firstWhere((u) => u.email.startsWith('alex'))
            .accessRevokedAtMs = 1;
        alex.add(jsonEncode({
          'emote': 'wave',
          'at': 0,
          'to': [_sam],
        }));
        await until(() => api.minecraftEmotes.connected == 1);
        expect(samHeard, isEmpty);
      });
    });

    test('nobody dresses a player Mojang does not confirm', () async {
      final pass = await passFor(await register('eve@example.com'));
      final challenge =
          (await post('minecraft/cosmetics/challenge', {}, pass)).$2['challenge'];
      final (status, body) = await post('minecraft/cosmetics/prove',
          {'name': 'Alex', 'challenge': challenge}, pass);
      expect((status, body['error']), (403, 'not_that_player'));
      expect(
          (await post('minecraft/cosmetics/wear',
                  {'wearer': pass, 'worn': _moustache}, pass))
              .$1,
          403);
      mojangDown = true;
      final next =
          (await post('minecraft/cosmetics/challenge', {}, pass)).$2['challenge'];
      expect(
          (await post('minecraft/cosmetics/prove',
                  {'name': 'Alex', 'challenge': next}, pass))
              .$1,
          502);
    });

    test('a pass opens nothing else, and an account no longer let in is out',
        () async {
      final account = await register('kim@example.com');
      final pass = await passFor(account);
      const nobody = {'players': <String, int>{}};
      expect((await post('minecraft/cosmetics/lookup', nobody, pass)).$1, 200);
      expect((await post('minecraft/cosmetics/lookup', nobody, account)).$1, 401);
      expect((await post('minecraft/cosmetics/lookup', nobody, null)).$1, 401);
      expect((await post('minecraft/cosmetics/pass', {}, pass)).$1, 401);
      expect((await post('lumina/buy', {}, pass)).$1, 401);
      expect(
          (await post(
                  'minecraft/cosmetics/lookup',
                  {'players': {for (var i = 0; i < 201; i++) '$i': 0}},
                  pass))
              .$1,
          400);
      store.usersById.values.single.accessRevokedAtMs = 1;
      expect((await post('minecraft/cosmetics/lookup', nobody, pass)).$1, 403);
      store.usersById.clear();
      expect((await post('minecraft/cosmetics/lookup', nobody, pass)).$1, 401);
    });
  });
}
