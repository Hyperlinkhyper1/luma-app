import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/benchmark_prompts.dart';
import 'package:luma_sync_server/weapon_skin_scene.dart';
import 'package:test/test.dart';

List<int> _recipe(Map<String, dynamic> recipe) => utf8.encode(
    '<script type="application/json" id="weapon-skin">'
    '${jsonEncode(recipe)}</script>');

void main() {
  test('every gun is a test with a prompt and its own viewer script', () {
    for (final gun in kWeaponSkinGuns.values) {
      expect(AiBenchmarkStore.kinds, contains(gun.kind));
      expect(benchmarkPromptFor(gun.kind), contains(gun.name));
      expect(benchmarkPromptFor(gun.kind), contains('MESH EDITS (OPTIONAL)'));
      final script =
          File('benchmarks/weapon_skin/weapons/${gun.script}.js').readAsStringSync();
      expect(script, contains("file: '${gun.member}'"));
      expect(script, contains('size: ${gun.size},'));
      expect(script, contains("hash: '${gun.sha256Hex}'"));
      for (final zone in gun.zones) {
        expect(script, contains('    $zone: {'), reason: '${gun.kind} $zone');
      }
      for (final zone in gun.paintable) {
        expect(benchmarkPromptFor(gun.kind), contains('"$zone"'),
            reason: '${gun.kind} prompt names $zone');
      }
    }
  });

  test('scene ids map back to their gun', () {
    expect(weaponSkinGunForId('weapon_skin_opus_55_high')?.name, 'AWP');
    expect(weaponSkinGunForId('deagle_skin_opus_55_high')?.name, 'Desert Eagle');
    expect(weaponSkinGunForId('m4a1s_skin_x')?.name, 'M4A1-S');
    expect(weaponSkinGunForId('xm1014_skin_x')?.name, 'XM1014');
    expect(weaponSkinGunForId('lego_scene_x'), isNull);
  });

  test('zones are checked against the gun the recipe is for', () {
    final deagle = kWeaponSkinGuns['deagle_skin']!;
    final slide = _recipe({
      'name': 'Slide',
      'materials': {
        'slide': {'color': '#123456', 'art': '<rect width="10" height="10"/>'}
      },
    });
    expect(parseWeaponSkinRecipe(slide, gun: deagle)['name'], 'Slide');
    expect(() => parseWeaponSkinRecipe(slide), throwsArgumentError);
    expect(
        () => parseWeaponSkinRecipe(
            _recipe({
              'name': 'Trim art',
              'materials': {
                'trim': {'art': '<rect/>'}
              },
            }),
            gun: deagle),
        throwsArgumentError);
  });

  group('mesh edits', () {
    final m4 = kWeaponSkinGuns['m4a1s_skin']!;
    Map<String, dynamic> parse(Object mesh) => parseWeaponSkinRecipe(
        _recipe({
          'name': 'Edited',
          'materials': {
            'receiver': {'color': '#202020'}
          },
          'mesh': mesh,
        }),
        gun: m4);

    test('a well-formed edit is kept as written', () {
      final mesh = {
        'zones': {
          'silencer': {'hidden': true},
          'handguard': {
            'scale': [1.1, 1, 1],
            'offset': [0, 0.1, 0]
          },
        },
        'parts': [
          {
            'shape': 'lathe',
            'position': [-0.31, 4.58, 28],
            'profile': [
              [0.3, -1],
              [0.45, 0],
              [0.3, 1]
            ],
            'material': 'barrel',
          },
          {
            'shape': 'extrude',
            'position': [-0.9, 3, 4],
            'path': 'M0 0 L2 0 L1.5 1 Z',
            'depth': 0.1,
            'bevel': 0.02,
            'rotation': [0, 0, 10],
            'material': {'color': '#ff8800', 'metalness': 0.2},
          },
          {
            'shape': 'cylinder',
            'position': [-0.31, 4.58, 30],
            'radiusTop': 0,
            'radiusBottom': 0.4,
            'length': 2,
          },
        ],
      };
      expect(parse(mesh)['mesh'], mesh);
    });

    test('bad edits are refused with a reason', () {
      for (final mesh in <Object>[
        'not an object',
        {'bones': []},
        {
          'zones': {
            'scope': {'hidden': true}
          }
        },
        {
          'zones': {
            'stock': {
              'scale': [3, 1, 1]
            }
          }
        },
        {
          'zones': {
            'stock': {
              'offset': [0, 0, 40]
            }
          }
        },
        {
          'parts': [
            {
              'shape': 'teapot',
              'position': [0, 0, 0]
            }
          ]
        },
        {
          'parts': [
            {
              'shape': 'sphere',
              'radius': 1,
              'position': [0, 0, 200]
            }
          ]
        },
        {
          'parts': [
            {
              'shape': 'sphere',
              'radius': 0,
              'position': [0, 0, 0]
            }
          ]
        },
        {
          'parts': [
            {
              'shape': 'extrude',
              'path': 'M0 0 L1 1"/><script>',
              'depth': 1,
              'position': [0, 0, 0]
            }
          ]
        },
        {
          'parts': [
            {
              'shape': 'box',
              'size': [1, 1, 1],
              'position': [0, 0, 0],
              'material': 'lens'
            }
          ]
        },
        {
          'parts': [
            {
              'shape': 'box',
              'size': [1, 1, 1],
              'position': [0, 0, 0],
              'radius': 2
            }
          ]
        },
        {
          'parts': [
            for (var i = 0; i < 49; i++)
              {
                'shape': 'sphere',
                'radius': 0.1,
                'position': [0, 0, 0]
              }
          ]
        },
      ]) {
        expect(() => parse(mesh), throwsArgumentError, reason: '$mesh');
      }
    });
  });

  test('a new gun is served in its own viewer without the AWP stand-in',
      () async {
    final dir = await Directory.systemTemp.createTemp('luma_gun_skin_test_');
    addTearDown(() => dir.delete(recursive: true));
    final store = await AiBenchmarkStore.open(dir.path,
        seedDir: Directory('benchmarks').absolute.path);
    final bytes = await store.prepareScene(
        'xm1014_skin',
        _recipe({
          'name': 'Tube Runner',
          'materials': {
            'magazine': {'color': '#aa3300'}
          },
          'mesh': {
            'parts': [
              {
                'shape': 'torus',
                'radius': 0.6,
                'tube': 0.08,
                'position': [0, 2.56, 20],
                'material': 'magazine'
              }
            ]
          },
        }));
    final html = utf8.decode(bytes);
    expect(html, contains('Weapon Skin · XM1014'));
    expect(html, contains("file: 'weapon_shot_xm1014.obj'"));
    expect(html, contains('id="awp-model"></script>'));
    expect(html, contains('"torus"'));
    expect(html, isNot(contains('__LUMA_')));
    await store.saveUpload(
        kind: 'xm1014_skin',
        id: 'xm1014_skin_demo',
        model: 'Demo',
        vendor: 'openai',
        description: '',
        bytes: bytes);
    expect((await store.readScene('xm1014_skin_demo'))!.bytes, bytes);
    final authored = (await store.authoredScenes())
        .singleWhere((s) => s.kind == 'xm1014_skin');
    expect(authored.model, 'Demo');
    expect(authored.bytes, inInclusiveRange(1, bytes.length ~/ 10));
  });
}
