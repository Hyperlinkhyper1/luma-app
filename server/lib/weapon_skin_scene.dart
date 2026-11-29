import 'dart:convert';
import 'dart:io';

const _modelPlaceholder = '__LUMA_AWP_GLB__';
const _recipePlaceholder = '__LUMA_WEAPON_SKIN_JSON__';
const _workshopPlaceholder = '__LUMA_WORKSHOP_AWP_JS__';

const _paintableZones = {
  'stock',
  'fore_end',
  'receiver',
  'scope',
  'barrel',
  'magazine',
};
const _zones = {..._paintableZones, 'trim', 'lens'};
const _colorFields = {'color', 'emissive'};
const _numberFields = {
  'metalness': 1,
  'roughness': 1,
  'clearcoat': 1,
  'iridescence': 1,
  'emissiveIntensity': 2,
};

final _script =
    RegExp(r'<script\b([^>]*)>([\s\S]*?)</script\s*>', caseSensitive: false);
final _recipeId = RegExp(r'''(?:^|\s)id\s*=\s*["']weapon-skin["'](?=\s|$)''',
    caseSensitive: false);
final _jsonType = RegExp(
    r'''(?:^|\s)type\s*=\s*["']application/json["'](?=\s|$)''',
    caseSensitive: false);
final _hexColor = RegExp(r'^#[\da-fA-F]{6}$');

/// Turns a model's recipe into a standalone benchmark scene. The geometry and
/// viewer come from the seed. The model supplies only materials and SVG art,
/// which the viewer rasterizes as textures.
Future<List<int>> buildWeaponSkinScene(
    String? seedDir, List<int> submission) async {
  final recipe = _readRecipe(utf8.decode(submission, allowMalformed: true));
  if (seedDir == null) {
    throw StateError('The Weapon Skin base assets are missing.');
  }
  final directory = '$seedDir/weapon_skin';
  final files = await (
    File('$directory/viewer.html').readAsString(),
    File('$directory/awp.glb').readAsBytes(),
    File('$directory/workshop_awp.js').readAsString(),
  ).wait;
  final data = const JsonEncoder.withIndent('  ')
      .convert(recipe)
      .replaceAll('<', r'\u003c');
  return utf8.encode(files.$1
      .replaceFirst(_modelPlaceholder, base64Encode(files.$2))
      .replaceFirst(_workshopPlaceholder, files.$3)
      .replaceFirst(_recipePlaceholder, data));
}

/// Shared bytes that the model never writes and that should not count in the
/// dashboard's generation cost estimate.
Future<int?> weaponSkinSceneOverhead(String? seedDir) async {
  if (seedDir == null) return null;
  final directory = '$seedDir/weapon_skin';
  try {
    final (viewer, model, workshop) = await (
      File('$directory/viewer.html').length(),
      File('$directory/awp.glb').length(),
      File('$directory/workshop_awp.js').length(),
    ).wait;
    return viewer + workshop -
        _modelPlaceholder.length -
        _recipePlaceholder.length -
        _workshopPlaceholder.length +
        ((model + 2) ~/ 3) * 4;
  } on ParallelWaitError {
    return null;
  }
}

Map<String, dynamic> _readRecipe(String html) {
  final recipes = _script.allMatches(html).where((match) {
    final attrs = match[1]!;
    return _recipeId.hasMatch(attrs) && _jsonType.hasMatch(attrs);
  });
  if (recipes.length != 1) {
    throw ArgumentError(
        'Include one application/json script with id="weapon-skin".');
  }
  final source = recipes.single[2]!;
  if (source.length > 200000) {
    throw ArgumentError(
        'Keep the Weapon Skin recipe under 200,000 characters.');
  }
  final dynamic recipe;
  try {
    recipe = jsonDecode(source);
  } on FormatException {
    throw ArgumentError('The Weapon Skin recipe must contain valid JSON.');
  }
  if (recipe is! Map<String, dynamic>) {
    throw ArgumentError('The Weapon Skin recipe must be a JSON object.');
  }
  final name = recipe['name'];
  if (name is! String || name.trim().isEmpty || name.length > 72) {
    throw ArgumentError('Give the skin a name of up to 72 characters.');
  }
  final description = recipe['description'];
  if (description != null &&
      (description is! String || description.length > 240)) {
    throw ArgumentError('Keep the skin description under 240 characters.');
  }
  final materials = recipe['materials'];
  if (materials is! Map<String, dynamic> || materials.isEmpty) {
    throw ArgumentError('Style at least one material zone.');
  }
  for (final MapEntry(key: zone, value: finish) in materials.entries) {
    if (!_zones.contains(zone)) {
      throw ArgumentError('Unknown Weapon Skin material zone "$zone".');
    }
    if (finish is! Map<String, dynamic> || finish.isEmpty) {
      throw ArgumentError('Give "$zone" at least one material property.');
    }
    for (final MapEntry(key: field, value: value) in finish.entries) {
      if (_colorFields.contains(field)) {
        if (value is String && _hexColor.hasMatch(value)) continue;
        throw ArgumentError('Use a #RRGGBB color for "$zone.$field".');
      }
      if (_numberFields[field] case final max?) {
        if (value is num && value.isFinite && value >= 0 && value <= max) {
          continue;
        }
        throw ArgumentError('Use a number from 0 to $max for "$zone.$field".');
      }
      if (field == 'art' && _paintableZones.contains(zone)) {
        if (value is String &&
            value.trim().isNotEmpty &&
            value.length <= 30000) {
          continue;
        }
        throw ArgumentError(
            'Use up to 30,000 characters of SVG for "$zone.art".');
      }
      throw ArgumentError('Unknown Weapon Skin property "$zone.$field".');
    }
  }
  return {
    'name': name.trim(),
    if (description is String && description.trim().isNotEmpty)
      'description': description.trim(),
    'materials': materials,
  };
}
