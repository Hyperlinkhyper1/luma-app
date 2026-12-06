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

/// The current viewer can present both a new recipe and the recipe embedded
/// in a previously published scene.
class WeaponSkinViewer {
  WeaponSkinViewer._(this._template)
      : overhead = utf8.encode(_template).length - _recipePlaceholder.length;

  final String _template;

  /// Shared output bytes, excluded from estimated model generation costs.
  final int overhead;

  static Future<WeaponSkinViewer?> load(String? seedDir) async {
    if (seedDir == null) return null;
    final directory = '$seedDir/weapon_skin';
    try {
      final (viewer, bannerModel, workshop) = await (
        File('$directory/viewer.html').readAsString(),
        File('$directory/awp.glb').readAsBytes(),
        File('$directory/workshop_awp.js').readAsString(),
      ).wait;
      return WeaponSkinViewer._(viewer
          .replaceFirst(_modelPlaceholder, base64Encode(bannerModel))
          .replaceFirst(_workshopPlaceholder, workshop));
    } on ParallelWaitError {
      return null;
    }
  }

  List<int> build(Map<String, dynamic> recipe) {
    final data = const JsonEncoder.withIndent('  ')
        .convert(recipe)
        .replaceAll('<', r'\u003c');
    return utf8.encode(_template.replaceFirst(_recipePlaceholder, data));
  }
}

const _workshopSlot =
    '<script type="application/octet-stream" id="workshop-awp-gzip"></script>';

/// Fills a built viewer's empty Workshop slot with Valve's gzipped AWP, the
/// way the app does on device, so the banner renderer shows the same mesh.
/// A page without the slot (a legacy hand-installed scene) is returned as is.
List<int> embedWorkshopAwp(List<int> scene, List<int> gzippedObj) {
  final html = utf8.decode(scene, allowMalformed: true);
  if (!html.contains(_workshopSlot)) return scene;
  return utf8.encode(html.replaceFirst(
      _workshopSlot,
      _workshopSlot.replaceFirst(
          '</script>', '${base64Encode(gzippedObj)}</script>')));
}

Map<String, dynamic> parseWeaponSkinRecipe(List<int> submission,
    {bool stored = false}) {
  final html = utf8.decode(submission, allowMalformed: true);
  final recipes = _script.allMatches(html).where((match) {
    final attrs = match[1]!;
    return _recipeId.hasMatch(attrs) && _jsonType.hasMatch(attrs);
  });
  if (recipes.length != 1) {
    throw ArgumentError(
        'Include one application/json script with id="weapon-skin".');
  }
  final source = recipes.single[2]!;
  // The viewer escapes SVG markup again when serializing a validated recipe.
  final maxSourceLength = stored ? 1200000 : 200000;
  if (source.length > maxSourceLength) {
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
      if ((field == 'art' || field == 'workshopArt') &&
          _paintableZones.contains(zone)) {
        if (value is String &&
            value.trim().isNotEmpty &&
            value.length <= 30000) {
          continue;
        }
        throw ArgumentError(
            'Use a nonempty SVG string of up to 30,000 characters for "$zone.$field".');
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
