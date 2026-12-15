import 'dart:convert';
import 'dart:io';

import 'util.dart';

part 'document_benchmarks/prompts.dart';

/// The Excel, PowerPoint and Word tests: the model makes one real Office
/// file, and the file is the result.
///
/// A text reply can't carry a binary file, so the model answers with the
/// Python script that builds it, inside an HTML document because that is what
/// the benchmark queue's reply parser and retries understand. The
/// document-runner container (`server/document_runner/`) runs the script and
/// draws the file's pages; [renderDocumentPage] puts the pages and the file
/// itself into one viewer page, which is stored like any other scene.
const documentBenchmarks =
    <String, ({String label, String app, String ext, String prompt})>{
  'excel_workbook': (
    label: 'Excel Workbook',
    app: 'Excel',
    ext: 'xlsx',
    prompt: _excelPrompt,
  ),
  'powerpoint_deck': (
    label: 'PowerPoint Deck',
    app: 'PowerPoint',
    ext: 'pptx',
    prompt: _powerpointPrompt,
  ),
  'word_document': (
    label: 'Word Document',
    app: 'Word',
    ext: 'docx',
    prompt: _wordPrompt,
  ),
};

final _scriptTag = RegExp(
  r'''<script\b[^>]*\bid\s*=\s*["']benchmark-document["'][^>]*>([\s\S]*?)</script\s*>''',
  caseSensitive: false,
);

/// The Python script in a model's reply. Throws [ArgumentError] when there
/// is none.
String parseDocumentScript(String page) {
  final script = _scriptTag.firstMatch(page)?.group(1)?.trim() ?? '';
  if (script.isEmpty) {
    throw ArgumentError(
        'Expected a Python script in <script id="benchmark-document">.');
  }
  return '$script\n';
}

/// How many times a model may fix a script that failed.
const kDocumentMaxFixes = 3;

final _errorLine = RegExp(r'^The script failed at line (\d+):');

/// A script that ran and raised an error. [trace] is its traceback, for the
/// model that is asked to fix it; [message] is the short reason shown in the
/// dashboard.
class DocumentScriptError extends ArgumentError {
  DocumentScriptError(String super.message, [this.trace = '']);
  final String trace;
}

/// The request that sends a failed [script] back to the model: the test's
/// own [prompt], the script, its [error] with the lines around it, and the
/// [trace] that shows which call failed.
String documentFixPrompt(String prompt, String script, String error,
    {String trace = ''}) {
  final lines = script.split('\n');
  final at = int.tryParse(_errorLine.firstMatch(error)?.group(1) ?? '') ?? 0;
  final excerpt = [
    if (at > 0 && at <= lines.length)
      for (var n = at > 3 ? at - 3 : 1; n <= at + 3 && n <= lines.length; n++)
        '${n == at ? '>' : ' '} $n: ${lines[n - 1]}',
  ].join('\n');
  return '''$prompt

============================================================
YOUR PREVIOUS SCRIPT FAILED
============================================================

$error
${excerpt.isEmpty ? '' : '\n$excerpt\n'}${trace.isEmpty ? '' : '\nThe traceback:\n\n$trace\n'}
This was the script:

$script
Fix the cause, and check the rest of the script for the same mistake and for
anything else that could fail:

- An IndexError or KeyError means something was looked up that was never
  made: a sheet, row, cell, run, paragraph, section, placeholder or series.
  Keep the object you create in a variable and use that, rather than looking
  it up again by name or position.
- An AttributeError or TypeError means a method or argument that the library
  doesn't have. Replace it with a simpler call you are sure of, or leave
  that detail out.

Keep everything that works. Reply with the complete corrected document in
the same envelope, not only the changed lines.
''';
}

/// Whether [bytes] are an Office file rather than a page: all three formats
/// are ZIP archives.
bool isOfficeFile(List<int> bytes) =>
    bytes.length > 4 &&
    bytes[0] == 0x50 &&
    bytes[1] == 0x4b &&
    bytes[2] == 3 &&
    bytes[3] == 4;

/// The document runner can't take a job; the message is shown as is.
class DocumentRunnerUnavailable implements Exception {
  const DocumentRunnerUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A finished file with its pages drawn.
class DocumentBuild {
  const DocumentBuild({
    required this.file,
    required this.pages,
    required this.dpi,
    this.facts = const {},
    this.report = const {},
  });

  /// The Office file, as base64.
  final String file;

  /// Each page's name (a sheet's own name, or `Page 2`) and its JPEG, as
  /// base64.
  final List<({String name, String jpeg})> pages;

  /// Dots per inch the pages were drawn at.
  final int dpi;

  /// Counts of what the file holds, such as `charts`.
  final Map<String, int> facts;

  /// What `luma_tools.py` says about a file built from tool calls: its
  /// outline, warnings, text and colours. Empty for any other file.
  final Map<String, dynamic> report;

  static bool _isBase64(String text) {
    try {
      return base64.decode(text).isNotEmpty && !text.contains('%');
    } on FormatException {
      return false;
    }
  }

  /// The runner's result, or null when it isn't one. Nothing in it is
  /// trusted to be safe to put in a page.
  static DocumentBuild? parse(Map<String, dynamic> j) {
    final file = j['file'];
    final pages = j['pages'];
    if (file is! String || !_isBase64(file) || pages is! List) {
      return null;
    }
    final parsed = [
      for (final p in pages.take(60))
        if (p case {'name': final String name, 'jpeg': final String jpeg}
            when _isBase64(jpeg))
          (name: name.length > 60 ? name.substring(0, 60) : name, jpeg: jpeg),
    ];
    // A file just started with luma's tools has nothing to show yet.
    if (parsed.isEmpty && j['report'] is! Map) return null;
    final dpi = j['dpi'];
    return DocumentBuild(
      file: file,
      pages: parsed,
      dpi: dpi is int && dpi >= 48 && dpi <= 600 ? dpi : 130,
      facts: {
        if (j['facts'] case final Map<dynamic, dynamic> facts)
          for (final e in facts.entries)
            if (_factLabels.containsKey(e.key) && e.value is int)
              e.key as String: e.value as int,
      },
      report: j['report'] is Map<String, dynamic>
          ? j['report'] as Map<String, dynamic>
          : const {},
    );
  }
}

const _factLabels = {
  'sheets': ('sheet', 'sheets'),
  'slides': ('slide', 'slides'),
  'charts': ('chart', 'charts'),
  'tables': ('table', 'tables'),
  'formulas': ('formula', 'formulas'),
  'images': ('picture', 'pictures'),
  'notes': ('slide with notes', 'slides with notes'),
};

/// luma-sync's side of the folder it shares with the document runner:
/// `<id>.job.json` goes in, `<id>.result.json` comes out, and `status.json`
/// is the runner's heartbeat.
class DocumentRunner {
  DocumentRunner(
    this.dir, {
    this.timeout = const Duration(minutes: 10),
    this.pollEvery = const Duration(milliseconds: 500),
  });

  final String dir;

  /// How long one job may take, the wait behind other jobs included.
  final Duration timeout;
  final Duration pollEvery;

  static const _stale = Duration(minutes: 2);

  /// Why no job can be taken now, or null when one can.
  Future<String?> refusal() async {
    final status = await _readJson('$dir/status.json');
    final at = status?['updatedAtMs'];
    if (at is int &&
        DateTime.now().millisecondsSinceEpoch - at < _stale.inMilliseconds) {
      return null;
    }
    return 'The document runner isn\'t running. Its first start downloads '
        'LibreOffice, which takes a few minutes; to start it by hand, run '
        '`docker compose up -d --build document-runner` in server/.';
  }

  /// Builds an [ext] file from a Python [script], or takes a finished
  /// [file], and draws its pages. Throws [ArgumentError] when the script or
  /// file is at fault and [DocumentRunnerUnavailable] when the runner is.
  Future<DocumentBuild> build({
    required String ext,
    String? script,
    List<int>? file,
  }) =>
      _job({
        'ext': ext,
        if (script != null) 'script': script,
        if (file != null) 'file': base64.encode(file),
      });

  /// Builds an [ext] file from a model's tool [calls] (see
  /// `document_runner/luma_tools.py`). A [preview] has smaller pictures.
  /// Throws [ArgumentError] when a call is at fault.
  Future<DocumentBuild> buildWithTools({
    required String ext,
    required Map<String, dynamic> theme,
    required List<Map<String, dynamic>> calls,
    bool preview = false,
  }) =>
      _job({
        'ext': ext,
        'tools': {'theme': theme, 'calls': calls},
        if (preview) 'preview': true,
      });

  Future<DocumentBuild> _job(Map<String, Object> content) async {
    if (await refusal() case final message?) {
      throw DocumentRunnerUnavailable(message);
    }
    final id = [
      for (final b in randomBytes(10)) b.toRadixString(16).padLeft(2, '0'),
    ].join();
    final job = File('$dir/$id.job.json');
    final result = File('$dir/$id.result.json');
    final tmp = File('$dir/.$id.job.tmp');
    await tmp.writeAsString(jsonEncode(content), flush: true);
    await tmp.rename(job.path);
    try {
      final deadline = DateTime.now().add(timeout);
      while (true) {
        final j = await _readJson(result.path);
        if (j != null) return _read(j);
        if (DateTime.now().isAfter(deadline)) {
          throw DocumentRunnerUnavailable('The document runner sent nothing '
              'back within ${timeout.inMinutes} minutes.');
        }
        await Future<void>.delayed(pollEvery);
      }
    } finally {
      for (final f in [job, result]) {
        try {
          await f.delete();
        } on FileSystemException {
          // Never written, or already gone.
        }
      }
    }
  }

  static DocumentBuild _read(Map<String, dynamic> j) {
    final error = j['error'];
    if (j['state'] == 'failed') {
      final trace = j['trace'];
      throw DocumentScriptError(
          error is String ? error : 'The document could not be built.',
          trace is String ? trace : '');
    }
    final build = j['state'] == 'done' ? DocumentBuild.parse(j) : null;
    if (build == null) {
      throw DocumentRunnerUnavailable(
          error is String ? error : 'The document runner sent a bad result.');
    }
    return build;
  }

  static Future<Map<String, dynamic>?> _readJson(String path) async {
    try {
      final decoded = jsonDecode(await File(path).readAsString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }
}

/// The viewer page a finished file is stored as. It is self-contained and
/// carries the file itself in `#luma-document`, where the app's "Open in
/// Excel" button finds it (`document_file.dart`).
String renderDocumentPage(String kind, DocumentBuild build) {
  final test = documentBenchmarks[kind]!;
  const escape = HtmlEscape();
  final sheets = test.ext == 'xlsx';
  final facts = [
    if (!build.facts.containsKey('sheets') &&
        !build.facts.containsKey('slides'))
      build.pages.length == 1 ? '1 page' : '${build.pages.length} pages',
    for (final e in _factLabels.entries)
      if (build.facts[e.key] case final n? when n > 0)
        '$n ${n == 1 ? e.value.$1 : e.value.$2}',
  ];
  final pages = StringBuffer();
  final tabs = StringBuffer();
  for (final (i, page) in build.pages.indexed) {
    final name = escape.convert(page.name);
    pages.write('<figure${sheets && i > 0 ? ' hidden' : ''}>'
        '<img alt="$name" src="data:image/jpeg;base64,${page.jpeg}">'
        '</figure>');
    if (sheets) {
      tabs.write('<button type="button" role="tab" '
          'aria-selected="${i == 0}">$name</button>');
    }
  }
  final accent = switch (test.ext) {
    'xlsx' => '#1d8a55',
    'pptx' => '#d0562f',
    _ => '#3570d4',
  };
  return '''<!DOCTYPE html><html lang="en" class="${test.ext}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'unsafe-inline'">
<title>${test.label}</title>
<style>
*{box-sizing:border-box}
html,body{height:100%;margin:0}
body{display:flex;flex-direction:column;background:#23262e;color:#eef1f7;font:14px/1.4 system-ui,"Segoe UI",sans-serif}
header{display:flex;align-items:center;gap:12px;padding:8px 14px;background:#191c22;border-bottom:1px solid #353a45}
.badge{flex:none;width:28px;height:28px;border-radius:6px;background:$accent;color:#fff;font-weight:700;display:grid;place-items:center}
.facts{flex:1;min-width:0;color:#b4bac7;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.zoom{flex:none;display:flex;gap:4px}
button{font:inherit;color:inherit;background:#2c313b;border:1px solid #414754;border-radius:6px;min-width:34px;height:32px;padding:0 9px;cursor:pointer}
button:hover{background:#373d49}
button:focus-visible{outline:2px solid #9db9f5;outline-offset:-2px}
main{flex:1;min-height:0;overflow:auto;padding:20px}
figure{margin:0 auto 20px;width:max-content}
figure[hidden]{display:none}
img{display:block;background:#fff;box-shadow:0 2px 14px #0007}
nav{flex:none;display:flex;gap:2px;overflow-x:auto;background:#191c22;border-top:1px solid #353a45;padding:0 10px}
nav button{flex:none;border:0;border-radius:0;background:none;height:38px;color:#b4bac7;border-top:3px solid transparent;padding:0 14px}
nav button[aria-selected=true]{color:#fff;border-top-color:$accent;background:#2c313b}
.xlsx main{padding:0;background:#fff}
.xlsx figure{margin:0}
.xlsx img{box-shadow:none}
.banner header,.banner nav{display:none}
.banner main{overflow:hidden}
.banner.docx main{display:flex;gap:26px;justify-content:center;align-items:flex-start;padding:30px}
.banner.docx figure{margin:0}
.banner.pptx main{padding:0}
.banner figure:nth-child(n+4){display:none}
</style></head><body>
<header><span class="badge" aria-hidden="true">${test.ext == 'xlsx' ? 'X' : test.app[0]}</span>
<span class="facts">${facts.join(' · ')}</span>
<span class="zoom"><button type="button" id="out" aria-label="Zoom out">−</button><button type="button" id="fit">Fit</button><button type="button" id="in" aria-label="Zoom in">+</button></span></header>
<main tabindex="0">$pages</main>
${sheets ? '<nav role="tablist" aria-label="Sheets">$tabs</nav>' : ''}
<script type="application/octet-stream" id="luma-document" data-ext="${test.ext}">${build.file}</script>
<script>
(() => {
  const main = document.querySelector('main');
  const figures = [...main.children];
  const tabs = [...document.querySelectorAll('nav button')];
  const sheets = $sheets;
  const slides = ${test.ext == 'pptx'};
  const perDot = 96 / ${build.dpi};
  const banner = () => document.documentElement.classList.contains('banner');
  let zoom = 0;
  const natural = img => img.naturalWidth * perDot;
  const fitted = img => {
    if (banner()) {
      return slides || sheets ? main.clientWidth
        : Math.min((main.clientHeight - 60) * img.naturalWidth / img.naturalHeight,
          (main.clientWidth - 112) / 3);
    }
    const room = main.clientWidth - (sheets ? 0 : 40);
    return Math.min(room, slides ? Infinity : Math.max(natural(img), sheets ? 0 : 820));
  };
  const apply = () => {
    for (const img of main.querySelectorAll('img')) {
      img.style.width = (zoom === 0 ? fitted(img) : natural(img) * zoom) + 'px';
    }
  };
  const step = by => {
    const img = main.querySelector('figure:not([hidden]) img');
    const now = zoom || fitted(img) / natural(img);
    zoom = Math.min(4, Math.max(0.15, now * by));
    apply();
  };
  document.getElementById('in').onclick = () => step(1.2);
  document.getElementById('out').onclick = () => step(1 / 1.2);
  document.getElementById('fit').onclick = () => { zoom = 0; apply(); };
  tabs.forEach((tab, at) => {
    tab.onclick = () => {
      figures.forEach((figure, i) => { figure.hidden = i !== at; });
      tabs.forEach((t, i) => t.setAttribute('aria-selected', i === at));
      main.scrollTo(0, 0);
      apply();
    };
  });
  window.addEventListener('resize', apply);
  window.lumaDocumentBanner = () => {
    document.documentElement.classList.add('banner');
    apply();
  };
  Promise.all([...main.querySelectorAll('img')].map(img => img.decode().catch(() => {}))).then(() => {
    apply();
    document.documentElement.dataset.ready = 'true';
  });
})();
</script>
</body></html>''';
}
