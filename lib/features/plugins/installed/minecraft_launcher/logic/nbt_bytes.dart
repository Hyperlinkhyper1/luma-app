import 'dart:typed_data';

/// Java's own spelling of UTF-8, which NBT uses: an emoji is written as its two
/// halves, which a normal UTF-8 decoder refuses.
String decodeJavaUtf8(Uint8List bytes, [int start = 0, int? end]) {
  final stop = end ?? bytes.length;
  var plain = true;
  for (var i = start; i < stop; i++) {
    if (bytes[i] >= 0x80) {
      plain = false;
      break;
    }
  }
  if (plain) return String.fromCharCodes(bytes, start, stop);
  int next(int i) => i < stop ? bytes[i] & 0x3F : 0;
  final units = <int>[];
  for (var i = start; i < stop;) {
    final b = bytes[i];
    if (b < 0x80) {
      units.add(b);
      i += 1;
    } else if (b < 0xE0) {
      units.add((b & 0x1F) << 6 | next(i + 1));
      i += 2;
    } else if (b < 0xF0) {
      units.add((b & 0x0F) << 12 | next(i + 1) << 6 | next(i + 2));
      i += 3;
    } else {
      // Not something Java writes, but other tools do.
      final code =
          (b & 0x07) << 18 | next(i + 1) << 12 | next(i + 2) << 6 | next(i + 3);
      units.addAll(
        code <= 0x10FFFF ? String.fromCharCode(code).codeUnits : [0xFFFD],
      );
      i += 4;
    }
  }
  return String.fromCharCodes(units);
}

Uint8List encodeJavaUtf8(String text) {
  final out = BytesBuilder();
  for (final unit in text.codeUnits) {
    if (unit > 0 && unit < 0x80) {
      out.addByte(unit);
    } else if (unit < 0x800) {
      out.add([0xC0 | unit >> 6, 0x80 | unit & 0x3F]);
    } else {
      out.add([0xE0 | unit >> 12, 0x80 | unit >> 6 & 0x3F, 0x80 | unit & 0x3F]);
    }
  }
  return out.takeBytes();
}

/// Walks big-endian NBT without building a tree of it. Chunks hold far more
/// than a map needs, and a settings change has to leave the rest of a file
/// exactly as it was.
class NbtCursor {
  NbtCursor(this.bytes) : data = ByteData.sublistView(bytes);

  final Uint8List bytes;
  final ByteData data;
  int pos = 0;

  int u8() => data.getUint8(pos++);

  int i32() {
    pos += 4;
    return data.getInt32(pos - 4);
  }

  String string() {
    final length = data.getUint16(pos);
    pos += 2 + length;
    return decodeJavaUtf8(bytes, pos - length, pos);
  }

  /// Any whole-number tag as an int, null (and skipped) for the others.
  int? integer(int type) {
    final start = pos;
    skip(type);
    return switch (type) {
      1 => data.getInt8(start),
      2 => data.getInt16(start),
      3 => data.getInt32(start),
      4 => data.getInt64(start),
      _ => null,
    };
  }

  /// Steps into the outermost compound.
  void enterRoot() {
    if (u8() != 10) throw const FormatException('Not an NBT file');
    string();
  }

  /// Calls [visit] for each entry of the compound at [pos]. Whatever it leaves
  /// unread is skipped.
  void compound(void Function(String name, int type) visit) {
    while (true) {
      final type = u8();
      if (type == 0) return;
      final name = string();
      final start = pos;
      visit(name, type);
      if (pos == start) skip(type);
    }
  }

  /// Calls [visit] for each compound in the list at [pos].
  void compounds(void Function(int index) visit) {
    final type = u8();
    final length = i32();
    for (var i = 0; i < length; i++) {
      if (type == 10) {
        visit(i);
      } else {
        skip(type);
      }
    }
  }

  void skip(int type) {
    switch (type) {
      case 0:
        return;
      case 1:
        pos += 1;
      case 2:
        pos += 2;
      case 3 || 5:
        pos += 4;
      case 4 || 6:
        pos += 8;
      case 7:
        _jump(i32(), 1);
      case 8:
        final length = data.getUint16(pos);
        pos += 2 + length;
      case 9:
        final element = u8();
        final length = i32();
        for (var i = 0; i < length; i++) {
          skip(element);
        }
      case 10:
        while (true) {
          final child = u8();
          if (child == 0) return;
          skip(8);
          skip(child);
        }
      case 11:
        _jump(i32(), 4);
      case 12:
        _jump(i32(), 8);
      default:
        throw FormatException('Unknown NBT tag $type');
    }
  }

  void _jump(int length, int size) {
    if (length < 0) throw const FormatException('Broken NBT array');
    pos += length * size;
  }
}

/// Where the value at [path] sits in an uncompressed NBT file.
({int type, int start, int end})? findNbt(Uint8List bytes, List<String> path) {
  final cursor = NbtCursor(bytes)..enterRoot();
  ({int type, int start, int end})? found;
  void look(int depth) => cursor.compound((name, type) {
    if (found != null || name != path[depth]) return;
    if (depth == path.length - 1) {
      final start = cursor.pos;
      cursor.skip(type);
      found = (type: type, start: start, end: cursor.pos);
    } else if (type == 10) {
      look(depth + 1);
    }
  });
  look(0);
  return found;
}

/// [bytes] with the whole number or text at [path] replaced and every other
/// byte untouched, or null when there is no such value.
Uint8List? replaceNbt(Uint8List bytes, List<String> path, Object value) {
  final spot = findNbt(bytes, path);
  if (spot == null) return null;
  final Uint8List payload;
  if (value is String) {
    if (spot.type != 8) return null;
    final text = encodeJavaUtf8(value);
    if (text.length > 0xFFFF) return null;
    payload = Uint8List(2 + text.length)
      ..[0] = text.length >> 8
      ..[1] = text.length & 0xFF
      ..setAll(2, text);
  } else if (value is int && spot.type >= 1 && spot.type <= 4) {
    final size = 1 << (spot.type - 1);
    payload = Uint8List(size);
    for (var i = 0; i < size; i++) {
      payload[size - 1 - i] = value >> (8 * i) & 0xFF;
    }
  } else {
    return null;
  }
  return (BytesBuilder(copy: false)
        ..add(Uint8List.sublistView(bytes, 0, spot.start))
        ..add(payload)
        ..add(Uint8List.sublistView(bytes, spot.end)))
      .takeBytes();
}
