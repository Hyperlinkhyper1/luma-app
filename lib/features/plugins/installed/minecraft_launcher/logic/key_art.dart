import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'library_view.dart';
import 'mc_paths.dart';

/// The artwork Mojang published for one Minecraft update.
@immutable
class KeyArt {
  const KeyArt({
    required this.id,
    required this.since,
    required this.archive,
    this.updateName,
  });

  /// File name of the picture on this device, without extension.
  final String id;

  /// The first game version this update came with.
  final String since;

  /// The wallpaper archive's name on minecraft.net.
  final String archive;

  /// What Mojang calls the update; a product name, so never translated.
  final String? updateName;

  Uri get url => Uri.https(
    'www.minecraft.net',
    '/content/dam/minecraftnet/games/minecraft/software/$archive.zip',
  );
}

/// Art for versions from before updates had their own.
const kClassicKeyArt = KeyArt(
  id: 'java_edition',
  since: '0',
  archive: 'wallpapers_minecraft_java_edition',
);

/// Newest first. These are the wallpaper downloads on
/// minecraft.net/collectibles: Mojang's art is fetched from there by the
/// device that shows it and is never part of luma.
const kKeyArt = <KeyArt>[
  KeyArt(
    id: 'deep_freeze',
    since: '26.4',
    archive: 'wallpapers_deep_freeze_drop',
    updateName: 'Deep Freeze',
  ),
  KeyArt(
    id: 'wilderness_bound',
    since: '26.3',
    archive: 'wallpapers_wilderness_bound_drop',
    updateName: 'Wilderness Bound',
  ),
  KeyArt(
    id: 'chaos_cubed',
    since: '26.2',
    archive: 'wallpapers_chaos_cubed_drop',
    updateName: 'Chaos Cubed',
  ),
  KeyArt(
    id: 'tiny_takeover',
    since: '26.1',
    archive: 'wallpapers_tiny_takeover_drop',
    updateName: 'Tiny Takeover',
  ),
  KeyArt(
    id: 'mounts_of_mayhem',
    since: '1.21.11',
    archive: 'wallpapers_mounts_of_mayhem_drop',
    updateName: 'Mounts of Mayhem',
  ),
  KeyArt(
    id: 'copper_age',
    since: '1.21.9',
    archive: 'wallpapers_the_copper_age_drop-1',
    updateName: 'The Copper Age',
  ),
  KeyArt(
    id: 'chase_the_skies',
    since: '1.21.6',
    archive: 'wallpapers_chase_the_skies_update',
    updateName: 'Chase the Skies',
  ),
  KeyArt(
    id: 'spring_to_life',
    since: '1.21.5',
    archive: 'wallpapers_spring_to_life_update',
    updateName: 'Spring to Life',
  ),
  KeyArt(
    id: 'garden_awakens',
    since: '1.21.4',
    archive: 'wallpapers_the_garden_awakens_update',
    updateName: 'The Garden Awakens',
  ),
  KeyArt(
    id: 'bundles_of_bravery',
    since: '1.21.2',
    archive: 'wallpapers_bundles_of_bravery',
    updateName: 'Bundles of Bravery',
  ),
  KeyArt(
    id: 'tricky_trials',
    since: '1.21',
    archive: 'wallpapers_tricky_trials_update2',
    updateName: 'Tricky Trials',
  ),
  KeyArt(
    id: 'trails_and_tales',
    since: '1.20',
    archive: 'Minecraft_Trails_and_Tales_.Net',
    updateName: 'Trails & Tales',
  ),
  KeyArt(
    id: 'wild_update',
    since: '1.19',
    archive: 'wallpaper_minecraft_wild_update',
    updateName: 'The Wild Update',
  ),
  KeyArt(
    id: 'caves_and_cliffs_2',
    since: '1.18',
    archive: 'wallpapers_minecraft_caves_cliffs(part2)',
    updateName: 'Caves & Cliffs: Part II',
  ),
  KeyArt(
    id: 'caves_and_cliffs_1',
    since: '1.17',
    archive: 'wallpapers_minecraft_caves_cliffs(part1)',
    updateName: 'Caves & Cliffs: Part I',
  ),
  KeyArt(
    id: 'nether_update',
    since: '1.16',
    archive: 'wallpapers_minecraft_nether_update',
    updateName: 'Nether Update',
  ),
  KeyArt(
    id: 'buzzy_bees',
    since: '1.15',
    archive: 'wallpapers_minecraft_buzzybees',
    updateName: 'Buzzy Bees',
  ),
  KeyArt(
    id: 'village_and_pillage',
    since: '1.14',
    archive: 'wallpapers_minecraft_village_pillage',
    updateName: 'Village & Pillage',
  ),
  KeyArt(
    id: 'update_aquatic',
    since: '1.13',
    archive: 'wallpapers_minecraft_update_aquatic',
    updateName: 'Update Aquatic',
  ),
  KeyArt(
    id: 'world_of_color',
    since: '1.12',
    archive: 'wallpapers_minecraft_world_color',
    updateName: 'World of Color',
  ),
  kClassicKeyArt,
];

/// Stands for "whatever Mojang's own launcher shows today": the art of an
/// update that came out after this list was written.
const kCurrentKeyArt = KeyArt(id: 'current', since: '', archive: '');

final _weeklySnapshot = RegExp(r'^\d\dw\d\d');

/// The art that belongs to [versionId]. Weekly snapshots (`24w14a`) don't
/// say which update they led to, so they get the classic picture.
KeyArt keyArtFor(String versionId) {
  if (_weeklySnapshot.hasMatch(versionId)) return kClassicKeyArt;
  final newest = kKeyArt.first;
  if (_updateOf(versionId) case final update?
      when compareGameVersionsNewestFirst(update, newest.since) < 0) {
    return kCurrentKeyArt;
  }
  for (final art in kKeyArt) {
    if (compareGameVersionsNewestFirst(versionId, art.since) <= 0) return art;
  }
  return kClassicKeyArt;
}

/// `26.5.1-rc-2` → `26.5`: the numbering an update keeps through its fixes.
String? _updateOf(String versionId) =>
    RegExp(r'^\d+\.\d+').firstMatch(versionId)?.group(0);

final _pictureName = RegExp(r'(\d{3,4})x(\d{3,4})\.(?:png|jpe?g)$');

/// Picks the picture that suits a wide window best from an archive's entry
/// names: 2560x1440 when it is there, else the widest landscape one.
String? pickWallpaper(Iterable<String> names) {
  String? best;
  var bestScore = 0;
  for (final name in names) {
    if (name.startsWith('__MACOSX')) continue;
    final match = _pictureName.firstMatch(name.toLowerCase());
    if (match == null) continue;
    final width = int.parse(match.group(1)!);
    final height = int.parse(match.group(2)!);
    if (width < height * 1.3) continue;
    final score = width == 2560 && height == 1440 ? 1 << 20 : width;
    if (score > bestScore) {
      best = name;
      bestScore = score;
    }
  }
  return best;
}

const _maxPictureBytes = 40 * 1024 * 1024;

/// Reads the wallpaper out of [zipPath]. The Wild Update's download is an
/// archive of archives, so one level of nesting is followed.
Uint8List? readWallpaper(String zipPath) {
  final input = InputFileStream(zipPath);
  try {
    final archive = ZipDecoder().decodeStream(input);
    final direct = _pictureIn(archive);
    if (direct != null) return direct;
    final nested = archive.files
        .where((f) => f.isFile && f.name.toLowerCase().endsWith('.zip'))
        .where((f) => f.size <= _maxPictureBytes)
        .firstOrNull;
    final bytes = nested?.readBytes();
    return bytes == null ? null : _pictureIn(ZipDecoder().decodeBytes(bytes));
  } finally {
    input.closeSync();
  }
}

Uint8List? _pictureIn(Archive archive) {
  final name = pickWallpaper([
    for (final file in archive.files)
      if (file.isFile && file.size <= _maxPictureBytes) file.name,
  ]);
  return name == null ? null : archive.findFile(name)?.readBytes();
}

/// Downloads Mojang's update art once and keeps it in `minecraft/key_art/`.
/// One at a time, in the order asked; what cannot be had is simply missing
/// and tried again a few minutes later.
class KeyArtStore extends ChangeNotifier {
  KeyArtStore({http.Client Function()? client})
    : _newClient = client ?? http.Client.new;

  static KeyArtStore instance = KeyArtStore();

  static const _retryAfter = Duration(minutes: 3);
  static const _maxDownloadBytes = 90 * 1024 * 1024;
  static const _contentHost = 'launchercontent.mojang.com';

  final http.Client Function() _newClient;
  final Map<String, File> _files = {};
  final Map<String, DateTime> _failed = {};
  final Set<String> _wanted = {};
  Future<void> _queue = Future.value();

  /// The picture of [art] if it is on this device, else null.
  File? fileFor(KeyArt art) =>
      _files[art.id] ??
      (art.id == kCurrentKeyArt.id ? _files[kKeyArt.first.id] : null);

  /// Finds [art] on disk, or downloads it. Listeners hear when it arrives.
  Future<void> request(KeyArt art) {
    if (_files.containsKey(art.id) || !_wanted.add(art.id)) {
      return Future.value();
    }
    final failedAt = _failed[art.id];
    if (failedAt != null && DateTime.now().difference(failedAt) < _retryAfter) {
      _wanted.remove(art.id);
      return Future.value();
    }
    return _queue = _queue.then((_) async {
      try {
        final file = art.id == kCurrentKeyArt.id
            ? await _current()
            : await _fromArchive(art);
        _files[art.id] = file;
        _failed.remove(art.id);
        notifyListeners();
      } catch (_) {
        _failed[art.id] = DateTime.now();
        if (art.id == kCurrentKeyArt.id) unawaited(request(kKeyArt.first));
      } finally {
        _wanted.remove(art.id);
      }
    });
  }

  Future<File> _fromArchive(KeyArt art) async {
    final folder = await McPaths.keyArt();
    final target = File('${folder.path}${Platform.pathSeparator}${art.id}.png');
    if (await target.exists()) return target;
    final zip = File('${target.path}.zip.part');
    try {
      await _download(art.url, zip);
      final path = zip.path;
      final picture = await Isolate.run(() => readWallpaper(path));
      if (picture == null) {
        throw const FormatException('No wide picture in the archive');
      }
      return await _write(target, picture);
    } finally {
      if (await zip.exists()) await zip.delete();
    }
  }

  /// The picture behind the Java Edition page of Mojang's own launcher.
  Future<File> _current() async {
    final folder = await McPaths.keyArt();
    final feed = File('${folder.path}${Platform.pathSeparator}games.json.part');
    final Uri url;
    try {
      await _download(Uri.https(_contentHost, '/v2/games.json'), feed);
      url = currentHeroUrl(await feed.readAsString());
    } finally {
      if (await feed.exists()) await feed.delete();
    }
    final name = url.pathSegments.last.replaceAll(RegExp(r'[^\w.-]'), '_');
    final target = File('${folder.path}${Platform.pathSeparator}current_$name');
    if (await target.exists()) return target;
    final part = File('${target.path}.part');
    try {
      await _download(url, part);
      return await part.rename(target.path);
    } finally {
      if (await part.exists()) await part.delete();
    }
  }

  @visibleForTesting
  static Uri currentHeroUrl(String feed) {
    final json = jsonDecode(feed) as Map<String, dynamic>;
    for (final entry in json['entries'] as List<dynamic>) {
      if (entry case {
        'productId': 'java',
        'heroImage': {'url': final String path},
      }) {
        final url = Uri.https(_contentHost, '/').resolve(path);
        if (url.scheme == 'https' &&
            url.host == _contentHost &&
            RegExp(r'\.(?:png|jpe?g)$').hasMatch(url.path.toLowerCase())) {
          return url;
        }
      }
    }
    throw const FormatException('No Java hero image in the feed');
  }

  static Future<File> _write(File target, Uint8List bytes) async {
    final part = File('${target.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    return part.rename(target.path);
  }

  Future<void> _download(Uri url, File target) async {
    final client = _newClient();
    try {
      final response = await client
          .send(http.Request('GET', url))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}', uri: url);
      }
      final sink = target.openWrite();
      try {
        var received = 0;
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 30),
        )) {
          received += chunk.length;
          if (received > _maxDownloadBytes) {
            throw HttpException('Too large', uri: url);
          }
          sink.add(chunk);
        }
      } finally {
        await sink.close();
      }
    } finally {
      client.close();
    }
  }
}
