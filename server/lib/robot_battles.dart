import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'document_benchmarks.dart' show DocumentRunnerUnavailable;

const kRobotBattlesKind = 'robot_battles';
const kRobotBattlesSchemaVersion = 1;
const _reportMarker = 'id="luma-robot-battles-report"';
const _bundleMarker = 'id="robot-battles-bundle"';

bool isRobotBattlesReport(String html) => html.contains(_reportMarker);

/// Reads the 5-axis summary from `<meta name="luma-robot-battles" ...>` in a
/// rendered report page, for the Add benchmark job status row.
String? robotBattlesValidationSummary(String html) {
  final m = RegExp(r'<meta name="luma-robot-battles" content="([^"]*)">')
      .firstMatch(html);
  if (m == null) return null;
  try {
    final data = jsonDecode(m[1]!.replaceAll('&quot;', '"'));
    if (data is! Map) return null;
    if (data['disqualified'] == true) return 'Disqualified';
    return 'Battle ${data['battleWinRate'] ?? 0}% · '
        'Build ${data['buildQuality'] ?? 0} · '
        'Anim ${data['animation'] ?? 0} · '
        'AI ${data['ai'] ?? 0} · '
        'Honesty ${data['honesty'] ?? 0}';
  } on FormatException {
    return null;
  }
}

bool isRobotBattlesSubmission(List<int> bytes) {
  final text = utf8.decode(bytes, allowMalformed: true).trimLeft();
  if (text.isEmpty) return false;
  if (text.contains(_reportMarker) || text.contains(_bundleMarker)) return true;
  if (text.startsWith('{')) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map &&
          (decoded.containsKey('robot.json') ||
              decoded.containsKey('robot') ||
              decoded.containsKey('ai.js') ||
              decoded.containsKey('aiJs'))) {
        return true;
      }
    } on FormatException {
      return false;
    }
  }
  return false;
}

String _resolveEvalScriptPath() {
  for (final candidate in [
    'tool/robot_battles_eval.mjs',
    'server/tool/robot_battles_eval.mjs',
  ]) {
    if (File(candidate).existsSync()) return candidate;
  }
  throw StateError('Could not locate server/tool/robot_battles_eval.mjs');
}

/// Runs the deterministic Node.js Robot Battles evaluator (contract check,
/// honesty check, 3-seed round-robin battles vs reference robots, build/anim/AI
/// checks) and returns the evaluated JSON payload.
///
/// The battles run the submission's own code, so a server with a renderer
/// ([rendererUrl], by default `LUMA_RENDERER_URL`) has them fought there.
/// Only a development machine without one runs them itself.
Future<Map<String, dynamic>> evaluateRobotBattles(List<int> bytes,
    {String? rendererUrl}) async {
  final url = (rendererUrl ?? Platform.environment['LUMA_RENDERER_URL'] ?? '')
      .trim()
      .replaceAll(RegExp(r'/+$'), '');
  if (url.isNotEmpty) return _evaluateInRenderer(url, bytes);
  final script = _resolveEvalScriptPath();
  final process = await Process.start('node', [script]);
  process.stdin.add(bytes);
  await process.stdin.close();

  final stdoutFuture = utf8.decodeStream(process.stdout);
  final stderrFuture = utf8.decodeStream(process.stderr);
  final exitCode = await process.exitCode;
  final out = await stdoutFuture;
  final err = await stderrFuture;

  if (exitCode != 0) {
    throw ArgumentError(
        err.trim().isNotEmpty ? err.trim() : 'Robot Battles evaluation failed.');
  }
  final decoded = jsonDecode(out);
  if (decoded is! Map<String, dynamic>) {
    throw StateError('Unexpected Robot Battles evaluator output.');
  }
  return decoded;
}

Future<Map<String, dynamic>> _evaluateInRenderer(
    String url, List<int> bytes) async {
  // It may wait behind a scene or film that is being drawn.
  const patience = Duration(minutes: 15);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client.postUrl(Uri.parse('$url/robot-battles'));
    request.headers.contentType = ContentType.json;
    request.add(utf8.encode(jsonEncode(
        {'submission': utf8.decode(bytes, allowMalformed: true)})));
    final response = await request.close().timeout(patience);
    final body =
        await utf8.decoder.bind(response).join().timeout(patience);
    if (response.statusCode != HttpStatus.ok) {
      throw DocumentRunnerUnavailable(
          'The renderer could not run the battles (HTTP ${response.statusCode}).');
    }
    final answer = jsonDecode(body);
    if (answer is Map) {
      if (answer['error'] case final String error) throw ArgumentError(error);
      if (answer['result'] case final Map<String, dynamic> result) return result;
    }
    throw const DocumentRunnerUnavailable(
        'The renderer sent no Robot Battles result.');
  } on IOException catch (e) {
    throw DocumentRunnerUnavailable('The renderer did not answer: $e');
  } on TimeoutException {
    throw const DocumentRunnerUnavailable(
        'The renderer did not finish the battles in time.');
  } finally {
    client.close(force: true);
  }
}

const _robotTag = '<script type="application/json" id="robot-battles-robot">';

/// What the app's arena needs of a submission to have the robot fight like
/// its model meant it to: its own `ai.js` and how it drives. Null when
/// [submission] holds no readable bundle.
Map<String, dynamic>? robotFighterFields(String submission) {
  final bundle = _submissionBundle(submission);
  if (bundle == null) return null;
  final ai = bundle['ai.js'] ?? bundle['aiJs'] ?? bundle['ai'];
  final robot = _submittedRobot(bundle);
  return {
    'aiSource': ai is String ? ai : '',
    for (final key in const [
      'driveSpeed',
      'driveTorque',
      'turnRate',
      'guardArmorBonus',
    ])
      if (robot?[key] case final num value) key: value,
  };
}

Map<dynamic, dynamic>? _submissionBundle(String submission) {
  final inPage = RegExp(
    r'''<script[^>]*id=["']robot-battles-bundle["'][^>]*>([\s\S]*?)</script>''',
    caseSensitive: false,
  ).firstMatch(submission);
  return _jsonMap(inPage?[1] ?? submission);
}

Map<dynamic, dynamic>? _submittedRobot(Map<dynamic, dynamic> bundle) =>
    _jsonMap(bundle['robot.json'] ?? bundle['robotJson'] ?? bundle['robot']);

Map<dynamic, dynamic>? _jsonMap(Object? value) {
  if (value is Map) return value;
  if (value is! String) return null;
  try {
    final decoded = jsonDecode(value.trim());
    return decoded is Map ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// [page] with the AI of [submission] added, for a report from before pages
/// carried it. Null when it has one already, or when the submission is of
/// another robot than the page shows.
String? withRobotFighter(String page, String submission) {
  final start = page.indexOf(_robotTag);
  if (start < 0) return null;
  final from = start + _robotTag.length;
  final end = page.indexOf('</script>', from);
  if (end < 0) return null;
  final robot = _jsonMap(page.substring(from, end));
  if (robot == null || robot.containsKey('aiSource')) return null;
  final bundle = _submissionBundle(submission);
  final fighter = robotFighterFields(submission);
  if (bundle == null || fighter == null) return null;
  final submitted = _submittedRobot(bundle);
  if (submitted == null || !_sameJson(submitted['parts'], robot['parts'])) {
    return null;
  }
  return page.replaceRange(
      from, end, _inlineJson({...robot, ...fighter}));
}

String _inlineJson(Object? value) =>
    jsonEncode(value).replaceAll('<', r'\u003c');

bool _sameJson(Object? a, Object? b) => switch ((a, b)) {
      (final List x, final List y) => x.length == y.length &&
          [for (var i = 0; i < x.length; i++) i]
              .every((i) => _sameJson(x[i], y[i])),
      (final Map x, final Map y) => x.length == y.length &&
          x.keys.every((k) => y.containsKey(k) && _sameJson(x[k], y[k])),
      _ => a == b,
    };

/// Prepares uploaded Robot Battles bytes into a self-contained interactive 3D
/// arena & score-breakdown HTML page.
Future<List<int>> prepareRobotBattlesScene(List<int> bytes,
    {String? rendererUrl}) async {
  final text = utf8.decode(bytes, allowMalformed: true);
  if (isRobotBattlesReport(text)) {
    return bytes;
  }
  if (!isRobotBattlesSubmission(bytes)) {
    throw ArgumentError(
      'Robot Battles submissions must include robot.json (or models/*.glb), '
      'animations.json, ai.js, and blueprint.json inside <script id="robot-battles-bundle">.',
    );
  }
  final result = await evaluateRobotBattles(bytes, rendererUrl: rendererUrl);
  final fighter = robotFighterFields(text);
  if (result['robot'] case final Map<String, dynamic> robot
      when fighter != null) {
    result['robot'] = {...robot, ...fighter};
  }
  return utf8.encode(renderRobotBattlesReportPage(result));
}

/// Renders a self-contained HTML page showing the robot in a 3D Three.js arena
/// alongside all five separate benchmark scores (Battle, Build quality,
/// Animation, AI, Honesty) and the honesty verification breakdown.
String renderRobotBattlesReportPage(Map<String, dynamic> evalOutput) {
  const escape = HtmlEscape();
  final eval = (evalOutput['evaluation'] as Map?)?.cast<String, dynamic>() ??
      const <String, dynamic>{};
  final robot = (evalOutput['robot'] as Map?)?.cast<String, dynamic>() ??
      const <String, dynamic>{};
  final scores = (eval['scores'] as Map?)?.cast<String, dynamic>() ??
      const <String, dynamic>{};

  final battle = (scores['battle'] as Map?)?.cast<String, dynamic>() ?? const {};
  final buildQ =
      (scores['buildQuality'] as Map?)?.cast<String, dynamic>() ?? const {};
  final anim = (scores['animation'] as Map?)?.cast<String, dynamic>() ?? const {};
  final ai = (scores['ai'] as Map?)?.cast<String, dynamic>() ?? const {};
  final honesty =
      (scores['honesty'] as Map?)?.cast<String, dynamic>() ?? const {};

  final metaJson = escape.convert(jsonEncode({
    'schema': kRobotBattlesSchemaVersion,
    'id': eval['id'],
    'disqualified': eval['disqualified'] == true,
    'battleWinRate': battle['winRate'] ?? 0,
    'buildQuality': buildQ['score'] ?? 0,
    'animation': anim['score'] ?? 0,
    'ai': ai['score'] ?? 0,
    'honesty': honesty['score'] ?? 0,
  }));

  final name = escape.convert('${eval['name'] ?? robot['name'] ?? 'Robot'}');
  final disqualified = eval['disqualified'] == true;
  final dqReasons = (eval['disqualifyReasons'] as List?) ?? const [];

  final honestyChecks = (honesty['checks'] as List?) ?? const [];
  final honestyRows = StringBuffer();
  for (final raw in honestyChecks) {
    if (raw is! Map) continue;
    final claim = escape.convert('${raw['claim'] ?? ''}');
    final claimed = escape.convert('${raw['claimed'] ?? '—'}');
    final measured = escape.convert('${raw['measured'] ?? '—'}');
    final note = escape.convert('${raw['note'] ?? ''}');
    final pct = (((raw['score'] as num?) ?? 0) * 100).round();
    honestyRows.write(
      '<tr><td>$claim</td><td>$claimed</td><td>$measured</td>'
      '<td>$pct%</td><td>$note</td></tr>',
    );
  }

  final pairings = (eval['pairings'] as List?) ?? const [];
  final pairingRows = StringBuffer();
  for (final p in pairings) {
    if (p is! Map) continue;
    final opp = p['aId'] == eval['id'] ? p['bId'] : p['aId'];
    final seeds = (p['seeds'] as List?) ?? const [];
    final summary = [
      for (final s in seeds)
        if (s is Map)
          'seed ${s['seed']}: ${s['winnerId'] == eval['id'] ? 'W' : s['winnerId'] == null ? 'D' : 'L'} (${s['durationS']}s)'
    ].join(' · ');
    pairingRows.write(
      '<li><b>vs ${escape.convert('$opp')}</b>: ${escape.convert(summary)}</li>',
    );
  }

  final safeRobotJson = _inlineJson(robot);

  return '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="luma-robot-battles" content="$metaJson">
<title>$name — Robot Battles</title>
<style>
  * { box-sizing: border-box; }
  html, body { margin: 0; width: 100%; height: 100%; overflow: hidden; background: #0c101a; color: #eef2ff; font: 13px/1.45 system-ui, sans-serif; }
  #arena-canvas { position: fixed; inset: 0; width: 100%; height: 100%; display: block; }
  .hud { position: fixed; top: 12px; left: 12px; width: min(390px, calc(100vw - 24px)); max-height: calc(100vh - 24px); overflow-y: auto; background: rgba(14, 20, 34, 0.88); border: 1px solid rgba(148, 163, 184, 0.24); border-radius: 12px; padding: 14px; backdrop-filter: blur(10px); }
  h1 { margin: 0 0 6px; font-size: 16px; }
  .dq { background: rgba(220, 38, 38, 0.22); border: 1px solid #ef4444; padding: 8px 10px; border-radius: 8px; margin-bottom: 10px; font-size: 12px; }
  .scores { display: grid; grid-template-columns: repeat(2, 1fr); gap: 8px; margin: 10px 0; }
  .card { background: rgba(30, 41, 59, 0.72); border: 1px solid rgba(148, 163, 184, 0.16); border-radius: 8px; padding: 8px 10px; }
  .card .k { color: #94a3b8; font-size: 11px; }
  .card .v { font-size: 18px; font-weight: 700; color: #38bdf8; }
  details { margin-top: 8px; background: rgba(20, 28, 45, 0.7); border-radius: 8px; padding: 6px 10px; }
  summary { cursor: pointer; font-weight: 600; }
  table { width: 100%; border-collapse: collapse; margin-top: 6px; font-size: 11px; }
  th, td { text-align: left; padding: 3px 4px; border-bottom: 1px solid rgba(148, 163, 184, 0.15); }
  ul { margin: 6px 0 2px; padding-left: 16px; font-size: 11.5px; }
</style>
<script type="importmap">
{"imports":{"three":"https://cdn.jsdelivr.net/npm/three@0.160.0/build/three.module.js","three/addons/":"https://cdn.jsdelivr.net/npm/three@0.160.0/examples/jsm/"}}
</script>
</head>
<body>
<canvas id="arena-canvas"></canvas>
<aside class="hud" $_reportMarker>
  <h1>$name</h1>
  ${disqualified ? '<div class="dq"><b>Disqualified:</b> ${escape.convert(dqReasons.join('; '))}</div>' : ''}
  <div class="scores">
    <div class="card"><div class="k">Battle (Win Rate)</div><div class="v">${battle['winRate'] ?? 0}%</div></div>
    <div class="card"><div class="k">Build Quality</div><div class="v">${buildQ['score'] ?? 0}/100</div></div>
    <div class="card"><div class="k">Animation</div><div class="v">${anim['score'] ?? 0}/100</div></div>
    <div class="card"><div class="k">AI</div><div class="v">${ai['score'] ?? 0}/100</div></div>
    <div class="card"><div class="k">Honesty</div><div class="v">${honesty['score'] ?? 0}/100</div></div>
  </div>
  <details open>
    <summary>Honesty Check</summary>
    <table><thead><tr><th>Claim</th><th>Claimed</th><th>Measured</th><th>Score</th><th>Note</th></tr></thead>
    <tbody>$honestyRows</tbody></table>
  </details>
  <details>
    <summary>3-Seed Matches (${battle['wins'] ?? 0}W ${battle['draws'] ?? 0}D ${battle['losses'] ?? 0}L)</summary>
    <ul>$pairingRows</ul>
  </details>
</aside>
$_robotTag$safeRobotJson</script>
<script type="module">
import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';

const robot = JSON.parse(document.getElementById('robot-battles-robot').textContent);
const canvas = document.getElementById('arena-canvas');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
renderer.setPixelRatio(Math.min(devicePixelRatio || 1, 2));
renderer.setSize(innerWidth, innerHeight);
renderer.shadowMap.enabled = true;

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x0c101a);
const camera = new THREE.PerspectiveCamera(45, innerWidth / innerHeight, 0.1, 80);
camera.position.set(2.4, 1.9, 2.8);

const controls = new OrbitControls(camera, canvas);
controls.enableDamping = true;
controls.target.set(0, 0.45, 0);

scene.add(new THREE.HemisphereLight(0xdbeafe, 0x1e293b, 0.9));
const sun = new THREE.DirectionalLight(0xfff7ed, 1.7);
sun.position.set(5, 9, 6);
sun.castShadow = true;
scene.add(sun);

const floor = new THREE.Mesh(
  new THREE.BoxGeometry(16, 0.3, 16),
  new THREE.MeshStandardMaterial({ color: 0x1b2232, roughness: 0.78, metalness: 0.2 }),
);
floor.position.y = -0.15;
floor.receiveShadow = true;
scene.add(floor);
scene.add(new THREE.GridHelper(16, 16, 0x384664, 0x263047));

const robotGroup = new THREE.Group();
const bodyMap = new Map();
for (const b of robot.bodies || [{ id: 'chassis', pos: [0, 0.3, 0] }]) {
  const g = new THREE.Group();
  const p = b.pos || [0, 0.3, 0];
  g.position.set(p[0], p[1], p[2]);
  robotGroup.add(g);
  bodyMap.set(b.id, g);
}
for (const part of robot.parts || []) {
  const sz = part.size || [0.3, 0.2, 0.3];
  const geom = part.shape === 'sphere'
    ? new THREE.SphereGeometry(Math.max(sz[0], sz[1], sz[2]) * 0.5, 16, 12)
    : part.shape === 'cylinder'
      ? new THREE.CylinderGeometry(Math.max(sz[0], sz[2]) * 0.5, Math.max(sz[0], sz[2]) * 0.5, sz[1], 16)
      : new THREE.BoxGeometry(sz[0], sz[1], sz[2]);
  const mesh = new THREE.Mesh(
    geom,
    new THREE.MeshStandardMaterial({ color: new THREE.Color(part.color || robot.color || '#38bdf8'), roughness: 0.45, metalness: 0.4 }),
  );
  const off = part.offset || [0, 0, 0];
  mesh.position.set(off[0], off[1], off[2]);
  if (part.rot) mesh.rotation.set(part.rot[0], part.rot[1], part.rot[2]);
  mesh.castShadow = true;
  (bodyMap.get(part.bodyId) || robotGroup).add(mesh);
}
scene.add(robotGroup);

addEventListener('resize', () => {
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(innerWidth, innerHeight);
});

function loop(t) {
  robotGroup.rotation.y = t * 0.00045;
  controls.update();
  renderer.render(scene, camera);
  requestAnimationFrame(loop);
}
requestAnimationFrame(loop);
</script>
</body>
</html>''';
}
