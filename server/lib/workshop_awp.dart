import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Valve's CS2 Workshop AWP, the mesh the app shows Weapon Skin results on.
///
/// The app fetches it on each device (`workshop_awp_asset.dart`); the banner
/// renderer's network is sealed off, so the server fetches the same verified
/// file here and hands it over inside the page it asks to be rendered. It is
/// cached under the data directory and never served to clients.
class WorkshopAwp {
  WorkshopAwp(this.cacheDir, {Future<Uint8List> Function()? download})
      : _download = download ?? _downloadArchive;

  static const memberName = 'weapon_snip_awp.obj';
  static const size = 5038096;
  static const sha256Hex =
      '6a7f6fd0d4e532935b02a9b6537acd0aa9d5b46a24cef770576e047ef2baa814';
  static final url = Uri.parse(
      'https://media.steampowered.com/apps/csgo/images/workshop/workshop/'
      'cs2_weapon_model_geometry.zip');
  static const _archiveLimit = 32 * 1024 * 1024;
  static const _timeout = Duration(seconds: 30);

  final String cacheDir;
  final Future<Uint8List> Function() _download;
  Future<List<int>>? _pending;

  File get _cache => File('$cacheDir${Platform.pathSeparator}$sha256Hex.obj.gz');

  /// The verified OBJ, gzip-compressed the way the viewer's
  /// `workshop-awp-gzip` slot expects it.
  Future<List<int>> gzipped() => _pending ??= _load().catchError(
      (Object error, StackTrace stack) {
        _pending = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<List<int>> _load() async {
    final cache = _cache;
    if (await cache.exists() && await cache.length() <= size) {
      final bytes = await cache.readAsBytes();
      try {
        if (isWorkshopAwp(gzip.decode(bytes))) return bytes;
      } on FormatException {
        // Corrupt cache: fetch it again.
      }
    }
    final compressed = gzip.encode(extractWorkshopAwp(await _download()));
    try {
      await cache.parent.create(recursive: true);
      final partial = File('${cache.path}.part');
      await partial.writeAsBytes(compressed, flush: true);
      await partial.rename(cache.path);
    } on FileSystemException {
      // Still usable for this run when the disk refuses the cache.
    }
    return compressed;
  }

  static bool isWorkshopAwp(List<int> obj) =>
      obj.length == size && sha256.convert(obj).toString() == sha256Hex;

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

/// Pulls [WorkshopAwp.memberName] out of Valve's zip and verifies it. Reads
/// the central directory directly: the archive is a plain (non-Zip64) zip of
/// stored or deflated members.
Uint8List extractWorkshopAwp(Uint8List archive) {
  final data = ByteData.sublistView(archive);
  int u16(int at) => data.getUint16(at, Endian.little);
  int u32(int at) => data.getUint32(at, Endian.little);
  const unverified = FormatException('Valve’s Workshop AWP could not be verified.');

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
    if (name != WorkshopAwp.memberName ||
        uncompressedSize != WorkshopAwp.size ||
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
    if (WorkshopAwp.isWorkshopAwp(obj)) return Uint8List.fromList(obj);
  }
  throw unverified;
}
