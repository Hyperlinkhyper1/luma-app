import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:luma_sync_server/ai_mode_routing.dart';
import 'package:luma_sync_server/fish_library.dart';
import 'package:luma_sync_server/fish_species_file.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// A tiny stand-in for the GitHub Git Data API over an in-memory repository:
/// enough of refs, trees, blobs and commits for FishLibrary.
class FakeGithub {
  FakeGithub(Map<String, String> files) {
    _commit(files, 'initial');
  }

  final Map<String, String> blobs = {};
  final Map<String, Map<String, String>> trees = {};
  final Map<String, ({String tree, String message})> commits = {};
  late String head;
  final List<String> calls = [];

  String _sha(String text) => sha1.convert(utf8.encode(text)).toString();

  String _tree(Map<String, String> files) {
    final shas = {for (final e in files.entries) e.key: _blob(e.value)};
    final sha = _sha(jsonEncode(shas));
    trees[sha] = shas;
    return sha;
  }

  String _blob(String text) {
    final sha = _sha('blob:$text');
    blobs[sha] = text;
    return sha;
  }

  void _commit(Map<String, String> files, String message) {
    final tree = _tree(files);
    final sha = _sha('commit:$tree:$message:${commits.length}');
    commits[sha] = (tree: tree, message: message);
    head = sha;
  }

  Map<String, String> get files => {
        for (final e in trees[commits[head]!.tree]!.entries) e.key: blobs[e.value]!,
      };

  /// Someone else pushing to the branch.
  void push(Map<String, String> changes) =>
      _commit({...files, ...changes}, 'outside push');

  Future<({int status, String body})> call(
      String method, Uri url, Map<String, String> headers, String? body) async {
    if (url.host == 'raw.githubusercontent.com') {
      // /<owner>/<repo>/<commit>/<path…>
      final segments = url.pathSegments;
      calls.add('RAW ${segments.skip(3).join('/')}');
      final tree = trees[commits[segments[2]]?.tree];
      final sha = tree?[segments.skip(3).join('/')];
      return sha == null ? (status: 404, body: '404') : (status: 200, body: blobs[sha]!);
    }
    final path = url.path.replaceFirst(RegExp(r'^/repos/[^/]+/[^/]+'), '');
    calls.add('$method $path');
    ({int status, String body}) ok(Object json) =>
        (status: 200, body: jsonEncode(json));
    final input = body == null ? null : jsonDecode(body) as Map<String, dynamic>;
    if (method == 'GET' && path == '/git/ref/heads/master') {
      return ok({'object': {'sha': head}});
    }
    if (method == 'GET' && path.startsWith('/git/trees/')) {
      final commit = commits[path.substring('/git/trees/'.length)]!;
      return ok({
        'tree': [
          for (final e in trees[commit.tree]!.entries)
            {'path': e.key, 'type': 'blob', 'sha': e.value},
        ],
      });
    }
    if (method == 'GET' && path.startsWith('/git/blobs/')) {
      final text = blobs[path.substring('/git/blobs/'.length)];
      if (text == null) return (status: 404, body: '{"message":"Not Found"}');
      return ok({'content': base64.encode(utf8.encode(text)), 'encoding': 'base64'});
    }
    if (method == 'GET' && path.startsWith('/git/commits/')) {
      return ok({'tree': {'sha': commits[path.substring('/git/commits/'.length)]!.tree}});
    }
    if (method == 'POST' && path == '/git/blobs') {
      return ok({'sha': _blob(input!['content'] as String)});
    }
    if (method == 'POST' && path == '/git/trees') {
      final base = Map<String, String>.from(trees[input!['base_tree']]!);
      for (final entry in (input['tree'] as List).cast<Map>()) {
        base[entry['path'] as String] = entry['sha'] as String;
      }
      final sha = _sha(jsonEncode(base));
      trees[sha] = base;
      return ok({'sha': sha});
    }
    if (method == 'POST' && path == '/git/commits') {
      final sha = _sha('commit:${input!['tree']}:${input['message']}:${commits.length}');
      commits[sha] = (tree: input['tree'] as String, message: input['message'] as String);
      pending[sha] = (input['parents'] as List).first as String;
      return ok({'sha': sha});
    }
    if (method == 'PATCH' && path == '/git/refs/heads/master') {
      final sha = input!['sha'] as String;
      if (pending[sha] != head) {
        return (status: 422, body: '{"message":"Update is not a fast forward"}');
      }
      head = sha;
      return ok({'object': {'sha': sha}});
    }
    return (status: 404, body: '{"message":"Not Found"}');
  }

  final Map<String, String> pending = {};
}

const _trout = '''return {
	Name = "Trout",
	Rarity = "Common",
	RarityDenominator = 4,
	MinKg = 0.3,
	AverageKg = 1.2,
	MaxKg = 9,
	BaseValue = 10,
	Fight = 0.04,
	Pools = { "MainLake" },
	Seasons = { "Summer" },
	Shapes = {
		Normal = { "##" },
		Big = { "###" },
		Huge = { "###", "###" },
	},
	Build = function(b, kit)
		local rgb = kit.rgb
		b:fishBody(0.21, 0.12, { back = rgb(78, 90, 54), side = rgb(184, 188, 160), belly = rgb(240, 236, 224) })
	end,
}
''';

const _shark = '''return {
	Name = "Shark Meat",
	Rarity = "Common",
	RarityDenominator = 1 / 0.60,
	MinKg = 1,
	AverageKg = 1,
	MaxKg = 1,
	BaseValue = 35,
	Fight = 0,
	DropOnly = true,
	Shapes = {
		Normal = { "#" },
	},
}
''';

const _catalog = '''local JUNK = { "WoodenBranch" }
Catalog.Pools = {
	MainLake = { Name = "Gullhaven Sound", Area = "lake", Inherits = "OpenSea", Junk = JUNK },
	OpenSea = { Name = "Open Sea", Area = "open", Junk = JUNK },
	CoralShallows = { Name = "Coral Shallows", Area = "tropical", Inherits = "OpenSea", Junk = JUNK },
}
''';

Map<String, String> _syntheticRepo() => {
      'src/shared/AnglerCatalog.luau': _catalog,
      'src/shared/FishSpecies.luau': '-- format docs\nreturn {}\n',
      'src/shared/FishModels.luau':
          'local Builder = {}\nfunction Builder:fishBody() end\nlocal kit = {\n\trgb = rgb,\n}\n',
      'src/shared/FishMutations.luau': 'return {}\n',
      'src/shared/Fish/Trout.luau': _trout,
      'src/shared/Fish/SharkMeat.luau': _shark,
      'README.md': 'game',
    };

Request _get(String path) => Request('GET', Uri.parse('http://localhost$path'));
Request _post(String path, Object body) => Request(
    'POST', Uri.parse('http://localhost$path'),
    body: jsonEncode(body), headers: {'content-type': 'application/json'});

Future<Map<String, dynamic>> _json(FutureOr<Response> response) async =>
    jsonDecode(await (await response).readAsString()) as Map<String, dynamic>;

Future<FishJob?> _settle(FishLibrary library, String id) async {
  for (var i = 0; i < 600; i++) {
    final job = await _json(library.job(_get('/'), id));
    if (!const {'queued', 'generating', 'previewing', 'committing'}
        .contains(job['status'])) {
      await library.idle;
      return null;
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail('job $id never finished');
}

String _reply(String module) =>
    jsonEncode({
      'choices': [
        {'message': {'content': 'Here you go.\n```lua\n$module```\nShort note.'}},
      ],
      'usage': {'prompt_tokens': 100, 'completion_tokens': 50},
    });

void main() {
  late Directory dir;
  late FakeGithub github;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('luma_fish_library_test');
    github = FakeGithub(_syntheticRepo());
  });
  tearDown(() => dir.delete(recursive: true));

  FishLibrary library({
    List<String>? replies,
    List<String>? prompts,
    AiTransport? ai,
    LuauRunner? luau,
    String? token = 'gh-token',
    String? wikiDir,
  }) {
    final queue = [...?replies];
    // Previews read the wiki's Roblox mock and exporter; the fake runner
    // never executes them.
    final wiki = wikiDir ?? '${dir.path}/wiki';
    final mocks = Directory('$wiki/source/scripts/fish-models')..createSync(recursive: true);
    for (final name in ['roblox-mock.luau', 'export.luau']) {
      File('${mocks.path}/$name').writeAsStringSync('-- $name\n');
    }
    return FishLibrary(
      dataDir: dir.path,
      wikiDir: wiki,
      environment: {
        if (token != null) 'LUMA_FISHING_WATERS_GITHUB_TOKEN': token,
      },
      github: github.call,
      aiKey: (u) => u == AiUpstream.openrouter ? 'or-key' : null,
      batchPollInterval: Duration.zero,
      ai: ai ?? (method, url, headers, body) async {
        prompts?.add(body!);
        if (queue.isEmpty) return (status: 500, body: '{"error":"no reply"}');
        return (status: 200, body: _reply(queue.removeAt(0)));
      },
      luau: luau ??
          (source) async => (
                code: 0,
                stdout: 'FISHCHECK 1\n${jsonEncode(_fakeExport(source))}\n',
                stderr: '',
              ),
    );
  }

  group('species files', () {
    test('parse data lines, including divided odds', () {
      final trout = FishSpeciesFile('Trout', _trout).toJson();
      expect(trout['rarity'], 'Common');
      expect(trout['odds'], 4);
      expect(trout['pools'], ['MainLake']);
      expect(trout['seasons'], ['Summer']);
      expect(trout['requires'], isEmpty);
      expect(trout['hasBuild'], isTrue);
      final shark = FishSpeciesFile('SharkMeat', _shark).toJson();
      expect(shark['odds'], closeTo(1 / 0.6, 1e-9));
      expect(shark['dropOnly'], isTrue);
      expect(shark['hasBuild'], isFalse);
    });

    test('rewrite, insert and remove fields in module order', () {
      final edited = FishSpeciesFile('Trout', _trout).withFields({
        'Rarity': 'Rare',
        'Requires': ['Rain', 'Night'],
        'Seasons': <String>[],
        'MaxKg': 12.5,
      });
      final lines = edited.source.split('\n');
      expect(lines, contains('\tRarity = "Rare",'));
      expect(lines, contains('\tMaxKg = 12.5,'));
      expect(edited.source, isNot(contains('Seasons')));
      expect(lines.indexOf('\tRequires = { "Rain", "Night" },'),
          lines.indexOf('\tPools = { "MainLake" },') + 1);
      expect(edited.source, contains('Build = function'));
    });

    test('refuse modules that reach outside their Build', () {
      expect(forbiddenIdentifier(_trout), isNull);
      expect(forbiddenIdentifier('local x = require(123)'), 'require');
      expect(forbiddenIdentifier('game:GetService("HttpService")'), 'game');
      expect(forbiddenIdentifier('-- require(1)\nlocal s = "game"'), isNull);
      expect(forbiddenIdentifier('b:wait() p.task = 1'), isNull);
      expect(forbiddenIdentifier('getfenv(0)'), 'getfenv');
    });

    test('flag impossible conditions and bad data', () {
      final pools = {'MainLake', 'OpenSea'};
      FishSpeciesFile edit(Map<String, Object?> f) =>
          FishSpeciesFile('Trout', _trout).withFields(f);
      expect(edit({}).problem(pools), isNull);
      expect(edit({'Requires': ['Day', 'Night']}).problem(pools), contains('day and night'));
      // Weather keys are alternatives, so any mix of them is fine.
      expect(edit({'Requires': ['Rain', 'Clear', 'Supercell', 'BlackHole']}).problem(pools), isNull);
      expect(edit({'Requires': ['Hail']}).problem(pools), contains('Unknown condition'));
      expect(edit({'MinKg': 20}).problem(pools), contains('MinKg'));
      expect(edit({'Pools': ['Moon']}).problem(pools), contains('Unknown pool'));
      expect(edit({'Rarity': 'Mythic'}).problem(pools), contains('Rarity'));
    });

    test('names become ids and slugs', () {
      expect(fishIdFromName('ember snapper'), 'EmberSnapper');
      expect(fishIdFromName('!!'), isNull);
      expect(fishSlug('GreatWhiteTooth'), 'great-white-tooth');
    });
  });

  test('the library lists species, pools and what may be edited', () async {
    final json = await _json(library().library(_get('/admin/fishing-waters/fish')));
    expect(json['canCommit'], isTrue);
    expect((json['pools'] as List).map((p) => p['id']),
        ['MainLake', 'OpenSea', 'CoralShallows']);
    expect((json['pools'] as List).first['name'], 'Gullhaven Sound');
    expect((json['pools'] as List).first['inherits'], 'OpenSea');
    expect((json['pools'] as List).last['inherits'], 'OpenSea');
    final fish = {for (final f in json['fish'] as List) f['id']: f};
    expect(fish.keys, containsAll(['Trout', 'SharkMeat']));
    expect(fish['Trout']['seasons'], ['Summer']);
  });

  test('without a token the library reads files raw, spending two API calls', () async {
    final json = await _json(library(token: null).library(_get('/')));
    expect(json['canCommit'], isFalse);
    expect((json['fish'] as List).map((f) => f['id']), containsAll(['Trout', 'SharkMeat']));
    expect(github.calls.where((c) => !c.startsWith('RAW ')), hasLength(2));
    expect(github.calls, contains('RAW src/shared/Fish/Trout.luau'));
  });

  test('GitHub failures answer with a reason the proxy passes through', () async {
    final lib = FishLibrary(
      dataDir: dir.path,
      environment: const {},
      github: (method, url, headers, body) async =>
          (status: 403, body: '{"message":"API rate limit exceeded for 1.2.3.4."}'),
    );
    final response = await lib.library(_get('/'));
    expect(response.statusCode, 424);
    expect((await _json(response))['message'], contains('rate limit'));
  });

  test('a repo still on the single-file layout says so', () async {
    github = FakeGithub({'src/shared/AnglerCatalog.luau': _catalog});
    final json = await _json(library().library(_get('/')));
    expect(json['fish'], isEmpty);
    expect(json['problem'], contains('src/shared/Fish'));
  });

  test('quick edits commit one rewritten module', () async {
    final lib = library();
    final json = await _json(lib.quickEdit(
        _post('/', {
          'changes': {
            'rarity': 'Uncommon',
            'value': 22,
            'seasons': ['Winter', 'Spring'],
            'requires': ['Storm', 'Night'],
            'pools': ['MainLake', 'CoralShallows'],
          },
        }),
        'Trout'));
    expect(json['commit'], contains('/commit/'));
    final file = github.files['src/shared/Fish/Trout.luau']!;
    expect(file, contains('\tRarity = "Uncommon",'));
    expect(file, contains('\tBaseValue = 22,'));
    expect(file, contains('\tSeasons = { "Spring", "Winter" },'));
    expect(file, contains('\tRequires = { "Storm", "Night" },'));
    expect(file, contains('\tPools = { "MainLake", "CoralShallows" },'));
    expect(github.files['src/shared/Fish/SharkMeat.luau'], _shark);
    expect(github.commits[github.head]!.message, startsWith('Fish library: Trout'));

    final all = await _json(lib.quickEdit(
        _post('/', {'changes': {'seasons': ['Spring', 'Summer', 'Autumn', 'Winter']}}), 'Trout'));
    expect(all['fish']['seasons'], isEmpty);
    expect(github.files['src/shared/Fish/Trout.luau'], isNot(contains('Seasons')));
  });

  test('quick edits refuse bad values and need the token', () async {
    final lib = library();
    for (final changes in [
      {'minKg': 50},
      {'requires': ['Day', 'Night']},
      {'pools': ['Atlantis']},
      {'rarity': 'Mythic'},
      {'nope': 1},
    ]) {
      final response = await lib.quickEdit(_post('/', {'changes': changes}), 'Trout');
      expect(response.statusCode, 400, reason: '$changes');
    }
    expect(github.files['src/shared/Fish/Trout.luau'], _trout);
    final readOnly = await library(token: null)
        .quickEdit(_post('/', {'changes': {'value': 1}}), 'Trout');
    expect(readOnly.statusCode, 503);
  });

  test('a new fish is generated, previewed, approved and committed', () async {
    final wiki = Directory('${dir.path}/wiki')..createSync();
    final prompts = <String>[];
    final module = _trout
        .replaceFirst('"Trout"', '"Ember Snapper"')
        .replaceFirst('"Common"', '"Epic"')
        .replaceFirst('{ "MainLake" }', '{ "OpenSea" }');
    final lib = library(replies: [module], prompts: prompts, wikiDir: wiki.path);
    final created = await _json(lib.createJob(_post('/', {
      'mode': 'new',
      'provider': 'openrouter',
      'model': 'vendor/model',
      'effort': 'high',
      'prompt': 'Glowing orange fins.',
      'fields': {
        'name': 'Ember Snapper',
        'rarity': 'Rare',
        'seasons': ['Autumn'],
        'requires': ['Night'],
        'pools': ['CoralShallows'],
      },
    })));
    expect(created['fishId'], 'EmberSnapper');
    await _settle(lib, created['id'] as String);
    final job = await _json(lib.job(_get('/'), created['id'] as String));
    expect(job['status'], 'ready', reason: '${job['error']}');
    expect(job['hasPreview'], isTrue);
    // The chosen fields win over what the model wrote.
    expect(job['result'], contains('\tRarity = "Rare",'));
    expect(job['result'], contains('\tPools = { "CoralShallows" },'));
    expect(job['result'], contains('\tRequires = { "Night" },'));
    expect(job['result'], contains('\tSeasons = { "Autumn" },'));
    expect(job['notes'], contains('Short note'));
    final sent = jsonDecode(prompts.single) as Map;
    expect(sent['reasoning'], {'effort': 'high'});
    expect(jsonEncode(sent['messages']), contains('Glowing orange fins'));
    expect(jsonEncode(sent['messages']), contains('Coral Shallows'));

    final preview = await lib.preview(_get('/'), created['id'] as String);
    expect(jsonDecode(await preview.readAsString())['parts'], isNotEmpty);

    final approved = await _json(lib.approveJob(_post('/', {}), created['id'] as String));
    expect(approved['status'], 'committed');
    expect(github.files['src/shared/Fish/EmberSnapper.luau'], job['result']);
    expect(github.commits[github.head]!.message, startsWith('Add Ember Snapper'));
    expect(File('${dir.path}/fish_models/ember-snapper.json').existsSync(), isTrue);
    expect(File('${wiki.path}/.fish-refresh-request').existsSync(), isTrue);
  });

  test('a broken module goes back to the model with the error', () async {
    final prompts = <String>[];
    final bad = _trout.replaceFirst('local rgb = kit.rgb', 'local http = require(12345)\n\t\tlocal rgb = kit.rgb');
    final good = _trout.replaceFirst('BaseValue = 10', 'BaseValue = 12');
    final lib = library(replies: [bad, good], prompts: prompts);
    final created = await _json(lib.createJob(_post('/', {
      'mode': 'edit',
      'fishId': 'Trout',
      'provider': 'openrouter',
      'model': 'vendor/model',
      'effort': '',
      'prompt': 'Worth a bit more.',
    })));
    await _settle(lib, created['id'] as String);
    final job = await _json(lib.job(_get('/'), created['id'] as String));
    expect(job['status'], 'ready');
    expect(job['result'], contains('BaseValue = 12'));
    expect(prompts, hasLength(2));
    expect(prompts.last, contains('require'));
    expect(job['original'], _trout);
  });

  test('a new fish built only from spheres goes back for a mesh skin', () async {
    final prompts = <String>[];
    final spheres = _trout.replaceFirst(
        'b:fishBody(0.21, 0.12, {', 'b:layered("Body", Vector3.zero, Vector3.one, {');
    final lib = library(
      replies: [spheres, _trout],
      prompts: prompts,
      // Stands in for the real exporter: only fishBody bodies report a skin.
      luau: (source) async {
        final fish = _fakeExport(source);
        if (source.contains('b:fishBody(')) fish['skin'] = {'mode': 'bands', 'rings': <Object>[]};
        return (code: 0, stdout: 'FISHCHECK 1\n${jsonEncode(fish)}\n', stderr: '');
      },
    );
    File('${dir.path}/wiki/source/scripts/fish-models/export.luau')
        .writeAsStringSync('local function encodeSkin() end\n');
    final created = await _json(lib.createJob(_post('/', {
      'mode': 'new', 'provider': 'openrouter', 'model': 'm', 'effort': '', 'prompt': '',
      'fields': {'name': 'Ember Snapper', 'pools': ['OpenSea']},
    })));
    await _settle(lib, created['id'] as String);
    final job = await _json(lib.job(_get('/'), created['id'] as String));
    expect(job['status'], 'ready', reason: '${job['error']}');
    expect(prompts, hasLength(2));
    expect(prompts.last, contains('smooth 3D mesh skin'));
    expect(job['result'], contains('b:fishBody('));
    final preview = jsonDecode(await (await lib.preview(_get('/'), created['id'] as String)).readAsString());
    expect(preview['skin'], isNotNull);
  });

  group('smooth skins', () {
    // Packed parts: chest side/back/belly spheres, then a fin.
    List<Object> part(List<num> size, List<num> pos, String color) =>
        [1, ...size, ...pos, 1, 0, 0, 0, 1, 0, 0, 0, 1, color, 'SmoothPlastic', 0];
    final parts = [
      part([2.4, 0.96, 0.48], [0.4, 0, 0], '#c41e2e'),
      part([2.364, 0.8256, 0.4858], [0.4, 0.1152, 0], '#78101e'),
      part([2.328, 0.768, 0.4829], [0.4, -0.1344, 0], '#ec786e'),
      part([0.4, 0.3, 0.01], [-1.6, 0, 0], '#333333'),
    ];
    Map<String, dynamic> raw({List<num> shift = const [0, 0, 0]}) => {
          'id': 'Trout',
          'scale': 4,
          'mode': 'bands',
          'rings': [
            [0.4, 0.05, -0.05, 0.03],
            [0.1, 0.12, -0.12, 0.06],
            [-0.4, 0.02, -0.02, 0.01],
          ],
          'swatch': {
            'Side': [2.4, 0.96, 0.48, 0.4 - shift[0], 0 - shift[1], 0 - shift[2]],
            'Back': [2.364, 0.8256, 0.4858, 0.4 - shift[0], 0.1152 - shift[1], 0 - shift[2]],
            'Belly': [2.328, 0.768, 0.4829, 0.4 - shift[0], -0.1344 - shift[1], 0 - shift[2]],
          },
          'hide': [
            [2.4, 0.96, 0.48, 0.4 - shift[0], 0 - shift[1], 0 - shift[2]],
            [2.364, 0.8256, 0.4858, 0.4 - shift[0], 0.1152 - shift[1], 0 - shift[2]],
            [2.328, 0.768, 0.4829, 0.4 - shift[0], -0.1344 - shift[1], 0 - shift[2]],
          ],
        };

    test('fit the export: swatch and hidden parts by index, rings in studs', () {
      final skin = fitSkin(parts, raw())!;
      expect(skin['swatch'], [0, 1, 2]);
      expect(skin['hide'], [0, 1, 2]);
      expect(skin['mode'], 'bands');
      expect(skin['z'], 0);
      expect((skin['rings'] as List).first, [1.6, 0.2, -0.2, 0.12]);
    });

    test('follow an export that moved the whole model', () {
      final skin = fitSkin(parts, raw(shift: [0.5, -0.25, 0.1]))!;
      expect(skin['swatch'], [0, 1, 2]);
      expect(skin['z'], 0.1);
      expect((skin['rings'] as List).first, [2.1, -0.05, -0.45, 0.12]);
    });

    test('give up when the parts are from another build', () {
      final other = [...parts]..removeAt(1);
      expect(fitSkin(other, raw()), isNull);
      expect(fitSkin(parts, {'id': 'Trout', 'none': true}), isNull);
    });

    test('read only well-formed FISHSKIN lines', () {
      final lines = fishSkinLines('FISHCHECK 1\nFISHSKIN {"id":"Trout","none":true}\r\n'
          'FISHSKIN {broken\nFISHSKINERR Pike no Side swatch\n');
      expect(lines.keys, ['Trout']);
    });

    test('served models gain the game\'s skin', () async {
      final bundles = <String>[];
      final lib = library(luau: (source) async {
        bundles.add(source);
        return (code: 0, stdout: 'FISHSKIN ${jsonEncode(raw())}\n', stderr: '');
      });
      final models = Directory('${dir.path}/wiki/source/public/models/fish')
        ..createSync(recursive: true);
      File('${models.path}/trout.json')
          .writeAsStringSync(jsonEncode({'id': 'Trout', 'parts': parts, 'variants': {}}));
      final model = await _json(lib.model(_get('/'), 'trout'));
      expect((model['skin'] as Map)['swatch'], [0, 1, 2]);
      expect(bundles.single, contains(fishSkinScript));
      expect(bundles.single, contains('FishSpecies["Trout"]'));
      // Built once per game commit, then kept.
      await _json(lib.model(_get('/'), 'trout'));
      expect(bundles, hasLength(1));
      expect(File('${dir.path}/fish_skins.json').existsSync(), isTrue);
    });

    test('previews carry the skin, and a new sphere-only fish goes back', () async {
      final prompts = <String>[];
      final spheres = _trout.replaceFirst(
          'b:fishBody(0.21, 0.12, {', 'b:layered("Body", Vector3.zero, Vector3.one, {');
      final lib = library(
        replies: [spheres, _trout],
        prompts: prompts,
        luau: (source) async {
          final fish = _fakeExport(source);
          final skin = source.contains('b:fishBody(')
              ? {
                  'id': fish['id'], 'scale': 4, 'mode': 'bands',
                  'rings': [[0.5, 0.05, -0.05, 0.04], [-0.5, 0.02, -0.02, 0.01]],
                  'swatch': {'Side': [1, 0.4, 0.3, 0, 0, 0]},
                  'hide': [[1, 0.4, 0.3, 0, 0, 0]],
                }
              : {'id': fish['id'], 'none': true};
          return (
            code: 0,
            stdout: 'FISHCHECK 1\nFISHSKIN ${jsonEncode(skin)}\n${jsonEncode(fish)}\n',
            stderr: ''
          );
        },
      );
      final created = await _json(lib.createJob(_post('/', {
        'mode': 'new', 'provider': 'openrouter', 'model': 'm', 'effort': '', 'prompt': '',
        'fields': {'name': 'Ember Snapper', 'pools': ['OpenSea']},
      })));
      await _settle(lib, created['id'] as String);
      final job = await _json(lib.job(_get('/'), created['id'] as String));
      expect(job['status'], 'ready', reason: '${job['error']}');
      expect(prompts, hasLength(2));
      expect(prompts.last, contains('smooth 3D mesh skin'));
      final preview = jsonDecode(
          await (await lib.preview(_get('/'), created['id'] as String)).readAsString());
      expect(preview['skin']['swatch'], [0, 0, 0]);
      expect(preview['skin']['hide'], [0]);
      expect(preview['skin']['rings'][0], [2, 0.2, -0.2, 0.16]);
    });
  });

  test('a failing preview is retried, then the job fails', () async {
    final lib = library(
        replies: [_trout, _trout, _trout],
        luau: (source) async => (code: 1, stdout: '', stderr: 'bundle:12: attempt to call a nil value'));
    final created = await _json(lib.createJob(_post('/', {
      'mode': 'edit', 'fishId': 'Trout', 'provider': 'openrouter',
      'model': 'm', 'effort': '', 'prompt': 'x',
    })));
    await _settle(lib, created['id'] as String);
    final job = await _json(lib.job(_get('/'), created['id'] as String));
    expect(job['status'], 'failed');
    expect(job['error'], contains('nil value'));
  });

  test('approving fails safely when the file changed on GitHub meanwhile', () async {
    final lib = library(replies: [_trout.replaceFirst('BaseValue = 10', 'BaseValue = 11')]);
    final created = await _json(lib.createJob(_post('/', {
      'mode': 'edit', 'fishId': 'Trout', 'provider': 'openrouter',
      'model': 'm', 'effort': '', 'prompt': 'x',
    })));
    await _settle(lib, created['id'] as String);
    github.push({'src/shared/Fish/Trout.luau': _trout.replaceFirst('BaseValue = 10', 'BaseValue = 99')});
    expect((await _json(lib.job(_get('/'), created['id'] as String)))['status'], 'ready');
    final response = await lib.approveJob(_post('/', {}), created['id'] as String);
    expect(response.statusCode, 409);
    expect((await _json(response))['error'], 'conflict');
    expect(github.files['src/shared/Fish/Trout.luau'], contains('BaseValue = 99'));
    // Unrelated pushes don't block a commit: it is rebuilt on the new head.
    github.push({'README.md': 'changed'});
    final quick = await lib.quickEdit(_post('/', {'changes': {'fight': 0.05}}), 'Trout');
    expect(quick.statusCode, 200);
    expect(github.files['README.md'], 'changed');
  });

  test('jobs need a provider with a key and a sane request', () async {
    final lib = library();
    Future<int> status(Map<String, Object?> body) async =>
        (await lib.createJob(_post('/', body))).statusCode;
    final base = {'mode': 'edit', 'fishId': 'Trout', 'provider': 'openrouter', 'model': 'm', 'effort': '', 'prompt': 'x'};
    expect(await status({...base, 'provider': 'google'}), 400);
    expect(await status({...base, 'model': 'bad model!'}), 400);
    expect(await status({...base, 'prompt': ''}), 400);
    expect(await status({...base, 'image': 'data:text/html;base64,AAAA'}), 400);
    expect(await status({'mode': 'new', 'provider': 'openrouter', 'model': 'm', 'effort': '',
        'fields': {'name': 'X Fish', 'pools': <String>[]}}), 400);
    expect(await status({...base, 'host': 'Wafer US!'}), 400);
  });

  test('a batch model uses the OpenRouter Batch API', () async {
    final paths = <String>[];
    final lib = library(ai: (method, url, headers, body) async {
      paths.add(url.path);
      if (url.path == '/api/v1/chat/completions') {
        return (
          status: 404,
          body: jsonEncode({
            'error': {
              'message':
                  'deepseek/deepseek-v4.1-flash-1017:batch cannot be used with the chat/completions endpoint (adapter MorphBatchAdapter).',
            }
          })
        );
      }
      expect(method, 'POST');
      final sent = jsonDecode(body!) as Map;
      expect(sent['endpoint'], '/v1/chat/completions');
      expect(sent['model'], 'deepseek/deepseek-v4.1-flash-1017');
      expect(sent['provider'], {
        'only': ['morph'],
        'allow_fallbacks': false
      });
      final request = (sent['requests'] as List).single as Map;
      final input = request['body'] as Map;
      expect(input['reasoning'], {'effort': 'high'});
      expect(input.containsKey('provider'), isFalse);
      return (
        status: 202,
        body: jsonEncode({
          'id': 'batch_123',
          'status': 'completed',
          'usage': {
            'prompt_tokens': 100,
            'completion_tokens': 50,
            'cost': 0.01
          },
          'results': [
            {
              'custom_id': request['custom_id'],
              'response': {
                'status_code': 200,
                'body': {
                  ...jsonDecode(_reply(_trout)) as Map,
                  'usage': {
                    'prompt_tokens': 100,
                    'completion_tokens': 50,
                    'cost': null
                  },
                }
              },
            }
          ],
        })
      );
    });
    final created = await _json(lib.createJob(_post('/', {
      'mode': 'edit',
      'fishId': 'Trout',
      'provider': 'openrouter',
      'model': 'deepseek/deepseek-v4.1-flash-1017:batch',
      'effort': 'high',
      'prompt': 'Improve the fins.',
      'host': 'morph',
    })));
    await _settle(lib, created['id'] as String);
    final job = await _json(lib.job(_get('/'), created['id'] as String));
    expect(job['status'], 'ready', reason: '${job['error']}');
    expect(job['tokens'], 150);
    expect(job['cost'], 0.01);
    expect(job['model'], 'deepseek/deepseek-v4.1-flash-1017:batch');
    expect(paths, ['/api/v1/batches']);
  });

  test('a picked OpenRouter host is pinned without fallbacks', () async {
    final prompts = <String>[];
    final lib = library(
        replies: [_trout.replaceFirst('BaseValue = 10', 'BaseValue = 12')],
        prompts: prompts);
    final created = await _json(lib.createJob(_post('/', {
      'mode': 'edit',
      'fishId': 'Trout',
      'provider': 'openrouter',
      'model': 'vendor/model',
      'effort': '',
      'prompt': 'x',
      'host': 'wafer/fp8',
    })));
    expect(created['host'], 'wafer/fp8');
    await _settle(lib, created['id'] as String);
    final sent = jsonDecode(prompts.first) as Map;
    expect(sent['model'], 'vendor/model');
    expect(sent['provider'], {
      'order': ['wafer/fp8'],
      'allow_fallbacks': false
    });
  });

  test('a queued batch is polled through retries and then previewed', () async {
    final calls = <String>[];
    String? requestId;
    var polls = 0;
    final waiting = Completer<void>();
    final resume = Completer<void>();
    final lib = library(ai: (method, url, headers, body) async {
      calls.add('$method ${url.path}');
      expect(headers['Authorization'], 'Bearer or-key');
      expect(headers['HTTP-Referer'], 'https://luma-app.cc');
      expect(headers['X-OpenRouter-Title'], 'luma');
      expect(headers['X-OpenRouter-Categories'], 'game,programming-app');
      if (method == 'POST') {
        requestId = ((jsonDecode(body!) as Map)['requests'] as List)
            .single['custom_id'] as String;
        return (
          status: 202,
          body: '{"id":"batch_queued","status":"validating"}'
        );
      }
      expect(body, isNull);
      switch (++polls) {
        case 1:
          waiting.complete();
          await resume.future;
          return (status: 429, body: 'Too many requests');
        case 2:
          return (status: 503, body: 'Temporarily unavailable');
        case 3:
          throw const SocketException('Connection reset');
        case 4:
          return (
            status: 200,
            body: '{"id":"batch_queued","status":"in_progress"}'
          );
        case 5:
          return (
            status: 200,
            body: '{"id":"batch_queued","status":"completed","results":null}'
          );
        default:
          return (
            status: 200,
            body: jsonEncode({
              'id': 'batch_queued',
              'status': 'completed',
              'results': [
                {
                  'custom_id': 'another-request',
                  'error': {'message': 'Ignore this result'}
                },
                {
                  'custom_id': requestId,
                  'response': {
                    'status_code': 200,
                    'body': jsonDecode(_reply(_trout.replaceFirst(
                        'BaseValue = 10', 'BaseValue = 12')))
                  }
                },
              ],
            })
          );
      }
    });
    final created = await _json(lib.createJob(_post('/', {
      'mode': 'edit',
      'fishId': 'Trout',
      'provider': 'openrouter',
      'model': 'deepseek/deepseek-v4.1-flash-1017:batch',
      'effort': '',
      'prompt': 'x',
    })));
    await waiting.future;
    final pending = await _json(lib.job(_get('/'), created['id'] as String));
    expect(pending['status'], 'generating');
    expect(pending['stage'], contains('batch_queued'));
    expect(github.files['src/shared/Fish/Trout.luau'], _trout);
    resume.complete();
    await _settle(lib, created['id'] as String);
    final job = await _json(lib.job(_get('/'), created['id'] as String));
    expect(job['status'], 'ready', reason: '${job['error']}');
    expect(job['tokens'], 150);
    expect(job['hasPreview'], isTrue);
    expect(calls, [
      'POST /api/v1/batches',
      ...List.filled(6, 'GET /api/v1/batches/batch_queued')
    ]);
    final approved =
        await _json(lib.approveJob(_post('/', {}), created['id'] as String));
    expect(approved['status'], 'committed');
    expect(
        github.files['src/shared/Fish/Trout.luau'], contains('BaseValue = 12'));
  });

  for (final status in [
    'failed',
    'expired',
    'cancelled',
    'request-error',
    'http-error',
    'missing-result'
  ]) {
    test('a batch $status surfaces as a failed fish job', () async {
      String? requestId;
      final lib = library(ai: (method, url, headers, body) async {
        if (method == 'POST') {
          requestId = ((jsonDecode(body!) as Map)['requests'] as List)
              .single['custom_id'] as String;
          return (
            status: 202,
            body: '{"id":"batch_bad","status":"validating"}'
          );
        }
        if (status == 'http-error')
          return (
            status: 402,
            body: '{"error":{"message":"Insufficient credits"}}'
          );
        if (status == 'request-error' || status == 'missing-result') {
          return (
            status: 200,
            body: jsonEncode({
              'id': 'batch_bad',
              'status': 'completed',
              'results': [
                if (status == 'request-error')
                  {
                    'custom_id': requestId,
                    'error': {'message': 'Model refused this request'},
                  }
              ],
            })
          );
        }
        return (
          status: 200,
          body: jsonEncode({'id': 'batch_bad', 'status': status})
        );
      });
      final created = await _json(lib.createJob(_post('/', {
        'mode': 'edit',
        'fishId': 'Trout',
        'provider': 'openrouter',
        'model': 'deepseek/deepseek-v4.1-flash-1017:batch',
        'effort': '',
        'prompt': 'x',
      })));
      await _settle(lib, created['id'] as String);
      final job = await _json(lib.job(_get('/'), created['id'] as String));
      expect(job['status'], 'failed');
      expect(
          job['error'],
          contains(switch (status) {
            'request-error' => 'Model refused this request',
            'http-error' => 'Insufficient credits',
            'missing-result' => 'did not return this fish request',
            _ => status,
          }));
      expect(github.files['src/shared/Fish/Trout.luau'], _trout);
    });
  }

  test('discarding a queued batch stops polling and prevents a preview',
      () async {
    final polling = Completer<void>();
    final resume = Completer<void>();
    var polls = 0;
    final lib = library(ai: (method, url, headers, body) async {
      if (method == 'POST')
        return (
          status: 202,
          body: '{"id":"batch_discard","status":"validating"}'
        );
      polls++;
      polling.complete();
      await resume.future;
      return (
        status: 200,
        body: '{"id":"batch_discard","status":"in_progress"}'
      );
    });
    final created = await _json(lib.createJob(_post('/', {
      'mode': 'edit',
      'fishId': 'Trout',
      'provider': 'openrouter',
      'model': 'deepseek/deepseek-v4.1-flash-1017:batch',
      'effort': '',
      'prompt': 'x',
    })));
    await polling.future;
    final discarded =
        await _json(lib.discardJob(_post('/', {}), created['id'] as String));
    expect(discarded['status'], 'discarded');
    resume.complete();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final job = await _json(lib.job(_get('/'), created['id'] as String));
    expect(job['status'], 'discarded');
    expect(job['hasPreview'], isFalse);
    expect(polls, 1);
  });

  final game = Platform.environment['LUMA_TEST_FISHING_WATERS'] ??
      '${Directory.current.path}/../../Roblox Fishing Waters';
  final wikiSource = Platform.environment['LUMA_TEST_WIKI_SOURCE'] ??
      '${Directory.current.path}/../../Portofilio';
  final lute = Platform.environment['LUMA_TEST_LUTE'] ?? 'lute';
  final haveGame = Directory('$game/src/shared/Fish').existsSync() &&
      File('$wikiSource/scripts/fish-models/export.luau').existsSync();

  test('the real game builds a previewed species under lute', () async {
    final files = <String, String>{};
    for (final entity in Directory('$game/src/shared').listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.luau')) {
        final rel = entity.path.substring(game.length + 1).replaceAll(r'\', '/');
        files[rel] = entity.readAsStringSync();
      }
    }
    github = FakeGithub(files);
    final wiki = Directory('${dir.path}/wiki/source/scripts/fish-models')..createSync(recursive: true);
    for (final name in ['roblox-mock.luau', 'export.luau']) {
      File('$wikiSource/scripts/fish-models/$name').copySync('${wiki.path}/$name');
    }
    // Every species in the game passes the module checks.
    final pools = {'MainLake', 'OpenSea', 'SoddenMire', 'CoralShallows', 'CinderIsles', 'FrostmereExpanse'};
    for (final e in files.entries.where((e) => e.key.startsWith('src/shared/Fish/'))) {
      final id = e.key.split('/').last.replaceAll('.luau', '');
      expect(FishSpeciesFile(id, e.value).problem(pools), isNull, reason: id);
    }
    final pike = files['src/shared/Fish/Pike.luau']!
        .replaceFirst('"Pike"', '"Lava Pike"')
        .replaceAll(RegExp(r'rgb\(\d+, \d+, \d+\)'), 'rgb(230, 90, 30)');
    final lib = FishLibrary(
      dataDir: dir.path,
      wikiDir: '${dir.path}/wiki',
      environment: const {'LUMA_FISHING_WATERS_GITHUB_TOKEN': 't'},
      github: github.call,
      aiKey: (_) => 'k',
      ai: (method, url, headers, body) async => (status: 200, body: _reply(pike)),
      luau: (source) async {
        final file = File('${dir.path}/bundle.luau')..writeAsStringSync(source);
        final run = await Process.run(lute, ['run', file.path]);
        return (code: run.exitCode, stdout: '${run.stdout}', stderr: '${run.stderr}');
      },
    );
    final created = await _json(lib.createJob(_post('/', {
      'mode': 'new', 'provider': 'openrouter', 'model': 'm', 'effort': '', 'prompt': '',
      'fields': {'name': 'Lava Pike', 'pools': ['CinderIsles'], 'requires': ['Clear', 'Day']},
    })));
    await _settle(lib, created['id'] as String);
    final job = await _json(lib.job(_get('/'), created['id'] as String));
    expect(job['status'], 'ready', reason: '${job['error']}');
    final model = jsonDecode(await (await lib.preview(_get('/'), created['id'] as String)).readAsString());
    expect(model['id'], 'LavaPike');
    expect((model['parts'] as List).length, greaterThan(20));
    expect((model['variants'] as Map).keys, containsAll(['Albino', 'Rainbow', 'Windy']));
    expect(jsonEncode(model['parts']), contains('#e65a1e'));
  }, skip: haveGame ? false : 'needs the game and wiki checkouts', timeout: const Timeout(Duration(minutes: 3)));
}

/// What the exporter would print for the bundle's one species: a single
/// block part, plus an Albino variant that repaints it.
Map<String, Object> _fakeExport(String bundle) {
  final id = RegExp(r'FishModels\.has\("(\w+)"\)').firstMatch(bundle)![1]!;
  Map<String, Object> part(String color) => {
        'n': 'Body', 's': 'sphere', 'z': [1, 0.4, 0.3], 'p': [0, 0, 0],
        'r': [[1, 0, 0], [0, 1, 0], [0, 0, 1]], 'c': color, 'm': 'SmoothPlastic',
      };
  Map<String, Object> model(String color) => {
        'parts': [part(color)], 'effects': <Object>[],
        'boundsCenter': [0, 0, 0], 'boundsSize': [1, 0.4, 0.3],
      };
  return {
    'id': id,
    'view': [0.18, 0.16, 1],
    'variants': {'Normal': model('#336699'), 'Albino': model('#f0f0f0')},
  };
}
