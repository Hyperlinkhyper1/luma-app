part of '../tool_benchmarks.dart';

/// The help a model gets to finish the job. It measures the files against what
/// the brief itself asks for in numbers, and against the theme. It never says
/// anything about the facts in them: whether the late changes were worked
/// through is for `checks.dart` to find out, and stays the model's own work.
extension ToolHelp on ToolWorkspace {
  /// What the brief asks for that the files, all of them there, don't have
  /// yet: one line each, with what was measured.
  List<String> get shortfalls {
    if (!holdsToBrief) return const [];
    ToolFile? first(Set<String> ext) => files.values.where((f) => ext.contains(f.ext) && !f.empty).firstOrNull;
    int fact(ToolFile f, String name) => ((f.report['facts'] as Map?)?[name] as num?)?.toInt() ?? 0;
    final out = <String>[];
    if (first({'docx'}) case final doc?) {
      final pages = doc.build?.pages.length ?? 0;
      if (pages < 8 || pages > 16) out.add('${doc.name} has $pages pages; the brief asks for 8 to 16.');
      if (fact(doc, 'charts') < 2) out.add('${doc.name} has ${fact(doc, 'charts')} charts; the brief asks for at least two (a block of type chart).');
      if (fact(doc, 'drawings') < 2) out.add('${doc.name} has ${fact(doc, 'drawings')} drawings; the brief asks for at least two (a block of type drawing).');
    }
    if (first({'xlsx'}) case final sheet?) {
      final sheets = fact(sheet, 'sheets'), formulas = fact(sheet, 'formulas');
      if (sheets < 5) out.add('${sheet.name} has $sheets sheets; the brief asks for at least five.');
      if (fact(sheet, 'charts') < 3) out.add('${sheet.name} has ${fact(sheet, 'charts')} charts; the brief asks for at least three (charts of edit_sheet).');
      if (formulas < 20) out.add('${sheet.name} has only $formulas formulas; the brief wants every total, share and result to be a live one.');
      final errors = sheet.report['errors'] as List? ?? const [];
      if (errors.isNotEmpty) out.add('${sheet.name} has formulas that give an error: ${errors.take(6).join('; ')}.');
    }
    if (first({'pptx'}) case final deck?) {
      final slides = fact(deck, 'slides');
      if (slides < 10 || slides > 14) out.add('${deck.name} has $slides slides; the brief asks for 10 to 14.');
      if (fact(deck, 'notes') < slides) out.add('${deck.name} has speaker notes on ${fact(deck, 'notes')} of its $slides slides; the brief asks for them on every slide.');
      if (fact(deck, 'charts') < 3) out.add('${deck.name} has ${fact(deck, 'charts')} native charts; the brief asks for at least three (elements of type chart).');
    }
    if (first({'mp4'}) case final film?) {
      final seconds = film.film?.seconds ?? film.scenes.fold<double>(0, (sum, s) => sum + (s['seconds'] as double));
      if (seconds < 25 || seconds > 45) out.add('${film.name} lasts ${seconds.toStringAsFixed(1)} seconds; the brief asks for 25 to 45.');
      final still = film.film?.stillSeconds ?? 0;
      if (still > 0) out.add('In ${film.name} nothing moves in $still of its seconds; the brief asks for motion in every one. Let something drift, roll or sail in every scene, from its first frame to its last.');
    }
    final made = files.values.where((f) => !f.empty).toList();
    final wrong = {for (final f in made) f.name: _themeGap(f)}..removeWhere((_, gap) => gap.isEmpty);
    for (final gap in wrong.values.toSet()) {
      out.add('The theme of ${wrong.keys.where((n) => wrong[n] == gap).join(', ')} is not the one in the brand source: $gap. Put it right with set_theme.');
    }
    for (final f in made) {
      final used = colorsUsedIn(f);
      final other = used.keys.where((c) => !isBrandTint(c)).toList()..sort((a, b) => used[b]!.compareTo(used[a]!));
      final total = used.values.fold(0, (a, b) => a + b);
      if (other.fold(0, (a, c) => a + used[c]!) <= total * .05) continue;
      out.add('${f.name} uses colours that are not the brand\'s: ${other.take(6).map((c) => '#$c').join(', ')}. Use the theme\'s colours and tints of them.');
    }
    final warned = made.where((f) => f.office && (f.report['openWarnings'] as List? ?? const []).isNotEmpty).toList();
    if (warned.fold(0, (a, f) => a + (f.report['openWarnings'] as List).length) > 2) {
      for (final f in warned) {
        out.add('${f.name} still has layout warnings: ${(f.report['openWarnings'] as List).take(5).join('; ')}.');
      }
    }
    return out;
  }

  /// How the theme of [file] differs from the brand source, or empty.
  static String _themeGap(ToolFile file) {
    final has = file.colors.values.toSet();
    final colors = [
      for (final e in _brandColors.entries)
        if (!has.contains(e.value)) e.key,
    ];
    bool same(Object? a, String b) => '$a'.trim().toLowerCase() == b.toLowerCase();
    return [
      if (colors.isNotEmpty) 'it lacks ${colors.join(', ')}',
      if (!same(file.theme['heading_font'], _brand.heading)) 'its heading_font is ${file.theme['heading_font']}',
      if (!same(file.theme['body_font'], _brand.body)) 'its body_font is ${file.theme['body_font']}',
    ].join(', ');
  }

  /// Renders the film when its newest scenes haven't been: only then is it
  /// known whether something moves in all of it.
  Future<void> _measureFilm() async {
    for (final file in files.values) {
      if (file.ext != 'mp4' || file.empty || file.film != null) continue;
      try {
        final film = await this.film.render(theme: file.theme, scenes: file.scenes);
        if (film.mp4 != null) file.film = film;
      } on DocumentRunnerUnavailable {
        // The end of the run renders it again, and says so if it can't.
      }
    }
  }

  /// The theme [sent] for [file]. Names its old one had stay known, as the
  /// file's content may use them.
  static Map<String, dynamic> _newTheme(ToolFile file, Map<String, dynamic> sent) {
    final fresh = ToolWorkspace._theme(sent);
    final names = {for (final c in fresh['colors'] as List) '${(c as Map)['name']}'.trim().toLowerCase()};
    return {
      ...fresh,
      'colors': [
        ...fresh['colors'] as List,
        for (final c in file.theme['colors'] as List)
          if (!names.contains('${(c as Map)['name']}'.trim().toLowerCase())) c,
      ],
    };
  }

  /// Gives [file] another theme and draws it again with it.
  Future<({String text, String? file, int? version, String label})> _retheme(ToolFile file, Map<String, dynamic> sent) async {
    final theme = _newTheme(file, sent), before = file.theme;
    file.theme = theme;
    int? version;
    try {
      if (file.office) {
        final build = await _build(file, file.calls);
        file
          ..build = build
          ..report = build.report;
        version = recorder.version(file.name, file.empty ? const [] : build.pages).version;
      } else if (file.image && !file.empty) {
        version = (await _image(file, {'code': file.content, 'width': file.imageWidth, 'height': file.imageHeight})).version;
      } else if (file.ext == 'mp4' && !file.empty) {
        version = (await _film(file, {'action': 'replace', 'at': 0, 'count': file.scenes.length, 'scenes': file.scenes})).version;
      }
    } catch (_) {
      file.theme = before;
      rethrow;
    }
    final gap = holdsToBrief ? _themeGap(file) : '';
    return (
      text: '${file.name} has the new theme.${gap.isEmpty ? '' : ' It still differs from the brand source: $gap.'}',
      file: file.name,
      version: version,
      label: 'Set the theme of ${file.name}',
    );
  }
}

const _themeShape = '{"colors": [{"name": "…", "value": "#……"}, … every colour of the brand source], '
    '"heading_font": "…", "body_font": "…"}';

final _brandColors = {
  for (final e in ((jsonDecode(toolBenchmarkSources['brand']!.text) as Map)['colors'] as Map).entries)
    '${e.key}': '${e.value}'.substring(1).toUpperCase(),
};

/// How often each colour is used in [file].
Map<String, int> colorsUsedIn(ToolFile file) {
  if (file.office) {
    return {
      for (final e in (file.report['colors'] as Map? ?? const {}).entries) '${e.key}': (e.value as num).toInt(),
    };
  }
  final used = <String, int>{};
  final source = file.ext == 'mp4' ? file.scenes.map((s) => s['code']).join('\n') : file.content;
  for (final m in RegExp(r'#([0-9a-fA-F]{6})\b').allMatches(source)) {
    final c = m[1]!.toUpperCase();
    used[c] = (used[c] ?? 0) + 1;
  }
  return used;
}

/// Checks a resumed run can't or mustn't be helped with: what already
/// happened, and mistakes in the facts, which are the model's own result. A
/// run that only failed these is finished.
const _settledChecks = {
  'Read every source before starting',
  'At least 90% of calls worked',
  'Worked out the corrected 2032 revenue',
  'Asks for the corrected amount',
  'None of the replaced figures left',
  'Tagline word for word',
};

/// Whether going on with a run can still put the check [label] right.
bool toolCheckMendable(String label) => !_settledChecks.contains(label);

final _garbledCall = RegExp(
    r'invalid tool (generation|call)|tool_use_failed|malformed[ _](function|tool)[ _]call|'
    r'failed to (call a function|generate|parse)[^.]{0,40}(tool|function)',
    caseSensitive: false);

/// Whether a provider's [error] says the model's own tool call came out
/// broken. The same request mostly goes well the next time.
bool toolCallGarbled(String error) => _garbledCall.hasMatch(error);

/// The most output tokens a refusal says a request may ask for, or null.
int? toolOutputLimit(String error) {
  if (!RegExp(r'max[_ ]?(output[_ ]?|completion[_ ]?)?tokens', caseSensitive: false).hasMatch(error)) return null;
  final m = RegExp(
          r'(?:max_model_len\S*?=|cannot be greater than|at most|less than or equal to|<=|maximum (?:allowed )?(?:value )?(?:is|of))\s*(?:max_total_tokens=)?(\d{3,7})\b',
          caseSensitive: false)
      .firstMatch(error);
  return m == null ? null : int.parse(m[1]!);
}

/// The tools with every large schema that comes back a second time replaced
/// by a pointer to the first, for a deployment whose quota they would fill.
List<Map<String, Object>> compactToolDefinitions() {
  final seen = <String, String>{};
  Object? walk(Object? value, String path) {
    if (value is List) return [for (final v in value) walk(v, path)];
    if (value is! Map) return value;
    if (value['type'] == 'array' || value['type'] == 'object') {
      final name = path.split('.').last;
      final text = jsonEncode(value);
      final first = text.length > 700 && const {'elements', 'blocks', 'chart', 'style', 'columns'}.contains(name) ? seen[name] : null;
      if (first != null) {
        return {
          'type': value['type'],
          if (value['type'] == 'array') 'items': {'type': 'object'},
          'description': 'Takes the same as $first.',
        };
      }
      if (text.length > 700) seen[name] = path;
    }
    return {
      for (final e in value.entries)
        '${e.key}': walk(e.value, const {'properties', 'items', 'function', 'parameters'}.contains(e.key) ? path : '$path.${e.key}'),
    };
  }

  return [
    for (final t in benchmarkToolDefinitions())
      (walk(t, '${(t['function'] as Map)['name']}') as Map).cast<String, Object>(),
  ];
}

extension ToolGuidance on ToolBenchmarkRun {
  /// Adds [note] to the end of the conversation, as the user's words.
  void _tell(String note) {
    if (messages.last['role'] == 'user') {
      messages.last = {...messages.last, 'content': '${messages.last['content']}\n\n$note'};
    } else {
      messages.add({'role': 'user', 'content': note});
    }
  }

  /// What is still to do after the model asked to finish.
  String get _leftToDo {
    final left = workspace.shortfalls;
    return left.isEmpty ? '' : 'What the files still lack:\n${left.map((l) => '- $l').join('\n')}\n';
  }

  /// Leaves only the job itself and where it stands: the last way on for a
  /// model whose conversation no longer fits or no longer works. The files
  /// hold everything that was made. False when there was nothing else.
  bool _startOver() {
    if (messages.length <= 3) return false;
    messages.removeRange(1, messages.length);
    messages.add({'role': 'user', 'content': prompt});
    _tell('You have been working on this job for a while. The conversation about it was cleared to make room, '
        'and everything in the files is still there. Read a source again when you need it, one in each reply, and '
        'use look_at_file before you change a file.\n$standing');
    return true;
  }

  /// Tells a model whose replies haven't changed a file for a while exactly
  /// how to make the next one.
  void _coach() {
    final empty = workspace.files.values.where((f) => f.empty).firstOrNull;
    final String how;
    if (!scaleDown) {
      how = empty != null
          ? 'Fill ${empty.name} now, with one small part in one call.'
          : 'Make the next missing file now: create_file with file and theme $_themeShape, then one small call that fills it.';
    } else if (empty == null) {
      how = 'Make the next missing file with one step, written exactly like this, with your own file name and the '
          'values of the brand source:\n\n### Step\nUse create_file to create longitude-plan.docx.\n```\n$_themeShape\n```';
    } else {
      final (tool, block) = switch (empty.ext) {
        'docx' => ('edit_document on ${empty.name} to append', '[{"type": "heading", "text": "…"}, {"type": "paragraph", "text": "…"}]'),
        'pptx' => ('edit_slides on ${empty.name} to append', '[{"title": "…", "background": "…", "elements": [{"type": "text", "x": 1, "y": 1, "w": 8, "h": 1, "text": "…"}], "notes": "…"}]'),
        'xlsx' => ('edit_sheet on ${empty.name} for the sheet Finance', '{"cells": [{"at": "B2", "rows": [["Year", "Revenue"], ["…", "…"]]}]}'),
        'png' => ('draw_image on ${empty.name}', '… the JavaScript that draws it …'),
        'glb' => ('build_model on ${empty.name}', 'import bpy\n… the rest of the script …'),
        'mp4' => ('edit_film on ${empty.name} to append a scene with the name Dawn, 8 seconds long', '… the JavaScript that draws the scene …'),
        _ => ('write_file on ${empty.name}', '… the complete file …'),
      };
      how = 'Fill ${empty.name} with one step, written like this, with your own content:\n\n### Step\nUse $tool.\n```\n$block\n```';
    }
    _tell('Your last replies did not change any file.${lastFailure.isEmpty ? '' : lastFailure} $how\n\n$standing');
  }
}
