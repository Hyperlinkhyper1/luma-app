import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

/// A free-licence photo found for a document, ready to embed.
class StockImage {
  const StockImage({
    required this.id,
    required this.bytes,
    required this.extension,
    required this.width,
    required this.height,
    this.title = '',
    this.creator = '',
    this.license = '',
    this.licenseVersion = '',
    this.provider = '',
    this.landingUrl = '',
  });

  /// The source's own id, so one document does not get the same photo twice.
  final String id;
  final Uint8List bytes;

  /// `jpg` or `png`.
  final String extension;
  final int width;
  final int height;
  final String title;
  final String creator;

  /// An Openverse licence code: `cc0`, `pdm`, `by`, `by-sa`, …
  final String license;
  final String licenseVersion;
  final String provider;
  final String landingUrl;

  /// The line printed under the photo, as its licence asks for:
  /// `Photo: Ann Lee (Flickr), CC BY 2.0`.
  String get credit {
    final licence = switch (license.toLowerCase()) {
      'cc0' => 'CC0',
      'pdm' => 'public domain',
      '' => '',
      final code =>
        'CC ${code.toUpperCase()}${licenseVersion.isEmpty ? '' : ' $licenseVersion'}',
    };
    final where =
        _providerNames[provider.toLowerCase()] ?? _titleCase(provider);
    final who = [
      if (creator.trim().isNotEmpty) creator.trim(),
      if (where.isNotEmpty) creator.trim().isEmpty ? where : '($where)',
    ].join(' ');
    final text = [
      if (who.isNotEmpty) 'Photo: $who' else 'Photo',
      if (licence.isNotEmpty) licence,
    ].join(', ');
    return text.replaceAll('"', "'").replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static const _providerNames = {
    'flickr': 'Flickr',
    'wikimedia': 'Wikimedia Commons',
    'stocksnap': 'StockSnap',
    'rawpixel': 'rawpixel',
    'nappy': 'nappy',
  };

  static String _titleCase(String raw) => raw
      .replaceAll('_', ' ')
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

/// Finds a stock photo for a search, skipping the ids in [avoid]. Throws a
/// [FormatException] the model can act on when nothing usable turns up.
abstract class StockImageSource {
  Future<StockImage> find(String query, {Set<String> avoid = const {}});
}

/// Openverse (openverse.org): an open index of CC-licensed and public-domain
/// images that needs no API key. Only licences that allow commercial reuse
/// are asked for, so a photo can go in any document, credited.
///
/// This is a third-party service, not a luma server: the search words and
/// the photo download go straight to Openverse and the photo's host.
class OpenverseStockImages implements StockImageSource {
  OpenverseStockImages({this.client});

  /// The client to use; null opens and closes one per search.
  final http.Client? client;

  static const _endpoint = 'https://api.openverse.org/v1/images/';
  static const _maxDownloadBytes = 15 * 1024 * 1024;
  static const _timeout = Duration(seconds: 20);

  /// Photos wider than this are scaled down before they go in a document.
  static const maxWidth = 1600;

  @override
  Future<StockImage> find(String query, {Set<String> avoid = const {}}) async {
    final words = query.trim();
    if (words.isEmpty) {
      throw const FormatException('A stock photo needs search words.');
    }
    final client = this.client ?? http.Client();
    try {
      final uri = Uri.parse(_endpoint).replace(
        queryParameters: {
          'q': words.length > 200 ? words.substring(0, 200) : words,
          'page_size': '20',
          'license': 'cc0,pdm,by,by-sa',
          'extension': 'jpg,png',
          'mature': 'false',
        },
      );
      final http.Response response;
      try {
        response = await client
            .get(uri, headers: const {'User-Agent': 'luma-app'})
            .timeout(_timeout);
      } on Exception {
        throw const FormatException(
          'The stock photo library could not be reached. Leave the picture '
          'out and tell the user.',
        );
      }
      if (response.statusCode == 429) {
        throw const FormatException(
          'The stock photo library is busy. Leave the picture out and tell '
          'the user they can ask again later.',
        );
      }
      if (response.statusCode != 200) {
        throw const FormatException(
          'The stock photo library could not be reached. Leave the picture '
          'out and tell the user.',
        );
      }
      final decoded = jsonDecode(response.body);
      final results = decoded is Map ? decoded['results'] : null;
      var tries = 0;
      for (final hit in results is List ? results : const []) {
        if (hit is! Map) continue;
        final id = hit['id']?.toString() ?? '';
        if (id.isEmpty || avoid.contains(id)) continue;
        if (hit['mature'] == true) continue;
        if (++tries > 4) break;
        for (final url in [hit['url'], hit['thumbnail']]) {
          if (url is! String || !url.startsWith('https://')) continue;
          final bytes = await _download(client, Uri.parse(url));
          if (bytes == null) continue;
          final prepared = await Isolate.run(() => prepareStockImage(bytes));
          if (prepared == null) continue;
          return StockImage(
            id: id,
            bytes: prepared.bytes,
            extension: 'jpg',
            width: prepared.width,
            height: prepared.height,
            title: hit['title']?.toString() ?? '',
            creator: hit['creator']?.toString() ?? '',
            license: hit['license']?.toString() ?? '',
            licenseVersion: hit['license_version']?.toString() ?? '',
            provider: (hit['provider'] ?? hit['source'])?.toString() ?? '',
            landingUrl: hit['foreign_landing_url']?.toString() ?? '',
          );
        }
      }
      throw FormatException(
        'No free stock photo was found for "$words". Try two or three '
        'simpler English words, or leave the picture out.',
      );
    } finally {
      if (this.client == null) client.close();
    }
  }

  static Future<Uint8List?> _download(http.Client client, Uri uri) async {
    try {
      final request = http.Request('GET', uri)
        ..headers['User-Agent'] = 'luma-app';
      final response = await client.send(request).timeout(_timeout);
      if (response.statusCode != 200) return null;
      final length = response.contentLength;
      if (length != null && length > _maxDownloadBytes) return null;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(_timeout)) {
        builder.add(chunk);
        if (builder.length > _maxDownloadBytes) return null;
      }
      return builder.takeBytes();
    } on Exception {
      return null;
    }
  }
}

/// [bytes] decoded, scaled down to [OpenverseStockImages.maxWidth] and saved
/// again as a JPEG without its metadata, or null when it is not an image.
({Uint8List bytes, int width, int height})? prepareStockImage(Uint8List bytes) {
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    return null;
  }
  if (decoded == null || decoded.width < 64 || decoded.height < 64) {
    return null;
  }
  final image = decoded.width > OpenverseStockImages.maxWidth
      ? img.copyResize(
          decoded,
          width: OpenverseStockImages.maxWidth,
          interpolation: img.Interpolation.average,
        )
      : decoded;
  var flat = image;
  if (image.hasAlpha) {
    flat = img.Image(width: image.width, height: image.height)
      ..clear(img.ColorRgb8(255, 255, 255));
    img.compositeImage(flat, image);
  }
  return (
    bytes: img.encodeJpg(flat, quality: 85),
    width: flat.width,
    height: flat.height,
  );
}

/// A piece of document content: plain text, or a request for a stock photo.
sealed class StockSegment {
  const StockSegment();
}

class StockText extends StockSegment {
  const StockText(this.text);
  final String text;
}

class StockRequest extends StockSegment {
  const StockRequest({required this.caption, required this.query});
  final String caption;
  final String query;
}

/// `![A quiet lake](stock:mountain lake)` on a line of its own.
final stockImageLine = RegExp(
  r'^[ \t]*!\[([^\]\n]*)\]\([ \t]*stock:[ \t]*([^)\n]+?)[ \t]*\)[ \t]*$',
  multiLine: true,
);

/// The most stock photos one tool call may ask for, so a call stays quick.
const maxStockImagesPerCall = 4;

/// Splits [content] at its stock photo lines.
List<StockSegment> splitStockLines(String content) {
  final segments = <StockSegment>[];
  var cursor = 0;
  for (final match in stockImageLine.allMatches(content)) {
    if (match.start > cursor) {
      segments.add(StockText(content.substring(cursor, match.start)));
    }
    segments.add(
      StockRequest(
        caption: match.group(1)!.trim(),
        query: match.group(2)!.trim(),
      ),
    );
    cursor = match.end;
  }
  if (cursor < content.length) {
    segments.add(StockText(content.substring(cursor)));
  }
  final requests = segments.whereType<StockRequest>().length;
  if (requests > maxStockImagesPerCall) {
    throw const FormatException(
      'Ask for at most $maxStockImagesPerCall stock photos per call.',
    );
  }
  return segments;
}

/// The pixel size in a PNG or JPEG header, or null for anything else.
(int, int)? imageSizeOf(Uint8List bytes) {
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    final data = ByteData.sublistView(bytes);
    return (data.getUint32(16), data.getUint32(20));
  }
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
  var i = 2;
  while (i + 9 < bytes.length) {
    if (bytes[i] != 0xFF) {
      i++;
      continue;
    }
    final marker = bytes[i + 1];
    if (marker == 0xFF) {
      i++;
      continue;
    }
    if (marker == 0xD8 ||
        marker == 0x01 ||
        (marker >= 0xD0 && marker <= 0xD7)) {
      i += 2;
      continue;
    }
    final length = (bytes[i + 2] << 8) | bytes[i + 3];
    final isFrame =
        marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isFrame) {
      final height = (bytes[i + 5] << 8) | bytes[i + 6];
      final width = (bytes[i + 7] << 8) | bytes[i + 8];
      return (width, height);
    }
    i += 2 + length;
  }
  return null;
}
