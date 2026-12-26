import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'util.dart';

/// Where a cosmetic can be worn, as in `CosmeticSlot` in the app.
const kCosmeticSlots = <String>{
  'hat',
  'face',
  'neck',
  'top',
  'belt',
  'bottom',
  'boots',
  'gloves',
  'cape',
  'back',
  'wings',
  'tail',
  'shoulder',
  'pet',
  'aura',
};

final _cosmeticId = RegExp(r'^[a-z0-9_]{1,48}$');
final _minecraftName = RegExp(r'^[A-Za-z0-9_]{1,16}$');
final _minecraftId = RegExp(r'^[0-9a-f]{32}$');

bool isMinecraftName(Object? value) =>
    value is String && _minecraftName.hasMatch(value);

/// A Minecraft account's id without dashes and in small letters, or null.
String? cleanMinecraftId(Object? value) {
  if (value is! String) return null;
  final id = value.replaceAll('-', '').toLowerCase();
  return _minecraftId.hasMatch(id) ? id : null;
}

/// The most a simple face item can move up or down, in head pixels.
const kMaxFaceOffset = 3.0;

double? _cleanOffset(Object? raw) {
  if (raw is! num || !raw.isFinite || raw.abs() > kMaxFaceOffset) return null;
  final rounded = (raw * 100).roundToDouble() / 100;
  return rounded == 0 ? null : rounded;
}

/// The places in [raw] that hold something this server could pass on. Null
/// when it is not an outfit at all.
Map<String, Map<String, Object>>? cleanWornCosmetics(Object? raw) {
  if (raw is! Map) return null;
  return {
    for (final slot in kCosmeticSlots)
      if (raw[slot] case {
        'id': final String id,
        'variant': final String variant,
      } when _cosmeticId.hasMatch(id) &&
          (variant.isEmpty || _cosmeticId.hasMatch(variant)))
        slot: {
          'id': id,
          'variant': variant,
          if (slot == 'gloves')
            if (raw[slot] case {'hand': final String hand}
                when hand == 'left' || hand == 'right')
              'hand': hand,
          if (slot == 'face')
            if (_cleanOffset(raw[slot]['offset']) case final double offset)
              'offset': offset,
        },
  };
}

/// Whether Mojang saw the player called [name] join the "server" named
/// [challenge]: their account's id, or null when it did not. The check every
/// online-mode server does, so luma never sees a Minecraft token.
typedef MojangJoinCheck = Future<String?> Function(
    String name, String challenge);

/// Mojang could not be asked, which says nothing about the player.
class MojangUnreachable implements Exception {
  const MojangUnreachable();
}

Future<String?> askMojang(String name, String challenge) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    final request = await client.getUrl(Uri.https(
        'sessionserver.mojang.com',
        '/session/minecraft/hasJoined',
        {'username': name, 'serverId': challenge}));
    final response = await request.close().timeout(const Duration(seconds: 8));
    if (response.statusCode == 204 || response.statusCode == 403) return null;
    if (response.statusCode != 200) throw const MojangUnreachable();
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 8));
    final json = jsonDecode(body);
    return json is Map ? cleanMinecraftId(json['id']) : null;
  } on MojangUnreachable {
    rethrow;
  } catch (_) {
    throw const MojangUnreachable();
  } finally {
    client.close(force: true);
  }
}

class _SharedOutfit {
  const _SharedOutfit(this.userId, this.worn, this.revision);

  final String userId;
  final Map<String, Map<String, Object>> worn;

  /// When it was put on, in microseconds, and never twice the same.
  final int revision;
}

/// What the players of the Luma Client wear, so they can see each other's
/// cosmetics, in `minecraft_cosmetics.json`.
///
/// The game never gets the account's own token: any mod could read it there.
/// It gets a pass that is good for nothing but this. To dress a Minecraft
/// account it also has to prove that the player is signed in to it, with a
/// [challenge] that Mojang confirms.
class MinecraftCosmetics {
  MinecraftCosmetics(
    String dataDir, {
    required List<int> secret,
    this.joined = askMojang,
    DateTime Function()? now,
  })  : _file = File('$dataDir/minecraft_cosmetics.json'),
        _key = Hmac(sha256, secret)
            .convert(utf8.encode('minecraft-cosmetics-v1'))
            .bytes,
        _now = now ?? DateTime.now {
    _load();
  }

  /// Someone can start the game from Mojang's own launcher, without luma
  /// handing out a new pass, so it lasts a while.
  static const passLife = Duration(days: 30);
  static const wearerLife = Duration(days: 1);
  static const _challengeLife = Duration(minutes: 2);
  static const _mostChallenges = 5000;

  /// An outfit nobody has worn for this long is forgotten. The game sends it
  /// again whenever it starts.
  static const keptFor = Duration(days: 60);

  /// Minecraft accounts one luma account can dress.
  static const mostPerAccount = 10;

  final MojangJoinCheck joined;
  final File _file;
  final List<int> _key;
  final DateTime Function() _now;
  final Map<String, _SharedOutfit> _outfits = {};
  final Map<String, ({String userId, int until})> _challenges = {};
  final AsyncLock _lock = AsyncLock();
  int _lastRevision = 0;

  void _load() {
    if (!_file.existsSync()) return;
    try {
      final json = jsonDecode(_file.readAsStringSync()) as Map;
      for (final MapEntry(:key, :value) in json.entries) {
        final worn = cleanWornCosmetics((value as Map)['worn']);
        if (worn == null) continue;
        final outfit = _SharedOutfit(
            value['user'] as String, worn, value['revision'] as int);
        _outfits[key as String] = outfit;
        if (outfit.revision > _lastRevision) _lastRevision = outfit.revision;
      }
    } catch (e) {
      // Every game sends its outfit again, so nothing is lost for long.
      stderr.writeln('[luma] could not read ${_file.path}: $e');
      _outfits.clear();
    }
  }

  Future<void> _save() {
    final oldest = _now().subtract(keptFor).microsecondsSinceEpoch;
    _outfits.removeWhere((_, outfit) => outfit.revision < oldest);
    return atomicWriteString(
        _file.path,
        jsonEncode({
          for (final MapEntry(key: id, value: outfit) in _outfits.entries)
            id: {
              'user': outfit.userId,
              'worn': outfit.worn,
              'revision': outfit.revision,
            },
        }));
  }

  String _sign(String kind, String content) => base64Url
      .encode(Hmac(sha256, _key).convert(utf8.encode('$kind|$content')).bytes)
      .replaceAll('=', '');

  ({String token, int expiresAtMs}) _issue(
      String kind, String subject, Duration life) {
    final expires = _now().add(life).millisecondsSinceEpoch;
    final content =
        base64Url.encode(utf8.encode('$expires|$subject')).replaceAll('=', '');
    return (token: '$content.${_sign(kind, content)}', expiresAtMs: expires);
  }

  /// What [token] was issued for, or null when it is not ours or too old.
  String? _read(String kind, Object? token) {
    if (token is! String || token.length > 1024) return null;
    final parts = token.split('.');
    if (parts.length != 2) return null;
    if (!constantTimeEquals(
        utf8.encode(parts[1]), utf8.encode(_sign(kind, parts[0])))) {
      return null;
    }
    final content =
        utf8.decode(base64Url.decode(base64Url.normalize(parts[0])));
    final split = content.indexOf('|');
    final expires = int.parse(content.substring(0, split));
    if (expires <= _now().millisecondsSinceEpoch) return null;
    return content.substring(split + 1);
  }

  /// Lets a game look at outfits, for the luma account [userId].
  ({String token, int expiresAtMs}) issuePass(String userId) =>
      _issue('pass', userId, passLife);

  /// The account a pass belongs to.
  String? passOwner(String? pass) => _read('pass', pass);

  /// Something to join at Mojang, once. It is made here and not by the game:
  /// a Minecraft server could otherwise pass on what its own players joined
  /// with and dress them.
  String challenge(String userId) {
    final now = _now().millisecondsSinceEpoch;
    _challenges.removeWhere((_, c) => c.until <= now);
    if (_challenges.length >= _mostChallenges) {
      _challenges.remove(_challenges.keys.first);
    }
    final challenge =
        [for (final b in randomBytes(20)) b.toRadixString(16).padLeft(2, '0')]
            .join();
    _challenges[challenge] =
        (userId: userId, until: now + _challengeLife.inMilliseconds);
    return challenge;
  }

  /// Lets a game change what the Minecraft account called [name] wears, once
  /// Mojang confirms that it joined [challenge]. Null when it does not.
  Future<({String token, int expiresAtMs, String minecraftId})?> prove(
      String userId, String name, String challenge) async {
    final open = _challenges.remove(challenge);
    if (open == null ||
        open.userId != userId ||
        open.until <= _now().millisecondsSinceEpoch) {
      return null;
    }
    final id = await joined(name, challenge);
    if (id == null) return null;
    final (:token, :expiresAtMs) = _issue('wearer', '$id|$userId', wearerLife);
    return (token: token, expiresAtMs: expiresAtMs, minecraftId: id);
  }

  /// The Minecraft account [wearer] may dress for [userId].
  String? wearerOf(String userId, Object? wearer) {
    final subject = _read('wearer', wearer);
    if (subject == null || !subject.endsWith('|$userId')) return null;
    return subject.substring(0, subject.length - userId.length - 1);
  }

  Future<void> wear(String userId, String minecraftId,
          Map<String, Map<String, Object>> worn) =>
      _lock.synchronized(() async {
        if (worn.isEmpty) {
          if (_outfits.remove(minecraftId) == null) return;
        } else {
          final now = _now().microsecondsSinceEpoch;
          _lastRevision = now > _lastRevision ? now : _lastRevision + 1;
          _outfits[minecraftId] = _SharedOutfit(userId, worn, _lastRevision);
          final own = [
            for (final MapEntry(:key, :value) in _outfits.entries)
              if (value.userId == userId) (key, value.revision),
          ]..sort((a, b) => b.$2.compareTo(a.$2));
          for (final (id, _) in own.skip(mostPerAccount)) {
            _outfits.remove(id);
          }
        }
        await _save();
      });

  /// The outfits in [known] that changed: Minecraft ids to the revision the
  /// game has, 0 for none. Ids are given back the way they came.
  Map<String, Map<String, Object>> changedSince(Map<String, int> known) {
    final changed = <String, Map<String, Object>>{};
    for (final MapEntry(key: id, value: revision) in known.entries) {
      final outfit = _outfits[cleanMinecraftId(id)];
      if ((outfit?.revision ?? 0) == revision) continue;
      changed[id] = {
        'revision': outfit?.revision ?? 0,
        'worn': outfit?.worn ?? const <String, Object>{},
      };
    }
    return changed;
  }

  Future<void> deleteUser(String userId) => _lock.synchronized(() async {
        final before = _outfits.length;
        _outfits.removeWhere((_, outfit) => outfit.userId == userId);
        if (_outfits.length != before) await _save();
      });
}
