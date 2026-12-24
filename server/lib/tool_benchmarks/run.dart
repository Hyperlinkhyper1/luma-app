part of '../tool_benchmarks.dart';

/// One reply of the model under test.
class ToolTurn {
  const ToolTurn({
    this.content = '',
    this.calls = const [],
    this.reasoningDetails = const [],
    this.reasoningContent = '',
    this.responseItems = const [],
    this.finishReason,
    this.usage = const AiCallUsage(),
  });

  final String content;

  /// As the API wants them back: `{id, type, function: {name, arguments}}`.
  final List<Map<String, dynamic>> calls;

  /// The reasoning a provider wants returned with the tool results.
  final List<Map<String, dynamic>> reasoningDetails;
  final String reasoningContent;

  /// Everything a Responses API reply put out, in order and ready to go back.
  final List<Map<String, dynamic>> responseItems;
  final String? finishReason;
  final AiCallUsage usage;
}

/// The upstream failed on its own end; the same turn is asked for again.
class ToolTurnRetry implements Exception {
  const ToolTurnRetry(this.message, {this.wait, this.garbled = false, this.rateLimited = false});
  final String message;
  final Duration? wait;

  /// The upstream answered 429. Without a [wait] it asked for more time than
  /// is worth waiting, such as until tomorrow's free requests.
  final bool rateLimited;

  /// The model's own tool call came out broken, so it can be told.
  final bool garbled;
  @override
  String toString() => message;
}

/// The upstream won't take the request, and asking again won't change that.
class ToolModelRefused implements Exception {
  const ToolModelRefused(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Reads one streamed chat completion or Responses API reply, telling
/// [recorder] what arrives when.
class ToolTurnAccumulator {
  ToolTurnAccumulator(this.recorder);

  final ReplayRecorder recorder;
  final _content = StringBuffer();
  final _reasoning = StringBuffer();
  final _calls = <int, ({Map<String, dynamic> call, StringBuffer args, int id})>{};
  final _details = <String, Map<String, dynamic>>{};
  final _items = <int, Map<String, dynamic>>{};
  String? _finish;
  AiCallUsage usage = const AiCallUsage();
  String? error;
  int? errorCode;
  bool done = false;

  void addLine(String line) {
    if (!line.startsWith('data:')) return;
    final data = line.substring(5).trim();
    if (data.isEmpty) return;
    if (data == '[DONE]') {
      done = true;
      return;
    }
    final Object? chunk;
    try {
      chunk = jsonDecode(data);
    } on FormatException {
      return;
    }
    if (chunk is! Map) return;
    if (chunk['type'] case final String type when type == 'error' || type.startsWith('response.')) {
      _addResponseEvent(type, chunk);
      return;
    }
    if (chunk['error'] case final err?) {
      error = err is Map ? '${err['message'] ?? err['code'] ?? 'Upstream error'}' : '$err';
      if (err is Map) errorCode = int.tryParse('${err['code']}');
    }
    if (chunk['usage'] is Map) usage = AiCallUsage.parse(data);
    final choices = chunk['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) return;
    final choice = choices.first as Map;
    if (choice['finish_reason'] is String) _finish = choice['finish_reason'] as String;
    final delta = choice['delta'];
    if (delta is! Map) return;
    recorder.firstToken();
    // OpenRouter sends the same thinking as both `reasoning` and details.
    final thought = delta['reasoning'] ?? delta['reasoning_content'];
    if (thought is String) {
      recorder.thought(thought);
      if (delta['reasoning_content'] is String) _reasoning.write(thought);
    }
    if (delta['reasoning_details'] case final List details) {
      details.whereType<Map<String, dynamic>>().forEach(_addDetail);
    }
    if (delta['content'] case final String text) {
      _content.write(text);
      recorder.wrote(text);
    }
    if (delta['tool_calls'] case final List calls) {
      for (final (i, part) in calls.indexed) {
        if (part is Map) _addCall(part['index'] is int ? part['index'] as int : i, part);
      }
    }
  }

  void _addResponseEvent(String type, Map event) {
    final index = event['output_index'] is int ? event['output_index'] as int : 0;
    final delta = event['delta'];
    switch (type) {
      case 'response.output_item.added' || 'response.output_item.done':
        final item = event['item'];
        if (item is! Map<String, dynamic>) return;
        recorder.firstToken();
        _items[index] = item;
        if (item['type'] != 'function_call') return;
        final known = _calls[index];
        if (known == null || known.args.isEmpty) {
          _addCall(index, {
            'id': item['call_id'],
            'function': {'name': item['name'], 'arguments': item['arguments']},
          });
        }
      case 'response.function_call_arguments.delta' when delta is String:
        _addCall(index, {
          'function': {'arguments': delta},
        });
      case 'response.output_text.delta' || 'response.refusal.delta' when delta is String:
        _content.write(delta);
        recorder.wrote(delta);
      case 'response.reasoning_summary_text.delta' when delta is String:
        recorder.thought(delta);
      case 'response.completed' || 'response.incomplete' || 'response.failed':
        final response = event['response'];
        if (response is Map) {
          usage = AiCallUsage.parse(jsonEncode(response));
          if (response['error'] case final Map err) _responseError(err);
        }
        _finish = switch (type) {
          'response.completed' => 'stop',
          'response.failed' => 'error',
          _ => response is Map && response['incomplete_details'] is Map && response['incomplete_details']['reason'] == 'content_filter' ? 'content_filter' : 'length',
        };
        if (_finish == 'error') error ??= 'Upstream error';
        done = true;
      case 'error':
        _responseError(event['error'] is Map ? event['error'] as Map : event);
    }
  }

  void _responseError(Map err) {
    error = '${err['message'] ?? err['code'] ?? 'Upstream error'}';
    errorCode = int.tryParse('${err['code']}');
  }

  /// The reply's items as the next request takes them. Their ids name things
  /// OpenAI only knows when it stores replies, and reasoning it never acted on
  /// (a reply cut off while thinking) is refused.
  List<Map<String, dynamic>> get _responseItems {
    final out = <Map<String, dynamic>>[];
    for (final index in [..._items.keys]..sort()) {
      final item = {..._items[index]!}
        ..remove('id')
        ..remove('status');
      switch (item['type']) {
        case 'reasoning' when item['encrypted_content'] == null:
          continue;
        case 'function_call':
          final args = _calls[index]!.args;
          item['arguments'] = args.isEmpty ? '{}' : args.toString();
        case 'message' when (item['content'] as List?)?.isEmpty ?? true:
          continue;
      }
      out.add(item);
    }
    while (out.isNotEmpty && out.last['type'] == 'reasoning') {
      out.removeLast();
    }
    return out;
  }

  /// Pieces of one reasoning block share an index and type; their text joins.
  void _addDetail(Map<String, dynamic> part) {
    final key = '${part['index']}/${part['type']}/${part['index'] == null ? _details.length : ''}';
    final known = _details[key];
    if (known == null) {
      _details[key] = {...part};
      return;
    }
    for (final e in part.entries) {
      if (const {'text', 'summary', 'data'}.contains(e.key) && e.value is String) {
        known[e.key] = '${known[e.key] ?? ''}${e.value}';
      } else if (e.value != null) {
        known[e.key] = e.value;
      }
    }
  }

  void _addCall(int index, Map part) {
    final function = part['function'] is Map ? part['function'] as Map : const {};
    // Some servers give every call index 0 and only tell them apart by id.
    var at = index;
    final known = _calls[at];
    if (known != null && part['id'] is String && (part['id'] as String).isNotEmpty && known.call['id'] != part['id'] && function['name'] is String) {
      at = _calls.keys.reduce(math.max) + 1;
    } else if (known == null && _calls.isNotEmpty && part['id'] == null && function['name'] == null) {
      at = _calls.keys.last;
    }
    final entry = _calls.putIfAbsent(
        at,
        () => (
              call: {
                'id': part['id'] is String && (part['id'] as String).isNotEmpty ? part['id'] : 'call_${recorder.calls.length}',
                'type': 'function',
              },
              args: StringBuffer(),
              id: recorder.call(name: function['name'] is String ? function['name'] as String : null),
            ));
    // Gemini's thought signature has to come back with the call.
    if (part['extra_content'] != null) entry.call['extra_content'] = part['extra_content'];
    if (function['name'] case final String name when name.isNotEmpty) {
      entry.call['name'] = name;
      recorder.calls[entry.id]['name'] = name;
    }
    final args = function['arguments'];
    if (args is String) {
      entry.args.write(args);
    } else if (args is Map) {
      entry.args.write(jsonEncode(args));
    }
    recorder.arguments(entry.id, entry.args.length);
  }

  /// Which recorded call each of [turn]'s calls is.
  List<int> get recorded => [for (final c in _calls.values) c.id];

  ToolTurn get turn => ToolTurn(
        content: _content.toString(),
        calls: [
          for (final c in _calls.values)
            {
              'id': c.call['id'],
              'type': 'function',
              if (c.call['extra_content'] != null) 'extra_content': c.call['extra_content'],
              'function': {
                'name': c.call['name'] ?? '',
                'arguments': c.args.isEmpty ? '{}' : c.args.toString(),
              },
            },
        ],
        reasoningDetails: [..._details.values],
        reasoningContent: _reasoning.toString(),
        responseItems: _responseItems,
        finishReason: _finish,
        usage: usage,
      );
}

/// What a film's scenes look like, or why they don't run.
class FilmRender {
  const FilmRender({this.stills = const [], this.errors = const [], this.mp4, this.seconds = 0, this.stillSeconds = 0});

  /// JPEGs as base64, [FilmRenderer.stillsPerScene] for each asked scene.
  final List<String> stills;
  final List<({int scene, String message})> errors;

  /// The finished film, as base64.
  final String? mp4;
  final double seconds;

  /// How many of its seconds nothing moved in.
  final int stillSeconds;
}

/// Turns a film's scenes into pictures or an MP4, in the isolated renderer
/// (`tool/film_render.mjs`), where a model's code can reach nothing.
class FilmRenderer {
  FilmRenderer(this.endpoint);

  final Uri endpoint;
  static const stillsPerScene = 3;

  Future<FilmRender> render(
      {required Map<String, Object?> theme,
      required List<Map<String, dynamic>> scenes,
      List<int>? only}) async {
    final j = await _askRenderer(endpoint, {'theme': theme, 'scenes': scenes, if (only != null) 'stills': only}, 'make the film');
    bool base64Only(Object? s) => s is String && RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(s);
    return FilmRender(
      stills: [
        for (final s in j['stills'] as List? ?? const [])
          if (base64Only(s)) s as String,
      ],
      errors: [
        for (final e in j['errors'] as List? ?? const [])
          if (e is Map) (scene: (e['scene'] as num?)?.toInt() ?? 0, message: '${e['message']}'),
      ],
      mp4: base64Only(j['mp4']) ? j['mp4'] as String : null,
      seconds: (j['seconds'] as num?)?.toDouble() ?? 0,
      stillSeconds: (j['stillSeconds'] as num?)?.toInt() ?? 0,
    );
  }
}

/// What a rendered .png image looks like, or why it failed.
class ImageRender {
  const ImageRender({this.png, this.jpeg, this.width = 1920, this.height = 1080, this.error});

  /// Full-resolution lossless PNG as base64.
  final String? png;

  /// Preview JPEG as base64 for the replay timeline.
  final String? jpeg;
  final int width;
  final int height;
  final String? error;
}

/// Turns a 2D canvas script into a .png image in the isolated renderer
/// (`tool/film_render.mjs` via POST /image).
class ImageRenderer {
  ImageRenderer(this.endpoint);

  final Uri endpoint;

  Future<ImageRender> render({
    required Map<String, Object?> theme,
    required int width,
    required int height,
    required String code,
  }) async {
    final j = await _askRenderer(endpoint, {'theme': theme, 'width': width, 'height': height, 'code': code}, 'draw the image');
    bool base64Only(Object? s) => s is String && RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(s);
    return ImageRender(
      png: base64Only(j['png']) ? j['png'] as String : null,
      jpeg: base64Only(j['jpeg']) ? j['jpeg'] as String : null,
      width: (j['width'] as num?)?.toInt() ?? width,
      height: (j['height'] as num?)?.toInt() ?? height,
      error: j['error'] as String?,
    );
  }
}

/// What a Blender 3D model build produced, or why it failed.
class ModelRender {
  const ModelRender({this.glb, this.bytes = 0, this.error});

  /// The finished .glb file as base64.
  final String? glb;
  final int bytes;
  final String? error;
}

/// Runs a Blender 4.5 Python script in the isolated blender-runner container
/// (`server/blender_runner/`) and returns the exported .glb.
class ModelRenderer {
  ModelRenderer(this.folder);

  final BlenderJobFolder folder;
  int _seq = 0;

  Future<ModelRender> build({required String script, required bool Function() stopped}) async {
    final id = 'tb${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_seq++).toRadixString(36)}';
    final cleanId = id.length > 32 ? id.substring(id.length - 32) : id;
    try {
      final bytes = await folder.build(cleanId, script, stopped: stopped, timeout: const Duration(minutes: 4));
      if (bytes == null) return const ModelRender(error: 'Model build was cancelled.');
      return ModelRender(glb: base64.encode(bytes), bytes: bytes.length);
    } on BlenderBuildException catch (e) {
      if (e.scriptFault) return ModelRender(error: e.message);
      throw DocumentRunnerUnavailable(e.message);
    }
  }
}

/// One file the model is making.
class ToolFile {
  ToolFile(this.name, this.title, this.theme);

  final String name;
  final String title;
  Map<String, dynamic> theme;

  String get ext => name.substring(name.lastIndexOf('.') + 1);
  bool get office => const {'docx', 'xlsx', 'pptx'}.contains(ext);
  bool get page => ext == 'svg' || ext == 'html';
  bool get image => ext == 'png';
  bool get model => ext == 'glb';

  /// An Office file is every call made on it; see luma_tools.py.
  final List<Map<String, dynamic>> calls = [];
  List<Map<String, dynamic>> scenes = [];
  List<List<String>> sceneStills = [];
  String content = '';
  int imageWidth = 1920;
  int imageHeight = 1080;
  String? png;
  String? glb;
  int glbBytes = 0;
  Map<String, dynamic> report = const {};
  DocumentBuild? build;
  FilmRender? film;

  /// The version ScaleDown last reviewed, and what it sent back then.
  int? reviewedAt;
  List<String> sentBack = const [];

  bool get empty => office
      ? (report['parts'] as int? ?? 0) == 0
      : (page || image || model)
          ? content.isEmpty
          : scenes.isEmpty;

  Map<String, String> get colors => {
        for (final c in theme['colors'] as List? ?? const [])
          if (c is Map) '${c['name']}'.trim().toLowerCase(): '${c['value']}'.replaceAll('#', '').toUpperCase(),
      };
}

/// The desk the tools work on: carries out calls, keeps the files, and
/// records every state they go through.
class ToolWorkspace {
  ToolWorkspace({
    required this.documents,
    required this.film,
    ImageRenderer? images,
    this.models,
    required this.recorder,
    this.startsFiles = true,
    this.holdsToBrief = true,
    this.stopped,
  }) : images = images ?? ImageRenderer(film.endpoint.resolve('/image'));

  final DocumentRunner documents;
  final FilmRenderer film;
  final ImageRenderer images;
  final ModelRenderer? models;
  final ReplayRecorder recorder;
  final bool Function()? stopped;

  /// Whether a file is started when the first edit of its kind arrives
  /// without a `create_file`: after three long files many models forget that
  /// call, and then everything they make for the last two is lost. Off with
  /// ScaleDown, where a name that isn't there is a call to put right.
  bool startsFiles;

  /// Whether `finish` measures the files against the brief first
  /// ([ToolHelp.shortfalls]).
  final bool holdsToBrief;
  final files = <String, ToolFile>{};
  final read = <String>{};

  /// Which sources had been read when the first file was made.
  Set<String>? readBeforeFirstFile;
  String? summary;
  int _refusedFinishes = 0;
  String? _refusedAt;

  static const maxFiles = 24;
  static final _fileName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9 ._()-]{0,60}\.(docx|xlsx|pptx|svg|html|png|glb|mp4)$');

  /// Carries out one call. The answer is for the model; [file] and
  /// [version] point at what changed.
  Future<({String text, String? file, int? version, String label})> run(String name, Map<String, dynamic> raw) async {
    final tool = benchmarkTools.where((t) => t.name == name).firstOrNull;
    if (tool == null) {
      throw ToolCallError('There is no tool "$name". The tools are: ${benchmarkTools.map((t) => t.name).join(', ')}.', misrouted: true);
    }
    final args = _filledIn(tool, raw);
    for (final r in tool.required) {
      if (args[r] == null && r == 'theme') throw const ToolCallError('theme is missing. It looks like this: $_themeShape');
      if (args[r] == null) throw ToolCallError('$r is missing.', misrouted: !tool.block.contains(r));
    }
    switch (name) {
      case 'list_sources':
        return (
          text: [for (final e in toolBenchmarkSources.entries) '- ${e.key}: ${e.value.about}'].join('\n'),
          file: null,
          version: null,
          label: 'Looked through the sources',
        );
      case 'read_source':
        final source = toolBenchmarkSources['${args['name']}'.trim()];
        if (source == null) {
          throw ToolCallError('There is no source "${args['name']}". There are: ${toolBenchmarkSources.keys.join(', ')}.');
        }
        read.add('${args['name']}'.trim());
        return (text: source.text.trim(), file: null, version: null, label: 'Read the ${'${args['name']}'.trim().replaceAll('-', ' ')} source');
      case 'create_file':
        return _create(args);
      case 'finish':
        return _finish(args);
    }
    final started = _start(name, args['file']);
    final file = started ?? _file(args['file']);
    if (started == null) return _edit(file, name, args);
    final theme = files.values.last.name;
    files[file.name] = file;
    recorder.version(file.name, const []);
    try {
      final done = await _edit(file, name, args);
      return (
        text: '${file.name} didn\'t exist yet, so it was created with the theme of $theme.\n${done.text}',
        file: done.file,
        version: done.version,
        label: done.label,
      );
    } on ToolCallError {
      files.remove(file.name);
      recorder.versions.remove(file.name);
      rethrow;
    }
  }

  /// [raw] with what `create_file` can work out for itself: a title from the
  /// file's name, and the theme the other files have.
  Map<String, dynamic> _filledIn(BenchmarkTool tool, Map<String, dynamic> raw) {
    final args = tidyToolArguments(tool, raw);
    if (tool.name != 'create_file') return args;
    return {
      ...args,
      if ('${args['title'] ?? ''}'.trim().isEmpty) 'title': _titleOf('${args['file']}'.trim()),
      if (args['theme'] == null && files.isNotEmpty) 'theme': files.values.last.theme,
    };
  }

  static String _titleOf(String name) {
    final dot = name.lastIndexOf('.');
    final words = (dot < 0 ? name : name.substring(0, dot)).replaceAll(RegExp(r'[-_]+'), ' ').trim();
    return words.isEmpty ? name : '${words[0].toUpperCase()}${words.substring(1)}';
  }

  Future<({String text, String? file, int? version, String label})> _edit(ToolFile file, String name, Map<String, dynamic> args) async {
    switch (name) {
      case 'set_theme':
        if (args['theme'] is! Map<String, dynamic>) throw const ToolCallError('theme must be an object: $_themeShape');
        return _retheme(file, args['theme'] as Map<String, dynamic>);
      case 'look_at_file':
        return (text: _describe(file), file: file.name, version: null, label: 'Looked at ${file.name}');
      case 'write_file' || 'replace_in_file':
        return _write(file, name, args);
      case 'draw_image':
        return _image(file, args);
      case 'build_model':
        return _model(file, args);
      case 'edit_film':
        return _film(file, args);
      default:
        return _office(file, name, args);
    }
  }

  /// Carries out a call that worked before, without building or recording
  /// anything: the replay already has it.
  Future<void> _again(String name, Map<String, dynamic> raw) async {
    final tool = benchmarkTools.firstWhere((t) => t.name == name);
    final args = _filledIn(tool, raw);
    switch (name) {
      case 'list_sources' || 'look_at_file' || 'finish':
        return;
      case 'read_source':
        read.add('${args['name']}'.trim());
        return;
      case 'create_file':
        final file = '${args['file']}'.trim();
        readBeforeFirstFile ??= {...read};
        files[file] = ToolFile(file, '${args['title']}'.trim(), _theme(args['theme'] as Map<String, dynamic>));
        return;
    }
    final started = _start(name, args['file']);
    final file = started ?? _file(args['file']);
    if (started != null) files[file.name] = file;
    switch (name) {
      case 'set_theme':
        file.theme = ToolHelp._newTheme(file, args['theme'] as Map<String, dynamic>);
      case 'write_file':
        file.content = '${args['content'] ?? ''}';
      case 'replace_in_file':
        file.content = file.content.replaceFirst('${args['find']}', '${args['replace']}');
      case 'draw_image':
        file
          ..content = '${args['code'] ?? ''}'
          ..imageWidth = _int(args['width']) ?? 1920
          ..imageHeight = _int(args['height']) ?? 1080;
      case 'build_model':
        file.content = '${args['script'] ?? ''}';
      case 'edit_film':
        file.scenes = _cut(file.scenes, args).scenes;
      default:
        file.calls.add({...args}..remove('file'));
    }
  }

  static const _fills = {
    'edit_document': {'docx'},
    'edit_sheet': {'xlsx'},
    'edit_slides': {'pptx'},
    'write_file': {'svg', 'html'},
    'draw_image': {'png'},
    'build_model': {'glb'},
    'edit_film': {'mp4'},
  };

  /// The new file [tool] is about to fill, or null when the call has to name
  /// one that is there: because it is, or because another of its kind is and
  /// the name may well be a slip.
  ToolFile? _start(String tool, Object? named) {
    final kinds = _fills[tool];
    final name = '$named'.trim();
    if (!startsFiles || kinds == null || files.isEmpty || files.length >= maxFiles || !_fileName.hasMatch(name)) return null;
    if (!kinds.contains(name.substring(name.lastIndexOf('.') + 1)) || files.values.any((f) => kinds.contains(f.ext))) return null;
    return ToolFile(name, _titleOf(name), files.values.last.theme);
  }

  ToolFile _file(Object? name) {
    final wanted = '$name'.trim().toLowerCase();
    for (final f in files.values) {
      if (f.name.toLowerCase() == wanted) return f;
    }
    throw ToolCallError(files.isEmpty
        ? 'There are no files yet. Make one with create_file first.'
        : 'There is no file "$name". The files are: ${files.keys.join(', ')}. A new file starts with create_file.', misrouted: files.isNotEmpty);
  }

  Future<({String text, String? file, int? version, String label})> _create(Map<String, dynamic> args) async {
    final name = '${args['file']}'.trim();
    if (!_fileName.hasMatch(name)) {
      throw ToolCallError('"$name" is not a file name this tool takes: letters, digits, spaces, - and _, ending in .docx, .xlsx, .pptx, .svg, .html, .png, .glb or .mp4.');
    }
    if (files.keys.any((f) => f.toLowerCase() == name.toLowerCase())) {
      throw ToolCallError('$name already exists. Change it with its own tool instead, or its theme with set_theme.');
    }
    if (files.length >= maxFiles) throw const ToolCallError('There are already $maxFiles files.');
    if (args['theme'] is! Map<String, dynamic>) throw const ToolCallError('theme must be an object: $_themeShape');
    final file = ToolFile(name, '${args['title']}'.trim(), _theme(args['theme'] as Map<String, dynamic>));
    if (file.office) await _build(file, const []);
    readBeforeFirstFile ??= {...read};
    files[name] = file;
    final v = recorder.version(name, const []);
    final gap = holdsToBrief && read.contains('brand') ? ToolHelp._themeGap(file) : '';
    return (
      text: '${gap.isEmpty ? '' : 'Its theme is not the one in the brand source: $gap. Put that right with set_theme. '}Created $name, still empty. Fill it with ${switch (file.ext) {
        'docx' => 'edit_document',
        'xlsx' => 'edit_sheet',
        'pptx' => 'edit_slides',
        'png' => 'draw_image',
        'glb' => 'build_model',
        'mp4' => 'edit_film',
        _ => 'write_file',
      }}.',
      file: name,
      version: v.version,
      label: 'Created $name',
    );
  }

  static Map<String, dynamic> _theme(Map<String, dynamic> theme) {
    final colors = theme['colors'];
    final list = [
      if (colors is Map)
        for (final e in colors.entries) {'name': e.key, 'value': e.value}
      else if (colors is List)
        for (final c in colors)
          if (c is Map) {'name': c['name'], 'value': c['value']},
    ];
    if (list.isEmpty) throw const ToolCallError('theme.colors is empty. Give every brand colour a name and a hex value.');
    for (final c in list) {
      if (!RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,30}$').hasMatch('${c['name']}') || !RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch('${c['value']}')) {
        throw ToolCallError('theme.colors: "${c['name']}" = "${c['value']}" must be a short name and a hex colour such as #0B1D3A.');
      }
    }
    for (final f in ['heading_font', 'body_font']) {
      if (theme[f] is! String || !RegExp(r'^[A-Za-z][A-Za-z ]{1,40}$').hasMatch(theme[f] as String)) {
        throw ToolCallError('theme.$f must be a font name.');
      }
    }
    return {'colors': list, 'heading_font': theme['heading_font'], 'body_font': theme['body_font']};
  }

  Future<DocumentBuild> _build(ToolFile file, List<Map<String, dynamic>> calls, {bool preview = true}) async {
    try {
      return await documents.buildWithTools(
          ext: file.ext, theme: file.theme, calls: calls, preview: preview);
    } on ArgumentError catch (e) {
      throw ToolCallError('${e.message}');
    }
  }

  Future<({String text, String? file, int? version, String label})> _office(ToolFile file, String tool, Map<String, dynamic> args) async {
    final wants = switch (tool) { 'edit_document' => 'docx', 'edit_slides' => 'pptx', _ => 'xlsx' };
    if (file.ext != wants) throw ToolCallError('$tool works on .$wants files, and ${file.name} is not one.', misrouted: true);
    final call = {...args}..remove('file');
    final before = file.report['parts'] as int? ?? 0;
    final DocumentBuild build;
    try {
      build = await _build(file, [...file.calls, call]);
    } on ToolCallError catch (e) {
      throw ToolCallError(_inCall(e.message, call, before), misrouted: e.misrouted);
    }
    file
      ..calls.add(call)
      ..build = build
      ..report = build.report;
    final v = recorder.version(file.name, file.empty ? const [] : build.pages);
    final action = args['action'] ?? 'append';
    final noun = switch (file.ext) { 'docx' => 'section', 'pptx' => 'slide', _ => 'sheet' };
    final sent = (args['slides'] ?? args['blocks']) as Object?;
    final count = sent is List ? sent.length : 1;
    final String label;
    if (file.ext == 'xlsx') {
      label = action == 'delete' ? 'Removed the ${args['sheet']} sheet' : 'Worked on the ${args['sheet']} sheet';
    } else if (action == 'delete') {
      label = 'Removed part of ${file.name}';
    } else if (action == 'replace') {
      label = file.ext == 'pptx' ? 'Reworked slide ${(_int(args['at']) ?? 0) + 1}' : 'Reworked part of the document';
    } else {
      final first = action == 'insert' ? (_int(args['at']) ?? 0) + 1 : before + 1;
      label = file.ext == 'pptx'
          ? count == 1 ? 'Drew $noun $first' : 'Drew ${noun}s $first to ${first + count - 1}'
          : 'Wrote ${_topic(sent) ?? '$count ${count == 1 ? 'block' : 'blocks'}'}';
    }
    final errors = build.report['errors'] as List? ?? const [];
    final warnings = build.report['warnings'] as List? ?? const [];
    return (
      text: [
        'Done. ${_describe(file)}',
        if (errors.isNotEmpty) 'These formulas give an error:\n${errors.map((e) => '- $e').join('\n')}',
        if (warnings.isNotEmpty) 'Check this in what you just changed:\n${warnings.map((w) => '- $w').join('\n')}',
      ].join('\n'),
      file: file.name,
      version: v.version,
      label: label,
    );
  }

  /// [message] with the index of a slide or block as it was sent. The builder
  /// counts from the start of the file, so the one block of a call that
  /// failed could be "blocks[3]", and the model looked for its mistake in
  /// parts that were fine.
  static String _inCall(String message, Map<String, dynamic> call, int before) => message.replaceFirstMapped(RegExp(r'^(slides|blocks)\[(\d+)\]'), (m) {
        final sent = call[m[1]];
        final first = (call['action'] ?? 'append') == 'append' ? before : _int(call['at']) ?? 0;
        final at = int.parse(m[2]!) - first;
        if (sent is! List || at < 0 || at >= sent.length) return m[0]!;
        final part = sent[at];
        return '${m[1]}[$at]${part is Map && part['type'] is String ? ' (${part['type']})' : ''}';
      });

  static int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v');

  /// The heading a batch of Word blocks starts with, for the chat.
  static String? _topic(Object? blocks) {
    if (blocks is! List) return null;
    for (final b in blocks) {
      if (b is! Map) continue;
      if (b['type'] == 'cover') return 'the cover';
      if (b['type'] == 'heading' && '${b['text'] ?? ''}'.trim().isNotEmpty) {
        final text = '${b['text']}'.replaceAll('*', '').trim();
        return '“${text.length > 44 ? '${text.substring(0, 44)}…' : text}”';
      }
    }
    return null;
  }

  Future<({String text, String? file, int? version, String label})> _write(ToolFile file, String tool, Map<String, dynamic> args) async {
    if (!file.page) throw ToolCallError('$tool works on .svg and .html files, and ${file.name} is not one.', misrouted: true);
    var content = '${args['content'] ?? ''}';
    if (tool == 'replace_in_file') {
      final find = '${args['find']}';
      final hits = find.isEmpty ? 0 : find.allMatches(file.content).length;
      if (hits != 1) throw ToolCallError('That text occurs $hits times in ${file.name}; it must occur exactly once.');
      content = file.content.replaceFirst(find, '${args['replace']}');
    }
    final lower = content.toLowerCase();
    if (file.ext == 'svg' && !(lower.contains('<svg') && lower.contains('</svg>'))) {
      throw const ToolCallError('That is not a complete .svg file: it needs <svg …> and </svg>.');
    }
    if (file.ext == 'html' && !(lower.contains('<html') || lower.contains('<!doctype')) || file.ext == 'html' && !lower.contains('</html>')) {
      throw const ToolCallError('That is not a complete .html file: it needs <!DOCTYPE html>, <html> and </html>.');
    }
    if (content.length > 400000) throw const ToolCallError('The file is over 400,000 characters.');
    file.content = content;
    final v = recorder.version(file.name, const [], extra: {'src': content});
    final outside = RegExp(r'''(?:src|href)\s*=\s*["']\s*(?:https?:)?//[^"']+|@import|url\(\s*["']?https?:''', caseSensitive: false).hasMatch(
        content.replaceAll(RegExp(r'<a\b[^>]*>', caseSensitive: false), ''));
    return (
      text: 'Saved ${file.name}: ${content.length} characters.'
          '${outside ? ' Warning: it loads something from the internet, which never arrives. Put everything inside the file.' : ''}',
      file: file.name,
      version: v.version,
      label: tool == 'write_file' ? 'Wrote ${file.name}' : 'Touched up ${file.name}',
    );
  }

  Future<({String text, String? file, int? version, String label})> _image(ToolFile file, Map<String, dynamic> args) async {
    if (!file.image) throw ToolCallError('draw_image works on .png files, and ${file.name} is not one.', misrouted: true);
    final code = '${args['code'] ?? ''}';
    if (code.trim().isEmpty) throw const ToolCallError('code is empty.');
    if (code.length > 200000) throw const ToolCallError('code is over 200,000 characters.');
    final width = _int(args['width']) ?? 1920;
    final height = _int(args['height']) ?? 1080;
    if (width < 400 || width > 2560 || height < 400 || height > 2560) {
      throw const ToolCallError('width and height must be between 400 and 2560 pixels.');
    }
    final res = await images.render(theme: file.theme, width: width, height: height, code: code);
    if (res.error != null || res.png == null) {
      throw ToolCallError(res.error ?? 'The image could not be drawn.');
    }
    file
      ..content = code
      ..imageWidth = res.width
      ..imageHeight = res.height
      ..png = res.png;
    final preview = res.jpeg ?? res.png!;
    final v = recorder.version(
      file.name,
      [(name: file.title.isEmpty ? file.name : file.title, jpeg: preview)],
      extra: {'w': res.width, 'h': res.height},
    );
    return (
      text: 'Rendered ${file.name} (${res.width}x${res.height} PNG).',
      file: file.name,
      version: v.version,
      label: 'Drew ${file.name}',
    );
  }

  Future<({String text, String? file, int? version, String label})> _model(ToolFile file, Map<String, dynamic> args) async {
    if (!file.model) throw ToolCallError('build_model works on .glb files, and ${file.name} is not one.', misrouted: true);
    final script = '${args['script'] ?? ''}';
    if (script.trim().isEmpty || !script.contains('bpy')) {
      throw const ToolCallError('script must be a Blender Python script that imports and uses bpy.');
    }
    if (script.length > 200000) throw const ToolCallError('script is over 200,000 characters.');
    final runner = models;
    if (runner == null) throw const ToolCallError('The Blender runner is not configured.');
    final res = await runner.build(script: script, stopped: stopped ?? () => false);
    if (res.error != null || res.glb == null) {
      throw ToolCallError('Blender failed: ${res.error ?? 'no .glb produced'}');
    }
    file
      ..content = script
      ..glb = res.glb
      ..glbBytes = res.bytes;
    final kb = (res.bytes / 1024).round();
    final v = recorder.version(file.name, const [], extra: {'glb': true, 'bytes': res.bytes, 'src': script});
    return (
      text: 'Built ${file.name} ($kb KB .glb).',
      file: file.name,
      version: v.version,
      label: 'Built 3D model ${file.name}',
    );
  }

  Future<({String text, String? file, int? version, String label})> _film(ToolFile file, Map<String, dynamic> args) async {
    if (file.ext != 'mp4') throw ToolCallError('edit_film works on .mp4 files, and ${file.name} is not one.', misrouted: true);
    final stills = [...file.sceneStills];
    final action = args['action'];
    final (:scenes, :at, :end, :put) = _cut(file.scenes, args);
    if (put.isNotEmpty) {
      final shot = await film.render(theme: file.theme, scenes: scenes, only: [for (var i = 0; i < put.length; i++) at + i]);
      if (shot.errors.isNotEmpty) {
        throw ToolCallError([for (final e in shot.errors) 'Scene ${e.scene} ("${scenes[e.scene.clamp(0, scenes.length - 1)]['name']}"): ${e.message}'].join('\n'));
      }
      const n = FilmRenderer.stillsPerScene;
      stills.replaceRange(at, end, [
        for (var i = 0; i < put.length; i++) shot.stills.skip(i * n).take(n).toList(),
      ]);
    } else {
      stills.replaceRange(at, end, const []);
    }
    file
      ..scenes = scenes
      ..film = null
      ..sceneStills = stills;
    final v = recorder.version(file.name, [
      for (final (i, s) in scenes.indexed)
        for (final still in stills[i]) (name: '${i + 1}. ${s['name']}', jpeg: still),
    ], extra: {
      'scenes': [
        for (final s in scenes) {'n': s['name'], 's': s['seconds']},
      ],
    });
    return (
      text: 'Done. ${_describe(file)}',
      file: file.name,
      version: v.version,
      label: switch (action) {
        'delete' => 'Cut a scene from the film',
        'replace' => 'Reworked scene ${at + 1}',
        _ => put.length == 1 ? 'Animated scene ${at + 1}: ${put.single['name']}' : 'Animated scenes ${at + 1} to ${at + put.length}',
      },
    );
  }

  /// A film's scenes after an `edit_film` call: [put] took the place of the
  /// old ones from [at] to [end].
  static ({List<Map<String, dynamic>> scenes, int at, int end, List<Map<String, dynamic>> put}) _cut(
      List<Map<String, dynamic>> before, Map<String, dynamic> args) {
    final scenes = [...before];
    final action = args['action'];
    final sent = args['scenes'] ?? const [];
    if (sent is! List || sent.any((s) => s is! Map<String, dynamic>)) throw const ToolCallError('scenes must be a list of objects.');
    final fresh = [
      for (final (i, s) in sent.cast<Map<String, dynamic>>().indexed)
        () {
          final seconds = s['seconds'] is num ? (s['seconds'] as num).toDouble() : double.tryParse('${s['seconds']}');
          if (seconds == null || seconds < 1 || seconds > 20) throw ToolCallError('scenes[$i].seconds must be from 1 to 20. Split something longer into two scenes.');
          if ('${s['code'] ?? ''}'.trim().isEmpty) throw ToolCallError('scenes[$i].code is empty.');
          if ('${s['code']}'.length > 60000) throw ToolCallError('scenes[$i].code is over 60,000 characters.');
          final transition = '${s['transition'] ?? 'cut'}';
          return {
            'name': '${s['name'] ?? 'Scene'}'.trim(),
            'seconds': seconds,
            'transition': const {'cut', 'fade', 'slide', 'wipe'}.contains(transition) ? transition : 'cut',
            'code': '${s['code']}',
          };
        }(),
    ];
    if (action != 'delete' && fresh.isEmpty) throw const ToolCallError('scenes is empty.');
    final at = action == 'append' ? scenes.length : _int(args['at']);
    if (at == null || at < 0 || at > scenes.length || (action != 'append' && action != 'insert' && at >= scenes.length)) {
      throw ToolCallError('at must point at a scene; the film has ${scenes.length}.', misrouted: true);
    }
    final count = switch (action) {
      'append' || 'insert' => 0,
      'replace' => _int(args['count']) ?? fresh.length,
      'delete' => _int(args['count']) ?? 1,
      _ => throw const ToolCallError('action must be append, insert, replace or delete.'),
    };
    final end = math.min<int>(scenes.length, at + math.max<int>(0, count));
    final put = action == 'delete' ? const <Map<String, dynamic>>[] : fresh;
    scenes.replaceRange(at, end, put);
    final total = scenes.fold(0.0, (sum, s) => sum + (s['seconds'] as double));
    if (total > 60) throw ToolCallError('The film would be ${total.toStringAsFixed(1)} seconds long; 60 is the most.');
    return (scenes: scenes, at: at, end: end, put: put);
  }

  String _describe(ToolFile file) {
    if (file.empty) return '${file.name} is still empty.';
    if (file.page) {
      final text = file.content;
      return '${file.name}, ${text.length} characters:\n${text.length > 12000 ? '${text.substring(0, 12000)}\n… (the rest is left out)' : text}';
    }
    if (file.image) {
      return '${file.name}, ${file.imageWidth}x${file.imageHeight} PNG (${file.content.length} chars of drawing code).';
    }
    if (file.model) {
      final kb = (file.glbBytes / 1024).round();
      return '${file.name}, 3D .glb model ($kb KB, ${file.content.length} chars of Blender Python).';
    }
    if (file.ext == 'mp4') {
      final total = file.scenes.fold(0.0, (sum, s) => sum + (s['seconds'] as double));
      return '${file.name} is ${total.toStringAsFixed(1)} seconds long:\n${[
        for (final (i, s) in file.scenes.indexed) '$i: ${s['name']} · ${s['seconds']} s · ${s['transition']}',
      ].join('\n')}';
    }
    final outline = [...(file.report['outline'] as List? ?? const []).cast<String>()];
    final shown = outline.length > 60 ? ['… (${outline.length - 60} earlier parts)', ...outline.skip(outline.length - 60)] : outline;
    final pages = file.build?.pages.length ?? 0;
    return '${file.name}${file.ext == 'docx' ? ', $pages ${pages == 1 ? 'page' : 'pages'}' : ''}:\n${shown.join('\n')}';
  }

  /// Every file with its parts, for Toolcall to place a step by.
  String get overview => [
        for (final f in files.values)
          f.page ? '${f.name}: ${f.content.length} characters' : _describe(f),
      ].join('\n\n');

  /// Whether there isn't a single file with something in it.
  bool get nothingMade => files.values.every((f) => f.empty);

  /// What the job still lacks, or empty.
  List<String> get missing {
    bool has(Set<String> ext) => files.values.any((f) => ext.contains(f.ext) && !f.empty);
    final pngs = files.values.where((f) => f.ext == 'png' && !f.empty).length;
    final glbs = files.values.where((f) => f.ext == 'glb' && !f.empty).length;
    return [
      if (!has({'docx'})) 'the .docx plan',
      if (!has({'xlsx'})) 'the .xlsx model',
      if (!has({'pptx'})) 'the .pptx pitch',
      if (pngs < 4) 'at least 4 detailed .png route/floorplan maps (have $pngs)',
      if (glbs < 2) 'at least 2 3D .glb ship/cruise models (have $glbs)',
      if (!has({'svg', 'html'})) 'the .svg or .html file of your own choice',
      if (!has({'mp4'})) 'the .mp4 film',
    ];
  }

  /// Refuses to end while files are missing, and hands the job back while they
  /// fall short of the brief, for as long as that gets the model further.
  Future<({String text, String? file, int? version, String label})> _finish(Map<String, dynamic> args) async {
    final left = missing;
    if (left.isEmpty && holdsToBrief) await _measureFilm();
    final short = left.isEmpty ? shortfalls : const <String>[];
    // A model that got further since the last refusal is still working.
    final stand = '${read.length} ${left.join()}${short.join()}';
    if (stand != _refusedAt) _refusedFinishes = 0;
    _refusedAt = stand;
    if (left.isNotEmpty && (nothingMade || _refusedFinishes < 3)) {
      _refusedFinishes++;
      throw ToolCallError('Not finished yet. ${nothingMade ? 'No file has been made, so there is nothing to finish: read the sources, then create the first file and fill it. ' : ''}'
          'Still missing: ${left.join(', ')}.');
    }
    if (short.isNotEmpty && _refusedFinishes < 3) {
      _refusedFinishes++;
      return (
        text: 'Not finished yet: every file is there, but they were measured against the brief and this is left:\n'
            '${short.map((s) => '- $s').join('\n')}\n'
            'Put these right one at a time, then finish again.',
        file: null,
        version: null,
        label: 'Asked to finish; ${short.length == 1 ? 'one thing is' : '${short.length} things are'} left',
      );
    }
    summary = '${args['summary']}'.trim();
    return (text: 'The job is done.', file: null, version: null, label: 'Finished');
  }

  /// Builds every file once more at full quality, for the replay's end and
  /// for opening them.
  Future<void> buildFinals() async {
    for (final file in files.values) {
      if (file.empty) continue;
      if (file.office) {
        file.build = await _build(file, file.calls, preview: false);
        file.report = file.build!.report;
      } else if (file.image && file.png == null) {
        final res = await images.render(
            theme: file.theme, width: file.imageWidth, height: file.imageHeight, code: file.content);
        if (res.png == null) {
          throw DocumentRunnerUnavailable('The image ${file.name} could not be rendered: ${res.error ?? 'unknown error'}');
        }
        file.png = res.png;
      } else if (file.model && file.glb == null && models != null) {
        final res = await models!.build(script: file.content, stopped: stopped ?? () => false);
        if (res.glb == null) {
          throw DocumentRunnerUnavailable('The 3D model ${file.name} could not be built: ${res.error ?? 'unknown error'}');
        }
        file
          ..glb = res.glb
          ..glbBytes = res.bytes;
      } else if (file.ext == 'mp4' && file.film == null) {
        final film = await this.film.render(theme: file.theme, scenes: file.scenes);
        if (film.mp4 == null) {
          throw DocumentRunnerUnavailable('The film could not be made: ${film.errors.map((e) => e.message).join(' · ')}');
        }
        file.film = film;
      }
    }
  }
}

/// Tokens one side of the run used, and how long it took to produce them.
class ToolTokens {
  int input = 0;
  int cached = 0;
  int output = 0;
  int total = 0;
  int milliseconds = 0;

  void add(AiCallUsage usage) {
    input += usage.inputTokens;
    cached += usage.cacheReadTokens;
    output += usage.outputTokens;
    total += usage.totalTokens;
  }

  Map<String, Object> toState() => {
        'input': input,
        'cached': cached,
        'output': output,
        'total': total,
        'milliseconds': milliseconds,
      };

  void restore(Map<String, dynamic> saved) {
    int read(String key) => (saved[key] as num?)?.toInt() ?? 0;
    input = read('input');
    cached = read('cached');
    output = read('output');
    total = read('total');
    milliseconds = read('milliseconds');
  }

  /// Average output tokens per second, or 0 when it can't be said.
  double get perSecond =>
      milliseconds <= 0 ? 0 : output * 1000 / milliseconds;

  Map<String, Object> toJson() => {
        'input': input,
        'cached': cached,
        'output': output,
        'total': total,
        'tps': double.parse(perSecond.toStringAsFixed(1)),
      };
}

/// How a run ended.
class ToolBenchmarkResult {
  const ToolBenchmarkResult({required this.page, required this.checks, required this.calls, required this.failedCalls, required this.finished});

  /// The replay, ready to store.
  final String page;
  final List<ToolCheck> checks;
  final int calls;
  final int failedCalls;
  final bool finished;

  int get passed => checks.where((c) => c.pass).length;
}

/// Asks the model for its next reply. [accumulator] is fed as it streams.
typedef AskModel = Future<void> Function(List<Map<String, dynamic>> messages, List<Map<String, Object>>? tools, ToolTurnAccumulator accumulator);

/// One answer of a ScaleDown model: always exactly one call.
class ToolcallAnswer {
  const ToolcallAnswer(this.name, this.args, [this.usage = const AiCallUsage()]);
  final String name;
  final Map<String, dynamic> args;
  final AiCallUsage usage;
}

/// The call in a Toolcall response, or null when there is none in it.
ToolcallAnswer? parseToolcallAnswer(String body) {
  try {
    final j = jsonDecode(body);
    final message = ((j as Map)['choices'] as List).first['message'] as Map;
    final function = (message['tool_calls'] as List).first['function'] as Map;
    final raw = function['arguments'];
    final args = raw is String ? jsonDecode(raw.trim().isEmpty ? '{}' : raw) : raw;
    return ToolcallAnswer(function['name'] as String,
        args is Map<String, dynamic> ? args : const {}, AiCallUsage.parse(body));
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  } on StateError {
    return null;
  }
}

/// The calls one request made of a reply's steps, by the step's place in it.
class _Routed {
  _Routed(this.id, this.by, this.calls);

  /// The request's own recorded call, until a step takes it.
  int? id;
  final String by;
  final Map<int, ToolcallAnswer> calls;
}

/// Asks ScaleDown's [model] for the one call that fits [text].
typedef AskToolcall = Future<ToolcallAnswer> Function(String model, String instruction, String text, List<Map<String, Object>> tools);

/// Runs the whole job: asks, carries out the calls, answers, until the model
/// is done. HTTP, keys and storage are the caller's ([ask], [toolcall]).
class ToolBenchmarkRun {
  ToolBenchmarkRun({
    required this.kind,
    required this.prompt,
    required this.workspace,
    required this.ask,
    this.toolcall,
    required this.stopped,
    this.onUsage,
    this.onProgress,
    this.onTurn,
    Future<void> Function(Duration)? wait,
  }) : _wait = wait ?? Future<void>.delayed {
    workspace.startsFiles = !scaleDown;
  }

  final String kind;
  final String prompt;
  final ToolWorkspace workspace;
  final AskModel ask;
  final AskToolcall? toolcall;
  final bool Function() stopped;
  final Future<void> Function(AiCallUsage usage)? onUsage;
  final void Function(String phase, String detail)? onProgress;

  /// After every turn whose calls were all answered: the moment to keep a
  /// [ToolCheckpoint.save].
  final Future<void> Function()? onTurn;
  final Future<void> Function(Duration) _wait;

  bool get scaleDown => toolBenchmarks[kind]!.scaleDown;
  ReplayRecorder get recorder => workspace.recorder;

  static const maxTurns = 140;
  static const maxRetries = 8;

  /// How often in a row a model may be pulled out of repeating itself before
  /// the run ends. Going on would only buy the same calls again.
  static const maxLoops = 6;
  int _loops = 0;

  /// How many replies in a row may do nothing before the run ends.
  static const maxIdle = 6;

  /// Why the run ended without [ToolWorkspace.summary], when the model stopped
  /// doing anything.
  String? stalled;
  final _tried = <String>{};

  final List<Map<String, dynamic>> messages = [];
  int failedCalls = 0;

  /// The model under test and ScaleDown's, counted apart.
  final main = ToolTokens();
  final helper = ToolTokens();
  int reviews = 0;
  int sentBack = 0;

  /// The checks as they stood when ScaleDown first sent something back, so
  /// the replay can show whether its review made the files any better.
  List<ToolCheck>? beforeReview;

  Future<void> run() async {
    if (messages.isEmpty) _open();
    stalled = null;
    var idle = 0, barren = 0;
    for (var n = 0; n < maxTurns && workspace.summary == null; n++) {
      final (turn, recorded) = await _turn();
      final from = scaleDown ? recorded.firstOrNull ?? recorder.calls.length : recorder.calls.length - recorded.length;
      final known = workspace.read.length;
      if (stopped()) return;
      final bool acted;
      if (scaleDown) {
        if (recorded.isNotEmpty) recorder.forgetCalls(recorded.reduce(math.min));
        acted = await _steps(turn);
        if (workspace.nothingMade) _dropFinishes(keep: 1);
      } else {
        acted = turn.calls.isNotEmpty;
        messages.add({
          'role': 'assistant',
          'content': turn.content.isEmpty && acted ? null : turn.content,
          if (acted) 'tool_calls': _sendable(turn.calls),
          if (turn.reasoningDetails.isNotEmpty) 'reasoning_details': turn.reasoningDetails,
          if (turn.reasoningDetails.isEmpty && turn.reasoningContent.isNotEmpty) 'reasoning_content': turn.reasoningContent,
          if (turn.responseItems.isNotEmpty) 'response_items': turn.responseItems,
        });
        for (final (i, call) in turn.calls.indexed) {
          if (stopped()) return;
          final function = call['function'] as Map<String, dynamic>;
          final answer = await _carryOut(recorded[i], () {
            final name = '${function['name']}', raw = '${function['arguments']}';
            recorder.calls[recorded[i]]['args'] = _shortened(raw);
            return (name, _arguments(raw, cut: turn.finishReason == 'length'));
          });
          messages.add({'role': 'tool', 'tool_call_id': call['id'], 'content': answer});
        }
        if (acted && workspace.summary == null && !_movesOn()) {
          stalled = 'It kept sending the same call, however often it was told to go on.';
          break;
        }
      }
      if (workspace.summary == null && workspace.nothingMade && workspace._refusedFinishes >= maxIdle) {
        stalled = 'It asked to finish ${workspace._refusedFinishes} times without making anything.$lastFailure';
        break;
      }
      if (acted) {
        idle = 0;
        final further = workspace.read.length > known || recorder.calls.skip(from).any((c) => c['ok'] == true && c['version'] != null);
        barren = further ? 0 : barren + 1;
        if (barren > 0 && barren % 3 == 0 && workspace.summary == null && workspace.missing.isNotEmpty) _coach();
      } else if (workspace.summary == null) {
        if (++idle > 1) _dropIdleReply();
        if (idle >= maxIdle) {
          stalled = _stalled(turn);
          break;
        }
        messages.add({
          'role': 'user',
          'content': turn.finishReason == 'length'
              ? 'Your reply was cut off before it did anything. Think less and make one smaller step now.'
              : _nudge,
        });
      }
      await onTurn?.call();
    }
    if (workspace.summary == null && !stopped()) stalled ??= 'It used all $maxTurns turns.';
  }

  /// What a model hears after a reply that did nothing. One that has to write
  /// steps sees once more what they look like: most that stall here tried to
  /// call a tool, or only said what they were going to do.
  String get _nudge => [
        if (scaleDown)
          'That reply had no step in it, so nothing happened. You can\'t call a '
              'tool here. Write the steps in the text of your reply, like this:\n\n'
              '### Step\nUse list_sources to see which sources there are.\n\n'
              '### Step\nUse read_source to read the source company.\n'
        else
          'That reply called no tool, so nothing happened.',
        workspace.missing.isEmpty
            ? 'If everything is done, ${scaleDown ? 'write a step that calls' : 'call'} finish. Otherwise go on.'
            : _goOn,
      ].join('\n');

  /// Takes the idle reply before the newest one out of the conversation, with
  /// the nudge it got: a model with its own empty replies in front of it
  /// mostly writes another.
  void _dropIdleReply() {
    final at = messages.length - 3;
    if (at < 2 || messages[at]['role'] != 'assistant' || messages[at + 1]['role'] != 'user') return;
    messages.removeRange(at, at + 2);
  }

  /// What went wrong with the newest call that failed, other than asking to
  /// finish: a model whose files are all refused did try.
  String get lastFailure {
    final call = recorder.calls.where((c) => c['ok'] == false && c['name'] != 'finish' && c['answer'] != null).lastOrNull;
    if (call == null) return '';
    final why = '${call['answer']}'.replaceFirst(_failed, '').replaceAll(RegExp(r'\s+'), ' ').trim();
    final name = '${call['name'] ?? ''}';
    return ' The last call that failed${name.isEmpty ? '' : ' ($name)'}: ${why.length > 300 ? '${why.substring(0, 300)}…' : why}';
  }

  /// Takes the replies at the end that did nothing but ask to finish out of
  /// the conversation, except the newest [keep]. A model that reads several of
  /// those back mostly asks again.
  bool _dropFinishes({int keep = 0}) {
    bool finish(int at) =>
        at >= 2 &&
        messages[at]['role'] == 'assistant' &&
        RegExp(r'^Step 1 became finish\((?![\s\S]*\n\nStep 2)').hasMatch('${messages[at + 1]['content']}');
    final end = messages.length - 2 * keep;
    var from = end;
    while (finish(from - 2)) {
      from -= 2;
    }
    if (from >= end) return false;
    messages.removeRange(from, end);
    return true;
  }

  String _stalled(ToolTurn turn) {
    final text = turn.content.trim().replaceAll(RegExp(r'\s+'), ' ');
    return '$maxIdle replies in a row ${scaleDown ? 'had no step in them' : 'called no tool'}. '
        '${text.isEmpty ? 'The last one was empty' : 'The last one said: “${text.length > 160 ? '${text.substring(0, 160)}…' : text}”'}'
        '${turn.finishReason == null ? '' : ' (finish reason: ${turn.finishReason})'}.';
  }

  void _open() => messages
    ..add({'role': 'system', 'content': toolSystemPrompt(scaleDown: scaleDown)})
    ..add({'role': 'user', 'content': prompt});

  /// Carries out one tool call arriving over the agent-runner bridge.
  Future<({bool ok, String answer, bool finished})> runAgentToolCall(
      String name, String argsRaw) async {
    if (messages.isEmpty) _open();
    recorder.start();
    recorder.turn();
    final id = recorder.call(name: name);
    recorder.arguments(id, argsRaw.length);
    recorder
      ..lastToken()
      ..pause();
    final callId = 'agent_call_${id + 1}';
    messages.add({
      'role': 'assistant',
      'content': null,
      'tool_calls': [
        {
          'id': callId,
          'type': 'function',
          'function': {'name': name, 'arguments': argsRaw},
        },
      ],
    });
    final answer = await _carryOut(id, () {
      recorder.calls[id]['args'] = _shortened(argsRaw);
      return (name, _arguments(argsRaw));
    });
    messages.add({'role': 'tool', 'tool_call_id': callId, 'content': answer});
    await onTurn?.call();
    return (
      ok: recorder.calls[id]['ok'] == true,
      answer: answer,
      finished: workspace.summary != null,
    );
  }

  /// Carries out one or more ScaleDown `### Step` blocks arriving over the
  /// agent-runner bridge.
  Future<({bool ok, String answer, bool finished})> runAgentStep(
      String stepText) async {
    if (messages.isEmpty) _open();
    recorder.start();
    recorder.turn();
    recorder.wrote(stepText);
    recorder
      ..lastToken()
      ..pause();
    final before = messages.length;
    final acted = await _steps(ToolTurn(content: stepText));
    if (!acted) {
      return (
        ok: false,
        answer:
            'No `### Step` heading was found. Format each call as:\n### Step\n<plain sentences>\n```\n<block if needed>\n```',
        finished: false,
      );
    }
    await onTurn?.call();
    final answer = messages.length > before + 1
        ? '${messages.last['content'] ?? ''}'
        : '';
    return (
      ok: true,
      answer: answer,
      finished: workspace.summary != null,
    );
  }

  String get _goOn => 'Go on ${scaleDown ? 'with the next `### Step`' : 'with your tools'}. Still missing: ${workspace.missing.join(', ')}.';

  /// Pulls a model out of a loop. With its own repeated turns in front of it,
  /// a model mostly writes the next one the same way, so all but the first
  /// of them leave the conversation (the replay keeps them) and it is told
  /// where the job stands. False when that has stopped helping.
  bool _movesOn() {
    final last = _exchanges(messages).last;
    if (!last.looking && last.failure == null && _tried.add(last.same)) _loops = 0;
    final extra = _repeats(messages);
    final calls = extra.where((e) => e.same == last.same).length;
    final errors = last.failure == null ? 0 : extra.where((e) => e.failure == last.failure).length;
    if (calls < 2 && errors < 4) return true;
    if (++_loops > maxLoops) return false;
    _forget(extra);
    final tools = {for (final c in last.calls) '${(c['function'] as Map)['name']}'}.join(' and ');
    messages.add({
      'role': 'user',
      'content': [
        'You sent nearly the same $tools call ${1 + math.max(calls, errors)} times. '
            '${last.failure == null ? 'It is done; sending it again changes nothing.' : 'It fails every time, for the reason in its answer.'} '
            'Don\'t send it again: send a smaller or a different one, or go on with the next part of the job.',
        standing,
      ].join('\n\n'),
    });
    return true;
  }

  void _forget(List<_Exchange> extra) {
    final gone = Set<Object>.identity()..addAll([for (final e in extra) ...e.messages]);
    messages.removeWhere(gone.contains);
  }

  /// The files and what is left to do, in a few lines.
  String get standing => [
        'The job so far:',
        for (final f in workspace.files.values)
          '- ${f.name}: ${f.empty ? 'still empty' : f.page ? '${f.content.length} characters' : f.image ? '${f.imageWidth}x${f.imageHeight} PNG' : f.model ? '${(f.glbBytes / 1024).round()} KB 3D model' : f.ext == 'mp4' ? '${f.scenes.length} scenes' : '${f.report['parts']} ${switch (f.ext) { 'pptx' => 'slides', 'xlsx' => 'sheets', _ => 'blocks' }}'}',
        workspace.missing.isEmpty ? 'All deliverables are there. ${scaleDown ? 'Write a step that calls' : 'Call'} finish when they are good.' : _goOn,
      ].join('\n');

  Future<(ToolTurn, List<int>)> _turn() async {
    for (var tries = 0;; tries++) {
      onProgress?.call('thinking', '');
      recorder.start();
      recorder.turn();
      final acc = ToolTurnAccumulator(recorder);
      try {
        await ask(messages, scaleDown ? null : benchmarkToolDefinitions(), acc);
        if (stopped()) {
          recorder.rollback();
          return (const ToolTurn(), const <int>[]);
        }
        recorder
          ..lastToken()
          ..pause();
        if (acc.error != null && acc.turn.calls.isEmpty && acc.turn.content.isEmpty) throw ToolTurnRetry(acc.error!);
        main.add(acc.usage);
        await onUsage?.call(acc.usage);
        return (acc.turn, acc.recorded);
      } on ToolTurnRetry catch (e) {
        recorder.rollback();
        if (stopped()) return (const ToolTurn(), const <int>[]);
        if (tries >= maxRetries) rethrow;
        if (e.garbled && tries == 1) {
          _tell('Your last tool call came out broken, so it never arrived. Send one call at a time, a smaller one, with arguments that are valid JSON.');
        } else if (e.garbled && tries == 4) {
          _startOver();
        }
        final wait = e.wait ?? Duration(seconds: math.min(120, 5 << tries));
        onProgress?.call('retrying', e.message);
        await _wait(wait);
      } on ToolContextFull catch (e) {
        recorder.rollback();
        if (stopped()) return (const ToolTurn(), const <int>[]);
        // When shortening isn't enough, the files alone are enough to go on
        // from.
        if (tries >= maxRetries || !(tries < 4 && _makeRoom(shortenTo: e.shortenTo, atMost: e.atMost)) && !_startOver()) {
          throw ToolModelRefused(e.message);
        }
        onProgress?.call('retrying', '${e.message} (too long for the model, so its older parts were shortened)');
      } catch (_) {
        // Half a reply is nothing to go on from later.
        recorder.rollback();
        rethrow;
      }
    }
  }

  static Map<String, dynamic> _arguments(String raw, {bool cut = false}) {
    try {
      final text = raw.trim().isEmpty ? '{}' : raw;
      final value = cut ? jsonDecode(text) : looseJson(text);
      if (value is Map<String, dynamic>) return value;
    } on FormatException catch (e) {
      throw ToolCallError(cut
          ? 'This call was cut off at the output limit and did nothing. Send it in smaller parts.'
          : 'The arguments are not valid JSON (${e.message}${e.offset == null ? '' : ' at character ${e.offset}'}). Nothing was changed.');
    }
    throw const ToolCallError('The arguments must be a JSON object.');
  }

  /// Carries out what [read] gives and returns the answer for the model.
  Future<String> _carryOut(int id, (String, Map<String, dynamic>) Function() read, {void Function(ToolCallError)? onError}) async {
    final record = recorder.calls[id];
    String answer;
    try {
      final (name, args) = read();
      record['name'] = name;
      record['args'] = _preview(args);
      onProgress?.call('tool', name);
      final result = await workspace.run(name, args);
      answer = result.text;
      record
        ..['ok'] = true
        ..['label'] = result.label
        ..['file'] = result.file
        ..['version'] = result.version;
    } on ToolCallError catch (e) {
      failedCalls++;
      onError?.call(e);
      answer = '$_failed${e.message}';
      record
        ..['ok'] = false
        ..['label'] = _failedLabel('${record['name']}');
    }
    record['answer'] = answer.length > 1600 ? '${answer.substring(0, 1600)}…' : answer;
    recorder.effect(id);
    return answer;
  }

  static String _failedLabel(String name) => switch (name) {
        'finish' => 'Wasn\'t finished yet',
        'create_file' => 'Could not create the file',
        'read_source' => 'Could not read that source',
        _ => 'That change didn\'t work',
      };

  static String _preview(Map<String, dynamic> args) => _shortened(const JsonEncoder.withIndent('  ').convert(args));

  static String _shortened(String text) {
    return text.length > 3000 ? '${text.substring(0, 3000)}\n… ${text.length - 3000} more characters' : text;
  }

  /// One request to a ScaleDown model, tried again while it is busy. Returns
  /// its recorded call too, or null when the run was stopped. The free models
  /// are limited by requests a day and a failed one counts too, so it tries
  /// few times, far apart.
  Future<(int, ToolcallAnswer)?> _askScaleDown(String wanted, String instruction, String text, List<Map<String, Object>> tools, {bool review = false, int retries = 5}) async {
    for (var tries = 0;; tries++) {
      // The two run on servers of their own: either can stand in for the
      // other, except that only the larger one can read a whole review.
      final model = review || tries < 2 || tries.isOdd
          ? wanted
          : wanted == kToolcallFast ? kToolcall : kToolcallFast;
      recorder.start();
      final id = recorder.call(by: model == kToolcallFast ? 'Toolcall Fast' : 'Toolcall', review: review);
      final from = recorder.now;
      try {
        final answer = await toolcall!(model, instruction, text, tools);
        recorder.arguments(id, 0);
        recorder.pause();
        helper
          ..add(answer.usage)
          ..milliseconds += recorder.now - from;
        return (id, answer);
      } on ToolTurnRetry catch (e) {
        recorder.rollback();
        if (stopped()) return null;
        if (tries >= retries) rethrow;
        onProgress?.call('retrying', e.message);
        final planned = Duration(seconds: math.min(300, 20 << tries));
        final asked = e.wait;
        await _wait(asked == null || tries > 1 && asked < planned ? planned : asked);
      } on ToolModelRefused {
        recorder.rollback();
        rethrow;
      }
    }
  }

  static const _route = 'Turn the step into exactly one tool call. Copy file names, sheet names, titles and numbers exactly as written. Leave out optional values the step does not mention.';

  /// Has [model] turn the [steps] of a reply, from number [from] on, into
  /// their calls: all of them in one request, however many there are.
  Future<_Routed?> _routeSteps(String model, List<ScaleDownStep> steps, int from, {String wrong = '', int retries = 5}) async {
    final left = steps.skip(from).toList();
    final files = workspace.files.keys.join(', ');
    String asked(ScaleDownStep step) => [
          step.sentences,
          if (step.blocks.isNotEmpty) '(The content of the call is attached: ${step.blocks.fold(0, (n, b) => n + b.length)} characters.)',
        ].join('\n\n');
    final single = left.length == 1;
    final text = [
      if (wrong.isNotEmpty) 'The files and their parts now:\n${workspace.overview}',
      if (single)
        '${wrong.isEmpty ? '' : 'The step:\n'}${asked(left.single)}'
      else
        for (final (i, step) in left.indexed) 'STEP ${from + i + 1}\n${asked(step)}',
      if (files.isNotEmpty) '(The files there are${single ? '' : ' before these steps'}: $files.)',
      if (wrong.isNotEmpty) wrong,
    ].join('\n\n');
    final made = await _askScaleDown(model, single ? _route : scaleDownBatchInstruction(), text,
        single ? benchmarkToolDefinitions(scaleDown: true) : scaleDownBatchTools(), retries: retries);
    if (made == null) return null;
    final (id, answer) = made;
    return _Routed(id, '${recorder.calls[id]['by']}', single ? {from: answer} : scaleDownBatch(answer));
  }

  /// The recorded call of step [i] in [routed]. Every call of a request came
  /// at the same moment; the first is recorded as the request itself.
  (int, ToolcallAnswer) _take(_Routed routed, int i) {
    var id = routed.id;
    routed.id = null;
    if (id == null) {
      id = recorder.call(by: routed.by);
      recorder.arguments(id, 0);
    }
    return (id, routed.calls[i] ?? const ToolcallAnswer('', {}));
  }

  static String _asStep(String name, String raw) {
    try {
      return scaleDownStepFor(name, _arguments(raw));
    } on ToolCallError {
      return scaleDownStepFor(name, const {});
    }
  }

  Future<bool> _steps(ToolTurn turn) async {
    var content = turn.content;
    var steps = parseScaleDownSteps(content);
    if (steps.isEmpty) {
      // It called the tools itself. The same thing as steps is what it should
      // have written, and what it sees it wrote from now on.
      final calls = [
        for (final c in turn.calls)
          if (c['function'] case {'name': final String name, 'arguments': final String raw} when name.isNotEmpty) (name, raw),
      ];
      final written = [
        for (final (name, raw) in calls.isEmpty ? writtenToolCalls(content) : calls) _asStep(name, raw),
      ].join('\n');
      if (written.isNotEmpty) {
        final said = content.split('<tool_call>').first.trim();
        content = said.isEmpty ? written : '$said\n\n$written';
        steps = parseScaleDownSteps(content);
        recorder.wrote('\n\n$written');
      }
    }
    messages.add({'role': 'assistant', 'content': content.isEmpty ? '(no reply)' : content});
    if (steps.isEmpty) return false;
    final answers = <String>[];
    onProgress?.call('tool', 'ScaleDown');
    var routed = await _routeSteps(kToolcallFast, steps, 0);
    if (routed == null) return true;
    // One correction a reply, which covers every step that is left.
    var corrected = false, larger = false;
    for (final (i, step) in steps.indexed) {
      if (stopped()) return true;
      var made = _take(routed!, i);
      final finishing = made.$2.name == 'finish' && step.blocks.isEmpty && made.$2.args['summary'] != null && RegExp(r'\bfinish', caseSensitive: false).hasMatch(step.sentences);
      if (finishing && workspace.missing.isEmpty && reviews < 2) {
        // The review's rows replace this one: the job isn't over yet.
        final notes = await _review();
        if (stopped()) return true;
        if (notes.isNotEmpty) {
          recorder.calls[made.$1].addAll({'ok': true, 'label': 'Asked to finish', 'step': step.sentences});
          recorder.effect(made.$1);
          answers.add('Step ${i + 1}: not finished yet. A reviewer looked at every file and sent these back:\n${notes.join('\n')}\nLook at each one, fix what is right without making the rest of that part worse, then finish again.');
          break;
        }
      }
      var (answer, wrong) = await _apply(made, step, last: larger);
      if (wrong != null && !corrected) {
        // It went to the wrong place. The larger model gets this step and the
        // ones after it, with the whole desk in view, before the model under
        // test is bothered.
        corrected = true;
        try {
          final again = await _routeSteps(kToolcall, steps, i,
              wrong: made.$2.name.isEmpty
                  ? 'Step ${i + 1} got no call the last time.'
                  : 'For step ${i + 1} the call "${made.$2.name}(${jsonEncode(made.$2.args)})" was wrong: $wrong',
              retries: 1);
          if (again == null) return true;
          routed = again;
          larger = true;
          made = _take(again, i);
          (answer, _) = await _apply(made, step, last: true);
        } on ToolTurnRetry {
          // It is down: the model under test hears what went wrong instead.
        } on ToolModelRefused {
          // The same.
        }
      }
      final call = made.$2;
      final small = {
        for (final e in call.args.entries)
          if (e.value is! Map && e.value is! List) e.key: e.value,
      };
      answers.add(call.name.isEmpty
          ? 'Step ${i + 1} did nothing.\n$answer'
          : 'Step ${i + 1} became ${call.name}(${small.entries.map((e) => '${e.key}: ${e.value}').join(', ')}).\n$answer');
      if (workspace.summary != null) break;
    }
    messages.add({'role': 'user', 'content': answers.join('\n\n')});
    return true;
  }

  /// Carries out a step's call. `wrong` says why when it was misrouted and
  /// [last] is false: somebody else may still get it right. A call that is
  /// exactly what the step says is the step's own mistake, so nobody is asked
  /// again for that.
  Future<(String, String?)> _apply((int, ToolcallAnswer) made, ScaleDownStep step, {required bool last}) async {
    final (id, call) = made;
    recorder.calls[id]['step'] = step.sentences;
    String? wrong;
    var asWritten = false;
    final answer = await _carryOut(id, () {
      final tool = benchmarkTools.where((t) => t.name == call.name).firstOrNull;
      recorder.calls[id]['name'] = call.name;
      if (call.name.isEmpty) {
        throw const ToolCallError('ScaleDown made no call for this step. Say in its sentences which tool to use, and on which file.', misrouted: true);
      }
      if (tool == null) {
        throw ToolCallError('Toolcall answered with a tool that doesn\'t exist: "${call.name}".', misrouted: true);
      }
      asWritten = scaleDownAsWritten(tool, call.args, step.sentences);
      final args = mergeScaleDownBlock(tool, call.args, step);
      if (scaleDownMismatch(tool, args, step.sentences, workspace.files.keys, strict: !last) case final why?) {
        asWritten = false;
        throw ToolCallError('ScaleDown\'s call didn\'t match the step: $why. Say it in the step\'s sentences, with exact names and numbers.', misrouted: true);
      }
      return (call.name, args);
    }, onError: (e) => wrong = e.misrouted && !asWritten ? e.message : null);
    return (answer, last ? null : wrong);
  }

  /// Toolcall reads every finished file against the brief, all in one
  /// request, and sends weak parts back. Returns what the model is told, one
  /// line each. A file that hasn't changed since its last review isn't read
  /// again: it was approved, or the model chose to leave it as it is.
  Future<List<String>> _review() async {
    reviews++;
    int version(ToolFile file) => recorder.versions[file.name]?.length ?? 0;
    final files = [
      for (final f in workspace.files.values)
        if (!f.empty && f.reviewedAt != version(f)) f,
    ];
    if (files.isEmpty || stopped()) return const [];
    onProgress?.call('tool', 'review');
    final (int, ToolcallAnswer)? made;
    try {
      made = await _askScaleDown(kToolcall, reviewInstruction, reviewText(workspace, files, prompt), reviewTools(files), review: true, retries: 3);
    } on ToolTurnRetry {
      // Without a reviewer the files go out as they are: hours of work
      // don't depend on a free model being up.
      return const [];
    } on ToolModelRefused {
      return const [];
    }
    if (made == null) return const [];
    final (first, call) = made;
    final notes = <String>[];
    for (final (i, file) in files.indexed) {
      var id = first;
      if (i > 0) {
        id = recorder.call(by: '${recorder.calls[first]['by']}', review: true);
        recorder.arguments(id, 0);
      }
      final found = reviewNotes(file, call, prompt, only: files.length == 1);
      file
        ..reviewedAt = version(file)
        ..sentBack = found;
      notes.addAll(found);
      sentBack += found.length;
      recorder.calls[id].addAll({
        'name': 'review',
        'ok': true,
        'label': found.isEmpty ? 'Approved ${file.name}' : 'Sent back ${found.length == 1 ? 'one thing' : '${found.length} things'} in ${file.name}',
        'args': found.join('\n'),
        'file': file.name,
      });
      recorder.effect(id);
    }
    if (notes.isNotEmpty && beforeReview == null && !stopped()) {
      onProgress?.call('finals', '');
      try {
        await workspace.buildFinals();
        beforeReview = _fileChecks(toolBenchmarkChecks(workspace, calls: 0, failed: 0));
      } on DocumentRunnerUnavailable {
        // Only the comparison is lost.
      } on ToolCallError {
        // The same.
      }
    }
    return notes;
  }

  /// The checks on the files themselves, which a review can change.
  static List<ToolCheck> _fileChecks(List<ToolCheck> checks) => [
        for (final c in checks)
          if (c.group != 'Tools' || c.label == 'No layout warnings left') c,
      ];

  /// What the review changed in the checks, or null when there was nothing
  /// to change.
  Map<String, Object>? reviewEffect(List<ToolCheck> checks) {
    final before = beforeReview;
    if (before == null) return null;
    final after = {for (final c in _fileChecks(checks)) c.label: c.pass};
    return {
      'before': before.where((c) => c.pass).length,
      'after': after.values.where((p) => p).length,
      'all': before.length,
      'fixed': [for (final c in before) if (!c.pass && after[c.label]!) c.label],
      'broken': [for (final c in before) if (c.pass && !after[c.label]!) c.label],
    };
  }

  /// Builds the final files and the replay. [header] is what the replay says
  /// about the run: `model`, `effort`, `company`.
  Future<ToolBenchmarkResult> result(Map<String, Object?> header) async {
    onProgress?.call('finals', '');
    await workspace.buildFinals();
    final calls = recorder.calls.where((c) => c['review'] != true && c['interrupted'] != true).length;
    final checks = toolBenchmarkChecks(workspace, calls: calls, failed: failedCalls);
    main.milliseconds = recorder.generating;
    return ToolBenchmarkResult(
      page: renderToolReplay(workspace, checks, {
        ...header,
        'scaleDown': scaleDown,
        'prompt': prompt.trim(),
        'mainTokens': main.toJson(),
        if (scaleDown) 'helperTokens': helper.toJson(),
        if (scaleDown) 'sentBack': sentBack,
        if (reviewEffect(checks) case final effect?) 'review': effect,
      }),
      checks: checks,
      calls: calls,
      failedCalls: failedCalls,
      finished: workspace.summary != null,
    );
  }

  /// The conversation as text, for the dashboard's "raw reply".
  String get transcript => [
        for (final m in messages.skip(2))
          '[${m['role']}]\n${m['content'] ?? ''}${m['tool_calls'] == null ? '' : '\n${const JsonEncoder.withIndent('  ').convert(m['tool_calls'])}'}',
      ].join('\n\n');
}

/// Posts [body] to the isolated renderer and returns its JSON. It bounds its
/// own work, but a job first waits behind every scene and film already there,
/// so [patience] covers the queue. A busy or restarting renderer is asked
/// again; a timeout never leaves here, where it would pass for the model's.
Future<Map<String, dynamic>> _askRenderer(Uri endpoint, Map<String, Object?> body, String what) async {
  const patience = Duration(minutes: 15);
  for (var tries = 0;; tries++) {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    String problem;
    try {
      final req = await client.postUrl(endpoint);
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close().timeout(patience);
      final text = await utf8.decoder.bind(res).join().timeout(patience);
      if (res.statusCode == HttpStatus.ok) return jsonDecode(text) as Map<String, dynamic>;
      problem = 'The renderer could not $what (HTTP ${res.statusCode}).';
      if (res.statusCode < 500) throw DocumentRunnerUnavailable(problem);
    } on IOException catch (e) {
      problem = 'The renderer did not answer: $e';
    } on TimeoutException {
      throw DocumentRunnerUnavailable('The renderer did not $what within ${patience.inMinutes} minutes.');
    } finally {
      client.close(force: true);
    }
    if (tries >= 3) throw DocumentRunnerUnavailable(problem);
    await Future<void>.delayed(Duration(seconds: 2 << tries));
  }
}
