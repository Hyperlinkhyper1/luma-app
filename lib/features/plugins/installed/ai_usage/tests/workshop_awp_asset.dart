import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

const workshopAwpSlot =
    '<script type="application/octet-stream" id="workshop-awp-gzip"></script>';

/// Valve's Workshop OBJ for one Weapon Skin test's gun.
typedef WorkshopGun = ({String member, int size, String sha256});

/// Weapon Skin test kind → the gun its results are shown on. Mirrors
/// `kWeaponSkinGuns` in the server's `weapon_skin_scene.dart`.
const workshopGuns = <String, WorkshopGun>{
  'weapon_skin': (
    member: 'weapon_snip_awp.obj',
    size: 5038096,
    sha256: '6a7f6fd0d4e532935b02a9b6537acd0aa9d5b46a24cef770576e047ef2baa814',
  ),
  'deagle_skin': (
    member: 'weapon_pist_deagle.obj',
    size: 3180548,
    sha256: '56d3038484655236fa8b2dc095a165e2fc7f52d0f5c05ebd935d0eed58b4471a',
  ),
  'm4a1s_skin': (
    member: 'weapon_rif_m4a1_silencer.obj',
    size: 5633623,
    sha256: 'a8a00b05baf810d813b18aa3f39f529c799b32463915124646f569d669998fa2',
  ),
  'xm1014_skin': (
    member: 'weapon_shot_xm1014.obj',
    size: 3727902,
    sha256: '01652b4c37b0d80868d74911fbea65adbd096abbcd3197383489c48d85f2c457',
  ),
};

const _workshopUrl =
    'https://media.steampowered.com/apps/csgo/images/workshop/workshop/'
    'cs2_weapon_model_geometry.zip';
const _archiveLimit = 32 * 1024 * 1024;
const _timeout = Duration(seconds: 20);

final _pending = <String, Future<Uint8List>>{};

String embedWorkshopAwp(String html, List<int> gzipBytes) => html.replaceFirst(
  workshopAwpSlot,
  workshopAwpSlot.replaceFirst(
    '</script>',
    '${base64Encode(gzipBytes)}</script>',
  ),
);

/// The AWP's mesh, for the original Weapon Skin test.
Future<Uint8List> loadWorkshopAwp() => loadWorkshopMesh('weapon_skin');

/// Fetches Valve's public Workshop package directly on this device. Only the
/// verified gun meshes are kept, so opening another skin can reuse them.
Future<Uint8List> loadWorkshopMesh(String kind) {
  final gun = workshopGuns[kind];
  if (gun == null) {
    return Future.error(ArgumentError('No Workshop gun for $kind.'));
  }
  return _pending[kind] ??= _loadWorkshopMesh(gun).catchError((
    Object error,
    StackTrace stack,
  ) {
    _pending.remove(kind);
    Error.throwWithStackTrace(error, stack);
  });
}

Future<File> _cacheOf(WorkshopGun gun) async {
  final support = await getApplicationSupportDirectory();
  return File('${support.path}/weapon_skin/${gun.sha256}.obj.gz');
}

Future<Uint8List> _loadWorkshopMesh(WorkshopGun gun) async {
  final cache = await _cacheOf(gun);
  if (await cache.exists() && await cache.length() <= gun.size) {
    final bytes = await cache.readAsBytes();
    if (await Isolate.run(() => _isCachedWorkshopMesh(bytes, gun))) {
      return bytes;
    }
  }

  final archive = await _downloadWorkshopArchive();
  final meshes = await Isolate.run(() => extractWorkshopMeshes(archive));
  final compressed = meshes[gun.member];
  if (compressed == null) {
    throw const FormatException('Valve’s Workshop mesh could not be verified.');
  }
  // One download serves every gun: keep the others while it is here.
  for (final other in workshopGuns.values) {
    final bytes = meshes[other.member];
    if (bytes == null) continue;
    final file = await _cacheOf(other);
    if (other != gun && await file.exists()) continue;
    try {
      await file.parent.create(recursive: true);
      final partial = File('${file.path}.part');
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(file.path);
    } on FileSystemException {
      // Keep the verified bytes available for this session if storage is full.
    }
  }
  return compressed;
}

Future<Uint8List> _downloadWorkshopArchive() async {
  final client = HttpClient()..connectionTimeout = _timeout;
  try {
    final request = await client
        .getUrl(Uri.parse(_workshopUrl))
        .timeout(_timeout);
    final response = await request.close().timeout(_timeout);
    if (response.statusCode != HttpStatus.ok ||
        response.contentLength > _archiveLimit) {
      throw const FormatException('Valve’s Workshop archive is unavailable.');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(_timeout)) {
      if (bytes.length + chunk.length > _archiveLimit) {
        throw const FormatException('Valve’s Workshop archive is too large.');
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  } finally {
    client.close(force: true);
  }
}

/// Every verified gun in Valve's archive, gzip-compressed, by member name.
Map<String, Uint8List> extractWorkshopMeshes(Uint8List archive) {
  final found = <String, Uint8List>{};
  for (final file in ZipDecoder().decodeBytes(archive).files) {
    for (final gun in workshopGuns.values) {
      if (file.name != gun.member || !file.isFile || file.size != gun.size) {
        continue;
      }
      final obj = file.content;
      if (_isWorkshopMesh(obj, gun)) {
        found[gun.member] = Uint8List.fromList(gzip.encode(obj));
      }
    }
  }
  return found;
}

Uint8List extractWorkshopAwp(Uint8List archive) =>
    extractWorkshopMeshes(archive)[workshopGuns['weapon_skin']!.member] ??
    (throw const FormatException('Valve’s Workshop AWP could not be verified.'));

bool _isWorkshopMesh(List<int> obj, WorkshopGun gun) =>
    obj.length == gun.size && sha256.convert(obj).toString() == gun.sha256;

bool _isCachedWorkshopMesh(Uint8List compressed, WorkshopGun gun) {
  try {
    return _isWorkshopMesh(gzip.decode(compressed), gun);
  } on FormatException {
    return false;
  }
}
