import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'weapon_skin_scene.dart';

/// Valve's CS2 Workshop mesh for one Weapon Skin gun, the mesh the app shows
/// that test's results on.
///
/// The app fetches it on each device (`workshop_awp_asset.dart`); the banner
/// renderer's network is sealed off, so the server fetches the same verified
/// file here and hands it over inside the page it asks to be rendered. It is
/// cached under the data directory and never served to clients.
class WorkshopMesh {
  WorkshopMesh(this.cacheDir, this.gun,
      {Future<Uint8List> Function()? download})
      : _download = download ?? _downloadArchive;

  static final url = Uri.parse(
      'https://media.steampowered.com/apps/csgo/images/workshop/workshop/'
      'cs2_weapon_model_geometry.zip');
  static const _archiveLimit = 32 * 1024 * 1024;
  static const _timeout = Duration(seconds: 30);

  final String cacheDir;
  final WeaponSkinGun gun;
  final Future<Uint8List> Function() _download;
  Future<List<int>>? _pending;

  File _cacheOf(WeaponSkinGun gun) =>
      File('$cacheDir${Platform.pathSeparator}${gun.sha256Hex}.obj.gz');

  /// The verified OBJ, gzip-compressed the way the viewer's
  /// `workshop-awp-gzip` slot expects it.
  Future<List<int>> gzipped() => _pending ??= _load().catchError(
      (Object error, StackTrace stack) {
        _pending = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<List<int>> _load() async {
    final cache = _cacheOf(gun);
    if (await cache.exists() && await cache.length() <= gun.size) {
      final bytes = await cache.readAsBytes();
      try {
        if (isWorkshopMesh(gzip.decode(bytes), gun)) return bytes;
      } on FormatException {
        // Corrupt cache: fetch it again.
      }
    }
    final archive = await _download();
    final compressed = gzip.encode(extractWorkshopMesh(archive, gun));
    await _store(gun, compressed);
    // One download serves every gun: cache the others while it is here.
    for (final other in kWeaponSkinGuns.values) {
      if (other == gun || await _cacheOf(other).exists()) continue;
      try {
        await _store(other, gzip.encode(extractWorkshopMesh(archive, other)));
      } on FormatException {
        // Only the requested gun has to be there.
      }
    }
    return compressed;
  }

  Future<void> _store(WeaponSkinGun gun, List<int> compressed) async {
    final cache = _cacheOf(gun);
    try {
      await cache.parent.create(recursive: true);
      final partial = File('${cache.path}.part');
      await partial.writeAsBytes(compressed, flush: true);
      await partial.rename(cache.path);
    } on FileSystemException {
      // Still usable for this run when the disk refuses the cache.
    }
  }

  static bool isWorkshopMesh(List<int> obj, WeaponSkinGun gun) =>
      obj.length == gun.size && sha256.convert(obj).toString() == gun.sha256Hex;

  static Future<Uint8List> _downloadArchive() async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client.getUrl(url).timeout(_timeout);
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
}

/// The AWP's [WorkshopMesh], under the name it always had.
class WorkshopAwp extends WorkshopMesh {
  WorkshopAwp(String cacheDir, {Future<Uint8List> Function()? download})
      : super(cacheDir, kWeaponSkinGuns['weapon_skin']!, download: download);

  static final memberName = kWeaponSkinGuns['weapon_skin']!.member;
}

Uint8List extractWorkshopAwp(Uint8List archive) =>
    extractWorkshopMesh(archive, kWeaponSkinGuns['weapon_skin']!);

/// Pulls [gun]'s member out of Valve's zip and verifies it. Reads the central
/// directory directly: the archive is a plain (non-Zip64) zip of stored or
/// deflated members.
Uint8List extractWorkshopMesh(Uint8List archive, WeaponSkinGun gun) {
  final data = ByteData.sublistView(archive);
  int u16(int at) => data.getUint16(at, Endian.little);
  int u32(int at) => data.getUint32(at, Endian.little);
  final unverified = FormatException(
      'Valve’s Workshop ${gun.name} could not be verified.');

  var end = -1;
  for (var at = archive.length - 22; at >= 0 && at >= archive.length - 65557; at--) {
    if (u32(at) == 0x06054b50) {
      end = at;
      break;
    }
  }
  if (end < 0) throw unverified;
  final count = u16(end + 10);
  var at = u32(end + 16);
  for (var i = 0; i < count; i++) {
    if (at + 46 > archive.length || u32(at) != 0x02014b50) throw unverified;
    final method = u16(at + 10);
    final compressedSize = u32(at + 20);
    final uncompressedSize = u32(at + 24);
    final nameLength = u16(at + 28);
    final next = at + 46 + nameLength + u16(at + 30) + u16(at + 32);
    if (next > archive.length) throw unverified;
    final name = String.fromCharCodes(archive, at + 46, at + 46 + nameLength);
    final local = u32(at + 42);
    at = next;
    if (name != gun.member ||
        uncompressedSize != gun.size ||
        local + 30 > archive.length ||
        u32(local) != 0x04034b50) {
      continue;
    }
    final start = local + 30 + u16(local + 26) + u16(local + 28);
    if (start + compressedSize > archive.length) throw unverified;
    final stored = Uint8List.sublistView(archive, start, start + compressedSize);
    final List<int> obj = switch (method) {
      0 => stored,
      8 => ZLibDecoder(raw: true).convert(stored),
      _ => throw unverified,
    };
    if (WorkshopMesh.isWorkshopMesh(obj, gun)) return Uint8List.fromList(obj);
  }
  throw unverified;
}
