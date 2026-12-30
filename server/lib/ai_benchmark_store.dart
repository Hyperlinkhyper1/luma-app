import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'asset_models.dart';
import 'benchmark_generate.dart';
import 'benchmark_tasks.dart';
import 'benchmark_token_use.dart';
import 'document_benchmarks.dart';
import 'airline_game.dart';
import 'robot_battles.dart';
import 'tool_benchmarks.dart';
import 'util.dart';
import 'weapon_skin_scene.dart';

/// One interactive benchmark scene the app can download, e.g. a model's
/// independent implementation of the Pagoda, Engine, or Cathedral test.
///
/// The roster (id, kind, display name, description) lives in a `manifest.json`
/// next to the scenes; the heavy blobs — one HTML or GLB file per scene plus
/// optional PNG previews — live beside it. All three used to ship
/// inside the app bundle (`assets/tests/`), where ~6 MB of scenes made every
/// download bigger for data most installs never open. They now live on the
/// server and the app fetches them on demand, caching them on disk.
/// A scene as the website's Benchmarks page lists it (see
/// [AiBenchmarkStore.publicCatalog]).
typedef PublicBenchmark = ({
  String id,
  String kind,
  String model,
  String description,
  String vendor,
  bool hasPreview,
  int previewAtMs,
});

class AiBenchmarkEntry {
  const AiBenchmarkEntry({
    required this.id,
    required this.kind,
    required this.model,
    required this.description,
    required this.sizeBytes,
    required this.sha256,
    required this.updatedAtMs,
    required this.hasPreview,
    this.previewSha256 = '',
    this.vendor = '',
    this.harness = '',
    this.score,
    this.partOneScore,
    this.tokenUse,
  });

  /// What making the scene used, or null when that was never recorded.
  final BenchmarkTokenUse? tokenUse;

  /// For a scored text test, how many of the report's checks the model got
  /// right against the current `benchmarkTaskSet`. Null for every other test
  /// and for reports scored against an older, easier task set.
  final ({int passed, int total})? score;

  /// The score of a report from before the test had a second part.
  final ({int passed, int total})? partOneScore;

  /// How the scene was made: `api` (one model call, the default) or `agent`
  /// (a coding-agent CLI that could test and revise its page). '' for an
  /// entry from before the tag, which counts as `api`.
  final String harness;

  /// File stem of the scene, e.g. `pagoda_haiku45`. Also the detail-route key
  /// the client caches the download under.
  final String id;

  /// `pagoda`, `engine`, `pc`, `cathedral`, `keyboard` or `cruise_ship` — which test this
  /// scene implements.
  final String kind;

  /// Display name of the benchmarked model, e.g. `Haiku 4.5`.
  final String model;
  final String description;

  /// Vendor key of the company behind [model] (`anthropic`, `openai`, …), or
  /// '' when the app should work it out from the model name as it always has.
  final String vendor;

  /// The scene file's size and SHA-256, so the client can verify a download
  /// before pointing a WebView at it.
  final int sizeBytes;
  final String sha256;

  /// Last modification time of the scene file, milliseconds since epoch.
  final int updatedAtMs;

  /// Whether a per-scene PNG preview exists. Without one the client falls
  /// back to the kind's generic artwork, then to a plain icon tile.
  final bool hasPreview;

  /// SHA-256 of the preview PNG, or '' when there is none. The client caches
  /// previews on disk and re-downloads when this changes, so a re-rendered
  /// banner actually reaches installs that already cached the old one.
  final String previewSha256;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'model': model,
        'description': description,
        'sizeBytes': sizeBytes,
        'sha256': sha256,
        'updatedAtMs': updatedAtMs,
        'hasPreview': hasPreview,
        'previewSha256': previewSha256,
        if (vendor.isNotEmpty) 'vendor': vendor,
        if (harness.isNotEmpty) 'harness': harness,
        if (score case final s?) 'score': {'passed': s.passed, 'total': s.total},
        if (partOneScore case final s?)
          'partOneScore': {'passed': s.passed, 'total': s.total},
        if (tokenUse case final t?) 'tokenUse': t.toJson(),
      };
}

/// The roster's two run tags: one model call, or a coding agent.
const kBenchmarkHarnessTags = {'api', 'agent'};

/// Serves the AI benchmark scenes from disk.
///
/// Files are read from `<dataDir>/ai_benchmarks/`, overlaid on an optional
/// read-only seed directory (the `server/benchmarks/` checkout baked into the
/// Docker image, or `server/benchmarks/` when running from source): a file
/// the operator dropped into the data directory wins, everything else falls
/// back to the seed. The manifest is rebuilt from disk on every call, so an
/// operator who adds a scene and edits the manifest needs no restart and no
/// rescan step — the next manifest fetch simply lists it.
class AiBenchmarkStore {
  AiBenchmarkStore._(this._dataDir, this._seedDir, this.documents);

  final String _dataDir;
  final String? _seedDir;

  /// Builds the Excel, PowerPoint and Word tests' files; null without the
  /// document-runner container.
  final DocumentRunner? documents;
  final _weaponSkinViewers = <String, WeaponSkinViewer?>{};

  Future<WeaponSkinViewer?> _weaponSkinViewer(WeaponSkinGun gun) async =>
      _weaponSkinViewers[gun.kind] ??=
          await WeaponSkinViewer.load(_seedDir, gun);

  static const dirName = 'ai_benchmarks';

  static final RegExp idPattern = RegExp(r'^[a-z0-9_]{1,80}$');

  /// Every test a scene can implement. A scene's id always starts with its
  /// kind and an underscore.
  static const kinds = [
    'pagoda',
    'engine',
    'pc',
    'cathedral',
    'keyboard',
    'cruise_ship',
    'server_rack',
    'sports_car',
    'train_world',
    'world_timeline',
    'fluid_sim',
    'galaxy',
    'cruise_port',
    'website_landing_page',
    'website_3d_showcase',
    'website_luma',
    'butterfly_knife',
    'weapon_skin',
    'deagle_skin',
    'm4a1s_skin',
    'xm1014_skin',
    'motherboard_pcb',
    'lego_scene',
    'transport_hub',
    'minecraft_models',
    'minecraft_clone',
    'fighter_jet',
    'weather_sim',
    'medieval_battle_film',
    'space_battle_film',
    'night_drive_film',
    'ascii_animations',
    'cyberpunk_svg',
    'bug_fixing',
    'data_analysis',
    'document_understanding',
    'planning_optimization',
    'security_review',
    'excel_workbook',
    'powerpoint_deck',
    'word_document',
    kTransitLaunch,
    kScaleDownTransit,
    kAssetThreejs,
    kAssetBlender,
    kRobotBattlesKind,
    kAirlineAlgorithmKind,
  ];

  static final RegExp vendorPattern = RegExp(r'^[a-z0-9-]{0,40}$');

  /// Cap on one uploaded scene. The biggest checked-in GLB is ~16 MB; this
  /// stays under Cloudflare's 100 MB request limit and GitHub's 100 MB file
  /// limit even after the base64 blob upload inflates it by a third.
  static const maxUploadBytes = 60 * 1024 * 1024;

  /// File extension a scene of [kind] is stored under.
  static String extForKind(String kind) =>
      isBlenderKind(kind) ? 'glb' : 'html';

  /// Whether a model can rewrite a scene of [kind]: a page it wrote itself,
  /// not a binary model or the viewer around an Office file.
  static bool rewritable(String kind) =>
      extForKind(kind) == 'html' &&
      !documentBenchmarks.containsKey(kind) &&
      !toolBenchmarks.containsKey(kind);

  /// Resolve the shared mesh and viewer before storing or publishing a skin,
  /// and build a document test's file.
  Future<List<int>> prepareScene(String kind, List<int> bytes) async {
    if (documentBenchmarks[kind] case final test?) {
      final file = isOfficeFile(bytes);
      final script = file
          ? null
          : parseDocumentScript(utf8.decode(bytes, allowMalformed: true));
      final runner = documents;
      if (runner == null) {
        throw const DocumentRunnerUnavailable(
            'The document runner isn\'t set up (LUMA_DOCUMENT_JOBS_DIR).');
      }
      final build = await runner.build(
          ext: test.ext, script: script, file: file ? bytes : null);
      return utf8.encode(renderDocumentPage(kind, build));
    }
    if (toolBenchmarks.containsKey(kind)) {
      if (!isToolReplay(utf8.decode(bytes, allowMalformed: true))) {
        throw ArgumentError('This test only takes the replay page that '
            '"Add benchmark" makes; the model has to make its files with '
            'luma\'s tools.');
      }
      return bytes;
    }
    if (benchmarkTasks.containsKey(kind)) {
      final page = utf8.decode(bytes, allowMalformed: true);
      return utf8.encode(renderBenchmarkTask(kind, parseBenchmarkTaskAnswer(page)));
    }
    if (kind == kRobotBattlesKind) {
      return prepareRobotBattlesScene(bytes);
    }
    if (kind == kAirlineAlgorithmKind) return prepareAirlineScene(bytes);
    final gun = kWeaponSkinGuns[kind];
    if (gun == null) return bytes;
    final recipe = parseWeaponSkinRecipe(bytes, gun: gun);
    final viewer = await _weaponSkinViewer(gun);
    if (viewer == null) {
      throw StateError('The Weapon Skin base assets are missing.');
    }
    return viewer.build(recipe);
  }

  /// Generic artwork lives under fixed historical names (`pagoda-preview.png`),
  /// so hyphens are allowed here — unlike scene ids, these never become cache
  /// keys or file stems, they are only looked up in the previews directory.
  static final RegExp _previewFilePattern = RegExp(r'^[a-z0-9_-]+\.png$');

  static Future<AiBenchmarkStore> open(String dataDir,
      {String? seedDir, DocumentRunner? documents}) async {
    await Directory('$dataDir/$dirName').create(recursive: true);
    await Directory('$dataDir/$dirName/previews').create(recursive: true);
    return AiBenchmarkStore._(dataDir, seedDir, documents);
  }

  String get _dir => '$_dataDir/$dirName';

  String get _thumbsDir => '$_dir/previews/thumbs';

  /// Bumps the store revision when a preview banner is written outside this
  /// class (e.g. by [PreviewRenderService]), so cached manifests and catalogs
  /// pick it up immediately.
  static void notifyPreviewChanged() => _revision++;

  /// Current mutation revision across stores in this process.
  static int get revision => _revision;

  /// Scenes uploaded from the admin dashboard, kept apart from the operator's
  /// hand-dropped overrides: an upload is also committed to the repo, and
  /// once a deploy brings that (or a later) version into the seed, the seed
  /// must win again — see [_sceneFile] and [_readRoster].
  String get _uploadsDir => '$_dir/uploads';

  File get _uploadsRoster => File('$_dir/uploads.json');

  /// Every roster entry with a servable scene, with the fields the
  /// dashboard's edit form shows. `named` is false for a scene the roster
  /// doesn't name, whose `model` is only derived from its id.
  Future<List<Map<String, dynamic>>> editableEntries({
    List<({String id, bool hasPreview})>? coverage,
  }) async {
    final roster = await _readRoster();
    final byId = {for (final item in roster.benchmarks) item.id: item};
    final tokens = await tokenUses();
    return [
      for (final c in coverage ?? await previewCoverage())
        {
          'id': c.id,
          'kind': byId[c.id]?.kind ?? _kindOf(c.id),
          'model': byId[c.id]?.model ?? _prettyId(c.id),
          'vendor': byId[c.id]?.vendor ?? '',
          'description': byId[c.id]?.description ?? '',
          'harness': byId[c.id]?.harness ?? '',
          'named': byId.containsKey(c.id),
          if (tokens[c.id] case final t?) 'tokenUse': t.toJson(),
        },
    ];
  }

  /// Stores a scene uploaded from the admin dashboard and adds (or replaces)
  /// its roster stanza. Returns the stanza as it belongs in the manifest, or
  /// throws [ArgumentError] with a message fit for the dashboard.
  ///
  /// With [bytes] null this edits an existing entry: only the stanza
  /// changes, and the scene already served for [id] stays.
  /// A [generationOrder] allows only the latest successful run to write
  /// the scene, including when an older batch is rechecked after a restart.
  ///
  /// [tokenUse] is what making the scene used. New [bytes] without one drop
  /// the old figures, unless [keepTokenUse] says it is the same run's scene.
  Future<Map<String, dynamic>> saveUpload({
    required String kind,
    required String id,
    required String model,
    required String vendor,
    required String description,
    required List<int>? bytes,
    String? harness,
    int? generationOrder,
    BenchmarkTokenUse? tokenUse,
    bool keepTokenUse = false,
  }) async {
    final scene = bytes != null && extForKind(kind) == 'html'
        ? trimToPage(bytes)
        : bytes;
    // Null keeps the tag the entry already has, so editing a name or
    // description never turns an agent run into an untagged one.
    final tag = harness ??
        (await _readRoster())
            .benchmarks
            .where((e) => e.id == id)
            .firstOrNull
            ?.harness ??
        '';
    final entry = validateUpload(
      kind: kind,
      id: id,
      model: model,
      vendor: vendor,
      description: description,
      bytes: scene,
      harness: tag,
    );
    return _serialized(_sceneWriteKey(id), () async {
      final currentGeneration = (await _readUploads())
          .where((e) => e['id'] == id)
          .firstOrNull?['generationOrder'] as int?;
      final order = generationOrder ?? currentGeneration;
      if (generationOrder != null &&
          currentGeneration != null &&
          generationOrder < currentGeneration) {
        throw const BenchmarkGenerationSuperseded();
      }
      if (scene == null) {
        if (await _sceneFile(id) == null) {
          throw ArgumentError('There is no test "$id" to edit.');
        }
      } else {
        final current = generationOrder == null ? null : await _sceneFile(id);
        if (current != null) {
          final backup = File('$_dataDir/benchmark_repairs/'
              '$id/${DateTime.now().microsecondsSinceEpoch}.html');
          await backup.parent.create(recursive: true);
          await backup.writeAsBytes(await _readSceneBytes(id, current),
              flush: true);
        }
        final target = current != null && _isOperatorScene(id, current)
            ? current
            : File(_uploadedScenePath(id));
        await target.parent.create(recursive: true);
        await atomicWriteBytes(target.path, scene);
      }

      await _serialized(_uploadsRoster.path, () async {
        final uploads = await _readUploads();
        final now = DateTime.now().millisecondsSinceEpoch;
        // Editing the name or description doesn't make a scene new.
        final before = scene != null
            ? null
            : uploads.where((e) => e['id'] == id).firstOrNull;
        uploads.removeWhere((e) => e['id'] == id);
        uploads.add({
          ...entry,
          'uploadedAtMs': now,
          'sceneAtMs': before?['sceneAtMs'] ?? before?['uploadedAtMs'] ?? now,
          if (order != null) 'generationOrder': order,
        });
        final rosterTmp = File('${_uploadsRoster.path}.tmp');
        await rosterTmp.writeAsString(jsonEncode(uploads));
        await renameReplacing(rosterTmp, _uploadsRoster.path);
      });
      if (tokenUse != null || (scene != null && !keepTokenUse)) {
        await _writeTokenUses((all) =>
            tokenUse == null ? all.remove(id) : all[id] = tokenUse);
      }
      _revision++;
      return entry;
    });
  }

  /// Deletes an uploaded scene with its roster stanza and preview. False
  /// when there is no such upload.
  Future<bool> deleteUpload(String id) async {
    if (!_validId(id)) return false;
    return _serialized(_sceneWriteKey(id), () async {
      final scene = File(_uploadedScenePath(id));
      if (!await scene.exists()) return false;
      await scene.delete();
      for (final file in [
        File('$_dir/previews/$id.png'),
        File('$_thumbsDir/$id.webp'),
        File('$_dir/framing/$id.json'),
      ]) {
        if (await file.exists()) await file.delete();
      }
      await _serialized(_uploadsRoster.path, () async {
        final uploads = await _readUploads();
        uploads.removeWhere((e) => e['id'] == id);
        await atomicWriteString(_uploadsRoster.path, jsonEncode(uploads));
      });
      await _writeTokenUses((all) => all.remove(id));
      _revision++;
      return true;
    });
  }

  /// Token counts sit beside the roster, so neither a deploy's newer manifest
  /// nor an entry without an upload loses them.
  File get _tokenUseFile => File('$_dir/token_use.json');

  /// What making each scene used, by scene id, where that is known.
  Future<Map<String, BenchmarkTokenUse>> tokenUses() async {
    try {
      final decoded = jsonDecode(await _tokenUseFile.readAsString()) as Map;
      return {
        for (final e in decoded.entries)
          if (BenchmarkTokenUse.parse(e.value) case final use?)
            e.key as String: use,
      };
    } on PathNotFoundException {
      return {};
    } on FormatException catch (e) {
      stderr.writeln('[luma] could not read benchmark token use: $e');
      return {};
    }
  }

  Future<void> _writeTokenUses(
          void Function(Map<String, BenchmarkTokenUse>) change) =>
      _serialized(_tokenUseFile.path, () async {
        final all = await tokenUses();
        final before = jsonEncode(all);
        change(all);
        final after = jsonEncode(all);
        if (after == before) return;
        await _tokenUseFile.parent.create(recursive: true);
        await atomicWriteString(_tokenUseFile.path, after);
        _revision++;
      });

  /// Adds [found] for entries that have no token counts yet.
  Future<void> addTokenUses(Map<String, BenchmarkTokenUse> found) async {
    if (found.isEmpty) return;
    await _writeTokenUses((all) {
      for (final e in found.entries) {
        all.putIfAbsent(e.key, () => e.value);
      }
    });
  }

  /// The generation that wrote each uploaded scene, by scene id.
  Future<Map<String, int>> generationOrders() async => {
        for (final e in await _readUploads())
          if (e['generationOrder'] case final int order) e['id'] as String: order,
      };

  /// When each uploaded scene arrived, by id, in milliseconds.
  Future<Map<String, int>> sceneTimes() async => {
        for (final e in await _readUploads())
          if (e['sceneAtMs'] ?? e['uploadedAtMs'] case final int at)
            e['id'] as String: at,
      };

  String _sceneWriteKey(String id) => '$_dir:scene:$id';

  String _uploadedScenePath(String id) => '$_uploadsDir/$id.${_extOf(id)}';

  bool _isOperatorScene(String id, File file) =>
      file.path == '$_dir/$id.${_extOf(id)}' ||
      file.path == '$_dir/$id/index.html';

  /// Applies a reviewed HTML patch to the live scene only if its source is
  /// still the one the operator reviewed. The roster is independent of it.
  Future<bool> replaceSceneIfCurrent(
          String id, Digest originalHash, List<int> bytes) =>
      _serialized(_sceneWriteKey(id), () async {
        final kind = kindOfId(id);
        if (kind == null || extForKind(kind) != 'html') return false;
        final current = await _sceneFile(id);
        if (current == null ||
            sha256.convert(await current.readAsBytes()) != originalHash) {
          return false;
        }
        final target = _isOperatorScene(id, current)
            ? current.path
            : _uploadedScenePath(id);
        await File(target).parent.create(recursive: true);
        await atomicWriteBytes(target, bytes);
        _revision++;
        return true;
      });

  /// Gives uploaded Robot Battles pages from before they carried the model's
  /// AI that AI back, out of the replies kept in [runsDir]. Returns how many
  /// pages changed; the rest are left as they were.
  Future<int> restoreRobotFighters(String runsDir) async {
    var restored = 0;
    for (final MapEntry(key: id, value: order)
        in (await generationOrders()).entries) {
      if (kindOfId(id) != kRobotBattlesKind) continue;
      final reply = File('$runsDir/${order.toRadixString(36)}.txt');
      if (!await reply.exists()) continue;
      await _serialized(_sceneWriteKey(id), () async {
        final scene = await _sceneFile(id);
        if (scene == null || scene.path != _uploadedScenePath(id)) return;
        final page = withRobotFighter(
          utf8.decode(await scene.readAsBytes(), allowMalformed: true),
          utf8.decode(await reply.readAsBytes(), allowMalformed: true),
        );
        if (page == null) return;
        await atomicWriteBytes(scene.path, utf8.encode(page));
        _revision++;
        restored++;
      });
    }
    return restored;
  }

  /// A pasted model reply often keeps the model's closing prose before the
  /// page, or the markdown fence around it, and the WebView shows that as
  /// text instead of the scene. Keeps the page alone; bytes that are already
  /// just a page come back untouched.
  static List<int> trimToPage(List<int> bytes) {
    final text = utf8.decode(bytes, allowMalformed: true);
    final page = extractBenchmarkHtml(text);
    if (page == null || page == text.replaceFirst('﻿', '').trim()) {
      return bytes;
    }
    return utf8.encode('$page\n');
  }

  static final Map<String, Future<void>> _writeQueues = {};

  /// Runs [body] after every earlier call with the same [key] has finished.
  /// The roster is read, changed and rewritten whole, and the store is
  /// opened fresh in many places, so two saves at once (parallel repairs)
  /// would otherwise overwrite each other's entry or fight over the temp
  /// file. The lock is process-wide for that reason.
  static Future<T> _serialized<T>(String key, Future<T> Function() body) {
    final previous = _writeQueues[key] ?? Future<void>.value();
    final result = previous.then((_) => body());
    final tail = result.then<void>((_) {}, onError: (Object _) {});
    _writeQueues[key] = tail;
    tail.whenComplete(() {
      if (identical(_writeQueues[key], tail)) _writeQueues.remove(key);
    });
    return result;
  }

  /// Checks an upload's metadata and bytes (unless null, for an edit) and
  /// returns its manifest stanza.
  static Map<String, dynamic> validateUpload({
    required String kind,
    required String id,
    required String model,
    required String vendor,
    required String description,
    required List<int>? bytes,
    String harness = '',
  }) {
    if (!kinds.contains(kind)) throw ArgumentError('Unknown test "$kind".');
    if (harness.isNotEmpty && !kBenchmarkHarnessTags.contains(harness)) {
      throw ArgumentError('Unknown run tag "$harness".');
    }
    if (!idPattern.hasMatch(id) ||
        !id.startsWith('${kind}_') ||
        id.length <= kind.length + 1) {
      throw ArgumentError('The id must look like ${kind}_my_model: '
          'lowercase letters, digits and underscores.');
    }
    final name = model.trim();
    if (name.isEmpty || name.length > 80) {
      throw ArgumentError('Give the model a name (up to 80 characters).');
    }
    if (!vendorPattern.hasMatch(vendor)) {
      throw ArgumentError('Unknown company "$vendor".');
    }
    if (description.length > 300) {
      throw ArgumentError('Keep the description under 300 characters.');
    }
    if (bytes != null) _checkSceneBytes(kind, bytes);
    return {
      'id': id,
      'kind': kind,
      'model': name,
      if (vendor.isNotEmpty) 'vendor': vendor,
      'description': describe(kind, name, description),
      if (harness.isNotEmpty) 'harness': harness,
    };
  }

  /// What each test asks for, as the tail of a generated description.
  static const _testSubjects = {
    'pagoda': 'Interactive 3D voxel pagoda garden above the clouds',
    'engine': 'Real-time cutaway V8 engine with moving pistons, cams and '
        'valves',
    'pc': 'Real-time 3D gaming PC build with RGB lighting and a boot sequence',
    'cathedral': 'Megalophobic cathedral interior, exported as a GLB',
    'keyboard': 'Interactive 3D mechanical keyboard with assembly animation '
        'and sound',
    'cruise_ship': 'MSC Virtuosa at sea with walkable decks, a day/night '
        'cycle and weather',
    'server_rack': 'Interactive 3D server-rack architecture simulator',
    'sports_car': '3D sports car studio reveal and test drive',
    'train_world': 'Miniature model railway with three trains and working '
        'signals',
    'world_timeline': 'Animated SVG timeline of world history',
    'fluid_sim': 'Real-time 3D water simulation in a glass tank you can stir '
        'and tilt',
    'galaxy': 'Cinematic spaceship voyage across a procedural spiral galaxy',
    'cruise_port': '3D cruise ship docked at the Lisbon cruise terminal',
    'website_landing_page': 'Landing page for the Ember & Bean coffee '
        'roastery',
    'website_3d_showcase': 'Scroll-driven 3D website for the Meridian Lift '
        'space elevator',
    'website_luma': 'Website for the luma app, built as one big ad',
    'butterfly_knife': 'Original butterfly knife design with a 3D reveal and '
        'flip tricks',
    'weapon_skin': 'Original CS2 AWP weapon skin',
    'deagle_skin': 'Original CS2 Desert Eagle weapon skin',
    'm4a1s_skin': 'Original CS2 M4A1-S weapon skin',
    'xm1014_skin': 'Original CS2 XM1014 weapon skin',
    'motherboard_pcb': 'Mini-ITX motherboard engineering workbench with '
        'analysis maps and heat prediction',
    'transport_hub': 'Harbour city with a three-runway airport, a port with nine '
        'real ships, a multi-level station, metro and tram',
    'lego_scene': 'Huge brick-built LEGO diorama with working mechanisms and '
        'walking minifigures',
    'minecraft_models': 'Ten textured Minecraft block models, from a crate to '
        'a huge machine with animated textures',
    'minecraft_clone': 'Playable 3D voxel survival and creative game in a '
        'chunked world with biomes, caves, crafting, smelting and mobs',
    'fighter_jet': 'Original sixth-generation fighter jet simulator with an '
        'animated cockpit, physics-based flight and aerial training',
    'weather_sim': 'Interactive 3D weather simulation with evolving supercells, '
        'tornadoes and other weather systems',
    'medieval_battle_film': '30–45 second real-time short film of an epic '
        'medieval battle',
    'space_battle_film': '30–45 second real-time short film of a space '
        'battle between MEGA ships and swarms of smaller craft',
    'night_drive_film': 'Code-to-video clip of at most 30 seconds, looking '
        'into the shops of a cyberpunk city from a car in a thunderstorm',
    'ascii_animations': 'Three animations made of ASCII characters: Christmas, a '
        'rollercoaster and a golden hour view',
    'cyberpunk_svg': 'Hyperdetailed cyberpunk city illustration built entirely '
        'in SVG code',
    'excel_workbook': 'Excel business review with a dashboard, charts and '
        'live formulas',
    'powerpoint_deck': 'PowerPoint investor deck',
    'word_document': 'Word annual report',
    kTransitLaunch: 'Launch package for a mondial-to-local transit company '
        '(plan, model, pitch, PNG route maps, 3D ship models, showcase and '
        'film), made with luma\'s tools',
    kScaleDownTransit: 'Launch package for a mondial-to-local transit company '
        '(plan, model, pitch, PNG route maps, 3D ship models, showcase and '
        'film), with ScaleDown making the tool calls',
    kRobotBattlesKind: '3D combat robot design, AI controller, animations and '
        'honest capability blueprint evaluated in the 3D arena',
    kAirlineAlgorithmKind: 'Algorithm that runs an airline for five years by '
        'itself, against rivals and luck',
  };

  static const _efforts = {
    'minimal': 'minimal',
    'low': 'low',
    'medium': 'medium',
    'high': 'high',
    'xhigh': 'extra-high',
    'max': 'max',
    'ultra': 'ultra',
  };

  static final RegExp _placeholder =
      RegExp(r'^[\s\-–—_.·?/]*$|^\s*(n/?a|none|tbd|todo)\s*$',
          caseSensitive: false);

  static final RegExp _effortSuffix = RegExp(r'^(.*?)\s*\(([A-Za-z]+)\)$');

  /// [description] as given, or a sentence built from the test and [model]
  /// when it is blank or only a placeholder such as "-", so no card ever
  /// shows an empty line or a lone dash.
  static String describe(String kind, String model, String description) {
    final text = description.trim();
    if (!_placeholder.hasMatch(text)) return text;
    final subject = _testSubjects[kind] ?? benchmarkTasks[kind]?.label ?? 'Benchmark scene';
    final name = model.trim();
    if (name.isEmpty) return '$subject.';
    final match = _effortSuffix.firstMatch(name);
    final effort = _efforts[match?.group(2)?.toLowerCase()];
    if (match == null || effort == null) return '$subject, built by $name.';
    return '$subject, built by ${match.group(1)} at $effort reasoning effort.';
  }

  static void _checkSceneBytes(String kind, List<int> bytes) {
    if (bytes.isEmpty) throw ArgumentError('The file is empty.');
    if (bytes.length > maxUploadBytes) {
      throw ArgumentError(
          'The file is over ${maxUploadBytes ~/ (1024 * 1024)} MB.');
    }
    final isGlb =
        bytes.length >= 12 && String.fromCharCodes(bytes.take(4)) == 'glTF';
    if (extForKind(kind) == 'glb') {
      if (!isGlb) {
        throw ArgumentError('The $kind test takes a binary .glb model.');
      }
    } else {
      final head = utf8.decode(bytes.take(4096).toList(), allowMalformed: true);
      if (isGlb || !head.contains('<')) {
        throw ArgumentError(
            'The $kind test takes a self-contained .html page.');
      }
      if (_canvasKinds.contains(kind) &&
          !_drawsOnCanvas.hasMatch(utf8.decode(bytes, allowMalformed: true))) {
        throw ArgumentError('The $kind test is a 3D scene, but this page '
            'never draws to a canvas. Is it meant for another test?');
      }
    }
  }

  /// Tests whose scenes are always WebGL. The banner renderer waits for
  /// their canvas, so a page without one (a CSS keyboard filed under the
  /// wrong test) can only ever fail there.
  static const _canvasKinds = {
    'pagoda',
    'engine',
    'pc',
    'cruise_ship',
    'sports_car',
    'train_world',
    'fluid_sim',
    'galaxy',
    'cruise_port',
    'butterfly_knife',
    'weapon_skin',
    'deagle_skin',
    'm4a1s_skin',
    'xm1014_skin',
    'motherboard_pcb',
    'lego_scene',
    'transport_hub',
    'minecraft_models',
    'minecraft_clone',
    'fighter_jet',
    'weather_sim',
    'medieval_battle_film',
    'space_battle_film',
    'night_drive_film',
    'website_3d_showcase',
    kAssetThreejs,
    kRobotBattlesKind,
  };

  static final RegExp _drawsOnCanvas = RegExp(
      r'''<canvas|getcontext\(|webgl|three(\.module)?(\.min)?\.js|["']three["']''',
      caseSensitive: false);

  Future<List<Map<String, dynamic>>> _readUploads() async {
    try {
      final decoded = jsonDecode(await _uploadsRoster.readAsString());
      if (decoded is List) {
        return [
          for (final e in decoded)
            if (e is Map<String, dynamic> && e['id'] is String) e,
        ];
      }
    } catch (_) {
      // No uploads yet, or a torn file: the seed roster still stands.
    }
    return [];
  }

  /// Every benchmarked scene, manifest order first, then any scene file on
  /// disk the manifest doesn't name yet (with a derived display name, so a
  /// dropped-in file shows up instead of silently 404ing).
  Future<List<AiBenchmarkEntry>> list() async {
    final roster = await _readRoster();
    final sceneFiles = await _indexSceneFiles();
    final previewFiles = await _indexPreviews();
    final tokens = await tokenUses();
    final entries = <AiBenchmarkEntry>[];
    final seen = <String>{};
    for (final item in roster.benchmarks) {
      final scene = sceneFiles[item.id];
      if (scene == null) continue;
      entries.add(await _describe(item, scene,
          preview: previewFiles['${item.id}.png'], tokenUse: tokens[item.id]));
      seen.add(item.id);
    }
    final extraIds = sceneFiles.keys
        .where((id) => !seen.contains(id))
        .toList()
      ..sort();
    for (final id in extraIds) {
      final scene = sceneFiles[id]!;
      entries.add(await _describe(
        _RosterItem(
          id: id,
          kind: _kindOf(id),
          model: _prettyId(id),
          description: describe(_kindOf(id), _prettyId(id), ''),
        ),
        scene,
        preview: previewFiles['$id.png'],
        tokenUse: tokens[id],
      ));
    }
    return entries;
  }

  /// What the Add benchmark dialog needs of the roster: each scene's test,
  /// model and roughly how much of it the model wrote. The dashboard polls
  /// this every two seconds while a run goes, so it hashes nothing, reads only
  /// weapon skins (once each), and is kept for [_authoredFor] or until a save.
  Future<List<AuthoredScene>> authoredScenes() {
    final now = DateTime.now();
    final kept = _authored;
    if (kept != null &&
        kept.revision == _revision &&
        now.difference(kept.at) < _authoredFor) {
      return kept.scenes;
    }
    final scenes = _readAuthoredScenes();
    final mine = (at: now, revision: _revision, scenes: scenes);
    _authored = mine;
    scenes.then<void>((_) {}, onError: (Object _) {
      if (identical(_authored, mine)) _authored = null;
    });
    return scenes;
  }

  static const _authoredFor = Duration(seconds: 20);

  /// Counts saves and deletions, in any store of this process.
  static int _revision = 0;
  ({DateTime at, int revision, Future<List<AuthoredScene>> scenes})? _authored;

  Future<List<AuthoredScene>> _readAuthoredScenes() async {
    final sceneFiles = await _indexSceneFiles();
    final out = <AuthoredScene>[];
    final seen = <String>{};
    Future<void> add(String id, String kind, String model) async {
      final scene = sceneFiles[id];
      if (scene == null) return;
      seen.add(id);
      final stat = await scene.stat();
      final gun = kWeaponSkinGuns[kind];
      out.add((
        kind: kind,
        model: model,
        bytes: gun == null ? stat.size : await _recipeBytes(scene, stat, gun),
      ));
    }

    for (final item in (await _readRoster()).benchmarks) {
      await add(item.id, item.kind, item.model);
    }
    final extraIds = sceneFiles.keys
        .where((id) => !seen.contains(id))
        .toList()
      ..sort();
    for (final id in extraIds) {
      await add(id, _kindOf(id), _prettyId(id));
    }
    return out;
  }

  final _recipeSizes = <String, ({FileStat stat, int bytes})>{};

  /// The size of the recipe in a stored weapon skin; the viewer around it is
  /// shared. Zero for a page that has none.
  Future<int> _recipeBytes(File file, FileStat stat, WeaponSkinGun gun) async {
    final known = _recipeSizes[file.path];
    if (known != null && _unchanged(known.stat, stat)) return known.bytes;
    var bytes = 0;
    try {
      bytes = WeaponSkinViewer.encode(parseWeaponSkinRecipe(
              await file.readAsBytes(),
              stored: true,
              gun: gun))
          .length;
    } on ArgumentError {
      // A hand-installed page without a recipe.
    }
    _recipeSizes[file.path] = (stat: stat, bytes: bytes);
    return bytes;
  }

  static bool _unchanged(FileStat a, FileStat b) =>
      a.size == b.size && a.modified == b.modified;

  /// Every servable scene id and whether it has a preview, in [list] order.
  /// Unlike [list] this hashes nothing, so the admin dashboard can poll it.
  Future<List<({String id, bool hasPreview})>> previewCoverage() async {
    final sceneFiles = await _indexSceneFiles();
    final previewFiles = await _indexPreviews();
    final ids = <String>[];
    final seen = <String>{};
    for (final item in (await _readRoster()).benchmarks) {
      if (seen.add(item.id) && sceneFiles.containsKey(item.id)) {
        ids.add(item.id);
      }
    }
    final extraIds = sceneFiles.keys.where((id) => !seen.contains(id)).toList()
      ..sort();
    ids.addAll(extraIds);
    return [
      for (final id in ids)
        (id: id, hasPreview: previewFiles.containsKey('$id.png')),
    ];
  }

  /// Every servable scene for the dashboard's banner catalog: roster
  /// metadata, whether it has a banner (and when that was written, so the
  /// thumbnail can be cache-busted) and whether a hand-set framing exists.
  /// Like [previewCoverage] it hashes nothing.
  /// Every servable scene with what the website's Benchmarks page shows:
  /// roster metadata and whether a preview exists. Like [previewCoverage] it
  /// hashes nothing, so an anonymous request can't make the server read
  /// every scene.
  Future<List<PublicBenchmark>> publicCatalog() async {
    final roster = await _readRoster();
    final byId = {for (final item in roster.benchmarks) item.id: item};
    final sceneFiles = await _indexSceneFiles();
    final previewFiles = await _indexPreviews();
    final ids = <String>[];
    final seen = <String>{};
    for (final item in roster.benchmarks) {
      if (seen.add(item.id) && sceneFiles.containsKey(item.id)) {
        ids.add(item.id);
      }
    }
    final extraIds = sceneFiles.keys.where((id) => !seen.contains(id)).toList()
      ..sort();
    ids.addAll(extraIds);
    final out = <PublicBenchmark>[];
    for (final id in ids) {
      final item = byId[id];
      final preview = previewFiles['$id.png'];
      final previewAtMs = preview == null
          ? 0
          : (await preview.stat()).modified.millisecondsSinceEpoch;
      out.add((
        id: id,
        kind: item?.kind ?? _kindOf(id),
        model: item?.model ?? _prettyId(id),
        description:
            item?.description ?? describe(_kindOf(id), _prettyId(id), ''),
        vendor: item?.vendor ?? '',
        hasPreview: preview != null,
        previewAtMs: previewAtMs,
      ));
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> bannerCatalog() async {
    final roster = await _readRoster();
    final byId = {for (final item in roster.benchmarks) item.id: item};
    final previewFiles = await _indexPreviews();
    final tokens = await tokenUses();
    final out = <Map<String, dynamic>>[];
    for (final c in await previewCoverage()) {
      final item = byId[c.id];
      final preview = previewFiles['${c.id}.png'];
      out.add({
        'id': c.id,
        'kind': item?.kind ?? _kindOf(c.id),
        'model': item?.model ?? _prettyId(c.id),
        'hasPreview': c.hasPreview,
        'previewAtMs': preview == null
            ? 0
            : (await preview.stat()).modified.millisecondsSinceEpoch,
        'hasFraming': await _framingFile(c.id) != null,
        'framable': _extOf(c.id) == 'html',
        if (tokens[c.id] case final t?) 'tokenUse': t.toJson(),
      });
    }
    return out;
  }

  /// A scene's hand-set banner camera (see `server/tool/shot_control.mjs`),
  /// or null when its banner is framed automatically. Saved in the data
  /// directory's `framing/` and read with the seed's `framing/` beneath it,
  /// like every other benchmark file.
  Future<Map<String, dynamic>?> readFraming(String id) async {
    if (!_validId(id)) return null;
    final file = await _framingFile(id);
    if (file == null) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  /// Keeps only the numeric pose fields the renderer reads, so the file can
  /// never carry anything else.
  static Map<String, dynamic>? cleanFraming(Object? raw) {
    if (raw is! Map) return null;
    const required = ['px', 'py', 'pz', 'qx', 'qy', 'qz', 'qw'];
    const optional = ['fov', 'zoom'];
    final out = <String, dynamic>{};
    for (final k in [...required, ...optional]) {
      final v = raw[k];
      if (v is num && v.isFinite) {
        out[k] = v.toDouble();
      } else if (required.contains(k)) {
        return null;
      }
    }
    return out;
  }

  Future<bool> writeFraming(String id, Map<String, dynamic> pose) async {
    if (!_validId(id) || _extOf(id) != 'html') return false;
    final dir = Directory('$_dir/framing');
    await dir.create(recursive: true);
    final target = File('${dir.path}/$id.json');
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(jsonEncode({
      ...pose,
      'savedAtMs': DateTime.now().millisecondsSinceEpoch,
    }));
    await tmp.rename(target.path);
    _revision++;
    return true;
  }

  /// Drops the data directory's framing; a checked-in seed framing, if any,
  /// shows through again.
  Future<bool> deleteFraming(String id) async {
    if (!_validId(id)) return false;
    final file = File('$_dir/framing/$id.json');
    if (!await file.exists()) return false;
    await file.delete();
    _revision++;
    return true;
  }

  Future<File?> _framingFile(String id) async {
    final override = File('$_dir/framing/$id.json');
    if (await override.exists()) return override;
    final seed = _seedDir == null ? null : File('$_seedDir/framing/$id.json');
    if (seed != null && await seed.exists()) return seed;
    return null;
  }

  /// The read-only seed directory under the data-directory overrides, if any.
  String? get seedDir => _seedDir;

  /// Generic tile artwork per test kind, e.g. `pagoda-preview.png`.
  Future<Map<String, String>> fallbackPreviews() async =>
      (await _readRoster()).fallbacks;

  /// SHA-256 per generic artwork file, so clients refresh a fallback they
  /// already cached when the operator replaces it.
  Future<Map<String, String>> fallbackHashes() async {
    final hashes = <String, String>{};
    for (final file in (await _readRoster()).fallbacks.values.toSet()) {
      final found = await _previewFile(file);
      if (found == null) continue;
      final hash = await _fileHash(found);
      if (hash.isNotEmpty) hashes[file] = hash;
    }
    return hashes;
  }

  Future<({List<int> bytes, String etag})?> readScene(String id) async {
    if (!_validId(id)) return null;
    final file = await _sceneFile(id);
    if (file == null) return null;
    final bytes = await _readSceneBytes(id, file);
    final etag = weaponSkinGunForId(id) != null ||
            toolBenchmarks.containsKey(_kindOf(id))
        ? '"${sha256.convert(bytes)}"'
        : _etagFor(await file.stat(), bytes);
    return (bytes: bytes, etag: etag);
  }

  /// The file served for [id] exactly as stored (a weapon skin is not rebuilt),
  /// when it was written, and whether it is an operator's hand-dropped file,
  /// which outranks uploads. Null when there is no scene [id].
  Future<({List<int> bytes, DateTime modified, bool operatorFile})?>
      storedScene(String id) async {
    if (!_validId(id)) return null;
    final file = await _sceneFile(id);
    if (file == null) return null;
    return (
      bytes: await file.readAsBytes(),
      modified: await file.lastModified(),
      operatorFile: _isOperatorScene(id, file),
    );
  }

  /// The roster stanza the server currently lists for [id], or null.
  Future<({String kind, String model, String vendor, String description})?>
      rosterEntry(String id) async {
    for (final item in (await _readRoster()).benchmarks) {
      if (item.id == id) {
        return (
          kind: item.kind,
          model: item.model,
          vendor: item.vendor,
          description: item.description,
        );
      }
    }
    return null;
  }

  /// The test a scene id belongs to, or null when it matches none.
  static String? kindOfId(String id) {
    if (!idPattern.hasMatch(id)) return null;
    String? best;
    for (final kind in kinds) {
      if (id.startsWith('${kind}_') &&
          id.length > kind.length + 1 &&
          (best == null || kind.length > best.length)) {
        best = kind;
      }
    }
    return best;
  }

  Future<({List<int> bytes, String etag})?> readPreview(String id) async {
    if (!_validId(id)) return null;
    final file = await _previewFile('$id.png');
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return (bytes: bytes, etag: _etagFor(await file.stat(), bytes));
  }

  /// Reads a scene's preview image, optionally serving a compact resized WebP
  /// thumbnail (generated lazily with `cwebp` and cached under
  /// `previews/thumbs/<id>.webp`, falling back to PNG when `cwebp` is absent).
  Future<({List<int> bytes, String etag, String contentType})?> readPreviewImage(
    String id, {
    bool webp = false,
  }) async {
    if (!_validId(id)) return null;
    final file = await _previewFile('$id.png');
    if (file == null) return null;
    return _readImageFile(file, id, webp: webp);
  }

  /// Serves a generic artwork file from the previews directory (see
  /// [fallbackPreviews]). Only files actually present there are served, so
  /// this can't be used to read anything else off disk.
  Future<({List<int> bytes, String etag})?> readFallback(String file) async {
    if (!_previewFilePattern.hasMatch(file)) return null;
    final found = await _previewFile(file);
    if (found == null) return null;
    final bytes = await found.readAsBytes();
    return (bytes: bytes, etag: _etagFor(await found.stat(), bytes));
  }

  Future<({List<int> bytes, String etag, String contentType})?>
      readFallbackImage(String file, {bool webp = false}) async {
    if (!_previewFilePattern.hasMatch(file)) return null;
    final found = await _previewFile(file);
    if (found == null) return null;
    final stem = file.substring(0, file.length - 4);
    return _readImageFile(found, 'fallback_$stem', webp: webp);
  }

  static bool? _cwebpAvailable;
  final _webpInFlight = <String, Future<File?>>{};

  Future<({List<int> bytes, String etag, String contentType})> _readImageFile(
    File src,
    String thumbStem, {
    required bool webp,
  }) async {
    if (webp) {
      final thumb = await _webpThumbFor(src, thumbStem);
      if (thumb != null) {
        final stat = await thumb.stat();
        final bytes = await thumb.readAsBytes();
        return (
          bytes: bytes,
          etag: '"w-${stat.size}-${stat.modified.millisecondsSinceEpoch}"',
          contentType: 'image/webp',
        );
      }
    }
    final stat = await src.stat();
    final bytes = await src.readAsBytes();
    return (
      bytes: bytes,
      etag: _etagFor(stat, bytes),
      contentType: 'image/png',
    );
  }

  Future<File?> _webpThumbFor(File src, String stem) async {
    final thumb = File('$_thumbsDir/$stem.webp');
    try {
      final srcStat = await src.stat();
      if (await thumb.exists()) {
        final thumbStat = await thumb.stat();
        if (thumbStat.size > 0 &&
            !thumbStat.modified.isBefore(srcStat.modified)) {
          return thumb;
        }
      }
    } catch (_) {}
    if (_cwebpAvailable == false) return null;
    return _webpInFlight[stem] ??= _encodeWebpThumb(src, thumb).whenComplete(() {
      _webpInFlight.remove(stem);
    });
  }

  Future<File?> _encodeWebpThumb(File src, File thumb) async {
    final tmp = File(
        '${thumb.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    try {
      await thumb.parent.create(recursive: true);
      final result = await Process.run('cwebp', [
        '-quiet',
        '-q',
        '80',
        '-resize',
        '640',
        '0',
        src.path,
        '-o',
        tmp.path,
      ]);
      _cwebpAvailable = true;
      if (result.exitCode != 0 || !await tmp.exists()) {
        if (await tmp.exists()) await tmp.delete();
        return null;
      }
      await renameReplacing(tmp, thumb.path);
      return thumb;
    } on ProcessException {
      _cwebpAvailable = false;
      return null;
    } catch (_) {
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
      return null;
    }
  }

  ({
    int revision,
    String diskStamp,
    int atMs,
    Map<String, dynamic> json,
    String encoded,
    String etag,
  })? _manifestCache;
  Future<({Map<String, dynamic> json, String encoded, String etag})>?
      _manifestInFlight;

  static const _manifestCacheTtlMs = 15000;

  Future<String> _diskStamp() async {
    Future<int> mtime(FileSystemEntity entity) async {
      try {
        final s = await entity.stat();
        return s.type == FileSystemEntityType.notFound
            ? 0
            : s.modified.millisecondsSinceEpoch;
      } catch (_) {
        return 0;
      }
    }

    final parts = await Future.wait([
      mtime(Directory(_dir)),
      mtime(Directory(_uploadsDir)),
      mtime(Directory('$_dir/previews')),
      mtime(_uploadsRoster),
      mtime(File('$_dir/manifest.json')),
      if (_seedDir != null) mtime(File('$_seedDir/manifest.json')),
      if (_seedDir != null) mtime(Directory('$_seedDir/scenes')),
      if (_seedDir != null) mtime(Directory('$_seedDir/previews')),
    ]);
    return parts.join(':');
  }

  /// The manifest payload the app lists benchmarks from, with a content tag
  /// the client sends back as `If-None-Match`.
  Future<({Map<String, dynamic> json, String etag})> manifest() async {
    final res = await manifestEncoded();
    return (json: res.json, etag: res.etag);
  }

  /// Cached manifest with pre-encoded JSON so concurrent clients share one
  /// build and repeated requests skip re-encoding ~1.5 MB of JSON.
  Future<({Map<String, dynamic> json, String encoded, String etag})>
      manifestEncoded() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final stamp = await _diskStamp();
    final cached = _manifestCache;
    if (cached != null &&
        cached.revision == _revision &&
        cached.diskStamp == stamp &&
        now - cached.atMs < _manifestCacheTtlMs) {
      return (json: cached.json, encoded: cached.encoded, etag: cached.etag);
    }
    return _manifestInFlight ??= _buildManifest(stamp).whenComplete(
      () => _manifestInFlight = null,
    );
  }

  Future<({Map<String, dynamic> json, String encoded, String etag})>
      _buildManifest(String stamp) async {
    final rev = _revision;
    final benchmarks = await list();
    var refreshedAtMs = 0;
    final previewHashes = <String, String>{};
    for (final b in benchmarks) {
      if (b.updatedAtMs > refreshedAtMs) refreshedAtMs = b.updatedAtMs;
      if (b.previewSha256.isNotEmpty) previewHashes[b.id] = b.previewSha256;
    }
    final json = {
      'refreshedAtMs': refreshedAtMs,
      'fallbackPreviews': await fallbackPreviews(),
      'fallbackHashes': await fallbackHashes(),
      'previewHashes': previewHashes,
      'benchmarks': [for (final b in benchmarks) b.toJson()],
    };
    final encoded = jsonEncode(json);
    final etag = '"${sha256.convert(utf8.encode(encoded))}"';
    _manifestCache = (
      revision: rev,
      diskStamp: stamp,
      atMs: DateTime.now().millisecondsSinceEpoch,
      json: json,
      encoded: encoded,
      etag: etag,
    );
    return (json: json, encoded: encoded, etag: etag);
  }

  // ---- Files ---------------------------------------------------------------

  bool _validId(String id) =>
      idPattern.hasMatch(id) && kinds.any((kind) => id.startsWith('${kind}_'));

  Future<File?> _sceneFile(String id) async {
    final ext = _extOf(id);
    final override = File('$_dir/$id.$ext');
    if (await override.exists()) return override;
    if (ext == 'html') {
      final overrideIndex = File('$_dir/$id/index.html');
      if (await overrideIndex.exists()) return overrideIndex;
    }
    File? seed = _seedDir == null ? null : File('$_seedDir/scenes/$id.$ext');
    if (seed != null && !await seed.exists() && ext == 'html') {
      seed = File('$_seedDir/scenes/$id/index.html');
    }
    final seedExists = seed != null && await seed.exists();
    final upload = File(_uploadedScenePath(id));
    if (await upload.exists() &&
        (!seedExists ||
            !(await upload.lastModified()).isBefore(await seed.lastModified()))) {
      return upload;
    }
    if (seedExists) return seed;
    return null;
  }

  Future<File?> _previewFile(String file) async {
    final override = File('$_dir/previews/$file');
    if (await override.exists()) return override;
    final seed = _seedDir == null ? null : File('$_seedDir/previews/$file');
    if (seed != null && await seed.exists()) return seed;
    return null;
  }

  Future<Map<String, File>> _indexPreviews() async {
    final out = <String, File>{};
    final dirs = [
      if (_seedDir != null) Directory('$_seedDir/previews'),
      Directory('$_dir/previews'),
    ];
    for (final dir in dirs) {
      if (!await dir.exists()) continue;
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name.endsWith('.png')) out[name] = entity;
      }
    }
    return out;
  }

  /// Resolves every servable scene on disk in a single scan of each directory,
  /// preserving the exact precedence of [_sceneFile]:
  /// operator override (`_dir`) > upload (if not older than seed) > seed.
  Future<Map<String, File>> _indexSceneFiles() async {
    Future<Map<String, File>> scanDir(Directory dir) async {
      final found = <String, File>{};
      if (!await dir.exists()) return found;
      await for (final entity in dir.list()) {
        if (entity is Directory) {
          final id = entity.uri.pathSegments
              .where((segment) => segment.isNotEmpty)
              .last;
          if (_validId(id) && _extOf(id) == 'html') {
            final index = File('${entity.path}/index.html');
            if (await index.exists()) found.putIfAbsent(id, () => index);
          }
          continue;
        }
        if (entity is! File) continue;
        final base = entity.uri.pathSegments.last;
        final dot = base.lastIndexOf('.');
        if (dot < 0) continue;
        final id = base.substring(0, dot);
        if (base.substring(dot + 1) != _extOf(id)) continue;
        if (_validId(id)) found[id] = entity;
      }
      return found;
    }

    final seedMap = _seedDir == null
        ? const <String, File>{}
        : await scanDir(Directory('$_seedDir/scenes'));
    final uploadMap = await scanDir(Directory(_uploadsDir));
    final overrideMap = await scanDir(Directory(_dir));

    final result = <String, File>{...seedMap};
    for (final entry in uploadMap.entries) {
      final seed = result[entry.key];
      if (seed == null) {
        result[entry.key] = entry.value;
      } else {
        final uploadMod = await entry.value.lastModified();
        final seedMod = await seed.lastModified();
        if (!uploadMod.isBefore(seedMod)) {
          result[entry.key] = entry.value;
        }
      }
    }
    result.addAll(overrideMap);
    return result;
  }

  Future<AiBenchmarkEntry> _describe(_RosterItem item, File scene,
      {File? preview, BenchmarkTokenUse? tokenUse}) async {
    final stat = await scene.stat();
    final facts = await _factsOf(item, scene, stat);
    final resolvedPreview = preview ?? await _previewFile('${item.id}.png');
    return AiBenchmarkEntry(
      id: item.id,
      kind: item.kind,
      model: item.model,
      description: item.description,
      sizeBytes: facts.size,
      sha256: facts.sha256,
      updatedAtMs: stat.modified.millisecondsSinceEpoch,
      hasPreview: resolvedPreview != null,
      previewSha256:
          resolvedPreview == null ? '' : await _fileHash(resolvedPreview),
      vendor: item.vendor,
      harness: item.harness,
      score: facts.score,
      partOneScore: facts.partOneScore,
      tokenUse: tokenUse,
    );
  }

  /// What [list] says about a scene's contents, kept until its file changes:
  /// there are thousands of scenes, and every device asks for the manifest.
  /// Requests that arrive together share one read.
  final _facts = <String, ({FileStat stat, Future<_SceneFacts> facts})>{};

  Future<_SceneFacts> _factsOf(_RosterItem item, File scene, FileStat stat) {
    final key = '${item.kind}:${scene.path}';
    final known = _facts[key];
    if (known != null && _unchanged(known.stat, stat)) return known.facts;
    final facts = () async {
      final bytes = await _readSceneBytes(item.id, scene);
      final report = benchmarkTasks.containsKey(item.kind)
          ? utf8.decode(bytes, allowMalformed: true)
          : null;
      return (
        size: bytes.length,
        sha256: sha256.convert(bytes).toString(),
        score: report == null ? null : benchmarkTaskScore(report),
        partOneScore: report == null ? null : benchmarkTaskPartOneScore(report),
      );
    }();
    final mine = (stat: stat, facts: facts);
    _facts[key] = mine;
    facts.then<void>((_) {}, onError: (Object _) {
      if (identical(_facts[key], mine)) _facts.remove(key);
    });
    return facts;
  }

  Future<List<int>> _readSceneBytes(String id, File file) async =>
      sceneForViewing(id, await file.readAsBytes());

  /// Resolves shared viewer assets for a stored scene or a review snapshot.
  Future<List<int>> sceneForViewing(String id, List<int> bytes) async {
    if (toolBenchmarks.containsKey(_kindOf(id))) {
      return currentToolReplay(bytes);
    }
    final gun = weaponSkinGunForId(id);
    if (gun == null) return bytes;
    final viewer = await _weaponSkinViewer(gun);
    if (viewer == null) return bytes;
    try {
      return viewer.build(parseWeaponSkinRecipe(bytes, stored: true, gun: gun));
    } on ArgumentError {
      // A hand-installed legacy page may predate the recipe format.
      return bytes;
    }
  }

  /// SHA-256 of a small file, cached by modification time so every manifest
  /// fetch doesn't re-hash ~80 previews from scratch.
  final Map<String, ({int mtimeMs, String hash})> _hashCache = {};

  Future<String> _fileHash(File file) async {
    try {
      final stat = await file.stat();
      final mtimeMs = stat.modified.millisecondsSinceEpoch;
      final cached = _hashCache[file.path];
      if (cached != null && cached.mtimeMs == mtimeMs) return cached.hash;
      final hash = sha256.convert(await file.readAsBytes()).toString();
      _hashCache[file.path] = (mtimeMs: mtimeMs, hash: hash);
      return hash;
    } catch (_) {
      return '';
    }
  }

  String _etagFor(FileStat stat, List<int> bytes) =>
      '"${stat.size}-${stat.modified.millisecondsSinceEpoch}"';

  static String _extOf(String id) =>
      id.startsWith('cathedral_') || id.startsWith('${kAssetBlender}_')
          ? 'glb'
          : 'html';

  static String _kindOf(String id) {
    for (final kind in kinds) {
      if (id.startsWith('${kind}_')) return kind;
    }
    return 'pagoda';
  }

  /// `pagoda_gpt56_sol_xhigh` → `Gpt56 Sol Xhigh`: only ever a fallback for a
  /// scene the manifest doesn't name, where a rough label beats a raw id.
  static String _prettyId(String id) {
    final prefix = '${_kindOf(id)}_';
    final stem = id.startsWith(prefix) ? id.substring(prefix.length) : id;
    return stem
        .split('_')
        .where((p) => p.isNotEmpty)
        .map((p) => p[0].toUpperCase() + p.substring(1))
        .join(' ');
  }

  // ---- Roster ----------------------------------------------------------------

  /// The base roster with the dashboard's uploads laid over it. An upload
  /// replaces the stanza with its id, unless the seed manifest changed after
  /// the upload — then a deploy brought the committed version (or a later
  /// edit of it) in, and the seed is the truth again.
  Future<_Roster> _readRoster() async {
    final base = await _readBaseRoster();
    final uploads = await _readUploads();
    if (uploads.isEmpty) return base;
    final seedManifest =
        _seedDir == null ? null : File('$_seedDir/manifest.json');
    final seedAtMs = seedManifest != null && await seedManifest.exists()
        ? (await seedManifest.lastModified()).millisecondsSinceEpoch
        : 0;
    final items = [...base.benchmarks];
    for (final upload in uploads) {
      final item = _Roster.item(upload);
      if (item == null) continue;
      final at = upload['uploadedAtMs'];
      final index = items.indexWhere((e) => e.id == item.id);
      if (index < 0) {
        items.add(item);
      } else if (at is! int || at >= seedAtMs) {
        items[index] = item;
      }
    }
    return _Roster(benchmarks: items, fallbacks: base.fallbacks);
  }

  Future<_Roster> _readBaseRoster() async {
    final override = File('$_dir/manifest.json');
    if (await override.exists()) {
      try {
        return _Roster.parse(jsonDecode(await override.readAsString()));
      } catch (_) {
        // A broken override must not take the seed roster down with it.
      }
    }
    if (_seedDir != null) {
      final seed = File('$_seedDir/manifest.json');
      if (await seed.exists()) {
        try {
          return _Roster.parse(jsonDecode(await seed.readAsString()));
        } catch (_) {
          return const _Roster.empty();
        }
      }
    }
    return const _Roster.empty();
  }
}

/// A newer generation has already saved this scene.
class BenchmarkGenerationSuperseded implements Exception {
  const BenchmarkGenerationSuperseded();
}

/// A scene as the Add benchmark dialog counts it; [bytes] leaves out a weapon
/// skin's shared viewer.
typedef AuthoredScene = ({String kind, String model, int bytes});

typedef _SceneFacts = ({
  int size,
  String sha256,
  ({int passed, int total})? score,
  ({int passed, int total})? partOneScore,
});

class _RosterItem {
  const _RosterItem({
    required this.id,
    required this.kind,
    required this.model,
    this.description = '',
    this.vendor = '',
    this.harness = '',
  });

  final String id;
  final String kind;
  final String model;
  final String description;
  final String vendor;
  final String harness;
}

class _Roster {
  const _Roster({required this.benchmarks, required this.fallbacks});
  const _Roster.empty()
      : benchmarks = const [],
        fallbacks = const {};

  final List<_RosterItem> benchmarks;
  final Map<String, String> fallbacks;

  static _RosterItem? item(Map<String, dynamic> e) {
    final id = e['id'];
    if (id is! String || !AiBenchmarkStore.idPattern.hasMatch(id)) return null;
    final rawKind = e['kind'];
    final vendor = e['vendor'];
    final kind = rawKind is String && AiBenchmarkStore.kinds.contains(rawKind)
        ? rawKind
        : 'pagoda';
    final model = e['model'] as String? ?? id;
    return _RosterItem(
      id: id,
      kind: kind,
      model: model,
      description: AiBenchmarkStore.describe(
          kind, model, e['description'] as String? ?? ''),
      vendor:
          vendor is String && AiBenchmarkStore.vendorPattern.hasMatch(vendor)
              ? vendor
              : '',
      harness: kBenchmarkHarnessTags.contains(e['harness'])
          ? e['harness'] as String
          : '',
    );
  }

  static _Roster parse(Object? decoded) {
    if (decoded is! Map<String, dynamic>) return const _Roster.empty();
    return _Roster(
      benchmarks: [
        for (final e in (decoded['benchmarks'] as List? ?? const []))
          if (e is Map<String, dynamic>)
            if (item(e) case final parsed?) parsed,
      ],
      fallbacks: {
        for (final e
            in (decoded['fallbackPreviews'] as Map? ?? const {}).entries)
          if (e.key is String && e.value is String)
            e.key as String: e.value as String,
      },
    );
  }
}
