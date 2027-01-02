import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/data/skin_model.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/luma_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/skin_library.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/avatar_model.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetic_catalogue.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/emotes.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/wardrobe_store.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/wardrobe_views.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/launcher_kit.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/wardrobe/avatar_view.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/wardrobe/cosmetics_view.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/wardrobe/wardrobe_page.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/lumina/lumina_bundles.dart';
import 'package:luma/lumina/lumina_prices.dart';
import 'package:luma/lumina/lumina_repository.dart';
import 'package:luma/lumina/lumina_scope.dart';
import 'package:luma/theme/luma_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'support/fake_lumina.dart';

const _assets = 'assets/minecraft_cosmetics';

const _fullWheel = [
  'wave',
  'clap',
  'cheer',
  'groove',
  'dab',
  'laugh',
  'bow',
  'sit',
];

void _fill(WardrobeStore store) => _fullWheel.forEach(store.addToWheel);

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _NoAccount implements MinecraftLauncherRepository {
  @override
  Stream<McAccount?> watchActiveAccount() => Stream.value(null);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      fail('unexpected ${invocation.memberName}');
}

Iterable<CosmeticPart> _all(List<CosmeticPart> parts) =>
    parts.expand((p) => [p, ..._all(p.parts)]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final json =
      jsonDecode(File('$_assets/catalogue.json').readAsStringSync())
          as Map<String, dynamic>;
  final cosmetics = [
    for (final c in json['cosmetics'] as List)
      Cosmetic.fromJson(c as Map<String, dynamic>),
  ];
  final emotes = [
    for (final e in json['emotes'] as List)
      Emote.fromJson(e as Map<String, dynamic>),
  ];
  final languages = {for (final l in L.supportedLocales) l.languageCode};

  late Directory support;
  setUp(() {
    support = Directory.systemTemp.createTempSync('luma-wardrobe-');
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths(support.path);
    addTearDown(() {
      PathProviderPlatform.instance = previous;
      support.deleteSync(recursive: true);
    });
  });

  group('the catalogue', () {
    test('names everything once, in every language', () {
      for (final (ids, names) in [
        (cosmetics.map((c) => c.id), cosmetics.map((c) => c.names)),
        (emotes.map((e) => e.id), emotes.map((e) => e.names)),
      ]) {
        expect(ids.toSet(), hasLength(ids.length));
        for (final name in names) {
          expect(name.keys, containsAll(languages));
          expect(name.values.every((n) => n.trim().isNotEmpty), isTrue);
        }
      }
      for (final slot in CosmeticSlot.values) {
        expect(cosmetics.where((c) => c.slot == slot), isNotEmpty);
      }
      expect(
        emotes.map((e) => e.id),
        containsAll(Wardrobe.defaultWheel.nonNulls),
      );
    });

    test('has a texture for every colour, large enough for every box', () {
      final wanted = <String>{};
      for (final cosmetic in cosmetics) {
        for (final variant in cosmetic.variants) {
          final path = Cosmetic.texturePath(cosmetic.id, variant.id);
          wanted.add(path.split('/').last);
          final texture = AvatarTexture.fromPng(File(path).readAsBytesSync())!;
          expect(texture.height % cosmetic.frames, 0, reason: path);
          final height = texture.height ~/ cosmetic.frames;
          for (final part in _all(cosmetic.parts)) {
            for (final cube in part.cubes) {
              final [w, h, d] = cube.tex;
              final wide = d == 0 ? w : 2 * (w + d);
              expect(cube.uv[0] + wide, lessThanOrEqualTo(texture.width));
              expect(cube.uv[1] + h + d, lessThanOrEqualTo(height));
            }
          }
        }
      }
      expect(
        Directory(
          '$_assets/textures',
        ).listSync().map((f) => f.uri.pathSegments.last).toSet(),
        wanted,
      );
    });

    test('is as coarse as the skin it is worn on', () {
      // Creatures that float or sit on a shoulder are drawn finer.
      const finer = {
        CosmeticSlot.pet,
        CosmeticSlot.aura,
        CosmeticSlot.shoulder,
      };
      for (final cosmetic in cosmetics.where((c) => !finer.contains(c.slot))) {
        for (final cube in _all(cosmetic.parts).expand((p) => p.cubes)) {
          for (var axis = 0; axis < 3; axis++) {
            final pixels = cube.size[axis] + 2 * cube.grow;
            expect(
              cube.tex[axis],
              lessThanOrEqualTo(math.max(1, pixels + 0.6)),
              reason: '${cosmetic.id} at ${cube.at}',
            );
          }
        }
      }
    });

    test('shows the pictures of a moving texture in turn', () {
      final moving = cosmetics.where((c) => c.frames > 1);
      expect(moving, isNotEmpty);
      for (final cosmetic in moving) {
        expect(cosmetic.animated, isTrue);
        final texture = AvatarTexture.fromPng(
          File(
            Cosmetic.texturePath(cosmetic.id, cosmetic.variants.first.id),
          ).readAsBytesSync(),
        )!;
        final model = AvatarModel(
          skin: mannequinSkin(),
          slim: false,
          worn: [WornCosmetic(cosmetic, texture)],
        );
        int top(double seconds) => model
            .faces(AvatarPose.idle(), seconds)
            .firstWhere((f) => f.texture == texture)
            .v;
        final one = texture.height ~/ cosmetic.frames;
        double during(int frame) => (frame + 0.5) * cosmetic.frameTime;
        for (final frame in [1, cosmetic.frames - 1]) {
          expect(top(during(frame)) - top(during(0)), frame * one);
        }
        expect(top(during(cosmetic.frames)), top(during(0)));
        final last = texture.pixels.length - one * texture.width;
        expect(
          texture.pixels.sublist(0, one * texture.width),
          isNot(texture.pixels.sublist(last)),
        );
      }
    });

    test('has no place the server would leave out', () {
      final server = File(
        'server/lib/minecraft_cosmetics.dart',
      ).readAsStringSync();
      for (final slot in CosmeticSlot.values) {
        expect(server, contains("  '${slot.name}',"), reason: slot.name);
      }
    });

    test('marks only simple face items as movable', () {
      const movableFace = {
        'round_glasses',
        'pixel_shades',
        'visor',
        'moustache',
        'monocle',
        'aviator_goggles',
        'heart_glasses',
        'bubblegum',
        'masquerade_mask',
      };
      const fixedFace = {
        'kitsune_mask',
        'raven_mask',
        'half_void',
        'braided_beard',
        'oni_mask',
      };
      expect(
        cosmetics
            .where((c) => c.slot == CosmeticSlot.face)
            .map((c) => c.id)
            .toSet(),
        {...movableFace, ...fixedFace},
      );
      expect(
        cosmetics.where((c) => c.movable).map((c) => c.id).toSet(),
        movableFace,
      );
      for (final cosmetic in cosmetics.where((c) => c.movable)) {
        final (min, max) = cosmetic.shift!;
        expect(min, lessThan(0), reason: cosmetic.id);
        expect(max, greaterThan(0), reason: cosmetic.id);
      }
    });

    test('hangs every part on the player', () {
      for (final cosmetic in cosmetics) {
        expect(
          cosmetic.parts.every((p) => p.bone != null),
          isTrue,
          reason: cosmetic.id,
        );
        expect(
          _all(cosmetic.parts).any((p) => p.cubes.isNotEmpty),
          isTrue,
          reason: cosmetic.id,
        );
      }
    });

    // After a change to a cosmetic: ./gradlew installAsset in minecraft_client.
    for (final release in LumaClient.oldestLoaders.keys) {
      test('is the same in the jar for $release', () {
        final jar = ZipDecoder().decodeBytes(
          File(
            'assets/minecraft_client/luma-client-$release.jar',
          ).readAsBytesSync(),
        );
        const root = 'assets/luma_client';
        List<int>? inJar(String path) =>
            jar.findFile('$root/$path')?.content as List<int>?;
        expect(
          inJar('cosmetics/catalogue.json'),
          File('$_assets/catalogue.json').readAsBytesSync(),
        );
        for (final file in Directory(
          '$_assets/textures',
        ).listSync().whereType<File>()) {
          final name = file.uri.pathSegments.last;
          expect(
            inJar('textures/cosmetics/$name'),
            file.readAsBytesSync(),
            reason: name,
          );
        }
        for (final emote in emotes) {
          expect(inJar('textures/emotes/${emote.id}.png'), isNotNull);
        }
      });
    }
  });

  group('an emote', () {
    test('goes through its keys and never past them', () {
      for (final emote in emotes) {
        for (final tracks in emote.bones.values) {
          for (final track in tracks.values) {
            expect(track.times.first, 0);
            expect(track.times.last, closeTo(emote.length, 1e-9));
            for (var i = 0; i + 1 < track.times.length; i++) {
              final from = track.times[i], to = track.times[i + 1];
              expect(to, greaterThan(from));
              final a = track.values[i], b = track.values[i + 1];
              expect(track.at(from, loops: emote.loops), closeTo(a, 1e-9));
              for (var step = 1; step < 10; step++) {
                final value = track.at(
                  from + (to - from) * step / 10,
                  loops: emote.loops,
                );
                expect(value, greaterThanOrEqualTo((a < b ? a : b) - 1e-9));
                expect(value, lessThanOrEqualTo((a < b ? b : a) + 1e-9));
              }
            }
          }
        }
      }
    });

    test('that loops ends where it starts', () {
      for (final emote in emotes.where((e) => e.loops)) {
        for (final MapEntry(key: bone, value: tracks) in emote.bones.entries) {
          for (final track in tracks.values) {
            expect(
              (track.values.last - track.values.first) % 360,
              closeTo(0, 1e-9),
              reason: '${emote.id} $bone',
            );
          }
        }
      }
    });
  });

  group('an aura', () {
    final auras = cosmetics.where((c) => c.slot == CosmeticSlot.aura).toList();
    final blank = AvatarTexture(1, 1, Uint32List(1));
    const bones = [
      AvatarBone.head,
      AvatarBone.body,
      AvatarBone.rightArm,
      AvatarBone.leftArm,
      AvatarBone.rightLeg,
      AvatarBone.leftLeg,
    ];
    AvatarModel wearing(Cosmetic aura, {bool slim = false}) => AvatarModel(
      skin: McSkin(),
      slim: slim,
      worn: [WornCosmetic(aura, blank)],
    );

    /// The limb that [model]'s aura goes through, if any.
    AvatarBone? hit(AvatarModel model, AvatarPose pose, double seconds) {
      final places = pose.matrices();
      final limbs = [
        for (final (i, bone) in bones.indexed)
          (bone, places[bone]!.back, mcSkinBoxes(slim: model.slim)[i]),
      ];
      for (final face in model.faces(pose, seconds)) {
        if (face.texture != blank) continue;
        for (final (u, v) in const [(0.0, 0.0), (0.5, 0.0), (0.5, 1.0)]) {
          final corner = face.origin + face.across * u + face.down * v;
          for (final (bone, back, box) in limbs) {
            final p = back.point(corner);
            if (p.x > box.x &&
                p.x < box.x + box.w &&
                p.y > box.y &&
                p.y < box.y + box.h &&
                p.z > box.z &&
                p.z < box.z + box.d) {
              return bone;
            }
          }
        }
      }
      return null;
    }

    test('stays outside the player in every emote', () {
      for (final aura in auras) {
        for (final slim in const [false, true]) {
          final model = wearing(aura, slim: slim);
          for (final emote in emotes) {
            for (var i = 0; i < 24; i++) {
              final at = emote.length * i / 24;
              final pose = AvatarPose.idle().playing(
                emote,
                at,
                math.min(1, at / 0.16),
              );
              expect(
                hit(model, pose, at + i % 3 * 1.3),
                isNull,
                reason: '${aura.id} in ${emote.id} at $at',
              );
            }
          }
        }
      }
    });

    test('makes room little by little', () {
      final model = wearing(auras.firstWhere((c) => c.id == 'energy_rings'));
      double widest(double lift) {
        final pose = AvatarPose({AvatarBone.leftArm: BonePose(rz: lift)});
        return model
            .faces(pose)
            .where((f) => f.texture == blank)
            .map(
              (f) =>
                  math.sqrt(math.pow(f.origin.x, 2) + math.pow(f.origin.z, 2)),
            )
            .reduce(math.max);
      }

      final rest = widest(0);
      var before = rest, most = rest;
      for (var lift = 1.0; lift <= 180; lift++) {
        final now = widest(lift);
        expect(now, closeTo(before, 0.6), reason: 'at $lift degrees');
        before = now;
        most = math.max(most, now);
      }
      expect(most, greaterThan(rest + 3));
      expect(before, closeTo(rest, 1e-9));
    });
  });

  group('the outfits', () {
    final hat = cosmetics.firstWhere((c) => c.slot == CosmeticSlot.hat);
    final otherHat = cosmetics.lastWhere((c) => c.slot == CosmeticSlot.hat);
    final cape = cosmetics.firstWhere((c) => c.slot == CosmeticSlot.cape);

    test('remember the one hand gloves are on', () async {
      final gloves = cosmetics.firstWhere((c) => c.slot == CosmeticSlot.gloves);
      final store = WardrobeStore()
        ..wear(gloves, '', hand: GloveHand.left)
        ..wear(hat, '', hand: GloveHand.left);
      await store.saved;
      final worn = (await WardrobeStore().load()).active.worn;
      expect(worn[CosmeticSlot.gloves]!.hand, GloveHand.left);
      expect(worn[CosmeticSlot.hat]!.hand, isNull);
      final texture = AvatarTexture(1, 1, Uint32List(1));
      final both = WornCosmetic(gloves, texture).parts;
      final one = WornCosmetic(gloves, texture, hand: GloveHand.left).parts;
      expect(both.map((p) => p.bone), contains(AvatarBone.rightArm));
      expect(one.map((p) => p.bone).toSet(), {AvatarBone.leftArm});
    });

    test('remember face item height and ignore it on fixed items', () async {
      final glasses = cosmetics.firstWhere((c) => c.id == 'round_glasses');
      final mask = cosmetics.firstWhere((c) => c.id == 'kitsune_mask');
      final halfVoid = cosmetics.firstWhere((c) => c.id == 'half_void');
      final raven = cosmetics.firstWhere((c) => c.id == 'raven_mask');
      final store = WardrobeStore()
        ..wear(glasses, 'gold', offset: 99)
        ..wear(hat, '', offset: 1.5);
      await store.saved;
      final saved = jsonDecode((await WardrobeStore.file()).readAsStringSync());
      expect(saved['outfits'][0]['worn']['face'], {
        'id': 'round_glasses',
        'variant': 'gold',
        'offset': glasses.shift!.$2,
      });
      expect(saved['outfits'][0]['worn']['hat']['offset'], isNull);

      final loaded = (await WardrobeStore().load()).active.worn;
      expect(loaded[CosmeticSlot.face]!.offset, glasses.shift!.$2);
      expect(loaded[CosmeticSlot.hat]!.offset, 0);

      final texture = AvatarTexture(1, 1, Uint32List(1));
      double topY(Cosmetic cosmetic, double offset) => AvatarModel(
        skin: McSkin(),
        slim: false,
        worn: [WornCosmetic(cosmetic, texture, offset: offset)],
      )
          .faces(AvatarPose({AvatarBone.head: const BonePose(rx: 25)}))
          .where((f) => f.texture == texture)
          .map((f) => f.origin.y)
          .reduce(math.max);
      final base = AvatarModel(
        skin: McSkin(),
        slim: false,
        worn: [WornCosmetic(glasses, texture)],
      )
          .faces(AvatarPose({AvatarBone.head: const BonePose(rx: 25)}))
          .where((f) => f.texture == texture)
          .map((f) => f.origin.y)
          .first;
      final shifted = AvatarModel(
        skin: McSkin(),
        slim: false,
        worn: [WornCosmetic(glasses, texture, offset: 1.5)],
      )
          .faces(AvatarPose({AvatarBone.head: const BonePose(rx: 25)}))
          .where((f) => f.texture == texture)
          .map((f) => f.origin.y)
          .first;
      final headUp = AvatarPose({
        AvatarBone.head: const BonePose(rx: 25),
      }).matrices()[AvatarBone.head]!.direction(const Vec3(0, 1, 0)).y;
      expect(shifted - base, closeTo(1.5 * headUp, 1e-6));

      for (final fixed in [mask, raven, halfVoid]) {
        expect(topY(fixed, 2), closeTo(topY(fixed, 0), 1e-6), reason: fixed.id);
        store.wear(fixed, '', offset: 2);
        expect(store.value.active.worn[CosmeticSlot.face]!.offset, 0);
      }

      store.wear(glasses, 'gold', offset: 0);
      await store.saved;
      final resetJson = jsonDecode(
        (await WardrobeStore.file()).readAsStringSync(),
      );
      expect(resetJson['outfits'][0]['worn']['face']['offset'], isNull);
    });

    test('come back after a restart', () async {
      final store = WardrobeStore();
      await store.load();
      expect(store.value.active.worn, isEmpty);
      _fill(store);
      store
        ..wear(hat, hat.variants.last.id)
        ..wear(cape, 'no such colour')
        ..rename('Winter')
        ..add(copy: true)
        ..takeOff(CosmeticSlot.cape)
        ..removeFromWheel('clap')
        ..swapOnWheel(0, 1);
      await store.saved;

      final again = WardrobeStore();
      final wardrobe = await again.load();
      expect(wardrobe.outfits, hasLength(2));
      expect(wardrobe.outfits.first.name, 'Winter');
      expect(wardrobe.outfits.first.worn, {
        CosmeticSlot.hat: WornItem(hat.id, hat.variants.last.id),
        CosmeticSlot.cape: WornItem(cape.id, cape.variants.first.id),
      });
      expect(wardrobe.activeIndex, 1);
      expect(wardrobe.active.worn.keys, [CosmeticSlot.hat]);
      expect(wardrobe.wheel.take(3), [null, 'wave', 'cheer']);
      expect(
        (await WardrobeStore.file()).parent.listSync(),
        hasLength(1),
        reason: 'nothing half-written is left behind',
      );
    });

    test('are there for the game before anything was changed', () async {
      final untouched = await WardrobeStore().fileForGame();
      expect(
        jsonDecode(untouched.readAsStringSync()),
        jsonDecode(jsonEncode(const Wardrobe().toJson())),
      );

      final store = WardrobeStore();
      await store.load();
      store.wear(hat, hat.variants.first.id);
      await store.saved;
      final written = untouched.readAsStringSync();
      await WardrobeStore().fileForGame();
      expect(untouched.readAsStringSync(), written);
    });

    test('are written the way the game reads them', () async {
      final store = WardrobeStore()..wear(hat, hat.variants.first.id);
      await store.saved;
      final saved = jsonDecode((await WardrobeStore.file()).readAsStringSync());
      expect(saved['active'], saved['outfits'][0]['id']);
      expect(saved['outfits'][0]['worn'], {
        'hat': {'id': hat.id, 'variant': hat.variants.first.id},
      });
      expect(saved['wheel'], Wardrobe.defaultWheel);
    });

    test('hold one thing for each place, and always one outfit', () async {
      final store = WardrobeStore()
        ..wear(hat, '')
        ..wear(otherHat, '');
      expect(store.value.active.worn, hasLength(1));
      expect(store.value.active.worn[CosmeticSlot.hat]!.id, otherHat.id);
      final first = store.value.activeId;
      store.add();
      expect(store.value.active.worn, isEmpty);
      store.step(1);
      expect(store.value.activeId, first);
      store
        ..removeActive()
        ..removeActive();
      expect(store.value.outfits, hasLength(1));
      expect(store.value.active.worn, isEmpty);
      for (var i = 0; i < Wardrobe.mostOutfits + 5; i++) {
        store.add();
      }
      expect(store.value.outfits, hasLength(Wardrobe.mostOutfits));
      await store.saved;
    });

    test('start over when the file is broken', () async {
      final file = await WardrobeStore.file();
      for (final content in ['{', '[]', '{"outfits":[{"id":3}],"wheel":[1]}']) {
        file.writeAsStringSync(content);
        final wardrobe = await WardrobeStore().load();
        expect(wardrobe.outfits, hasLength(1), reason: content);
        expect(wardrobe.active.worn, isEmpty);
        expect(wardrobe.wheel, hasLength(Wardrobe.wheelSize));
      }
    });

    test('reach the game without what is not owned', () async {
      final store = WardrobeStore()..wear(hat, '');
      await store.saved;
      final next = WardrobeStore()..ownership = () => null;
      Future<Object?> worn() async =>
          (jsonDecode((await next.fileForGame()).readAsStringSync())
              as Map)['outfits'][0]['worn'];
      expect(await worn(), isNotEmpty, reason: 'the server was not reached');
      next.ownership = () =>
          (_) => false;
      expect(await worn(), isEmpty);
    });

    test('take over what was put on in the game', () async {
      final store = WardrobeStore();
      await store.load();
      store.wear(hat, '');
      await store.saved;

      Future<void> wearInGame(Map<String, Object> worn) async {
        final file = await WardrobeStore.file();
        final json = jsonDecode(file.readAsStringSync()) as Map;
        (json['outfits'] as List).first['worn'] = worn;
        file.writeAsStringSync(jsonEncode(json));
      }

      final capeInGame = {
        'cape': {'id': cape.id, 'variant': cape.variants.first.id},
      };
      await wearInGame(capeInGame);
      store.wear(otherHat, '');
      expect(store.value.active.worn[CosmeticSlot.cape]?.id, cape.id);
      expect(store.value.active.worn[CosmeticSlot.hat]?.id, otherHat.id);
      await store.saved;

      await wearInGame(capeInGame);
      var told = 0;
      store.addListener(() => told++);
      await store.refresh();
      expect(store.value.active.worn.keys, [CosmeticSlot.cape]);
      await store.refresh();
      expect(told, 1);

      (await WardrobeStore.file()).writeAsStringSync('{');
      await store.refresh();
      expect(store.value.active.worn.keys, [CosmeticSlot.cape]);
    });

    test('come with a list of what is owned once a game starts', () async {
      Set<String>? owned = {'b', 'a'};
      final store = WardrobeStore()..owned = () => owned;
      final file = await WardrobeStore.ownedFile();
      Object? listed() => (jsonDecode(file.readAsStringSync()) as Map)['owned'];

      await store.ownedChanged();
      expect(file.existsSync(), isFalse);
      await store.ownedForGame();
      expect(listed(), ['a', 'b']);
      owned = {'a', 'c'};
      await store.ownedChanged();
      expect(listed(), ['a', 'c']);
      owned = null;
      await store.ownedForGame();
      expect(listed(), ['a', 'c'], reason: 'signed out, or not known yet');
    });

    test('lose only what the account does not own', () async {
      final store = WardrobeStore();
      _fill(store);
      store
        ..wear(hat, '')
        ..wear(cape, '')
        ..add(copy: true)
        ..keepOnly({hat.id, 'dab'}.contains);
      for (final outfit in store.value.outfits) {
        expect(outfit.worn.keys, [CosmeticSlot.hat]);
      }
      expect(store.value.wheel, [
        for (final emote in _fullWheel) emote == 'dab' ? emote : null,
      ]);
      await store.saved;
    });

    test('leave a full wheel alone', () async {
      final store = WardrobeStore();
      _fill(store);
      expect(store.addToWheel('robot'), isFalse);
      expect(store.addToWheel('wave'), isTrue);
      store.removeFromWheel('bow');
      expect(store.addToWheel('robot'), isTrue);
      expect(store.value.wheel[6], 'robot');
      await store.saved;
    });
  });

  group('the page', () {
    late CosmeticCatalogue catalogue;
    late WardrobeStore store;
    late FakeLuminaAccount account;
    setUp(() {
      store = WardrobeStore();
      account = FakeLuminaAccount(
        owned: [...cosmetics.map((c) => c.id), ...emotes.map((e) => e.id)],
      );
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
    }

    /// Saving happens in the test's own time, which only passes when pumped.
    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      var saved = false;
      store.saved.then((_) => saved = true);
      for (var i = 0; i < 20 && !saved; i++) {
        await settle(tester);
      }
      expect(saved, isTrue);
    }

    Future<void> open(
      WidgetTester tester, {
      WardrobeTab tab = WardrobeTab.cosmetics,
      Size size = const Size(1400, 900),
      Locale? locale,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late final LuminaRepository lumina;
      // Loaded outside the test's own time, so the next test can use them too.
      await tester.runAsync(() async {
        catalogue = await CosmeticCatalogue.load();
        for (final cosmetic in catalogue.cosmetics) {
          for (final variant in cosmetic.variants) {
            await catalogue.texture(cosmetic, variant.id);
          }
        }
        await store.load();
        lumina = LuminaRepository(
          account,
          file: () async => File('${support.path}/lumina.json'),
        );
        await lumina.refresh();
        await lumina.saved;
      });
      await http.runWithClient(
        () => tester.pumpWidget(
          LuminaScope(
            repository: lumina,
            child: MaterialApp(
              theme: LumaTheme.dark,
              locale: locale,
              localizationsDelegates: L.localizationsDelegates,
              supportedLocales: L.supportedLocales,
              home: MinecraftLauncherScope(
                repository: _NoAccount(),
                child: Scaffold(
                  body: WardrobePage(
                    key: UniqueKey(),
                    initialTab: tab,
                    store: store,
                  ),
                ),
              ),
            ),
          ),
        ),
        () => MockClient((_) async => http.Response('', 404)),
      );
      await settle(tester);
    }

    Finder inside(String id, Finder what) =>
        find.descendant(of: find.byKey(ValueKey(id)), matching: what);

    testWidgets('shows featured bundles and buys items separately', (
      tester,
    ) async {
      account.owned.clear();
      account.balance = 4000;
      await open(tester, tab: WardrobeTab.featured, size: const Size(1600, 1000));
      expect(find.text('Top Bundles'), findsOneWidget);
      expect(find.text('Frost Warden Bundle'), findsOneWidget);
      expect(find.text('Crimson Knight Bundle'), findsOneWidget);
      expect(find.text('Buy separately'), findsWidgets);

      final bundle = kLuminaBundles.first;
      final single = bundle.items.first.id;
      final singlePrice = kLuminaPrices[single]!;
      final fullBundlePrice = luminaBundlePricing(
        bundle,
        const <String>{},
      ).bundlePrice;

      // Tap the bundle hero to try the whole bundle on the stand.
      await tester.tap(
        inside('bundle_${bundle.id}', find.text('Frost Warden Bundle')),
      );
      await settle(tester);
      expect(find.text('Trying on: Frost Warden Bundle'), findsOneWidget);

      // Buy one item separately from the side panel.
      await tester.tap(find.byKey(ValueKey('bundle_${bundle.id}_item_$single')));
      await settle(tester);
      await tester.tap(find.text('Buy for $singlePrice'));
      await settle(tester);
      await settle(tester);
      expect(account.owned, {single});
      expect(account.balance, 4000 - singlePrice);

      // Remaining bundle price is now lower.
      final restPrice = luminaBundlePricing(
        bundle,
        account.owned,
      ).bundlePrice;
      expect(restPrice, lessThan(fullBundlePrice));
      await tester.tap(
        inside('bundle_${bundle.id}', find.text('Buy rest')),
      );
      await settle(tester);
      await tester.tap(find.textContaining('Buy for '));
      await settle(tester);
      await settle(tester);
      for (final item in bundle.items) {
        expect(account.owned, contains(item.id));
        expect(store.value.active.worn.values.any((w) => w.id == item.id), isTrue);
      }
      await close(tester);
    });

    testWidgets('puts on, recolours and takes off', (tester) async {
      await open(tester);
      final hat = catalogue.cosmetics.first;
      await tester.tap(inside(hat.id, find.text('Wear')));
      await settle(tester);
      expect(
        store.value.active.worn[hat.slot],
        WornItem(hat.id, hat.variants.first.id),
      );
      expect(inside(hat.id, find.text('Take off')), findsOneWidget);

      await tester.tap(
        inside(
          hat.id,
          find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).color ==
                    Color(hat.variants.last.swatch),
          ),
        ).first,
      );
      await settle(tester);
      expect(store.value.active.worn[hat.slot]!.variant, hat.variants.last.id);

      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.tap(find.byTooltip('New outfit'));
      await settle(tester);
      expect(find.text('Outfit 2'), findsOneWidget);
      expect(store.value.active.worn, isEmpty);
      await tester.tap(find.byTooltip('Previous outfit'));
      await settle(tester);
      expect(find.text('Outfit 1'), findsOneWidget);
      expect(store.value.active.worn, isNotEmpty);
      await tester.tap(find.text('Take everything off'));
      await settle(tester);
      expect(store.value.active.worn, isEmpty);
      await close(tester);
    });

    testWidgets('puts gloves on one hand', (tester) async {
      await open(tester);
      await tester.tap(find.text('Gloves').first);
      await settle(tester);
      final gloves = catalogue.cosmetics.firstWhere(
        (c) => c.slot == CosmeticSlot.gloves,
      );
      GloveHand? pictured() => tester
          .widget<CosmeticPicture>(
            inside(gloves.id, find.byType(CosmeticPicture)),
          )
          .hand;
      await tester.tap(inside(gloves.id, find.byTooltip('Left hand')));
      await settle(tester);
      expect(store.value.active.worn, isEmpty);
      expect(pictured(), GloveHand.left);

      await tester.tap(inside(gloves.id, find.text('Wear')));
      await settle(tester);
      expect(store.value.active.worn[gloves.slot]!.hand, GloveHand.left);
      await tester.tap(inside(gloves.id, find.byTooltip('Right hand')));
      await settle(tester);
      expect(store.value.active.worn[gloves.slot]!.hand, GloveHand.right);
      expect(pictured(), GloveHand.right);
      await tester.tap(inside(gloves.id, find.byTooltip('Both hands')));
      await settle(tester);
      expect(store.value.active.worn[gloves.slot]!.hand, isNull);
      await close(tester);
    });

    testWidgets('moves simple face items up and down only when purchased', (
      tester,
    ) async {
      account.owned
        ..clear()
        ..addAll(['kitsune_mask', 'raven_mask', 'half_void']);
      account.balance = 1000;
      await open(tester);
      await tester.tap(find.text('Face').first);
      await settle(tester);

      final glasses = catalogue.cosmetic('round_glasses')!;
      // Unowned simple face items and owned full/half-face items cannot move.
      for (final id in [
        'round_glasses',
        'pixel_shades',
        'kitsune_mask',
        'raven_mask',
        'half_void',
      ]) {
        expect(
          inside(id, find.byTooltip('Move up')),
          findsNothing,
          reason: id,
        );
        expect(
          inside(id, find.byTooltip('Move down')),
          findsNothing,
          reason: id,
        );
      }

      // Buy round_glasses; now its height adjuster appears.
      final price = kLuminaPrices['round_glasses']!;
      await tester.tap(inside('round_glasses', find.text('$price')));
      await settle(tester);
      await tester.tap(find.text('Buy for $price'));
      await settle(tester);
      await settle(tester);

      expect(inside('round_glasses', find.byTooltip('Move up')), findsOneWidget);
      expect(inside('pixel_shades', find.byTooltip('Move up')), findsNothing);
      for (final id in ['kitsune_mask', 'raven_mask', 'half_void']) {
        expect(inside(id, find.byTooltip('Move up')), findsNothing, reason: id);
      }

      double picturedOffset() => tester
          .widget<CosmeticPicture>(
            inside('round_glasses', find.byType(CosmeticPicture)),
          )
          .offset;

      await tester.tap(inside('round_glasses', find.byTooltip('Move up')));
      await tester.pump();
      await tester.tap(inside('round_glasses', find.byTooltip('Move up')));
      await settle(tester);
      expect(store.value.active.worn[CosmeticSlot.face]!.offset, 1.0);
      expect(picturedOffset(), 1.0);
      expect(inside('round_glasses', find.text('+1')), findsOneWidget);

      // Recolouring keeps the chosen height.
      await tester.tap(
        inside(
          'round_glasses',
          find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).color ==
                    Color(glasses.variants.last.swatch),
          ),
        ).first,
      );
      await settle(tester);
      expect(store.value.active.worn[CosmeticSlot.face]!.offset, 1.0);

      // Taking off and putting back on preserves the offset.
      await tester.tap(inside('round_glasses', find.text('Take off')));
      await settle(tester);
      expect(picturedOffset(), 1.0);
      await tester.tap(inside('round_glasses', find.text('Wear')));
      await settle(tester);
      expect(store.value.active.worn[CosmeticSlot.face]!.offset, 1.0);

      // Clamps at the lowest offset and resets to 0 on tapping the readout.
      for (var i = 0; i < 8; i++) {
        await tester.tap(inside('round_glasses', find.byTooltip('Move down')));
        await tester.pump();
      }
      await settle(tester);
      expect(
        store.value.active.worn[CosmeticSlot.face]!.offset,
        glasses.shift!.$1,
      );
      await tester.tap(
        inside('round_glasses', find.byTooltip('Reset position')),
      );
      await settle(tester);
      expect(store.value.active.worn[CosmeticSlot.face]!.offset, 0);
      expect(picturedOffset(), 0);
      await close(tester);
    });

    testWidgets('sells what is not owned, after trying it on', (tester) async {
      account.owned.clear();
      await open(tester);
      final hat = catalogue.cosmetics.first;
      final price = kLuminaPrices[hat.id]!;
      expect(find.text('Wear'), findsNothing);
      expect(inside(hat.id, find.text('$price')), findsOneWidget);

      await tester.tap(inside(hat.id, find.byType(CosmeticPicture)));
      await settle(tester);
      expect(find.text('Trying on: ${hat.names['en']}'), findsOneWidget);
      expect(store.value.active.worn, isEmpty);

      await tester.tap(inside(hat.id, find.text('$price')));
      await settle(tester);
      await tester.tap(find.text('Buy for $price'));
      await settle(tester);
      await settle(tester);
      expect(account.balance, 1000 - price);
      expect(store.value.active.worn[hat.slot]!.id, hat.id);
      expect(inside(hat.id, find.text('Take off')), findsOneWidget);
      expect(find.textContaining('Trying on'), findsNothing);
      await close(tester);
    });

    testWidgets('puts a bought emote on the wheel', (tester) async {
      account.owned.clear();
      await open(tester, tab: WardrobeTab.emotes);
      final price = kLuminaPrices['clap']!;
      await tester.tap(inside('clap', find.text('$price')));
      await settle(tester);
      await tester.tap(find.text('Buy for $price'));
      await settle(tester);
      await settle(tester);
      expect(account.owned, {'clap'});
      expect(store.value.wheel.first, 'clap');
      await close(tester);
    });

    testWidgets('takes off what turns out not to be owned', (tester) async {
      account.owned.clear();
      final hat = cosmetics.first;
      await tester.runAsync(() async {
        await store.load();
        store.wear(hat, '');
        await store.saved;
      });
      await open(tester);
      expect(store.value.active.worn, isEmpty);
      await close(tester);
    });

    test('uses a Steve-styled mannequin by default', () {
      final skin = mannequinSkin();
      // Brown hair on top of head, white + indigo eyes on face, cyan shirt,
      // indigo jeans and grey shoes.
      expect(skin.at(10, 2) & 0xFF000000, 0xFF000000);
      expect((skin.at(10, 2) >> 16) & 0xFF, lessThan(0x50));
      expect(skin.at(9, 12), 0xFFF2F2F2);
      expect(skin.at(10, 12), 0xFF493B9E);
      expect(skin.at(21, 24), anyOf(0xFF00A8A8, 0xFF009B9B));
      expect(skin.at(5, 24), anyOf(0xFF3E3C9E, 0xFF35338E));
      expect(skin.at(5, 31), anyOf(0xFF6B6B6B, 0xFF555555));
    });

    testWidgets('finds by name, place and rarity', (tester) async {
      await open(tester);
      await tester.tap(find.text('Capes').first);
      await settle(tester);
      expect(find.text('Hats'), findsOneWidget);
      expect(find.byKey(const ValueKey('royal_cape')), findsOneWidget);
      expect(find.byKey(const ValueKey('top_hat')), findsNothing);
      await tester.tap(find.text('All'));
      await settle(tester);
      await tester.tap(find.text('Legendary').first);
      await settle(tester);
      expect(find.byKey(const ValueKey('halo')), findsOneWidget);
      expect(find.byKey(const ValueKey('top_hat')), findsNothing);
      await tester.tap(find.text('All'));
      await tester.enterText(find.byType(TextField), 'crow');
      await settle(tester);
      expect(find.byKey(const ValueKey('crown')), findsOneWidget);
      expect(find.byKey(const ValueKey('top_hat')), findsNothing);
      await tester.enterText(find.byType(TextField), 'zzz');
      await settle(tester);
      expect(find.text('Nothing found'), findsOneWidget);
      await close(tester);
    });

    testWidgets('shows everything on the skin of the player', (tester) async {
      final skin = mannequinSkin()..put(9, 9, 0xFF12AB34);
      late SkinLibrary library;
      late SavedSkin saved;
      await tester.runAsync(() async {
        library = await SkinLibrary.open();
        saved = (await library.add(skin.toPng(), name: 'Me', slim: true))!;
      });
      Iterable<AvatarView> views() =>
          tester.widgetList<AvatarView>(find.byType(AvatarView));
      for (final tab in [WardrobeTab.cosmetics, WardrobeTab.emotes]) {
        await open(tester, tab: tab);
        for (var i = 0; i < 10 && !views().every((v) => v.model.slim); i++) {
          await settle(tester);
        }
        expect(views().length, greaterThan(1));
        expect(views().every((v) => v.model.slim), isTrue, reason: '$tab');
        if (tab != WardrobeTab.cosmetics) continue;
        for (final picture in tester.widgetList<CosmeticPicture>(
          find.byType(CosmeticPicture),
        )) {
          expect(picture.mannequin!.skin.pixels, skin.pixels);
        }
      }
      await tester.runAsync(() => library.remove(saved));
      await close(tester);
    });

    testWidgets('zooms the stand in and out', (tester) async {
      await open(tester);
      final stand = find.byWidgetPredicate(
        (w) => w is AvatarView && w.turnable,
      );
      final zoom = tester.widget<AvatarView>(stand).zoom!;
      VoidCallback? button(String tooltip) => tester
          .widget<McRoundIconButton>(
            find.byWidgetPredicate(
              (w) => w is McRoundIconButton && w.tooltip == tooltip,
            ),
          )
          .onTap;
      expect(button('Zoom out'), isNull);
      await tester.tap(find.byTooltip('Zoom in'));
      await settle(tester);
      expect(zoom.value, greaterThan(1));
      await tester.tap(find.byTooltip('Zoom out'));
      await settle(tester);
      expect(zoom.value, 1);

      final feet =
          tester.getCenter(stand) + Offset(0, tester.getSize(stand).height / 4);
      Future<void> wheel(double by) async {
        for (var i = 0; i < 20; i++) {
          await tester.sendEventToBinding(
            PointerScrollEvent(position: feet, scrollDelta: Offset(0, by)),
          );
        }
        await settle(tester);
      }

      await wheel(-100);
      expect(zoom.value, AvatarZoom.closest);
      expect(button('Zoom in'), isNull);
      await wheel(100);
      expect(zoom.value, 1);
      expect(button('Zoom out'), isNull);

      final middle = tester.getCenter(stand);
      final one = await tester.startGesture(middle - const Offset(20, 0));
      final other = await tester.startGesture(
        middle + const Offset(20, 0),
        pointer: 91,
      );
      for (var i = 0; i < 4; i++) {
        await one.moveBy(const Offset(-15, 0));
        await other.moveBy(const Offset(15, 0));
      }
      await one.up();
      await other.up();
      await settle(tester);
      expect(zoom.value, greaterThan(1.5));
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('plays an emote on the stand and fills the wheel', (
      tester,
    ) async {
      await open(tester, tab: WardrobeTab.emotes);
      _fill(store);
      await settle(tester);
      EmotePlay? onStand() => tester
          .widgetList<AvatarView>(find.byType(AvatarView))
          .singleWhere((v) => v.turnable)
          .play;
      expect(onStand(), isNull);
      await tester.tap(inside('clap', find.byIcon(Icons.play_arrow_rounded)));
      await settle(tester);
      expect(onStand()!.emote.id, 'clap');
      await tester.tap(inside('clap', find.byIcon(Icons.stop_rounded)));
      await settle(tester);
      expect(onStand(), isNull);

      await tester.tap(inside('salute', find.text('Add to wheel')));
      await settle(tester);
      expect(find.textContaining('The wheel is full'), findsOneWidget);
      await tester.tap(inside('wave', find.text('Remove from wheel')));
      await settle(tester);
      expect(store.value.wheel.first, isNull);
      await tester.tap(inside('salute', find.text('Add to wheel')));
      await settle(tester);
      expect(store.value.wheel.first, 'salute');

      final from = tester.getCenter(find.text('1'));
      final to = tester.getCenter(find.text('3'));
      final drag = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(30, 0));
      await tester.pump();
      await drag.moveTo(to);
      await tester.pump();
      await drag.up();
      await settle(tester);
      expect(store.value.wheel.take(3), ['cheer', 'clap', 'salute']);
      await close(tester);
    });

    for (final locale in L.supportedLocales) {
      testWidgets('fits any window in ${locale.languageCode}', (tester) async {
        for (final size in const [
          Size(360, 640),
          Size(700, 900),
          Size(900, 600),
          Size(1600, 1000),
        ]) {
          for (final tab in WardrobeTab.values) {
            await open(tester, tab: tab, size: size, locale: locale);
            expect(tester.takeException(), isNull, reason: '$size $tab');
          }
        }
        await close(tester);
      });
    }
  });
}
