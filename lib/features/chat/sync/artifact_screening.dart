import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

/// Why a file was refused by [screenArtifactFile].
class ArtifactRejected implements Exception {
  const ArtifactRejected(this.reason);
  final String reason;
  @override
  String toString() => 'ArtifactRejected: $reason';
}

/// The only file types that may travel between devices as Assistant
/// artifacts, with the MIME type each one must be stored under. Anything
/// else (executables, scripts, archives, macro-enabled Office files, …) is
/// refused on both upload and download, whatever its name says.
const syncableArtifactTypes = <String, String>{
  'txt': 'text/plain',
  'md': 'text/markdown',
  'csv': 'text/csv',
  'json': 'application/json',
  'html': 'text/html',
  'svg': 'image/svg+xml',
  'pdf': 'application/pdf',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'pptx':
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
};

/// Largest single artifact that is synced. Bigger files stay on the device
/// they were made on. The server's per-account quota is the real limit; this
/// only stops one file from crowding everything else out.
const maxSyncedArtifactBytes = 8 * 1024 * 1024;

/// Upper bound on what an Office file may inflate to, so a zip bomb can't
/// exhaust memory while it is being inspected.
const _maxOfficeInflatedBytes = 64 * 1024 * 1024;
const _maxOfficeEntries = 2000;

const _windowsReserved = {
  'con', 'prn', 'aux', 'nul', //
  'com1', 'com2', 'com3', 'com4', 'com5', 'com6', 'com7', 'com8', 'com9',
  'lpt1', 'lpt2', 'lpt3', 'lpt4', 'lpt5', 'lpt6', 'lpt7', 'lpt8', 'lpt9',
};

/// Lower-case extension of [name] without the dot, or '' when it has none.
String artifactExtension(String name) =>
    p.extension(name).replaceFirst('.', '').toLowerCase();

/// A file name that is safe to create on Windows, Linux and Android: no
/// directories, no control or reserved characters, no reserved device
/// names, at most 100 characters, and always ending in an allowed
/// extension. Throws [ArtifactRejected] when the extension isn't allowed.
String sanitizeArtifactName(String raw) {
  final base = raw.replaceAll('\\', '/').split('/').last;
  final ext = artifactExtension(base);
  if (!syncableArtifactTypes.containsKey(ext)) {
    throw ArtifactRejected('File type ".$ext" is not allowed.');
  }
  var stem = base.substring(0, base.length - ext.length - 1);
  stem = stem
      .replaceAll(RegExp(r'[\x00-\x1f\x7f<>:"/\\|?*]'), '_')
      .replaceAll(RegExp(r'\.+'), '_')
      .trim();
  if (stem.length > 90) stem = stem.substring(0, 90);
  if (stem.isEmpty || _windowsReserved.contains(stem.toLowerCase())) {
    stem = 'artifact${stem.isEmpty ? '' : '_$stem'}';
  }
  return '$stem.$ext';
}

/// Checks that [bytes] really are the kind of file [name] and [mimeType]
/// claim, and that they carry none of the active content that file type
/// can hide (scripts, macros, embedded programs, launch actions). Throws
/// [ArtifactRejected] when anything is off.
///
/// This is a structural allowlist, not an antivirus: it refuses whole
/// classes of dangerous file instead of looking for known malware. Synced
/// snapshots are end-to-end encrypted, so the server only ever sees
/// ciphertext and cannot scan them; these checks run on the device, on the
/// way out and again on the way in.
void screenArtifactFile({
  required String name,
  required String mimeType,
  required Uint8List bytes,
}) {
  final ext = artifactExtension(name);
  final expectedMime = syncableArtifactTypes[ext];
  if (expectedMime == null) {
    throw ArtifactRejected('File type ".$ext" is not allowed.');
  }
  if (_normalMime(mimeType) != _normalMime(expectedMime)) {
    throw ArtifactRejected('"$name" claims to be $mimeType.');
  }
  if (bytes.isEmpty) throw const ArtifactRejected('The file is empty.');
  if (bytes.length > maxSyncedArtifactBytes) {
    throw const ArtifactRejected('The file is larger than the sync limit.');
  }
  switch (ext) {
    case 'png':
      _requireMagic(bytes, const [
        0x89,
        0x50,
        0x4e,
        0x47,
        0x0d,
        0x0a,
        0x1a,
        0x0a,
      ]);
    case 'jpg' || 'jpeg':
      _requireMagic(bytes, const [0xff, 0xd8, 0xff]);
    case 'webp':
      if (bytes.length < 12 ||
          ascii.decode(bytes.sublist(0, 4), allowInvalid: true) != 'RIFF' ||
          ascii.decode(bytes.sublist(8, 12), allowInvalid: true) != 'WEBP') {
        throw const ArtifactRejected('Not a WebP image.');
      }
    case 'pdf':
      _screenPdf(bytes);
    case 'docx' || 'pptx' || 'xlsx':
      _screenOffice(bytes, ext);
    case 'svg':
      _screenSvg(_text(bytes));
    case 'json':
      try {
        jsonDecode(_text(bytes));
      } on FormatException {
        throw const ArtifactRejected('Not valid JSON.');
      }
    default:
      _text(bytes);
  }
}

String _normalMime(String mime) => mime.split(';').first.trim().toLowerCase();

void _requireMagic(Uint8List bytes, List<int> magic) {
  if (bytes.length < magic.length) {
    throw const ArtifactRejected('The file does not match its type.');
  }
  for (var i = 0; i < magic.length; i++) {
    if (bytes[i] != magic[i]) {
      throw const ArtifactRejected('The file does not match its type.');
    }
  }
}

/// Text formats must be UTF-8 with no NUL bytes, which also rules out a
/// binary renamed to .txt.
String _text(Uint8List bytes) {
  if (bytes.contains(0)) {
    throw const ArtifactRejected('A text file contains binary data.');
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    throw const ArtifactRejected('A text file is not valid UTF-8.');
  }
}

final _svgActive = RegExp(
  r'<\s*script|<\s*foreignObject|<\s*iframe|<\s*embed|<\s*object|'
  r'\son[a-z]+\s*=|javascript:|data:text/html|<!ENTITY',
  caseSensitive: false,
);

void _screenSvg(String text) {
  if (!text.contains(RegExp(r'<svg[\s>]', caseSensitive: false))) {
    throw const ArtifactRejected('Not an SVG document.');
  }
  if (_svgActive.hasMatch(text)) {
    throw const ArtifactRejected(
      'The SVG contains scripts or embedded content.',
    );
  }
}

/// PDF names that run code or carry other files. luma's own PDFs are plain
/// text pages and never use them. A determined attacker can hide these
/// inside compressed object streams, which is one reason this is a filter
/// and not a guarantee.
final _pdfActive = RegExp(
  r'/(JavaScript|JS|Launch|EmbeddedFile|RichMedia|XFA|SubmitForm|ImportData)\b',
);

void _screenPdf(Uint8List bytes) {
  _requireMagic(bytes, ascii.encode('%PDF-'));
  if (_pdfActive.hasMatch(latin1.decode(bytes))) {
    throw const ArtifactRejected('The PDF contains scripts or embedded files.');
  }
}

void _screenOffice(Uint8List bytes, String ext) {
  _requireMagic(bytes, const [0x50, 0x4b, 0x03, 0x04]);
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes, verify: true);
  } catch (_) {
    throw const ArtifactRejected('The Office file is not a valid zip.');
  }
  if (archive.length > _maxOfficeEntries) {
    throw const ArtifactRejected('The Office file has too many parts.');
  }
  var inflated = 0;
  String? contentTypes;
  for (final entry in archive) {
    final entryName = entry.name.replaceAll('\\', '/');
    if (entryName.startsWith('/') ||
        entryName.split('/').contains('..') ||
        entryName.contains(':')) {
      throw const ArtifactRejected('The Office file has an unsafe part name.');
    }
    final lower = entryName.toLowerCase();
    if (lower.endsWith('vbaproject.bin') ||
        lower.contains('/activex/') ||
        lower.contains('/embeddings/') ||
        lower.endsWith('.exe') ||
        lower.endsWith('.dll') ||
        lower.endsWith('.bin')) {
      throw const ArtifactRejected(
        'The Office file contains macros or embedded programs.',
      );
    }
    inflated += entry.size;
    if (inflated > _maxOfficeInflatedBytes) {
      throw const ArtifactRejected('The Office file inflates too far.');
    }
    if (lower == '[content_types].xml') {
      contentTypes = utf8.decode(entry.content, allowMalformed: true);
    }
  }
  if (contentTypes == null) {
    throw const ArtifactRejected('Not an Office Open XML file.');
  }
  final ct = contentTypes.toLowerCase();
  if (ct.contains('macroenabled') ||
      ct.contains('vbaproject') ||
      ct.contains('activex') ||
      ct.contains('oleobject')) {
    throw const ArtifactRejected('The Office file is macro-enabled.');
  }
  final mainPart = switch (ext) {
    'docx' => 'word/document.xml',
    'pptx' => 'ppt/presentation.xml',
    _ => 'xl/workbook.xml',
  };
  if (archive.findFile(mainPart) == null) {
    throw ArtifactRejected('Not a .$ext file.');
  }
}
