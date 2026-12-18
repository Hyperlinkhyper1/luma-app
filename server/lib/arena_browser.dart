import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'asset_models.dart';
import 'benchmark_generate.dart';
import 'benchmark_prompts.dart';
import 'tool_benchmarks.dart';
import 'util.dart';
import 'zip_reader.dart';

/// luma-sync's side of the arena.ai browser: one Chromium in a container of
/// its own (`arena_browser/runner.mjs`), shown in the admin dashboard and used
/// there by hand. The two meet only in a shared folder: a socket carrying the
/// screen, a command file for the start and stop buttons, and the files the
/// operator downloaded.
///
/// luma never reads or drives the page. arena.ai's terms allow people, not
/// programs, so sending the prompt, voting and pressing Download stay with
/// the operator.

/// Where the dashboard's start buttons lead. `PAGES` in runner.mjs holds the
/// addresses; both lists have the same keys.
const kArenaModes = <String, String>{
  'random': 'random 1v1',
  'choose': 'side by side',
  'agent': 'Agent Mode',
};

/// Largest file taken, the same as `MAX_FILE` in runner.mjs.
const kArenaMaxFileBytes = 60 * 1024 * 1024;

/// Whether arena.ai can produce an entry for [kind]. Not the tests that need
/// luma's own tools, nor the one whose result is a .glb Blender has to build.
bool arenaTakesKind(String kind) =>
    kBenchmarkPrompts.containsKey(kind) &&
    !toolBenchmarks.containsKey(kind) &&
    !isBlenderKind(kind);

/// What a downloaded or copied file holds: the text to save as the entry, or
/// why there is none.
class ArenaContent {
  const ArenaContent.ok(this.text, {required this.page})
      : problem = '',
        needsBuild = false;
  const ArenaContent.bad(this.problem, {this.needsBuild = false})
      : text = '',
        page = false;

  final String text;

  /// Whether [text] is a web page. Skin tests answer with JSON instead.
  final bool page;
  final String problem;

  /// Whether this is the source of a project rather than a finished page.
  /// Those zips are kept in the benchmarks repository to be fixed by hand.
  final bool needsBuild;
}

ArenaContent arenaContentOf(Uint8List bytes) {
  if (bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4b) {
    return _zipContent(bytes);
  }
  final text = utf8.decode(bytes, allowMalformed: true);
  final page = extractBenchmarkHtml(text);
  if (page != null) {
    return benchmarkHtmlComplete(page)
        ? ArenaContent.ok('$page\n', page: true)
        : const ArenaContent.bad(
            'The page is cut off: its closing </html> is missing.');
  }
  if (text.trim().isEmpty || text.contains('\u0000')) {
    return const ArenaContent.bad('There is no readable text in this file.');
  }
  return ArenaContent.ok(text, page: false);
}

final _skippedPath =
    RegExp(r'(^|/)(node_modules|__MACOSX|\.[^/]+)(/|$)', caseSensitive: false);

ArenaContent _zipContent(Uint8List zip) {
  final List<ZipEntry> entries;
  try {
    entries = readZip(zip);
  } on FormatException {
    return const ArenaContent.bad('The zip is damaged or too big to unpack.');
  }
  final files = <String, ZipEntry>{
    for (final e in entries)
      if (!e.name.endsWith('/') && !_skippedPath.hasMatch(e.name)) e.name: e,
  };
  final pages = files.keys
      .where((n) => n.toLowerCase().endsWith('.html'))
      .toList()
    ..sort((a, b) => _pageRank(a).compareTo(_pageRank(b)));
  if (pages.isEmpty) {
    return const ArenaContent.bad('The zip has no .html page in it.');
  }
  try {
    return _inlinePage(pages.first, files);
  } on _ZipLimit {
    return const ArenaContent.bad(
        'The page in the zip is damaged or unpacks to over 60 MB.');
  }
}

/// index.html first, built output before source, then the shallowest page.
String _pageRank(String path) {
  final lower = path.toLowerCase();
  final index = lower.split('/').last == 'index.html' ? 0 : 1;
  final built = RegExp(r'(^|/)(dist|build|out)/').hasMatch(lower) ? 0 : 1;
  final depth = '/'.allMatches(path).length.toString().padLeft(3, '0');
  return '$index$built$depth$lower';
}

class _ZipLimit implements Exception {}

/// The page at [path] with the zip's own scripts, styles and pictures put
/// into it, since a benchmark entry is one file.
ArenaContent _inlinePage(String path, Map<String, ZipEntry> files) {
  var budget = kArenaMaxFileBytes;
  Uint8List? read(String name) {
    final entry = files[name];
    if (entry == null) return null;
    final bytes = entry.read(budget);
    if (bytes == null) throw _ZipLimit();
    budget -= bytes.length;
    return bytes;
  }

  final page =
      extractBenchmarkHtml(utf8.decode(read(path)!, allowMalformed: true));
  if (page == null || !benchmarkHtmlComplete(page)) {
    return ArenaContent.bad('$path is not a complete page.');
  }
  final folder =
      path.contains('/') ? path.substring(0, path.lastIndexOf('/') + 1) : '';
  String? problem;
  String? unbuilt;
  final deferred = StringBuffer();

  var html = page.replaceAllMapped(
      RegExp(r'<script\b([^>]*)>\s*</script>', caseSensitive: false), (m) {
    final attributes = m.group(1)!;
    final src = _attribute(attributes, 'src');
    if (src == null || !_isLocal(src)) return m.group(0)!;
    final name = _resolve(folder, src);
    final code = read(name);
    if (code == null) {
      problem ??= 'The page needs $src, which is not in the zip.';
      return m.group(0)!;
    }
    final text = utf8.decode(code, allowMalformed: true);
    if (RegExp(r'\.(tsx?|jsx)$', caseSensitive: false).hasMatch(name) ||
        RegExp(r'''(\bfrom|\bimport)\s*\(?\s*["']\.{0,2}/''').hasMatch(text)) {
      unbuilt ??= 'This is a project that needs building first ($name), not '
          'one finished page.';
      return m.group(0)!;
    }
    final safe = text.replaceAll(
        RegExp('</(?=script)', caseSensitive: false), r'<\/');
    if (RegExp(r'\bmodule\b').hasMatch(attributes)) {
      return '<script type="module">\n$safe\n</script>';
    }
    // An inline script runs where it stands, so one that waited for the page
    // moves to its end.
    if (RegExp(r'\bdefer\b').hasMatch(attributes)) {
      deferred.write('<script>\n$safe\n</script>\n');
      return '';
    }
    return '<script>\n$safe\n</script>';
  });

  html = html.replaceAllMapped(
      RegExp(r'<link\b([^>]*)>', caseSensitive: false), (m) {
    final attributes = m.group(1)!;
    final href = _attribute(attributes, 'href');
    final rel = (_attribute(attributes, 'rel') ?? '').toLowerCase();
    if (href == null ||
        !_isLocal(href) ||
        !rel.split(RegExp(r'\s+')).contains('stylesheet')) {
      return m.group(0)!;
    }
    final css = read(_resolve(folder, href));
    if (css == null) {
      problem ??= 'The page needs $href, which is not in the zip.';
      return m.group(0)!;
    }
    final safe = utf8
        .decode(css, allowMalformed: true)
        .replaceAll(RegExp('</(?=style)', caseSensitive: false), r'<\/');
    return '<style>\n$safe\n</style>';
  });

  html = html.replaceAllMapped(
      RegExp(r'''(\bsrc\s*=\s*)(["'])([^"']+)\2''', caseSensitive: false), (m) {
    final src = m.group(3)!;
    if (!_isLocal(src)) return m.group(0)!;
    final name = _resolve(folder, src);
    final type = _mediaTypes[name.split('.').last.toLowerCase()];
    final bytes = type == null ? null : read(name);
    if (bytes == null) return m.group(0)!;
    return '${m.group(1)}"data:$type;base64,${base64Encode(bytes)}"';
  });

  if (unbuilt case final reason?) {
    return ArenaContent.bad(reason, needsBuild: true);
  }
  final found = problem;
  if (found != null) return ArenaContent.bad(found);
  if (deferred.isNotEmpty) {
    final lower = html.toLowerCase();
    final body = lower.lastIndexOf('</body>');
    final end = body < 0 ? lower.lastIndexOf('</html>') : body;
    html = html.replaceRange(end, end, '$deferred');
  }
  return ArenaContent.ok('$html\n', page: true);
}

const _mediaTypes = {
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'svg': 'image/svg+xml',
  'mp3': 'audio/mpeg',
  'ogg': 'audio/ogg',
  'wav': 'audio/wav',
};

String? _attribute(String attributes, String name) {
  final m = RegExp(
          '(?:^|\\s)$name\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s>]+))',
          caseSensitive: false)
      .firstMatch(attributes);
  return m?.group(1) ?? m?.group(2) ?? m?.group(3);
}

bool _isLocal(String url) =>
    url.isNotEmpty &&
    !url.startsWith('//') &&
    !url.startsWith('#') &&
    !RegExp(r'^[a-z][a-z0-9+.-]*:', caseSensitive: false).hasMatch(url);

/// [url] as a path in the zip, for a page in [folder]. A leading slash means
/// the page's own folder, which is the site's root.
String _resolve(String folder, String url) {
  var path = url.split(RegExp('[?#]')).first;
  try {
    path = Uri.decodeComponent(path);
  } on ArgumentError {
    // Kept as written.
  }
  final parts = folder.split('/').where((p) => p.isNotEmpty).toList();
  for (final p in path.split('/')) {
    if (p.isEmpty || p == '.') continue;
    if (p != '..') {
      parts.add(p);
    } else if (parts.isNotEmpty) {
      parts.removeLast();
    }
  }
  return parts.join('/');
}

/// How one [side] of a match did, as its entry's description. [result] is the
/// winning side, `tie`, or empty when there was no vote.
String arenaDescription({
  required String mode,
  required String side,
  required String result,
  required String opponent,
}) {
  final String outcome;
  if (opponent.isEmpty || result.isEmpty) {
    outcome = '';
  } else if (result == 'tie') {
    outcome = ' · tied with $opponent';
  } else if (result == side) {
    outcome = ' · voted better than $opponent';
  } else {
    outcome = ' · lost the vote to $opponent';
  }
  return '${mode == 'agent' ? 'Agent' : 'API'} · arena.ai, '
      '${kArenaModes[mode]}$outcome.';
}

/// One file the operator downloaded, or text they copied, in the browser.
class ArenaFile {
  const ArenaFile(this.id, this.name, this.size, this.atMs, this.content,
      {this.commitUrl = ''});
  final String id;
  final String name;
  final int size;
  final int atMs;
  final ArenaContent content;

  /// Where the file was committed to be fixed by hand, or empty.
  final String commitUrl;

  /// Its name in the repository's `broken` folder. The browser's container
  /// chose [name], so only plain characters are taken over; [id] keeps two
  /// downloads with one name apart.
  String get brokenName {
    final stem = name
        .replaceFirst(RegExp(r'\.zip$', caseSensitive: false), '')
        .replaceAll(RegExp('[^A-Za-z0-9_-]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final short = stem.length > 80 ? stem.substring(0, 80) : stem;
    return '${short.isEmpty ? 'project' : short}-$id.zip';
  }

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'size': size,
        'atMs': atMs,
        'page': content.page,
        'problem': content.problem,
      };
}

/// The folder shared with the arena-browser container.
class ArenaBrowserFolder {
  ArenaBrowserFolder(this.dir, {Future<Socket> Function()? connect})
      : _connect = connect;

  final String dir;
  final Future<Socket> Function()? _connect;
  final _known = <String, ArenaFile>{};

  static final _idPattern = RegExp(r'^[0-9a-z]{8,40}$');

  String get _files => '$dir/files';

  /// The screen's stream, in the VNC protocol. Connecting starts the browser.
  Future<Socket> connect() =>
      _connect?.call() ??
      Socket.connect(
          InternetAddress('$dir/screen.sock', type: InternetAddressType.unix),
          0,
          timeout: const Duration(seconds: 10));

  Future<Map<String, Object>> status() async {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(await File('$dir/status.json').readAsString())
          as Map<String, dynamic>;
    } on Object {
      j = const {};
    }
    final at = j['atMs'];
    final age = DateTime.now().millisecondsSinceEpoch - (at is int ? at : 0);
    return {
      'online': age < 15000,
      'network': '${j['network'] ?? ''}',
      'browser': '${j['browser'] ?? 'stopped'}',
      'error': '${j['error'] ?? ''}',
    };
  }

  Future<void> open(String mode) => _command({'do': 'open', 'page': mode});

  Future<void> stop() => _command({'do': 'stop'});

  Future<void> _command(Map<String, Object> command) =>
      atomicWriteString('$dir/command.json', jsonEncode(command));

  /// Newest first. Each file is unpacked once and remembered.
  Future<List<ArenaFile>> files() async {
    final folder = Directory(_files);
    if (!await folder.exists()) return const [];
    final found = <ArenaFile>[];
    await for (final f in folder.list(followLinks: false)) {
      final name = f.uri.pathSegments.last;
      if (f is! File || !name.endsWith('.json')) continue;
      final file = await read(name.substring(0, name.length - 5));
      if (file != null) found.add(file);
    }
    _known.removeWhere((id, _) => !found.any((f) => f.id == id));
    return found..sort((a, b) => b.atMs.compareTo(a.atMs));
  }

  Future<ArenaFile?> read(String id) async {
    if (!_idPattern.hasMatch(id)) return null;
    if (_known[id] case final known?) return known;
    try {
      final meta = jsonDecode(await File('$_files/$id.json').readAsString())
          as Map<String, dynamic>;
      final bytes = meta['tooBig'] == true
          ? null
          : await File('$_files/$id.bin').readAsBytes();
      return _known[id] = ArenaFile(
        id,
        '${meta['name']}',
        meta['size'] as int,
        meta['atMs'] as int,
        bytes == null || bytes.length > kArenaMaxFileBytes
            ? const ArenaContent.bad('The file is over 60 MB.')
            : arenaContentOf(bytes),
        commitUrl: switch (meta['commitUrl']) {
          final String url when url.startsWith('https://github.com/') => url,
          _ => '',
        },
      );
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<List<int>> bytes(String id) => File('$_files/$id.bin').readAsBytes();

  /// Remembers that [id] was committed, so a restart doesn't do it again.
  Future<void> setCommitted(String id, String url) async {
    final file = File('$_files/$id.json');
    try {
      final meta = jsonDecode(await file.readAsString()) as Map;
      await atomicWriteString(
          file.path, jsonEncode({...meta, 'commitUrl': url}));
      _known.remove(id);
    } on FileSystemException {
      // Removed while it was being committed.
    }
  }

  /// Keeps [text], copied out of the browser, next to the downloads.
  Future<ArenaFile?> addCopied(String text) async {
    await Directory(_files).create(recursive: true);
    final now = DateTime.now().millisecondsSinceEpoch;
    final suffix = [
      for (final b in randomBytes(4)) b.toRadixString(16).padLeft(2, '0'),
    ].join();
    final id = '${now.toRadixString(36)}$suffix';
    final bytes = utf8.encode(text);
    await atomicWriteBytes('$_files/$id.bin', bytes);
    await atomicWriteString('$_files/$id.json',
        jsonEncode({'name': 'Copied text', 'size': bytes.length, 'atMs': now}));
    return read(id);
  }

  Future<void> delete(String id) async {
    if (!_idPattern.hasMatch(id)) return;
    _known.remove(id);
    for (final ext in const ['json', 'bin']) {
      try {
        await File('$_files/$id.$ext').delete();
      } on FileSystemException {
        // Already gone.
      }
    }
  }
}
