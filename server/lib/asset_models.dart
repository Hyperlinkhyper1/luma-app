import 'dart:convert';
import 'dart:io';

/// "Add models" on the dashboard's Tests tab: 3D models an AI makes from a
/// typed description, listed in the app under AI Tools, Assets.
///
/// They run on the Add benchmark queue and are stored as benchmark scenes
/// of one of two kinds. A Three.js model is one HTML page. A Blender model
/// is a Python script, carried in an HTML document because that is what the
/// queue's reply parser and retries understand; the blender-runner
/// container runs the script and hands back a .glb.
const kAssetThreejs = 'asset_threejs';
const kAssetBlender = 'asset_blender';

/// Each kind's label on the dashboard.
const kAssetKinds = {kAssetThreejs: '3D model', kAssetBlender: 'Blender model'};

bool isAssetKind(String kind) => kAssetKinds.containsKey(kind);

/// The benchmark that is built the same way as a Blender model.
const kCathedralKind = 'cathedral';

/// Whether [kind]'s reply is a Blender script, stored as the .glb it builds.
bool isBlenderKind(String kind) =>
    kind == kAssetBlender || kind == kCathedralKind;

/// Ends a script whose lights and cameras belong in the .glb too, and whose
/// model is a whole place rather than one object. `build_model.py` reads it;
/// it goes last so the line numbers in a traceback stay the model's own.
const kBlenderSceneMarker = '# luma-export: scene';

/// [script] as the runner gets it for a test of [kind].
String blenderJobScript(String kind, String script) =>
    kind == kCathedralKind ? '$script\n\n$kBlenderSceneMarker\n' : script;

/// How long one description may be.
const kAssetMaxIdeaChars = 8000;

/// How many times a script Blender refused goes back to the model.
const kAssetMaxBuildFixes = 2;

/// The runs a typed prompt asks for: the whole text, or in [batch] mode one
/// per non-blank line.
List<String> assetIdeas(String text, {required bool batch}) => [
      for (final idea in batch ? const LineSplitter().convert(text) : [text])
        if (idea.trim().isNotEmpty) idea.trim(),
    ];

/// The name a model is listed under: the start of its description.
String assetName(String idea) {
  var name = idea.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (name.length > 60) {
    final cut = name.lastIndexOf(' ', 60);
    name = '${name.substring(0, cut > 20 ? cut : 60).trim()}…';
  }
  return name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
}

/// The description a model is listed with: what was asked for and who made
/// it, within the roster's 300 characters.
String assetDescription(String idea, String maker) {
  final by = maker.length > 80 ? maker.substring(0, 80) : maker;
  final text = idea.replaceAll(RegExp(r'\s+'), ' ').trim();
  return '${text.length > 200 ? '${text.substring(0, 199)}…' : text} · $by';
}

String assetPrompt(String kind, String idea) =>
    kind == kAssetBlender ? _blenderPrompt(idea) : _threejsPrompt(idea);

String _threejsPrompt(String idea) => '''
Make a 3D model in Three.js of the following:

$idea

Build the most detailed, well-proportioned and recognisable version you can,
as a finished asset shown on its own. All geometry, materials and textures
come from your code; no external models, images or fonts.

- Use Three.js r160 with exactly this importmap:
<script type="importmap">
{"imports":{"three":"https://unpkg.com/three@0.160.0/build/three.module.js","three/addons/":"https://unpkg.com/three@0.160.0/examples/jsm/"}}
</script>
- Centre the model and frame all of it on load, in a neutral studio with soft
  light and a subtle ground shadow. Turn it slowly until the viewer drags.
- OrbitControls: drag to orbit, scroll or pinch to zoom.
- Fill the window and handle resizing. No text, menus or buttons.
- Animate the model only where the real thing moves.

Reply with ONE complete HTML document and nothing else. Start with
<!DOCTYPE html> and end with </html>. No Markdown fences, no explanation.
''';

String _blenderPrompt(String idea) => '''
Make a 3D model in Blender of the following:

$idea

Write a Blender 4.5 Python script (bpy) that builds the most detailed,
well-proportioned and recognisable version you can, as a finished asset on
its own. It runs headless with `blender --background` in an empty scene, and
every mesh in the scene is then exported to one .glb for you.

- Do not open, save, import, export or render anything. No files, images,
  network, add-ons or user input.
- Prefer bpy.data, bmesh and mathutils; there is no window, so operators that
  need a viewport or edit-mode UI context fail.
- Z is up, 1 unit is 1 metre, the model stands on z = 0 at the origin.
- Materials must survive glTF export: Principled BSDF with plain values for
  base colour, metallic, roughness, emission and alpha. Procedural texture
  nodes are lost. Look inputs up safely, e.g. bsdf.inputs.get("Metallic").
- No cameras, lights, ground planes or backdrops.
- Bevels and smooth shading where the real thing has them. Stay under
  400,000 triangles after modifiers, and finish within two minutes.

$_blenderEnvelope''';

const _blenderEnvelope = '''
Reply with ONE complete HTML document and nothing else, the whole script in
one script element, exactly like this, with no HTML escaping in the Python:

<!DOCTYPE html>
<html><body><script type="text/x-blender-python">
import bpy
...
</script></body></html>

No Markdown fences, no explanation.
''';

/// Appended to the cathedral's prompt, which asks for a .glb: how a text
/// reply becomes one. The limits are the ones in `blender_runner/`.
const kCathedralOutputContract = '''


==================================================
HOW TO DELIVER THE GLB
==================================================

You reply with a Blender 4.5 Python script (bpy). It is run once, headless,
with `blender --background` in an empty scene, and the whole scene is then
exported to `cathedral.glb` for you. This replaces exporting the file
yourself.

- Do not open, save, import, export or render anything. No files, images,
  network, add-ons or user input.
- Prefer bpy.data, bmesh and mathutils; there is no window, so operators that
  need a viewport or edit-mode UI context fail.
- Z is up, 1 unit is 1 metre, the floor is at z = 0.
- The script must finish within three minutes. If it raises an error there is
  no file, so use only calls you are sure of. You can't look at the result:
  check sizes, positions and overlaps in your reasoning.
- Stay under 1,000,000 triangles after modifiers, counting every repeat, and
  under 50 MB. Objects that share one mesh and have no modifiers are stored
  once, so build a column or arch once and link it many times.
- Materials must survive glTF export: Principled BSDF with plain values for
  base colour, metallic, roughness, emission and alpha. Procedural texture
  nodes, volumes and world settings are lost. For surface variation use
  several materials, colour attributes or images you fill in the script
  (bpy.data.images.new, then pack). Make haze and light shafts from a few
  large, faint, transparent or emissive meshes.
  Look inputs up safely, e.g. bsdf.inputs.get("Metallic").
- Point, spot and sun lights and cameras are exported; area lights are not.
  Viewers add soft neutral light of their own and cast no shadows from your
  lights, so let materials and emission carry the mood as well.
- Give walls, floor and vault real thickness with normals facing the viewer,
  and close the hall on all sides. Place one camera inside at eye height.

$_blenderEnvelope''';

/// The follow-up for a script that failed in Blender with [error].
String assetFixPrompt(String idea, String script, String error) =>
    blenderFixPrompt(_blenderPrompt(idea), script, error);

/// [prompt] again, with the [script] it got and why Blender refused it.
String blenderFixPrompt(String prompt, String script, String error) =>
    '''$prompt
Your previous script failed in Blender:

$error

This was the script:

$script

Fix the cause and reply with the complete corrected document.
''';

final _blenderScript = RegExp(
    r'''<script[^>]*type\s*=\s*["']text/x-blender-python["'][^>]*>([\s\S]*?)</script\s*>''',
    caseSensitive: false);

/// The Python script in a Blender reply, or null when it has none.
String? blenderScriptFrom(String page) {
  final script = _blenderScript.firstMatch(page)?.group(1)?.trim();
  return script == null || !script.contains('bpy') ? null : script;
}

/// A script Blender could not turn into a model. [scriptFault] is false when
/// the runner, not the script, gave out.
class BlenderBuildException implements Exception {
  const BlenderBuildException(this.message, {this.scriptFault = false});

  final String message;
  final bool scriptFault;

  @override
  String toString() => message;
}

/// The folder shared with the blender-runner container, from luma-sync's
/// side: `<id>.job.py` in, `<id>.glb` or `<id>.error.txt` out, and the
/// runner's heartbeat in `status.json`.
class BlenderJobFolder {
  BlenderJobFolder(this.dir);

  final String dir;

  static final _idPattern = RegExp(r'^[a-z0-9]{1,32}$');

  File _file(String name) => File('$dir/$name');

  /// Whether the runner has reported in during the last minute.
  Future<bool> online({DateTime? now}) async {
    try {
      final raw = jsonDecode(await _file('status.json').readAsString());
      final at = raw is Map ? raw['updatedAtMs'] : null;
      return at is num &&
          (now ?? DateTime.now()).millisecondsSinceEpoch - at < 60000;
    } on FileSystemException {
      return false;
    } on FormatException {
      return false;
    }
  }

  /// Runs [script] and returns the .glb, or null once [stopped] says so.
  Future<List<int>?> build(
    String id,
    String script, {
    required bool Function() stopped,
    Duration timeout = const Duration(minutes: 30),
    Duration poll = const Duration(seconds: 1),
  }) async {
    if (!_idPattern.hasMatch(id)) throw ArgumentError('Not a job id: $id');
    final job = _file('$id.job.py');
    final glb = _file('$id.glb');
    final error = _file('$id.error.txt');
    try {
      final tmp = _file('.$id.job.tmp');
      await tmp.writeAsString(script, flush: true);
      await tmp.rename(job.path);
      final deadline = DateTime.now().add(timeout);
      while (!stopped()) {
        if (await glb.exists()) return await glb.readAsBytes();
        if (await error.exists()) {
          throw BlenderBuildException((await error.readAsString()).trim(),
              scriptFault: true);
        }
        if (DateTime.now().isAfter(deadline)) {
          throw const BlenderBuildException(
              'The Blender runner sent no model back in time.');
        }
        await Future<void>.delayed(poll);
      }
      return null;
    } on FileSystemException catch (e) {
      throw BlenderBuildException('The Blender job folder failed: $e');
    } finally {
      for (final file in [job, glb, error]) {
        try {
          await file.delete();
        } on FileSystemException {
          // Never written, or already taken.
        }
      }
    }
  }
}
