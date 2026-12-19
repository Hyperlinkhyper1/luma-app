import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:luma_sync_server/admin_totp.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/arena_browser.dart';
import 'package:luma_sync_server/arena_usage.dart';
import 'package:luma_sync_server/benchmark_github.dart';
import 'package:luma_sync_server/benchmark_prompts.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

/// The arena.ai browser's side on luma-sync: what it makes of a downloaded
/// file, who gets to see the screen, and what a saved match turns into.
void main() {
  group('arenaContentOf', () {
    test('finds the page in a download, a copy and a fenced reply', () {
      const page = '<!DOCTYPE html><html><body>hi</body></html>';
      for (final text in [page, 'Here you go:\n```html\n$page\n```\nEnjoy!']) {
        final content = arenaContentOf(utf8.encode(text));
        expect(content.problem, isEmpty);
        expect(content.page, isTrue);
        expect(content.text, '$page\n');
      }
    });

    test('a cut-off page, a binary and an empty file are refused', () {
      expect(arenaContentOf(utf8.encode('<!DOCTYPE html><html><body>')).problem,
          contains('cut off'));
      expect(arenaContentOf(Uint8List.fromList([1, 0, 2])).problem, isNotEmpty);
      expect(arenaContentOf(Uint8List(0)).problem, isNotEmpty);
    });

    test('text without a page is kept as text', () {
      final content = arenaContentOf(utf8.encode('{"version": 1}'));
      expect(content.page, isFalse);
      expect(content.problem, isEmpty);
    });

    test('a zip becomes one page with its own files put in', () {
      final content = arenaContentOf(_zip({
        'node_modules/x/index.html': '<html>wrong</html>',
        'app/about.html': '<html>about</html>',
        'app/index.html': '<!DOCTYPE html><html><head>'
            '<link rel="stylesheet" href="./css/a.css">'
            '<script defer src="late.js"></script>'
            '<script src="https://cdn.example.com/three.js"></script>'
            '<script type="module" src="/main.js?v=2"></script></head>'
            '<body><img src="img/a.png"></body></html>',
        'app/css/a.css': 'body{color:red}',
        'app/main.js': 'const s = "</script>";',
        'app/late.js': 'late();',
        'app/img/a.png': 'PNG',
      }));
      expect(content.problem, isEmpty);
      final html = content.text;
      expect(html, contains('<style>\nbody{color:red}\n</style>'));
      expect(html, contains('<script type="module">\nconst s = "<\\/script>";'));
      expect(html, contains('src="https://cdn.example.com/three.js"'));
      expect(html, contains('src="data:image/png;base64,UE5H"'));
      expect(html.indexOf('late();'), greaterThan(html.indexOf('<img')));
      expect(html.trim(), endsWith('</html>'));
    });

    test('built output wins over the source it came from', () {
      final content = arenaContentOf(_zip({
        'index.html': '<html><script src="/src/main.tsx"></script></html>',
        'src/main.tsx': 'x',
        'dist/index.html': '<html>built</html>',
      }));
      expect(content.text, '<html>built</html>\n');
    });

    test('a project that still needs building says so', () {
      final source = arenaContentOf(_zip({
        'index.html':
            '<html><script type="module" src="/src/main.tsx"></script></html>',
        'src/main.tsx': 'render()',
      }));
      expect(source.problem, contains('needs building'));
      expect(source.needsBuild, isTrue);
      final split = arenaContentOf(_zip({
        'index.html':
            '<html><script type="module" src="a.js"></script></html>',
        'a.js': "import { b } from './b.js';",
        'b.js': 'export const b = 1;',
      }));
      expect(split.problem, contains('needs building'));
    });

    test('a missing file, no page and a broken zip are named', () {
      expect(
          arenaContentOf(
                  _zip({'a.html': '<html><script src="x.js"></script></html>'}))
              .problem,
          contains('x.js'));
      expect(arenaContentOf(_zip({'a.txt': 'x'})).problem, contains('no .html'));
      expect(arenaContentOf(utf8.encode('PK\u0003\u0004 nothing')).problem,
          contains('damaged'));
    });
  });

  test('descriptions say how the vote went, within the limit', () {
    String of(String side, String result, {String mode = 'random'}) =>
        arenaDescription(
            mode: mode, side: side, result: result, opponent: 'B' * 80);
    expect(of('a', 'a'), startsWith('API · arena.ai, random 1v1 · voted better'));
    expect(of('b', 'a'), contains('lost the vote to'));
    expect(of('a', 'tie', mode: 'choose'), contains('side by side · tied with'));
    expect(of('a', ''), 'API · arena.ai, random 1v1.');
    expect(of('b', 'a').length, lessThan(300));
    expect(
        arenaDescription(mode: 'agent', side: 'a', result: '', opponent: ''),
        'Agent · arena.ai, Agent Mode.');
  });

  test('tests that need luma\'s tools or Blender are left out', () {
    expect(arenaTakesKind('pagoda'), isTrue);
    expect(arenaTakesKind('bug_fixing'), isTrue);
    expect(arenaTakesKind('cathedral'), isFalse);
    expect(arenaTakesKind('transit_launch'), isFalse);
    expect(arenaTakesKind('nope'), isFalse);
  });

  group('the dashboard', () {
    late Directory dir;
    late Directory shared;
    late HttpServer server;
    late ServerSocket screen;
    late List<Socket> viewers;
    late String cookie;
    late AiUsageStore usage;
    late Api api;
    const owner = 'owner';
    late _FakeGithub github;
    final client = HttpClient();
    const adminKey = 'test-admin-key-that-is-long-enough-123';

    String origin() => 'http://localhost:${server.port}';

    Future<(int, String, HttpHeaders)> send(String method, String path,
        {Object? json,
        String? form,
        String? as,
        String? from,
        bool anonymous = false}) async {
      final request =
          await client.openUrl(method, Uri.parse('${origin()}$path'));
      request.followRedirects = false;
      if (!anonymous) request.headers.set('cookie', as ?? cookie);
      if (method == 'POST') request.headers.set('origin', from ?? origin());
      if (json != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(json));
      } else if (form != null) {
        request.headers.set('content-type', 'application/x-www-form-urlencoded');
        request.write(form);
      }
      final response = await request.close();
      return (
        response.statusCode,
        await utf8.decodeStream(response),
        response.headers
      );
    }

    Future<Map<String, dynamic>> state() async =>
        jsonDecode((await send('GET', '/admin/arena/state')).$2)
            as Map<String, dynamic>;

    Future<String> copy(String text) async {
      final (status, body, _) =
          await send('POST', '/admin/arena/copied', json: {'text': text});
      expect(status, 200, reason: body);
      return ((jsonDecode(body) as Map)['file'] as Map)['id'] as String;
    }

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('luma_arena');
      shared = await Directory.systemTemp.createTemp('arena');
      screen = await ServerSocket.bind(
          InternetAddress('${shared.path}/screen.sock',
              type: InternetAddressType.unix),
          0);
      viewers = [];
      screen.listen((socket) {
        viewers.add(socket);
        socket.write('RFB 003.008\n');
        socket.listen(socket.add, onError: (Object _) {});
      });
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
        adminKey: adminKey,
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
        adminTotpRequired: true,
        arenaBrowserDir: shared.path,
      );
      github = _FakeGithub();
      usage = await AiUsageStore.open(dir.path);
      final accounts = await Store.open(dir.path);
      accounts.userIdByEmail['aydenjue@outlook.com'] = owner;
      api = Api(
        accounts,
        config,
        Mailer(MailConfig.fromEnvironment(const {})),
        await FamilyStore.open(dir.path),
        await ChatStore.open(dir.path),
        usage,
        await SubwayStore.open(dir.path),
        await RecipeStore.open(dir.path),
        await AiModelCatalogStore.open(dir.path),
        await AiBenchmarkStore.open(dir.path),
        benchmarkGithub: github,
      );
      server =
          await shelf_io.serve(api.handler, InternetAddress.loopbackIPv4, 0);

      final login = (await send('POST', '/admin/login',
              form: 'key=$adminKey', anonymous: true))
          .$2;
      final token =
          RegExp(r'name="enrollment" value="([^"]+)"').firstMatch(login)![1]!;
      final secret = base32Decode(
          RegExp(r'secret=([A-Z2-7]+)').firstMatch(login)![1]!)!;
      final code =
          totpCode(secret, totpStep(DateTime.now().millisecondsSinceEpoch));
      final enrolled = await send('POST', '/admin/login/enroll',
          form: Uri(queryParameters: {'enrollment': token, 'code': code}).query,
          anonymous: true);
      cookie = enrolled.$3['set-cookie']!.first.split(';').first;
    });

    tearDown(() async {
      for (final viewer in viewers) {
        viewer.destroy();
      }
      await server.close(force: true);
      await screen.close();
      await dir.delete(recursive: true);
      await shared.delete(recursive: true);
    });

    Future<WebSocket> watch({String? as, String? from}) => WebSocket.connect(
          'ws://localhost:${server.port}/admin/arena/socket',
          headers: {'cookie': as ?? cookie, 'origin': from ?? origin()},
        );

    test('the screen streams both ways for a signed-in operator', () async {
      final socket = await watch();
      final frames = StreamIterator(socket);
      expect(await frames.moveNext(), isTrue);
      expect(utf8.decode(frames.current as List<int>), 'RFB 003.008\n');
      socket.add([1, 2, 3]);
      expect(await frames.moveNext(), isTrue);
      expect(frames.current, [1, 2, 3]);

      viewers.single.destroy();
      expect(await frames.moveNext(), isFalse);
      await socket.close();
    });

    test('nobody else gets the screen', () async {
      // Signed out means a redirect to the login page, which is no upgrade.
      final refused = throwsA(
          anyOf(isA<WebSocketException>(), isA<HttpException>()));
      await expectLater(watch(as: 'nothing=1'), refused);
      await expectLater(watch(from: 'https://evil.example'), refused);
      expect(viewers, isEmpty);
      // The bare key opens the rest of the dashboard, not this.
      final request = await client
          .getUrl(Uri.parse('${origin()}/admin/arena/socket'));
      request.headers.set('x-admin-key', adminKey);
      expect((await request.close()).statusCode, isNot(101));
      expect(viewers, isEmpty);
    });

    test('the page brings its own strict policy', () async {
      final (status, html, headers) = await send('GET', '/admin/arena');
      expect(status, 200);
      expect(html, contains('arena.js'));
      expect(headers.value('content-security-policy'),
          allOf(contains("script-src 'self'"), isNot(contains('unsafe'))));
      expect((await send('GET', '/admin/arena/web/novnc.js')).$1, 200);
      expect((await send('GET', '/admin/arena/web/runner.mjs')).$1, 404);
      expect((await send('GET', '/admin/arena', anonymous: true)).$1, 302);
      final (_, prompt, _) = await send('GET', '/admin/arena/prompt/pagoda');
      expect((jsonDecode(prompt) as Map)['prompt'], benchmarkPromptFor('pagoda'));
    });

    test('the buttons write a command, from this site only', () async {
      Future<int> open(Object mode, {String? from}) async =>
          (await send('POST', '/admin/arena/open',
                  json: {'mode': mode}, from: from))
              .$1;
      expect(await open('https://evil.example'), 400);
      expect(await open('random', from: 'https://evil.example'), 403);
      final command = File('${shared.path}/command.json');
      expect(command.existsSync(), isFalse);
      expect(await open('choose'), 200);
      expect(jsonDecode(command.readAsStringSync()),
          {'do': 'open', 'page': 'choose'});
    });

    test('a match becomes the entries that were ticked', () async {
      String page(String text) =>
          '<!DOCTYPE html><html><canvas></canvas>$text</html>';
      final a = await copy(page('left'));
      final b = await copy(page('right'));
      expect((await state())['files'], hasLength(2));

      Map<String, Object> side(String name, String file, {bool keep = true}) =>
          {'name': name, 'file': file, 'keep': keep, 'effort': 'high'};
      final (status, body, _) = await send('POST', '/admin/arena/import', json: {
        'kind': 'pagoda',
        'mode': 'random',
        'result': 'b',
        'a': side('Loser 1', a),
        'b': side('Winner 2', b),
      });
      expect(status, 200, reason: body);
      final store = await AiBenchmarkStore.open(dir.path);
      final loser = (await store.rosterEntry('pagoda_loser_1_high'))!;
      final winner = (await store.rosterEntry('pagoda_winner_2_high'))!;
      expect(winner.model, 'Winner 2 (High)');
      expect(winner.description,
          'API · arena.ai, random 1v1 · voted better than Loser 1 (High).');
      expect(loser.description, contains('lost the vote to Winner 2 (High)'));
      expect(utf8.decode((await store.readScene('pagoda_winner_2_high'))!.bytes),
          contains('right'));
      expect((await state())['files'], isEmpty);

      final calls = usage.usageCalls(owner);
      expect(calls.map((c) => c['id']),
          {'arena:pagoda_loser_1_high', 'arena:pagoda_winner_2_high'});
      expect(calls.first['feature'], kArenaUsageFeature);
      expect(calls.first['outputTokens'], greaterThan(0));
      expect(calls.first['costUsd'], isNull);
    });

    test('the list says what the chosen model still needs', () async {
      final file =
          await copy('<!DOCTYPE html><html><canvas></canvas>hi</html>');
      final (status, body, _) =
          await send('POST', '/admin/arena/import', json: {
        'kind': 'pagoda',
        'mode': 'agent',
        'result': '',
        'a': {
          'name': 'GPT Astra 6.3',
          'file': file,
          'keep': true,
          'effort': 'high',
          'vendor': 'openai',
        },
      });
      expect(status, 200, reason: body);

      Future<Map> pagoda(String query) async {
        final (status, body, _) = await send('GET', '/admin/arena/todo?$query');
        expect(status, 200, reason: body);
        final tests =
            ((jsonDecode(body) as Map)['tests'] as List).cast<Map>().toList();
        expect(tests.map((t) => t['value']),
            allOf(contains('engine'), isNot(contains('cathedral'))));
        expect(tests.where((t) => t['value'] != 'pagoda').map((t) => t['done']),
            everyElement(isFalse));
        return tests.firstWhere((t) => t['value'] == 'pagoda');
      }

      for (final query in [
        'model=gpt-6.3-astra&effort=high',
        'model=GPT+6.3+Astra+(High)',
      ]) {
        expect((await pagoda(query))['done'], isTrue, reason: query);
      }
      final low = await pagoda('model=GPT+6.3+Astra&effort=low');
      expect(low['done'], isFalse);
      expect(low['levels'], ['high']);
      expect((await pagoda('model=GPT+6.3+Luna&effort=high'))['levels'],
          isEmpty);
      expect((await send('GET', '/admin/arena/todo')).$1, 400);

      final setup = jsonDecode((await send('GET', '/admin/arena/setup')).$2);
      expect((setup as Map)['models'],
          contains(equals({'name': 'GPT Astra 6.3', 'vendor': 'openai'})));
    });

    test('an older entry counts once it is marked, on its own day', () async {
      Future<void> save(String description, List<int>? bytes) async {
        final request = await client.postUrl(Uri.parse(origin()).replace(
            path: '/admin/benchmarks/upload',
            queryParameters: {
              'kind': 'pagoda',
              'id': 'pagoda_old',
              'model': 'Old (Low)',
              'description': description,
            }));
        request.headers
          ..set('cookie', cookie)
          ..set('origin', origin());
        if (bytes != null) request.add(bytes);
        final response = await request.close();
        final body = await utf8.decodeStream(response);
        expect(response.statusCode, 200, reason: body);
        await api.logArenaUsage();
      }

      await save('Built by hand.',
          utf8.encode('<!DOCTYPE html><html><canvas></canvas>old</html>'));
      expect(usage.usageCalls(owner), isEmpty);
      final made = (await (await AiBenchmarkStore.open(dir.path))
          .sceneTimes())['pagoda_old'];
      await save('API · arena.ai, random 1v1.', null);
      await api.logArenaUsage();
      expect(usage.usageCalls(owner).single['atMs'], made);
    });

    test('nothing is saved when one ticked side is bad', () async {
      final good =
          await copy('<!DOCTYPE html><html><canvas></canvas>ok</html>');
      final bad = await copy('just some prose');
      Future<(int, String, HttpHeaders)> save(Map<String, Object> b,
              {String kind = 'pagoda'}) =>
          send('POST', '/admin/arena/import', json: {
            'kind': kind,
            'mode': 'random',
            'result': 'a',
            'a': {'name': 'One', 'file': good, 'keep': true},
            'b': b,
          });
      expect((await save({'name': 'Two', 'file': bad, 'keep': true})).$2,
          contains('no HTML page'));
      expect((await save({'name': 'Two', 'file': good, 'keep': true})).$2,
          contains('same file'));
      expect((await save({'name': '', 'file': bad, 'keep': true})).$2,
          contains('name of model B'));
      expect((await save({'keep': false}, kind: 'cathedral')).$1, 400);
      expect(await (await AiBenchmarkStore.open(dir.path))
          .rosterEntry('pagoda_one'), isNull);

      // Unticked, the same side only lends its name to the description.
      final (status, body, _) =
          await save({'name': 'Two', 'file': bad, 'keep': false});
      expect(status, 200, reason: body);
      final entry = await (await AiBenchmarkStore.open(dir.path))
          .rosterEntry('pagoda_one');
      expect(entry!.description, contains('voted better than Two'));
    });

    test('a project to build has its whole zip committed, once', () async {
      final zip = _zip({
        'index.html':
            '<html><script type="module" src="/src/main.tsx"></script></html>',
        'src/main.tsx': 'render()',
      });
      const id = 'abcdefgh12';
      final files = Directory('${shared.path}/files')..createSync();
      File('${files.path}/$id.bin').writeAsBytesSync(zip);
      File('${files.path}/$id.json').writeAsStringSync(jsonEncode(
          {'name': '../my robots.zip', 'size': zip.length, 'atMs': 1}));
      await copy('just some prose');

      Future<Map<String, dynamic>> broken(String state_) async {
        for (var i = 0; i < 100; i++) {
          final file = ((await state())['files'] as List)
              .cast<Map<String, dynamic>>()
              .singleWhere((f) => f['id'] == id);
          final found = file['broken'] as Map<String, dynamic>;
          if (found['state'] == state_) return found;
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        fail('The zip never became $state_.');
      }

      github.error = 'GitHub answered 500.';
      expect((await broken('failed'))['error'], contains('500'));
      await state();
      expect(github.sent, hasLength(1), reason: 'a failure waits for a click');

      github.error = null;
      final again =
          await send('POST', '/admin/arena/files/$id/broken', json: {});
      expect(again.$1, 200);
      expect((await broken('committed'))['url'], _FakeGithub.url);
      await state();
      expect(github.sent, hasLength(2));
      expect(github.sent.last.name, 'my-robots-$id.zip');
      expect(github.sent.last.bytes, zip);
      expect((await ArenaBrowserFolder(shared.path).read(id))!.commitUrl,
          _FakeGithub.url);
    });

    test('files are removed by id, and only by id', () async {
      final id = await copy('<html>x</html>');
      await send('POST', '/admin/arena/files/..%2F..%2Fstatus/delete', json: {});
      expect((await state())['files'], hasLength(1));
      await send('POST', '/admin/arena/files/$id/delete', json: {});
      expect((await state())['files'], isEmpty);
    });
  });
}

class _FakeGithub extends BenchmarkGithubPublisher {
  _FakeGithub()
      : super(
          environment: const {'LUMA_BENCHMARK_GITHUB_TOKEN': 'tok'},
          transport: (method, url, headers, body) async =>
              (status: 500, body: '{}'),
        );

  static const url = 'https://github.com/x/y/commit/c1';
  final sent = <({String name, List<int> bytes})>[];
  String? error;

  @override
  Future<String> publishBroken(
      {required String name, required List<int> bytes}) async {
    sent.add((name: name, bytes: bytes));
    if (error case final message?) throw GithubPublishException(message);
    return url;
  }
}

/// A zip of [files], stored without compression.
Uint8List _zip(Map<String, String> files) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  List<int> u16(int v) => [v & 255, v >> 8 & 255];
  List<int> u32(int v) => [...u16(v & 0xffff), ...u16(v >> 16)];
  files.forEach((path, text) {
    final name = utf8.encode(path);
    final data = utf8.encode(text);
    final sizes = [...u32(0), ...u32(data.length), ...u32(data.length)];
    final at = out.length;
    out
      ..add([...u32(0x04034b50), ...u16(20), ...u16(0), ...u16(0), ...u32(0)])
      ..add([...sizes, ...u16(name.length), ...u16(0), ...name, ...data]);
    central
      ..add([...u32(0x02014b50), ...u16(20), ...u16(20), ...u16(0), ...u16(0)])
      ..add([...u32(0), ...sizes, ...u16(name.length), ...u16(0), ...u16(0)])
      ..add([...u16(0), ...u16(0), ...u32(0), ...u32(at), ...name]);
  });
  final directory = central.takeBytes();
  final at = out.length;
  out
    ..add(directory)
    ..add([...u32(0x06054b50), ...u16(0), ...u16(0)])
    ..add([...u16(files.length), ...u16(files.length)])
    ..add([...u32(directory.length), ...u32(at), ...u16(0)]);
  return out.takeBytes();
}
