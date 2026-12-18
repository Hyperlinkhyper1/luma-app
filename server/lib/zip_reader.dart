import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// A zip64 archive, or one with more entries than [readZip] counts.
class ZipTooBig extends FormatException {
  const ZipTooBig() : super('The zip is too big to unpack.');
}

/// One file in a zip from outside. Nothing is inflated until [read].
class ZipEntry {
  ZipEntry._(this.name, this.size, this._body, this._deflated);

  final String name;

  /// What the zip claims; [read] doesn't rely on it.
  final int size;
  final Uint8List? _body;
  final bool _deflated;

  /// The file's bytes, or null when it is over [maxBytes], encrypted, damaged
  /// or packed some other way than stored or deflated.
  Uint8List? read(int maxBytes) {
    final body = _body;
    if (body == null || size > maxBytes) return null;
    if (_deflated) return _inflate(body, maxBytes);
    return body.length <= maxBytes ? Uint8List.fromList(body) : null;
  }
}

/// The entries of [zip], in its own order.
///
/// Only the central directory is trusted for where entries are, and each one
/// is inflated with a cap, so a zip that lies about its sizes stops at that
/// cap rather than filling memory. Entries whose name isn't UTF-8 are left
/// out. Throws a [FormatException] when [zip] isn't a zip.
List<ZipEntry> readZip(Uint8List zip) {
  const notZip = FormatException('This is not a zip.');
  final data = ByteData.sublistView(zip);
  var eocd = -1;
  for (var i = zip.length - 22; i >= math.max(0, zip.length - 65557); i--) {
    if (data.getUint32(i, Endian.little) == 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw notZip;
  final count = data.getUint16(eocd + 10, Endian.little);
  final cdOffset = data.getUint32(eocd + 16, Endian.little);
  if (cdOffset == 0xFFFFFFFF || count == 0xFFFF) throw const ZipTooBig();
  final entries = <ZipEntry>[];
  var at = cdOffset;
  for (var n = 0; n < count; n++) {
    if (at + 46 > zip.length ||
        data.getUint32(at, Endian.little) != 0x02014b50) {
      throw notZip;
    }
    final flags = data.getUint16(at + 8, Endian.little);
    final method = data.getUint16(at + 10, Endian.little);
    final packed = data.getUint32(at + 20, Endian.little);
    final size = data.getUint32(at + 24, Endian.little);
    final nameLength = data.getUint16(at + 28, Endian.little);
    final extraLength = data.getUint16(at + 30, Endian.little);
    final commentLength = data.getUint16(at + 32, Endian.little);
    final local = data.getUint32(at + 42, Endian.little);
    if (at + 46 + nameLength > zip.length) throw notZip;
    final rawName = zip.sublist(at + 46, at + 46 + nameLength);
    at += 46 + nameLength + extraLength + commentLength;

    final String name;
    try {
      name = utf8.decode(rawName);
    } on FormatException {
      continue;
    }
    Uint8List? body;
    if ((flags & 1) == 0 &&
        (method == 0 || method == 8) &&
        local + 30 <= zip.length &&
        data.getUint32(local, Endian.little) == 0x04034b50) {
      final start = local +
          30 +
          data.getUint16(local + 26, Endian.little) +
          data.getUint16(local + 28, Endian.little);
      if (start + packed <= zip.length) {
        body = Uint8List.sublistView(zip, start, start + packed);
      }
    }
    entries.add(ZipEntry._(name, size, body, method == 8));
  }
  return entries;
}

class _TooBig implements Exception {}

class _CappedSink implements Sink<List<int>> {
  _CappedSink(this.max);
  final int max;
  final BytesBuilder out = BytesBuilder(copy: false);

  @override
  void add(List<int> chunk) {
    if (out.length + chunk.length > max) throw _TooBig();
    out.add(chunk);
  }

  @override
  void close() {}
}

/// Inflates a raw deflate stream, giving up past [max] bytes.
Uint8List? _inflate(Uint8List packed, int max) {
  final sink = _CappedSink(max);
  try {
    final input = ZLibDecoder(raw: true).startChunkedConversion(sink);
    for (var i = 0; i < packed.length; i += 16384) {
      input.add(Uint8List.sublistView(
          packed, i, math.min(i + 16384, packed.length)));
    }
    input.close();
  } catch (_) {
    return null;
  }
  return sink.out.takeBytes();
}
