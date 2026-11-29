import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

const workshopAwpSlot =
    '<script type="application/octet-stream" id="workshop-awp-gzip"></script>';
const _workshopName = 'weapon_snip_awp.obj';
const _workshopSize = 5038096;
const _workshopSha =
    '6a7f6fd0d4e532935b02a9b6537acd0aa9d5b46a24cef770576e047ef2baa814';
const _workshopUrl =
    'https://media.steampowered.com/apps/csgo/images/workshop/workshop/'
    'cs2_weapon_model_geometry.zip';
const _archiveLimit = 32 * 1024 * 1024;
const _timeout = Duration(seconds: 20);

Future<Uint8List>? _pendingWorkshopAwp;

String embedWorkshopAwp(String html, List<int> gzipBytes) => html.replaceFirst(
  workshopAwpSlot,
  workshopAwpSlot.replaceFirst(
    '</script>',
    '${base64Encode(gzipBytes)}</script>',
  ),
);

/// Fetches Valve's public Workshop package directly on this device. Only the
/// verified AWP member is kept, so opening another skin can reuse it.
Future<Uint8List> loadWorkshopAwp() => _pendingWorkshopAwp ??=
    _loadWorkshopAwp().catchError((Object error, StackTrace stack) {
      _pendingWorkshopAwp = null;
      Error.throwWithStackTrace(error, stack);
    });

Future<Uint8List> _loadWorkshopAwp() async {
  final support = await getApplicationSupportDirectory();
  final cache = File('${support.path}/weapon_skin/$_workshopSha.obj.gz');
  if (await cache.exists() && await cache.length() <= _workshopSize) {
    final bytes = await cache.readAsBytes();
    if (await Isolate.run(() => _isCachedWorkshopAwp(bytes))) return bytes;
  }

  final archive = await _downloadWorkshopArchive();
  final compressed = await Isolate.run(() => extractWorkshopAwp(archive));
  try {
    await cache.parent.create(recursive: true);
    final partial = File('${cache.path}.part');
    await partial.writeAsBytes(compressed, flush: true);
    await partial.rename(cache.path);
  } on FileSystemException {
    // Keep the verified bytes available for this session if storage is full.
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

Uint8List extractWorkshopAwp(Uint8List archive) {
  for (final file in ZipDecoder().decodeBytes(archive).files) {
    if (file.name != _workshopName ||
        !file.isFile ||
        file.size != _workshopSize) {
      continue;
    }
    final obj = file.content;
    if (_isWorkshopAwp(obj)) return Uint8List.fromList(gzip.encode(obj));
  }
  throw const FormatException('Valve’s Workshop AWP could not be verified.');
}

bool _isWorkshopAwp(List<int> obj) =>
    obj.length == _workshopSize &&
    sha256.convert(obj).toString() == _workshopSha;

bool _isCachedWorkshopAwp(Uint8List compressed) {
  try {
    return _isWorkshopAwp(gzip.decode(compressed));
  } on FormatException {
    return false;
  }
}
