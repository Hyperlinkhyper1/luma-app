import 'dart:convert';
import 'dart:io';

const _modelPlaceholder = '__LUMA_AWP_GLB__';
const _recipePlaceholder = '__LUMA_WEAPON_SKIN_JSON__';
const _workshopPlaceholder = '__LUMA_WORKSHOP_AWP_JS__';
const _namePlaceholder = '__LUMA_WEAPON_NAME__';

/// One gun a Weapon Skin test paints: Valve's Workshop OBJ for it, its
/// material zones, and the OBJ's bounds, which mesh edits must stay near.
/// The viewer's side of each lives in `benchmarks/weapon_skin/weapons/`.
class WeaponSkinGun {
  const WeaponSkinGun({
    required this.kind,
    required this.script,
    required this.name,
    required this.member,
    required this.size,
    required this.sha256Hex,
    required this.paintable,
    required this.plain,
    required this.min,
    required this.max,
    this.standIn,
  });

  /// The test kind, which also prefixes its scene ids (`<kind>_<model>`).
  final String kind;

  /// `weapons/<script>.js` under the viewer's assets.
  final String script;
  final String name;
  final String member;
  final int size;
  final String sha256Hex;

  /// Zones that take SVG artwork, and zones that take material properties
  /// only.
  final Set<String> paintable;
  final Set<String> plain;
  Set<String> get zones => {...paintable, ...plain};

  /// The Workshop OBJ's bounding box, x/y/z.
  final List<double> min;
  final List<double> max;
  double get length => max[2] - min[2];

  /// The bundled stand-in mesh for banners made while Valve is unreachable.
  final String? standIn;
}

const kWeaponSkinGuns = <String, WeaponSkinGun>{
  'weapon_skin': WeaponSkinGun(
    kind: 'weapon_skin',
    script: 'awp',
    name: 'AWP',
    member: 'weapon_snip_awp.obj',
    size: 5038096,
    sha256Hex:
        '6a7f6fd0d4e532935b02a9b6537acd0aa9d5b46a24cef770576e047ef2baa814',
    paintable: {'stock', 'fore_end', 'receiver', 'scope', 'barrel', 'magazine'},
    plain: {'trim', 'lens'},
    min: [-2.78, -1.55, -12.89],
    max: [1.67, 8.94, 40.77],
    standIn: 'awp.glb',
  ),
  'deagle_skin': WeaponSkinGun(
    kind: 'deagle_skin',
    script: 'deagle',
    name: 'Desert Eagle',
    member: 'weapon_pist_deagle.obj',
    size: 3180548,
    sha256Hex:
        '56d3038484655236fa8b2dc095a165e2fc7f52d0f5c05ebd935d0eed58b4471a',
    paintable: {'slide', 'barrel', 'frame', 'grip', 'magazine'},
    plain: {'trim'},
    min: [-0.88, -1.80, -1.50],
    max: [0.87, 4.86, 10.05],
  ),
  'm4a1s_skin': WeaponSkinGun(
    kind: 'm4a1s_skin',
    script: 'm4a1s',
    name: 'M4A1-S',
    member: 'weapon_rif_m4a1_silencer.obj',
    size: 5633623,
    sha256Hex:
        'a8a00b05baf810d813b18aa3f39f529c799b32463915124646f569d669998fa2',
    paintable: {
      'stock',
      'grip',
      'receiver',
      'handguard',
      'barrel',
      'silencer',
      'magazine',
    },
    plain: {'trim'},
    min: [-1.88, -3.92, -13.49],
    max: [1.14, 7.85, 32.85],
  ),
  'xm1014_skin': WeaponSkinGun(
    kind: 'xm1014_skin',
    script: 'xm1014',
    name: 'XM1014',
    member: 'weapon_shot_xm1014.obj',
    size: 3727902,
    sha256Hex:
        '01652b4c37b0d80868d74911fbea65adbd096abbcd3197383489c48d85f2c457',
    paintable: {'stock', 'grip', 'receiver', 'fore_end', 'barrel', 'magazine'},
    plain: {'trim'},
    min: [-1.52, -2.04, -10.44],
    max: [0.70, 4.85, 24.90],
  ),
};

/// The Weapon Skin gun whose scene [id] is, or null for any other test.
WeaponSkinGun? weaponSkinGunForId(String id) {
  for (final gun in kWeaponSkinGuns.values) {
    if (id.startsWith('${gun.kind}_')) return gun;
  }
  return null;
}

const _maxMeshParts = 48;
const _shapes = {
  'box',
  'cylinder',
  'sphere',
  'torus',
  'capsule',
  'lathe',
  'extrude',
};
final _svgPathData = RegExp(r'^[MmLlHhVvCcSsQqTtAaZz0-9eE.,\s+-]+$');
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
  WeaponSkinViewer._(this._template);

  final String _template;

  static Future<WeaponSkinViewer?> load(String? seedDir,
      [WeaponSkinGun? gun]) async {
    if (seedDir == null) return null;
    gun ??= kWeaponSkinGuns['weapon_skin']!;
    final directory = '$seedDir/weapon_skin';
    final standIn = gun.standIn;
    try {
      final (viewer, bannerModel, weapon, workshop) = await (
        File('$directory/viewer.html').readAsString(),
        standIn == null
            ? Future.value(const <int>[])
            : File('$directory/$standIn').readAsBytes(),
        File('$directory/weapons/${gun.script}.js').readAsString(),
        File('$directory/workshop_mesh.js').readAsString(),
      ).wait;
      return WeaponSkinViewer._(viewer
          .replaceAll(_namePlaceholder, gun.name)
          .replaceFirst(_modelPlaceholder,
              bannerModel.isEmpty ? '' : base64Encode(bannerModel))
          .replaceFirst(_workshopPlaceholder, '$weapon\n$workshop'));
    } on ParallelWaitError {
      return null;
    }
  }

  List<int> build(Map<String, dynamic> recipe) => utf8
      .encode(_template.replaceFirst(_recipePlaceholder, _recipeJson(recipe)));

  /// [recipe] as [build] writes it into the page.
  static List<int> encode(Map<String, dynamic> recipe) =>
      utf8.encode(_recipeJson(recipe));

  static String _recipeJson(Map<String, dynamic> recipe) =>
      const JsonEncoder.withIndent('  ')
          .convert(recipe)
          .replaceAll('<', r'\u003c');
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
    {bool stored = false, WeaponSkinGun? gun}) {
  gun ??= kWeaponSkinGuns['weapon_skin']!;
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
    if (!gun.zones.contains(zone)) {
      throw ArgumentError(
          'Unknown ${gun.name} Weapon Skin material zone "$zone".');
    }
    if (finish is! Map<String, dynamic> || finish.isEmpty) {
      throw ArgumentError('Give "$zone" at least one material property.');
    }
    for (final MapEntry(key: field, value: value) in finish.entries) {
      if ((field == 'art' || field == 'workshopArt') &&
          gun.paintable.contains(zone)) {
        if (value is String &&
            value.trim().isNotEmpty &&
            value.length <= 30000) {
          continue;
        }
        throw ArgumentError(
            'Use a nonempty SVG string of up to 30,000 characters for "$zone.$field".');
      }
      _checkProperty(field, value, zone);
    }
  }
  final mesh = recipe['mesh'];
  if (mesh != null) _checkMesh(mesh, gun);
  return {
    'name': name.trim(),
    if (description is String && description.trim().isNotEmpty)
      'description': description.trim(),
    'materials': materials,
    if (mesh != null) 'mesh': mesh,
  };
}

void _checkProperty(String field, Object? value, String where) {
  if (_colorFields.contains(field)) {
    if (value is String && _hexColor.hasMatch(value)) return;
    throw ArgumentError('Use a #RRGGBB color for "$where.$field".');
  }
  if (_numberFields[field] case final max?) {
    if (value is num && value.isFinite && value >= 0 && value <= max) return;
    throw ArgumentError('Use a number from 0 to $max for "$where.$field".');
  }
  throw ArgumentError('Unknown Weapon Skin property "$where.$field".');
}

/// The optional mesh edits: whole zones moved, scaled or hidden, and parts
/// built from simple shapes, all in the Workshop OBJ's own units.
void _checkMesh(Object mesh, WeaponSkinGun gun) {
  if (mesh is! Map<String, dynamic>) {
    throw ArgumentError('"mesh" must be a JSON object.');
  }
  final reach = gun.length / 4;
  final span = gun.length;

  List<num> vector(Object? value, String where, num low, num high) {
    if (value is List &&
        value.length == 3 &&
        value.every((v) => v is num && v.isFinite && v >= low && v <= high)) {
      return value.cast<num>();
    }
    throw ArgumentError('Use three numbers from $low to $high for "$where".');
  }

  void size(Object? value, String where, {bool zeroOk = false}) {
    if (value is num &&
        value.isFinite &&
        (zeroOk ? value >= 0 : value > 0) &&
        value <= span) {
      return;
    }
    throw ArgumentError('Use a number above 0 and up to '
        '${span.toStringAsFixed(1)} for "$where".');
  }

  for (final key in mesh.keys) {
    if (key != 'zones' && key != 'parts') {
      throw ArgumentError('Unknown mesh field "mesh.$key".');
    }
  }
  final zoneEdits = mesh['zones'];
  if (zoneEdits != null) {
    if (zoneEdits is! Map<String, dynamic>) {
      throw ArgumentError('"mesh.zones" must be a JSON object.');
    }
    for (final MapEntry(key: zone, value: edit) in zoneEdits.entries) {
      if (!gun.zones.contains(zone)) {
        throw ArgumentError('Unknown ${gun.name} zone "mesh.zones.$zone".');
      }
      if (edit is! Map<String, dynamic> || edit.isEmpty) {
        throw ArgumentError('Give "mesh.zones.$zone" an edit.');
      }
      for (final MapEntry(key: field, value: value) in edit.entries) {
        final where = 'mesh.zones.$zone.$field';
        switch (field) {
          case 'hidden':
            if (value is! bool) {
              throw ArgumentError('Use true or false for "$where".');
            }
          case 'scale':
            vector(value, where, 0.5, 2);
          case 'offset':
            vector(value, where, -reach, reach);
          default:
            throw ArgumentError('Unknown zone edit "$where".');
        }
      }
    }
  }
  final parts = mesh['parts'];
  if (parts == null) return;
  if (parts is! List || parts.length > _maxMeshParts) {
    throw ArgumentError(
        '"mesh.parts" must be a list of up to $_maxMeshParts parts.');
  }
  for (var i = 0; i < parts.length; i++) {
    final part = parts[i];
    final at = 'mesh.parts[$i]';
    if (part is! Map<String, dynamic>) {
      throw ArgumentError('"$at" must be a JSON object.');
    }
    final shape = part['shape'];
    if (!_shapes.contains(shape)) {
      throw ArgumentError('Give "$at.shape" one of ${_shapes.join(', ')}.');
    }
    final position = vector(part['position'], '$at.position', -1e6, 1e6);
    for (var axis = 0; axis < 3; axis++) {
      if (position[axis] < gun.min[axis] - reach ||
          position[axis] > gun.max[axis] + reach) {
        throw ArgumentError('Keep "$at.position" on or near the ${gun.name}.');
      }
    }
    final allowed = {'shape', 'position', 'rotation', 'material'};
    switch (shape) {
      case 'box':
        allowed.add('size');
        final dims = part['size'];
        if (dims is! List || dims.length != 3) {
          throw ArgumentError('Give "$at.size" three numbers.');
        }
        for (final d in dims) {
          size(d, '$at.size');
        }
      case 'cylinder':
        allowed.addAll({'radius', 'radiusTop', 'radiusBottom', 'length'});
        size(part['length'], '$at.length');
        final top = part['radiusTop'] ?? part['radius'];
        final bottom = part['radiusBottom'] ?? part['radius'];
        size(top, '$at.radiusTop', zeroOk: true);
        size(bottom, '$at.radiusBottom', zeroOk: true);
        if (top == 0 && bottom == 0) {
          throw ArgumentError('Give "$at" a radius.');
        }
      case 'sphere':
        allowed.add('radius');
        size(part['radius'], '$at.radius');
      case 'torus':
        allowed.addAll({'radius', 'tube'});
        size(part['radius'], '$at.radius');
        size(part['tube'], '$at.tube');
      case 'capsule':
        allowed.addAll({'radius', 'length'});
        size(part['radius'], '$at.radius');
        size(part['length'], '$at.length');
      case 'lathe':
        allowed.add('profile');
        final profile = part['profile'];
        if (profile is! List || profile.length < 2 || profile.length > 64) {
          throw ArgumentError(
              'Give "$at.profile" 2 to 64 [radius, along] points.');
        }
        for (final point in profile) {
          if (point is! List ||
              point.length != 2 ||
              point.any((v) => v is! num || !v.isFinite) ||
              (point[0] as num) < 0 ||
              (point[0] as num) > span ||
              (point[1] as num).abs() > span) {
            throw ArgumentError('Each "$at.profile" point is [radius, along], '
                'with a radius of 0 or more.');
          }
        }
      case 'extrude':
        allowed.addAll({'path', 'depth', 'bevel'});
        final path = part['path'];
        if (path is! String ||
            path.length > 4000 ||
            !_svgPathData.hasMatch(path) ||
            !path.trimLeft().startsWith(RegExp('[Mm]'))) {
          throw ArgumentError(
              'Give "$at.path" SVG path data of up to 4,000 characters.');
        }
        size(part['depth'], '$at.depth');
        if (part['bevel'] != null) {
          size(part['bevel'], '$at.bevel', zeroOk: true);
        }
    }
    if (part['rotation'] != null) {
      vector(part['rotation'], '$at.rotation', -360, 360);
    }
    final material = part['material'];
    if (material is String) {
      if (!gun.zones.contains(material)) {
        throw ArgumentError(
            'Use one of the ${gun.name} zones for "$at.material".');
      }
    } else if (material != null) {
      if (material is! Map<String, dynamic> || material.isEmpty) {
        throw ArgumentError('Give "$at.material" a zone or material properties.');
      }
      for (final MapEntry(key: field, value: value) in material.entries) {
        _checkProperty(field, value, '$at.material');
      }
    }
    for (final key in part.keys) {
      if (!allowed.contains(key)) {
        throw ArgumentError('Unknown field "$at.$key" for a $shape.');
      }
    }
  }
}
