import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../assistant_files.dart';
import '../chat_usage.dart' show chatImagePathOf;
import '../data/chat_repository.dart';
import '../providers/ai_client.dart';
import '../stock_images.dart';
import 'office_authoring_prompt.dart';
import 'office_document.dart';
import 'office_export.dart';
import 'office_import.dart';
import 'office_quality.dart';

/// A file shown in the Assistant's preview panel.
class AssistantPreviewFile {
  const AssistantPreviewFile({
    required this.path,
    required this.name,
    this.artifactId,
    this.conversationId,
  });
  final String path;
  final String name;
  final int? artifactId;

  /// The chat the file belongs to; null when no chat owns it.
  final int? conversationId;

  String get extension => p.extension(name).replaceFirst('.', '').toLowerCase();
  OfficeKind? get officeKind => officeKindOf(name);
}

/// One Office file the Assistant is building, with the editable model that
/// produces it.
class OfficeSession {
  OfficeSession({required this.file, required this.document});
  final AssistantPreviewFile file;
  final OfficeDocument document;

  /// The last save could not overwrite the file, usually because it is open
  /// in another program. The preview and sidecar still hold the edit.
  String? saveError;
}

/// A picture the Assistant is drawing right now.
class PictureDrawing {
  const PictureDrawing({
    required this.job,
    required this.prompt,
    required this.editing,
    required this.pro,
    required this.startedAt,
    this.reference,
  });
  final int job;
  final String prompt;

  /// True when the picture model gets an earlier picture or an uploaded
  /// one to change, rather than drawing from the prompt alone.
  final bool editing;
  final bool pro;
  final DateTime startedAt;

  /// The picture the user attached to change, when there is one. Without
  /// it the newest version of the chat is what is being changed.
  final Uint8List? reference;
}

/// The chat's pictures as the preview panel shows them: every version so
/// far, the one picked, and the one being drawn.
class PictureStudio {
  PictureStudio({
    required this.conversationId,
    required this.versions,
    required this.selected,
    this.drawing,
  });

  final int conversationId;

  /// Paths of the chat's pictures on this device, oldest first.
  final List<String> versions;
  int selected;
  PictureDrawing? drawing;

  /// Why the last picture could not be drawn.
  String? error;

  /// The picture each version was made from, when that was an upload
  /// rather than the version before it.
  final Map<String, Uint8List> references = {};

  /// Set to the newest version's path when it just arrived, so the panel
  /// reveals it over what was there before, once.
  String? justDrawn;

  String? get selectedPath =>
      selected >= 0 && selected < versions.length ? versions[selected] : null;

  /// What the picture at [index] was made from: the upload it changed, or
  /// the version before it.
  ImageProvider? beforeOf(int index) {
    if (index < 0 || index >= versions.length) return null;
    final reference = references[versions[index]];
    if (reference != null) return MemoryImage(reference);
    return index == 0 ? null : FileImage(File(versions[index - 1]));
  }
}

/// Builds Word, PowerPoint and Excel files a few blocks at a time through
/// the Assistant's Office tools, and holds what the preview panel shows: the open
/// file, the document behind it and where the model is reading or writing.
///
/// Each edit is written straight to disk, with a `.luma.json` sidecar that
/// keeps the editable structure so a later turn can read and change the file.
class AssistantWorkbench extends ChangeNotifier {
  AssistantWorkbench(
    this.repository, {
    Future<Directory> Function()? directory,
    StockImageSource? stockImages,
  }) : _directory = directory ?? _defaultDirectory,
       _stockImages = stockImages ?? OpenverseStockImages();

  final ChatRepository repository;
  final Future<Directory> Function() _directory;
  final StockImageSource _stockImages;

  static Future<Directory> _defaultDirectory() async => Directory(
    p.join(
      (await getApplicationSupportDirectory()).path,
      'assistant_artifacts',
    ),
  );

  static const createTool = 'create_office_file';
  static const editTool = 'edit_office_file';
  static const readTool = 'read_office_file';
  static const editSlidesTool = 'edit_powerpoint_slides';
  static const reviewDeckTool = 'review_powerpoint_deck';
  static const editToolNames = {editTool, editSlidesTool};
  static const toolNames = {
    createTool,
    ...editToolNames,
    readTool,
    reviewDeckTool,
  };

  static String sidecarPath(String path) => '$path.luma.json';

  /// The folder beside a Word document that keeps its pictures, named by
  /// [DocBlock.src].
  static String imagesDir(String path) => '$path.images';

  final Map<int, OfficeSession> _sessions = {};

  AssistantPreviewFile? _file;
  OfficeSession? _session;
  OfficeFocus? _focus;
  bool _modelActive = false;
  int _revision = 0;

  PictureStudio? _picture;
  int _pictureJob = 0;

  AssistantPreviewFile? get file => _file;

  /// True while the panel has something to show: a file, or the chat's
  /// pictures.
  bool get hasFile => _file != null || _picture != null;

  /// The chat whose file or pictures the panel holds; null when what is
  /// open belongs to no chat.
  int? get conversationId => _picture?.conversationId ?? _file?.conversationId;

  /// True when the panel has something to show inside [conversationId]:
  /// another chat's file stays open but out of sight until its chat is
  /// back.
  bool showsIn(int? conversationId) =>
      hasFile &&
      (this.conversationId == null || this.conversationId == conversationId);

  /// The chat's pictures, when the panel shows them instead of a file.
  PictureStudio? get picture => _picture;

  /// The editable document behind [file], when it is an Office file luma
  /// built.
  OfficeSession? get session => _session;

  /// What the model touched last in [session].
  OfficeFocus? get focus => _focus;

  /// True while a reply that may still edit the file is being generated.
  bool get modelActive => _modelActive;

  /// Bumped on every change to the open document, so the panel can flash
  /// what just changed.
  int get revision => _revision;

  /// The formats whose authoring guidance the model already has this turn,
  /// from the system prompt or an earlier tool result. Every tool result
  /// stays in the conversation and is resent on each later step, so the
  /// guidance goes out once per turn rather than with every read.
  final Set<OfficeKind> _guidanceGiven = {};

  /// Records that the turn's system prompt already carries the guidance for
  /// [kinds].
  void guidanceInPrompt(Iterable<OfficeKind> kinds) =>
      _guidanceGiven.addAll(kinds);

  /// `authoring_guidance` for a tool result: the guidance the first time
  /// [kind] comes up in a turn, nothing after that.
  Map<String, String> _guidanceFor(OfficeKind kind) => _guidanceGiven.add(kind)
      ? {'authoring_guidance': officeFormatPrompt(kind)}
      : const {};

  set modelActive(bool value) {
    if (_modelActive == value) return;
    _modelActive = value;
    _guidanceGiven.clear();
    if (!value) _focus = null;
    notifyListeners();
  }

  Future<void> open(AssistantPreviewFile file) async {
    _file = file;
    _picture = null;
    _focus = null;
    _session = file.officeKind == null ? null : await _loadSession(file);
    _revision++;
    notifyListeners();
  }

  /// Opens the file at [path], looking up its artifact record for the name.
  /// A picture the chat drew opens among the chat's other versions.
  Future<void> openPath(String path) async {
    ChatArtifactRecord? record;
    try {
      final artifacts = await repository.watchArtifacts().first;
      record = artifacts.where((a) => a.path == path).firstOrNull;
    } catch (_) {
      record = null;
    }
    final conversationId = record?.conversationId;
    if (conversationId != null && _isPicture(path)) {
      final versions = await _pictureVersions(conversationId);
      final index = versions.indexOf(path);
      if (index >= 0) {
        final keep = _picture?.conversationId == conversationId
            ? _picture
            : null;
        _file = null;
        _session = null;
        _focus = null;
        _picture =
            PictureStudio(
                conversationId: conversationId,
                versions: versions,
                selected: index,
                drawing: keep?.drawing,
              )
              ..references.addAll(keep?.references ?? const {})
              ..error = keep?.error;
        _revision++;
        notifyListeners();
        return;
      }
    }
    await open(
      AssistantPreviewFile(
        path: path,
        name: record?.name ?? _displayName(path),
        artifactId: record?.id,
        conversationId: conversationId,
      ),
    );
  }

  void close() {
    _file = null;
    _session = null;
    _focus = null;
    _picture = null;
    notifyListeners();
  }

  static bool _isPicture(String path) => const {
    '.png',
    '.jpg',
    '.jpeg',
    '.webp',
  }.contains(p.extension(path).toLowerCase());

  /// The pictures [conversationId]'s replies drew that are on this device,
  /// oldest first.
  Future<List<String>> _pictureVersions(int conversationId) async {
    try {
      final messages = await repository.loadMessages(conversationId);
      return [
        for (final message in messages)
          if (message.role == 'assistant')
            if (chatImagePathOf(message.metadataJson) case final path?)
              if (File(path).existsSync()) path,
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Opens the panel on [conversationId]'s pictures while a new one is
  /// drawn from [prompt]. Returns the job that [finishPicture] or
  /// [failPicture] closes.
  Future<int> startPicture({
    required int conversationId,
    required String prompt,
    required bool editing,
    bool pro = false,
    Uint8List? reference,
  }) async {
    final job = ++_pictureJob;
    final versions = await _pictureVersions(conversationId);
    final keep = _picture?.conversationId == conversationId ? _picture : null;
    _file = null;
    _session = null;
    _focus = null;
    _picture = PictureStudio(
      conversationId: conversationId,
      versions: versions,
      selected: versions.length - 1,
      drawing: PictureDrawing(
        job: job,
        prompt: prompt,
        editing: editing,
        pro: pro,
        startedAt: DateTime.now(),
        reference: reference,
      ),
    )..references.addAll(keep?.references ?? const {});
    _revision++;
    notifyListeners();
    return job;
  }

  /// Shows the picture [job] drew at [path] as the newest version. Nothing
  /// changes when the panel was closed or moved on in the meantime.
  void finishPicture(int job, String path) {
    final studio = _picture;
    final drawing = studio?.drawing;
    if (studio == null || drawing?.job != job) return;
    studio.versions.add(path);
    if (drawing!.reference case final reference?) {
      studio.references[path] = reference;
    }
    studio
      ..selected = studio.versions.length - 1
      ..drawing = null
      ..error = null
      ..justDrawn = path;
    _revision++;
    notifyListeners();
  }

  /// Ends [job] without a picture, showing [message] in the panel.
  void failPicture(int job, String message) {
    final studio = _picture;
    if (studio == null || studio.drawing?.job != job) return;
    studio
      ..drawing = null
      ..error = message;
    _revision++;
    notifyListeners();
  }

  void selectPictureVersion(int index) {
    final studio = _picture;
    if (studio == null || index < 0 || index >= studio.versions.length) {
      return;
    }
    studio
      ..selected = index
      ..justDrawn = null;
    _revision++;
    notifyListeners();
  }

  /// Marks the newest picture's reveal as played.
  void pictureRevealed() => _picture?.justDrawn = null;

  static String _displayName(String path) =>
      p.basename(path).replaceFirst(RegExp(r'^\d{10,}_'), '');

  Future<OfficeSession?> _loadSession(AssistantPreviewFile file) async {
    final id = file.artifactId;
    if (id != null && _sessions[id] != null) return _sessions[id];
    final sidecar = File(sidecarPath(file.path));
    if (!await sidecar.exists()) return null;
    try {
      final document = OfficeDocument.fromJson(
        jsonDecode(await sidecar.readAsString()) as Map<String, dynamic>,
      );
      final session = OfficeSession(file: file, document: document);
      if (id != null) _sessions[id] = session;
      return session;
    } catch (_) {
      return null;
    }
  }

  static final schemas = <AiToolDefinition>[
    const AiToolDefinition(
      name: createTool,
      description:
          'Start a Word (.docx), PowerPoint (.pptx) or Excel (.xlsx) file. The user watches it '
          'fill in live beside the chat. Then build it with edit_office_file, one section, a few '
          'slides or one table per call, in reading order. Never claim the file is finished '
          'before your last edit succeeds.',
      parameters: {
        'type': 'object',
        'properties': {
          'type': {
            'type': 'string',
            'enum': ['docx', 'pptx', 'xlsx'],
          },
          'name': {
            'type': 'string',
            'description': 'Short file name without directories.',
          },
          'title': {
            'type': 'string',
            'description': 'Document title, shown in the file properties.',
          },
        },
        'required': ['type', 'name'],
      },
    ),
    const AiToolDefinition(
      name: editTool,
      description:
          'Change a new or existing Office file. Use the indices from the file contents '
          'shown in the prompt, or read_office_file for a file you have not seen. Keep each call to about one section, two or three slides or 40 rows. '
          'Word: content is Markdown blocks '
          '(# headings, paragraphs, - or 1. lists indented two spaces per level, > quotes, '
          '| pipe | tables |, --- page break, **bold**, *italic*). Only when the user asks for '
          'pictures, photos or stock images, a line ![caption](stock:2-4 English search words) '
          'places a free-licence stock photo there, credited under it; keep the '
          '![caption](image:…) lines read_office_file shows to keep existing pictures. '
          'PowerPoint: content is '
          'slides separated by --- lines, each with "# Title", an optional "## Subtitle" and '
          '- bullets. Before the title, use <!-- layout: cover|statement|columns|content --> '
          'to choose a layout. For columns, use two top-level heading bullets with indented '
          'items under each. Repeat <!-- note: paragraph --> to add speaker notes, '
          'and use an optional <!-- transition: morph 1.2s --> to set the transition into that slide. '
          'Use edit_powerpoint_slides to move or duplicate existing slides. Actions append, insert '
          '(before index), replace (the block or slide at index) and delete use 0-based indices '
          'from read_office_file. Excel: give sheet, cell (top-left, e.g. A1) and rows (an '
          'array of rows of values; text, numbers, or formulas such as =SUM(B2:B9)); action '
          'delete_sheet removes a sheet.',
      parameters: {
        'type': 'object',
        'properties': {
          'file_id': {'type': 'integer'},
          'action': {
            'type': 'string',
            'enum': [
              'append',
              'insert',
              'replace',
              'delete',
              'write',
              'delete_sheet',
            ],
          },
          'index': {'type': 'integer'},
          'content': {'type': 'string'},
          'sheet': {'type': 'string'},
          'cell': {'type': 'string'},
          'rows': {
            'type': 'array',
            'items': {
              'type': 'array',
              'items': {
                'type': 'string',
                'description':
                    'Text, a plain number such as 1250.5, or a formula.',
              },
            },
          },
        },
        'required': ['file_id', 'action'],
      },
    ),
    const AiToolDefinition(
      name: readTool,
      description:
          'Look inside an Office file whose contents you have not been shown. Without file_id: lists the Office '
          'files in this chat. With file_id only: a numbered outline. With index (and '
          'optionally end_index): those blocks, slides or sheets in full, in the Markdown '
          'edit_office_file accepts. For a sheet, range (e.g. A1:D20) limits the cells returned.',
      parameters: {
        'type': 'object',
        'properties': {
          'file_id': {'type': 'integer'},
          'index': {'type': 'integer'},
          'end_index': {'type': 'integer'},
          'range': {'type': 'string'},
        },
        'required': [],
      },
    ),
    const AiToolDefinition(
      name: editSlidesTool,
      description:
          'Move or duplicate existing slides in a PowerPoint deck. '
          'The slides keep their text, explicit layouts, transitions and speaker notes. '
          'Use current 0-based slide indices from read_office_file or '
          'review_powerpoint_deck. Use edit_office_file for new slide content.',
      parameters: {
        'type': 'object',
        'properties': {
          'file_id': {'type': 'integer'},
          'action': {
            'type': 'string',
            'enum': ['move', 'duplicate'],
          },
          'index': {
            'type': 'integer',
            'description': 'The first slide to move or duplicate, 0-based.',
          },
          'end_index': {
            'type': 'integer',
            'description':
                'The last slide in the range, inclusive. Omit for one slide.',
          },
          'destination_index': {
            'type': 'integer',
            'description':
                'The final 0-based index of the first moved slide or copy. '
                'For move, count positions after removing the selected range. '
                'For duplicate, count positions in the original deck.',
          },
        },
        'required': ['file_id', 'action', 'index', 'destination_index'],
      },
    ),
    const AiToolDefinition(
      name: reviewDeckTool,
      description:
          'Review the complete current PowerPoint deck. Returns the slide '
          'outline in order and detects issues such as overcrowded slides and '
          'unfinished text. Run after generating or making substantial edits, '
          'then fix relevant findings before reporting completion.',
      parameters: {
        'type': 'object',
        'properties': {
          'file_id': {'type': 'integer'},
        },
        'required': ['file_id'],
      },
    ),
  ];

  /// Runs one of the [toolNames] for [conversationId]. The returned map is
  /// what the model sees; a `created` result also describes the artifact.
  Future<Map<String, dynamic>> execute(
    int conversationId,
    String name,
    Map<String, dynamic> input,
  ) async {
    try {
      return switch (name) {
        createTool => await _create(conversationId, input),
        editTool => await _edit(input),
        readTool => await _read(conversationId, input),
        editSlidesTool => await _editSlides(conversationId, input),
        reviewDeckTool => await _reviewDeck(conversationId, input),
        _ => {'status': 'error', 'message': 'Unknown tool "$name".'},
      };
    } on FormatException catch (e) {
      return {'status': 'invalid', 'message': e.message};
    } on TypeError {
      return {
        'status': 'invalid',
        'message':
            'An argument had the wrong type. file_id, index, end_index and '
            'destination_index are whole numbers, content is text and rows '
            'is an array of arrays.',
      };
    }
  }

  /// How many blocks, slides or sheets the file with [fileId] holds, or
  /// null when it is not an Office file this workbench has open.
  int? partCountOf(int fileId) => _sessions[fileId]?.document.partCount;

  /// The open Office file with [fileId] in the shape a `created` result
  /// has, so a reply can link a file it edited; null when it is not open.
  Map<String, dynamic>? describeFile(int fileId) {
    final session = _sessions[fileId];
    if (session == null) return null;
    return {
      'file_id': fileId,
      'id': fileId,
      'name': session.file.name,
      'path': session.file.path,
      'mimeType': officeMimeTypes[session.document.kind],
    };
  }

  /// The Office files [conversationId] holds, newest first, except that
  /// the one a follow-up most likely means comes first: the file open in
  /// the panel when it is one of them, or the newest of kind [prefer].
  Future<List<ChatArtifactRecord>> officeFilesOf(
    int conversationId, {
    OfficeKind? prefer,
  }) async {
    final List<ChatArtifactRecord> artifacts;
    try {
      artifacts = await repository.watchArtifacts().first;
    } catch (_) {
      return const [];
    }
    final files = [
      for (final a in artifacts)
        if (a.conversationId == conversationId && officeKindOf(a.name) != null)
          a,
    ];
    bool preferred(ChatArtifactRecord a) =>
        prefer == null || officeKindOf(a.name) == prefer;
    var current = files.indexWhere(
      (a) => a.id == _file?.artifactId && preferred(a),
    );
    if (current < 0) current = files.indexWhere(preferred);
    if (current > 0) files.insert(0, files.removeAt(current));
    return files;
  }

  /// Names [files] for the model and, unless [withContents] is false, gives
  /// the first one's numbered contents, so a follow-up such as "add a line
  /// break after every sentence" goes straight to edit_office_file instead
  /// of spending steps on read_office_file, each of which resends the whole
  /// conversation. Null when there are no files.
  Future<String?> officeFilesPrompt(
    List<ChatArtifactRecord> files, {
    bool withContents = true,
    int limit = 12000,
  }) async {
    if (files.isEmpty) return null;
    final current = files.first;
    OfficeSession? session;
    if (withContents) {
      try {
        session = await _sessionFor(current.id);
      } on FormatException {
        session = null;
      }
    }
    final lines = [
      'Office files in this chat:',
      for (final file in files)
        '- "${file.name}" (file_id ${file.id})'
            '${file == current ? ', the current file' : ''}',
    ];
    if (session == null) return lines.join('\n');
    final document = session.document;
    return [
      ...lines,
      '',
      'Contents of "${current.name}" (file_id ${current.id}) at the start of '
          'this turn, numbered with the indices edit_office_file uses:',
      if (document.partCount == 0)
        '(empty)'
      else
        officeContentsForPrompt(document, limit: limit),
      '',
      'To change this file, edit it in place with edit_office_file using '
          'these indices; you do not need to read it first. Call '
          'read_office_file only for parts cut off above or for another file. '
          'Call create_office_file only when the user asks for a new, '
          'separate file.',
    ].join('\n');
  }

  /// A whole number from a model's argument, which may arrive as 3, 3.0 or
  /// "3" depending on the provider.
  static int? _int(Object? raw) => switch (raw) {
    null => null,
    num value => value.toInt(),
    String text when text.trim().isEmpty => null,
    String text =>
      int.tryParse(text.trim()) ??
          double.tryParse(text.trim())?.round() ??
          (throw FormatException('"$text" is not a whole number.')),
    _ => throw const FormatException('Indices must be whole numbers.'),
  };

  /// The rows of an Excel write. Some models send the array as a JSON
  /// string, or one flat row instead of an array of rows.
  static List<Object?> _rows(Object? raw) {
    var value = raw;
    if (value is String) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        throw const FormatException(
          'rows must be an array of rows, such as [["Item", "Cost"], ["Rent", 950]].',
        );
      }
    }
    if (value is! List) {
      throw const FormatException(
        'rows must be an array of rows, such as [["Item", "Cost"], ["Rent", 950]].',
      );
    }
    if (value.isNotEmpty && value.every((row) => row is! List)) {
      return [value];
    }
    return value;
  }

  Future<Map<String, dynamic>> _create(
    int conversationId,
    Map<String, dynamic> input,
  ) async {
    final kind = officeKindOf(input['type']?.toString() ?? '');
    if (kind == null) {
      throw const FormatException('type must be docx, pptx or xlsx.');
    }
    final name = _safeName(input['name']?.toString() ?? 'document', kind);
    final title = (input['title']?.toString().trim().isNotEmpty ?? false)
        ? input['title'].toString().trim()
        : p.basenameWithoutExtension(name);
    final session = await _register(
      conversationId,
      OfficeDocument(kind, title: title),
      name,
    );
    return {
      'status': 'created',
      'file_id': session.file.artifactId,
      'id': session.file.artifactId,
      'name': name,
      'path': session.file.path,
      'mimeType': officeMimeTypes[kind],
      ..._guidanceFor(kind),
    };
  }

  static String _safeName(String raw, OfficeKind kind) {
    final stem = p
        .basenameWithoutExtension(p.basename(raw))
        .replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '_')
        .trim();
    return '${stem.isEmpty ? 'document' : stem.substring(0, stem.length.clamp(0, 80))}.${kind.name}';
  }

  /// Writes [document] as a new artifact in [conversationId] and opens it.
  Future<OfficeSession> _register(
    int conversationId,
    OfficeDocument document,
    String name,
  ) async {
    final kind = document.kind;
    final directory = await _directory();
    await directory.create(recursive: true);
    final path = p.join(
      directory.path,
      '${DateTime.now().microsecondsSinceEpoch}_$name',
    );
    await File(path).writeAsBytes(exportOfficeDocument(document), flush: true);
    await File(sidecarPath(path)).writeAsString(jsonEncode(document.toJson()));
    final int id;
    try {
      id = await repository.addArtifact(
        conversationId: conversationId,
        name: name,
        path: path,
        mimeType: officeMimeTypes[kind]!,
      );
    } catch (_) {
      await File(path).delete();
      await File(sidecarPath(path)).delete();
      rethrow;
    }
    final file = AssistantPreviewFile(
      path: path,
      name: name,
      artifactId: id,
      conversationId: conversationId,
    );
    final session = OfficeSession(file: file, document: document);
    _sessions[id] = session;
    _file = file;
    _picture = null;
    _session = session;
    _focus = null;
    _revision++;
    notifyListeners();
    return session;
  }

  /// Turns an uploaded Word, PowerPoint or Excel file into an editable copy
  /// in [conversationId], opens it in the panel, and returns the text
  /// attachment the model sees in its place: the copy's file_id and its
  /// numbered contents. The uploaded original is never written to.
  Future<AssistantAttachment> importUpload(
    int conversationId,
    AssistantAttachment upload,
  ) async {
    final kind = officeKindOf(upload.name);
    final data = upload.base64Data;
    if (kind == null || data == null) {
      throw const FormatException(
        'Only .docx, .pptx and .xlsx files can be edited.',
      );
    }
    final imported = importOfficeFile(upload.name, base64Decode(data));
    final document = imported.document;
    final name = _safeName(upload.name, kind);
    if (document.title.isEmpty) {
      document.title = p.basenameWithoutExtension(name);
    }
    final session = await _register(conversationId, document, name);
    final label = switch (kind) {
      OfficeKind.docx => 'Word document',
      OfficeKind.pptx => 'PowerPoint deck',
      OfficeKind.xlsx => 'Excel workbook',
    };
    final text = [
      'The user uploaded the $label "$name". luma imported it as an editable '
          'copy with file_id ${session.file.artifactId}, now open beside the '
          'chat. Change it with edit_office_file (indices below) and look '
          'closer with read_office_file. Edits go to this copy; the uploaded '
          'original is not changed. Text, headings, lists, tables, slides and '
          'cell values were kept; pictures, charts and custom styling were not.',
      if (imported.truncated)
        "The file was larger than luma's limits, so only the first part was imported.",
      if (document.partCount == 0) 'The file has no text content yet.',
      '',
      officeContentsForPrompt(document),
    ].join('\n');
    return AssistantAttachment(
      name: name,
      mimeType: 'text/plain',
      text: text.length > 30000 ? text.substring(0, 30000) : text,
    );
  }

  Future<OfficeSession> _sessionFor(
    Object? rawId, {
    int? conversationId,
  }) async {
    final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId');
    if (id == null) throw const FormatException('file_id is required.');
    final cached = _sessions[id];
    if (cached != null &&
        (conversationId == null ||
            cached.file.conversationId == conversationId)) {
      return cached;
    }
    final artifacts = await repository.watchArtifacts().first;
    final record = artifacts
        .where(
          (a) =>
              a.id == id &&
              (conversationId == null || a.conversationId == conversationId),
        )
        .firstOrNull;
    if (record == null || officeKindOf(record.name) == null) {
      throw FormatException('There is no Office file with id $id.');
    }
    final session = await _loadSession(
      AssistantPreviewFile(
        path: record.path,
        name: record.name,
        artifactId: id,
        conversationId: record.conversationId,
      ),
    );
    if (session == null) {
      throw const FormatException(
        'This file was not made by luma, so it cannot be edited here.',
      );
    }
    return session;
  }

  /// Puts [session] in the panel with [focus] highlighted.
  void _show(OfficeSession session, OfficeFocus? focus) {
    _file = session.file;
    _picture = null;
    _session = session;
    _focus = focus;
    _revision++;
    notifyListeners();
  }

  Future<Map<String, dynamic>> _edit(Map<String, dynamic> input) async {
    final session = await _sessionFor(input['file_id']);
    final document = session.document;
    final action = input['action']?.toString() ?? '';
    final OfficeFocus focus;
    final pictures = <Map<String, String>>[];
    final missing = <String>[];
    if (document.kind == OfficeKind.xlsx) {
      final sheet =
          input['sheet']?.toString() ??
          (document.sheets.isEmpty ? 'Sheet1' : document.sheets.first.name);
      if (action == 'delete_sheet') {
        focus = document.deleteSheet(sheet);
      } else {
        final rows = _rows(input['rows']);
        focus = document.writeCells(
          sheetName: sheet,
          cell: input['cell']?.toString() ?? 'A1',
          values: [
            for (final row in rows)
              [
                for (final value in row is List ? row : [row])
                  value is num ? formatSheetNumber(value) : '${value ?? ''}',
              ],
          ],
        );
      }
    } else {
      var content = normalizeOfficeContent(input['content']?.toString() ?? '');
      if (content.length > 60000) {
        throw const FormatException(
          'Send at most 60,000 characters per edit; split it up.',
        );
      }
      if (document.kind == OfficeKind.docx) {
        final placed = await _placeStockImages(session, content);
        content = placed.content;
        pictures.addAll(placed.pictures);
        missing.addAll(placed.missing);
        await _checkPictureNames(session, content);
      } else if (splitStockLines(content).any((s) => s is StockRequest)) {
        throw const FormatException(
          'Stock photos go in Word documents and PDFs; slides cannot hold '
          'pictures yet. Leave the picture out of the deck.',
        );
      }
      focus = document.edit(
        action: action,
        index: _int(input['index']),
        content: content,
      );
    }
    return _saveEdit(session, focus, pictures: pictures, missing: missing);
  }

  Future<OfficeSession> _deckSession(int conversationId, Object? fileId) async {
    final session = await _sessionFor(fileId, conversationId: conversationId);
    if (session.document.kind != OfficeKind.pptx) {
      throw const FormatException('This tool needs a PowerPoint (.pptx) file.');
    }
    return session;
  }

  static int _slidePosition(Object? raw, String field, int min, int max) {
    final number = raw is num ? raw : num.tryParse('$raw');
    if (number == null ||
        !number.isFinite ||
        number < min ||
        number > max ||
        number.toInt() != number) {
      throw FormatException(
        '$field must be a whole number between $min and $max.',
      );
    }
    return number.toInt();
  }

  Future<Map<String, dynamic>> _editSlides(
    int conversationId,
    Map<String, dynamic> input,
  ) async {
    final session = await _deckSession(conversationId, input['file_id']);
    final slides = session.document.slides;
    if (slides.isEmpty) throw const FormatException('The deck is still empty.');
    final action = input['action'];
    if (action != 'move' && action != 'duplicate') {
      throw const FormatException('action must be move or duplicate.');
    }
    final first = _slidePosition(input['index'], 'index', 0, slides.length - 1);
    final last = _slidePosition(
      input['end_index'] ?? first,
      'end_index',
      first,
      slides.length - 1,
    );
    final length = last - first + 1;
    final moving = action == 'move';
    final destination = _slidePosition(
      input['destination_index'],
      'destination_index',
      0,
      moving ? slides.length - length : slides.length,
    );
    final selected = slides.sublist(first, last + 1);
    if (moving) {
      slides.removeRange(first, last + 1);
    }
    slides.insertAll(
      destination,
      moving
          ? selected
          : selected.map((slide) => OfficeSlide.fromJson(slide.toJson())),
    );
    return _saveEdit(
      session,
      OfficeFocus(
        activity: OfficeActivity.writing,
        start: destination,
        end: length > 1 ? destination + length - 1 : null,
      ),
    );
  }

  Future<Map<String, dynamic>> _reviewDeck(
    int conversationId,
    Map<String, dynamic> input,
  ) async {
    final session = await _deckSession(conversationId, input['file_id']);
    final document = session.document;
    final warnings = powerPointDeckWarnings(document);
    if (!identical(_session, session)) {
      _show(
        session,
        const OfficeFocus(activity: OfficeActivity.reading, start: -1),
      );
    }
    return {
      'status': 'ok',
      'file_id': session.file.artifactId,
      'title': document.title,
      'parts': document.partCount,
      'outline': document.outline(),
      'warning_count': warnings.length,
      'warnings': warnings.take(12).toList(),
      ..._guidanceFor(OfficeKind.pptx),
    };
  }

  Future<Map<String, dynamic>> _saveEdit(
    OfficeSession session,
    OfficeFocus focus, {
    List<Map<String, String>> pictures = const [],
    List<String> missing = const [],
  }) async {
    await _save(session);
    _show(session, focus);
    final document = session.document;
    final warnings = [...missing, ...officeQualityWarnings(document, focus)];
    return {
      'status': session.saveError == null ? 'saved' : 'saved_in_luma_only',
      if (session.saveError != null) 'message': session.saveError,
      'file_id': session.file.artifactId,
      'parts': document.partCount,
      'changed': _describe(document.kind, focus),
      if (pictures.isNotEmpty) 'pictures': pictures,
      if (warnings.isNotEmpty) ...{
        'warnings': warnings,
        'next_step':
            'The edit was saved, but fix these with another edit before you '
            'finish, unless one is intended.',
      },
    };
  }

  Future<Map<String, dynamic>> _read(
    int conversationId,
    Map<String, dynamic> input,
  ) async {
    if (input['file_id'] == null) {
      final artifacts = await repository.watchArtifacts().first;
      return {
        'status': 'ok',
        'files': [
          for (final a in artifacts)
            if (a.conversationId == conversationId &&
                officeKindOf(a.name) != null)
              {'file_id': a.id, 'name': a.name},
        ],
      };
    }
    final session = await _sessionFor(input['file_id']);
    final document = session.document;
    final authoringGuidance = _guidanceFor(document.kind);
    final index = _int(input['index']);
    if (index == null) {
      _show(
        session,
        const OfficeFocus(activity: OfficeActivity.reading, start: -1),
      );
      return {
        'status': 'ok',
        'file_id': session.file.artifactId,
        'type': document.kind.name,
        'title': document.title,
        'outline': document.outline(),
        ...authoringGuidance,
      };
    }
    if (index < 0 || index >= document.partCount) {
      throw FormatException(
        document.partCount == 0
            ? 'The file is still empty.'
            : 'index must be between 0 and ${document.partCount - 1}.',
      );
    }
    final end = (_int(input['end_index']) ?? index).clamp(
      index,
      document.partCount - 1,
    );
    if (document.kind == OfficeKind.xlsx) {
      final sheet = document.sheets[index];
      final range = input['range']?.toString().split(':');
      final from = range == null ? (0, 0) : parseCellName(range.first);
      final to = range == null
          ? (sheet.rows.length - 1, sheet.columnCount - 1)
          : parseCellName(range.last);
      if (from == null || to == null) {
        throw const FormatException('range must look like A1:D20.');
      }
      _show(
        session,
        OfficeFocus(
          activity: OfficeActivity.reading,
          start: index,
          cellStart: from,
          cellEnd: (to.$1.clamp(from.$1, from.$1 + 199), to.$2),
        ),
      );
      return {
        'status': 'ok',
        'sheet': sheet.name,
        ...authoringGuidance,
        'rows': [
          for (var r = from.$1; r <= to.$1 && r < from.$1 + 200; r++)
            {
              'row': r + 1,
              'cells': [
                for (var c = from.$2; c <= to.$2; c++) sheet.cell(r, c),
              ],
            },
        ],
      };
    }
    _show(
      session,
      OfficeFocus(
        activity: OfficeActivity.reading,
        start: index,
        end: end == index ? null : end,
      ),
    );
    final text = [
      for (var i = index; i <= end; i++) '[$i]\n${document.readPart(i)}',
    ].join('\n\n');
    return {
      'status': 'ok',
      ...authoringGuidance,
      'content': text.length > 20000 ? '${text.substring(0, 20000)}…' : text,
    };
  }

  /// Swaps each `![caption](stock:words)` line in [content] for a picture
  /// found by [_stockImages] and saved in the document's images folder. A
  /// photo that cannot be found is left out and named in `missing`, so the
  /// text of the edit is still saved.
  Future<
    ({String content, List<Map<String, String>> pictures, List<String> missing})
  >
  _placeStockImages(OfficeSession session, String content) async {
    final segments = splitStockLines(content);
    final pictures = <Map<String, String>>[];
    final missing = <String>[];
    if (!segments.any((s) => s is StockRequest)) {
      return (content: content, pictures: pictures, missing: missing);
    }
    final folder = Directory(imagesDir(session.file.path));
    await folder.create(recursive: true);
    final avoid = {
      for (final block in session.document.blocks)
        if (block.type == DocBlockType.image)
          p.basenameWithoutExtension(block.src),
    };
    final out = StringBuffer();
    for (final segment in segments) {
      if (segment is StockText) {
        out.write(segment.text);
        continue;
      }
      final request = segment as StockRequest;
      final StockImage image;
      try {
        image = await _stockImages.find(request.query, avoid: avoid);
      } on FormatException catch (e) {
        missing.add(
          'The picture "${request.caption.isEmpty ? request.query : request.caption}" '
          'was left out: ${e.message}',
        );
        continue;
      }
      final stem = image.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final name =
          '${stem.isEmpty ? 'photo' : stem.substring(0, stem.length.clamp(0, 76))}.${image.extension}';
      avoid.add(p.basenameWithoutExtension(name));
      await File(
        p.join(folder.path, name),
      ).writeAsBytes(image.bytes, flush: true);
      final caption = request.caption.replaceAll(']', '');
      out.write('![$caption](image:$name "${image.credit}")');
      pictures.add({
        'image': name,
        'caption': caption,
        'credit': image.credit,
        if (image.landingUrl.isNotEmpty) 'source': image.landingUrl,
      });
    }
    return (content: out.toString(), pictures: pictures, missing: missing);
  }

  static final _pictureRef = RegExp(
    r'^\s*!\[[^\]]*\]\(image:([^\s)"]+)',
    multiLine: true,
  );

  /// Refuses `image:` names the document's images folder does not hold, so
  /// a model cannot make up a picture or point outside the folder.
  Future<void> _checkPictureNames(OfficeSession session, String content) async {
    for (final match in _pictureRef.allMatches(content)) {
      final name = match.group(1)!;
      if (!docImageName.hasMatch(name) ||
          !await File(p.join(imagesDir(session.file.path), name)).exists()) {
        throw FormatException(
          '"image:$name" is not a picture in this document. Keep the image '
          'lines read_office_file showed, or add a new photo with '
          '![caption](stock:search words).',
        );
      }
    }
  }

  /// The bytes of the Word document's pictures, by name.
  Future<Map<String, Uint8List>> _picturesOf(OfficeSession session) async {
    final images = <String, Uint8List>{};
    if (session.document.kind != OfficeKind.docx) return images;
    for (final block in session.document.blocks) {
      if (block.type != DocBlockType.image || images.containsKey(block.src)) {
        continue;
      }
      final file = File(p.join(imagesDir(session.file.path), block.src));
      if (await file.exists()) images[block.src] = await file.readAsBytes();
    }
    return images;
  }

  Future<void> _save(OfficeSession session) async {
    final path = session.file.path;
    await File(
      sidecarPath(path),
    ).writeAsString(jsonEncode(session.document.toJson()), flush: true);
    final images = await _picturesOf(session);
    try {
      await File(path).writeAsBytes(
        exportOfficeDocument(session.document, images: images),
        flush: true,
      );
      session.saveError = null;
    } on FileSystemException {
      session.saveError =
          'The file is open in another program, so only luma\'s copy was '
          'updated. Ask the user to close it; the next edit saves everything.';
    }
  }

  static String _describe(OfficeKind kind, OfficeFocus focus) {
    if (kind == OfficeKind.xlsx) {
      final from = focus.cellStart;
      final to = focus.cellEnd;
      if (from == null) return 'sheet ${focus.start}';
      return '${cellName(from.$1, from.$2)}:${cellName((to ?? from).$1, (to ?? from).$2)}';
    }
    final noun = kind == OfficeKind.docx ? 'block' : 'slide';
    if (focus.activity == OfficeActivity.deleting) return '$noun removed';
    return focus.end == null
        ? '$noun ${focus.start}'
        : '${noun}s ${focus.start}-${focus.end}';
  }
}

/// Makes the [AssistantWorkbench] reachable from chat bubbles and the
/// Artifacts library, so opening a file shows it in the preview panel.
class AssistantWorkbenchScope extends InheritedWidget {
  const AssistantWorkbenchScope({
    super.key,
    required this.workbench,
    required super.child,
  });
  final AssistantWorkbench workbench;

  static AssistantWorkbench? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<AssistantWorkbenchScope>()
      ?.workbench;

  @override
  bool updateShouldNotify(AssistantWorkbenchScope oldWidget) =>
      workbench != oldWidget.workbench;
}
