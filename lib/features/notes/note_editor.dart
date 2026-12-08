import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../l10n/app_localizations.dart';
import '../../settings/settings_controller.dart';
import '../../settings/settings_scope.dart';
import '../../theme/luma_theme.dart';
import '../chat/clipboard_files.dart';
import 'note_ai.dart';
import 'note_ai_panel.dart';
import 'note_document.dart';
import 'note_embeds.dart';
import 'note_export.dart';
import 'note_markdown.dart';
import 'note_page_dialog.dart';
import 'note_page_setup.dart';
import 'note_text_case.dart';
import 'note_view.dart';
import 'notes_repository.dart';
import 'proofing/note_proof_panel.dart';
import 'proofing/note_proofing.dart';

const double _baseFontSize = 16;
const List<int> _fontSizes = [8, 9, 10, 11, 12, 14, 16, 18, 20, 24, 28, 32, 36, 48, 72];

const List<String> _textColors = [
  '#e53935', '#fb8c00', '#fdd835', '#43a047', '#00acc1', '#1e88e5', '#5e35b1', '#d81b60',
  '#b71c1c', '#e65100', '#f9a825', '#1b5e20', '#006064', '#0d47a1', '#311b92', '#880e4f',
  '#ffffff', '#e0e0e0', '#bdbdbd', '#9e9e9e', '#757575', '#616161', '#424242', '#000000',
];

const List<String> _highlightColors = [
  '#66ffeb3b', '#664caf50', '#6600bcd4', '#662196f3',
  '#669c27b0', '#66e91e63', '#66f44336', '#66ff9800',
];

const List<String> _symbols = [
  '©', '®', '™', '€', '£', '¥', '¢', '°',
  '±', '×', '÷', '≈', '≠', '≤', '≥', '∞',
  '√', 'π', 'µ', 'Ω', '∑', '½', '¼', '¾',
  '→', '←', '↑', '↓', '⇒', '↔', '•', '…',
  '–', '—', '§', '¶', '†', '‰', '«', '»',
  '✓', '✗', '★', '☆', '♥', '☐', '☑', '✉',
];

const List<double> _lineSpacings = [1.0, 1.15, 1.5, 2.0];

/// Font families offered in the ribbon. Windows has the usual document fonts
/// installed; elsewhere only the generic families are certain to resolve.
/// LumaPixel ships with the app, so it is there on every platform.
List<(String family, String label)> _fontChoices(L t) => [
  if (defaultTargetPlatform == TargetPlatform.windows) ...[
    for (final f in const [
      'Arial',
      'Calibri',
      'Cambria',
      'Comic Sans MS',
      'Consolas',
      'Courier New',
      'Georgia',
      'Segoe UI',
      'Times New Roman',
      'Verdana',
    ])
      (f, f),
  ] else ...[
    ('sans-serif', t.notesEditorFontSans),
    ('serif', t.notesEditorFontSerif),
    ('monospace', t.notesEditorFontMono),
  ],
  ('LumaPixel', 'Luma Pixel'),
];

/// Parses the `#rrggbb` / `#aarrggbb` strings the editor stores.
Color? noteColor(Object? value) {
  if (value is! String || !value.startsWith('#')) return null;
  final hex = value.substring(1);
  final parsed = int.tryParse(hex.length == 6 ? 'ff$hex' : hex, radix: 16);
  return parsed == null ? null : Color(parsed);
}

String formatNoteTime(L t, DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inSeconds < 60) return t.commonJustNow;
  if (diff.inMinutes < 60) return t.commonMinutesAgo(diff.inMinutes);
  if (diff.inHours < 24) return t.commonHoursAgo(diff.inHours);
  if (diff.inDays < 7) return t.commonDaysAgo(diff.inDays);
  return '${dt.day}/${dt.month}/${dt.year}';
}

/// A typed link address made safe to open: a bare `example.com` becomes
/// `https://example.com`, and only web, mail and phone links are accepted.
/// Returns null for anything else.
String? normalizeNoteLink(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(value);
  final candidate = hasScheme
      ? value
      : value.contains('@') && !value.contains('/')
      ? 'mailto:$value'
      : 'https://$value';
  final uri = Uri.tryParse(candidate);
  if (uri == null) return null;
  const allowed = {'http', 'https', 'mailto', 'tel'};
  if (!allowed.contains(uri.scheme.toLowerCase())) return null;
  if ((uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isEmpty) {
    return null;
  }
  return candidate;
}

class _FindIntent extends Intent {
  const _FindIntent();
}

class _ReplaceIntent extends Intent {
  const _ReplaceIntent();
}

class _LinkIntent extends Intent {
  const _LinkIntent();
}

class _PasteTextOnlyIntent extends Intent {
  const _PasteTextOnlyIntent();
}

class _PageBreakIntent extends Intent {
  const _PageBreakIntent();
}

class _GoToPageIntent extends Intent {
  const _GoToPageIntent();
}

enum _RibbonTab { home, insert, layout, review, view }

/// Languages offered for spelling and grammar, by their own names.
const Map<String, String> _proofLanguages = {
  'en': 'English',
  'nl': 'Nederlands',
  'fr': 'Français',
  'es': 'Español',
  'de': 'Deutsch',
};

typedef _TextCounts = ({int words, int characters});

/// A heading in the navigation pane: where it starts, its level and text.
typedef _Heading = ({int offset, int level, String text});

/// Inline formatting the format painter never copies: a link belongs to the
/// text it points from.
const Set<String> _unpaintedKeys = {'link'};

/// A note opened as a document: a tabbed ribbon (Home, Insert, Layout, View)
/// over a page of the note's paper size, with page and word counts underneath. Edits save on their own shortly after
/// typing stops, on Ctrl+S, and when the editor closes.
class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.note,
    required this.onSave,
    required this.onClose,
    required this.onDelete,
    this.onPageSetup,
    this.ai,
    this.proofreader,
  });

  final Note note;
  final void Function(String title, List<Map<String, Object?>> rich) onSave;
  final VoidCallback onClose;
  final VoidCallback onDelete;

  /// Saves a new paper size, orientation or margins for the note.
  final ValueChanged<NotePageSetup>? onPageSetup;

  /// Writes text for the AI side panel. Without it the panel's button is
  /// hidden.
  final NoteAiService? ai;

  /// Checks spelling and grammar. Defaults to the device's own spell
  /// checker; tests pass one with a fixed dictionary.
  final NoteProofreader? proofreader;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

enum _SaveState { untouched, pending, saved }

class _NoteEditorState extends State<NoteEditor> with WidgetsBindingObserver {
  late final TextEditingController _title = TextEditingController(
    text: widget.note.title,
  );
  late final QuillController _controller = QuillController(
    document: Document.fromJson(
      NoteDocument.normalize(
        widget.note.rich ?? NoteDocument.fromPlain(widget.note.content),
      ),
    ),
    selection: const TextSelection.collapsed(offset: 0),
    config: QuillControllerConfig(
      // Pasted HTML can carry remote images and size or colour values the
      // editor cannot render; both would break the page, so they are
      // dropped. Pictures copied inside the editor are kept.
      // ignore: experimental_member_use
      clipboardConfig: QuillClipboardConfig(
        // ignore: experimental_member_use
        onRichTextPaste: (delta, isExternal) async {
          final cleaned = NoteDocument.cleanFragment(delta.toJson());
          if (!isExternal) return Delta.fromJson(cleaned);
          final plain = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
          return Delta.fromJson(
            plain == null
                ? cleaned
                : NoteDocument.restoreBreaks(cleaned, plain),
          );
        },
        // ignore: experimental_member_use
        onClipboardPaste: _pastePictures,
        onImagePaste: NoteImages.prepare,
      ),
    ),
  );
  final FocusNode _focus = FocusNode();
  final ScrollController _scroll = ScrollController();
  final GlobalKey<EditorState> _editorKey = GlobalKey<EditorState>();
  final ValueNotifier<_SaveState> _saveState = ValueNotifier(
    _SaveState.untouched,
  );
  final ValueNotifier<_TextCounts> _counts = ValueNotifier((
    words: 0,
    characters: 0,
  ));
  final Set<_RenderPageBreakSpace> _pageBreaks = {};
  late final StreamSubscription<DocChange> _changes;

  /// Table cells focus under this node, not under the editor's [_focus].
  final FocusNode _embedFocusParent = FocusNode(
    debugLabel: 'note embeds',
    canRequestFocus: false,
    skipTraversal: true,
  );
  final Set<VoidCallback> _flushers = {};
  final Map<String, String> _pendingTables = {};
  NoteEmbedHost? _embedHost;
  bool _isolating = false;
  Timer? _saveTimer;
  bool _dirty = false;
  bool _closed = false;
  late String _savedTitle = widget.note.title;

  _RibbonTab _tab = _RibbonTab.home;
  SettingsController? _settings;
  NoteViewPrefs _localView = const NoteViewPrefs();

  bool _findOpen = false;
  bool _replaceOpen = false;
  bool _matchCase = false;
  bool _wholeWords = false;
  bool _bulkEdit = false;
  final TextEditingController _findText = TextEditingController();
  final TextEditingController _replaceText = TextEditingController();
  final FocusNode _findFocus = FocusNode();
  List<int> _matches = const [];
  int _matchIndex = -1;
  int? _replacedCount;

  late NotePageSetup _pageSetup = widget.note.page ?? const NotePageSetup();
  final ValueNotifier<(int, int)> _pages = ValueNotifier((0, 0));
  int _pageCount = 1;
  double? _layoutPageHeight;
  double _layoutPadTop = 0;
  bool _caretPageScheduled = false;
  int? _pageBreakCaret;
  final ValueNotifier<List<_Heading>> _headings = ValueNotifier(const []);

  /// The inline formatting the format painter is carrying, or null when it
  /// is off.
  Map<String, Object?>? _painter;
  bool _focusMode = false;

  bool _aiOpen = false;
  NoteAiSession? _aiSession;
  final ValueNotifier<String> _selectedText = ValueNotifier('');

  late final NoteProofreader _proofreader =
      widget.proofreader ?? NoteProofreader();

  /// Every issue the last check found, carried through edits since.
  List<ProofIssue> _proofAll = const [];

  /// What is underlined: [_proofAll] minus a word the caret is still at the
  /// end of, so a word being typed isn't flagged half-written.
  final ValueNotifier<List<ProofIssue>> _proofIssues = ValueNotifier(const []);
  final ValueNotifier<bool> _proofChecking = ValueNotifier(false);
  final Set<String> _proofIgnored = {};

  /// Bumped on every edit, so a check that is part-way through can tell
  /// whether the text it is reading is still the note's.
  int _docVersion = 0;

  /// Words whose suggestions are being fetched right now.
  final Set<String> _proofSuggesting = {};
  Timer? _proofTimer;
  int _proofRun = 0;
  bool _proofOpen = false;
  Object? _proofKey;
  String? _proofMissingDictionary;
  String? _proofDictionaryLanguage;

  /// Built once per page palette/locale and handed back unchanged on every
  /// rebuild. A new QuillEditor makes flutter_quill re-merge its styles,
  /// which re-lays out every line; each autosave rebuilds this widget.
  Widget? _editor;
  Object? _editorInputs;

  NoteViewPrefs get _view {
    final settings = _settings;
    return settings == null
        ? _localView
        : NoteViewPrefs.fromJson(settings.noteView);
  }

  void _setView(NoteViewPrefs view) {
    final settings = _settings;
    if (settings == null) {
      setState(() => _localView = view);
    } else {
      settings.setNoteView(view.toJson());
    }
  }

  void _zoomBy(int direction) =>
      _setView(_view.copyWith(zoom: _view.stepZoom(direction)));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _changes = _controller.document.changes.listen((change) {
      _docVersion++;
      _markDirty();
      if (_findOpen && !_bulkEdit) _refreshMatches();
      if (change.source == ChangeSource.local) {
        _keepEmbedsOnOwnLine(change.change);
      }
      _carryProof(change.change);
    });
    _proofIssues.addListener(_repaintProof);
    _title.addListener(() {
      if (_title.text != _savedTitle) _markDirty();
    });
    _controller.addListener(_readSelection);
    _updateCounts();
    if (widget.note.title.isNotEmpty || widget.note.content.isNotEmpty) {
      _controller.moveCursorToEnd();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _settings = context
        .dependOnInheritedWidgetOfExactType<SettingsScope>()
        ?.notifier;
  }

  Widget _editorFor(NotePagePalette palette) {
    final luma = context.luma;
    final placeholder = L.of(context).notesJotHint;
    final inputs = (palette, placeholder, luma);
    if (_editor != null && _editorInputs == inputs) return _editor!;
    _editorInputs = inputs;
    final host = _embedHost = NoteEmbedHost(
      palette: palette,
      focusParent: _embedFocusParent,
      flushers: _flushers,
      onLeave: _leaveEmbed,
      onWrite: () => _dirty = true,
      onDisposedPending: (from, to) => _pendingTables[from] = to,
    );
    return _editor = QuillEditor(
      controller: _controller,
      focusNode: _focus,
      scrollController: _scroll,
      config: QuillEditorConfig(
        editorKey: _editorKey,
        scrollable: false,
        placeholder: placeholder,
        embedBuilders: [
          NoteImageEmbedBuilder(host),
          NoteTableEmbedBuilder(host),
          _PageBreakEmbedBuilder(palette, _pageBreaks, _focus),
        ],
        customStyles: _editorStyles(context, palette),
        showCodeBlockLineNumbers: false,
        textSpanBuilder: _proofSpan,
        contextMenuBuilder: _contextMenu,
        customShortcuts: const {
          SingleActivator(LogicalKeyboardKey.keyF, control: true):
              _FindIntent(),
          SingleActivator(LogicalKeyboardKey.keyH, control: true):
              _ReplaceIntent(),
          SingleActivator(LogicalKeyboardKey.keyK, control: true):
              _LinkIntent(),
          SingleActivator(LogicalKeyboardKey.keyV, control: true, shift: true):
              _PasteTextOnlyIntent(),
          SingleActivator(LogicalKeyboardKey.enter, control: true):
              _PageBreakIntent(),
          SingleActivator(LogicalKeyboardKey.keyG, control: true):
              _GoToPageIntent(),
        },
        customActions: {
          _FindIntent: CallbackAction<_FindIntent>(
            onInvoke: (_) => _openFind(),
          ),
          _ReplaceIntent: CallbackAction<_ReplaceIntent>(
            onInvoke: (_) => _openFind(replace: true),
          ),
          _LinkIntent: CallbackAction<_LinkIntent>(
            onInvoke: (_) => _editLink(),
          ),
          _PasteTextOnlyIntent: CallbackAction<_PasteTextOnlyIntent>(
            onInvoke: (_) => _pasteTextOnly(),
          ),
          _PageBreakIntent: CallbackAction<_PageBreakIntent>(
            onInvoke: (_) => _insertPageBreak(),
          ),
          _GoToPageIntent: CallbackAction<_GoToPageIntent>(
            onInvoke: (_) => _showGoToPage(),
          ),
        },
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    if (_pendingTables.isNotEmpty) _dirty = true;
    if (_dirty && !_closed) {
      final title = _title.text;
      final rich = _currentRich();
      final onSave = widget.onSave;
      WidgetsBinding.instance.addPostFrameCallback((_) => onSave(title, rich));
    }
    _changes.cancel();
    _controller.removeListener(_readSelection);
    _proofTimer?.cancel();
    _proofIssues.dispose();
    _proofChecking.dispose();
    if (widget.proofreader == null) _proofreader.dispose();
    _aiSession?.dispose();
    _selectedText.dispose();
    _controller.dispose();
    _title.dispose();
    _focus.dispose();
    _scroll.dispose();
    _saveState.dispose();
    _counts.dispose();
    _pages.dispose();
    _headings.dispose();
    _findText.dispose();
    _replaceText.dispose();
    _findFocus.dispose();
    _embedFocusParent.dispose();
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    if (_findOpen) {
      _closeFind();
      return true;
    }
    if (_focusMode) {
      setState(() => _focusMode = false);
      return true;
    }
    if (_aiOpen || _proofOpen) {
      setState(() => _aiOpen = _proofOpen = false);
      return true;
    }
    _close();
    return true;
  }

  /// The document as delta ops, with the edits of any table that was torn
  /// down before it could write them (see [NoteEmbedHost.onDisposedPending]).
  List<Map<String, Object?>> _currentRich() {
    final ops = _controller.document.toDelta().toJson();
    if (_pendingTables.isEmpty) return NoteDocument.normalize(ops);
    return NoteDocument.normalize([
      for (final op in ops)
        if (op['insert'] case {NoteEmbed.tableType: final String data}
            when _pendingTables.containsKey(data))
          {
            ...op,
            'insert': {NoteEmbed.tableType: _pendingTables[data]},
          }
        else
          op,
    ]);
  }

  void _markDirty() {
    _dirty = true;
    _saveState.value = _SaveState.pending;
    _updateCounts();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _save);
  }

  void _updateCounts() {
    _counts.value = _countText(_controller.document.toPlainText());
    final headings = _readHeadings();
    if (!listEquals(headings, _headings.value)) _headings.value = headings;
  }

  static final _words = RegExp(r'\S+');

  static _TextCounts _countText(String text) {
    final visible = text.replaceAll(Embed.kObjectReplacementCharacter, '');
    return (
      words: _words.allMatches(visible).length,
      characters: visible.replaceAll('\n', '').characters.length,
    );
  }

  Future<void> _showWordCount() async {
    final t = L.of(context);
    final document = _counts.value;
    final selectedText = _selectedText.value;
    final selection = _countText(selectedText);
    final sections = [
      (t.notesEditorCountDocument, document),
      if (selectedText.isNotEmpty) (t.notesEditorCountSelection, selection),
    ];
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.notesEditorDocumentStatistics),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (label, counts) in sections)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.titleSmall),
                    Text(t.notesEditorWordCount(counts.words)),
                    Text(t.notesEditorCharacterCount(counts.characters)),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.commonClose),
          ),
        ],
      ),
    );
  }

  List<_Heading> _readHeadings() => [
    for (final node in _controller.document.root.children)
      if (node is Line &&
          node.style.attributes[Attribute.header.key]?.value is int &&
          node.toPlainText().trim().isNotEmpty)
        (
          offset: node.documentOffset,
          level: node.style.attributes[Attribute.header.key]!.value as int,
          text: node.toPlainText().trim(),
        ),
  ];

  void _jumpTo(int offset) {
    _controller.updateSelection(
      TextSelection.collapsed(offset: offset),
      ChangeSource.local,
    );
    _focus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(offset));
  }

  void _save() {
    _saveTimer?.cancel();
    for (final flush in _flushers.toList()) {
      flush();
    }
    if (!_dirty) return;
    _dirty = false;
    _savedTitle = _title.text;
    widget.onSave(_title.text, _currentRich());
    if (mounted) _saveState.value = _SaveState.saved;
  }

  void _close() {
    if (_closed) return;
    _save();
    _closed = true;
    widget.onClose();
  }

  void _delete() {
    _saveTimer?.cancel();
    _dirty = false;
    _closed = true;
    widget.onDelete();
  }

  void _focusEnd() {
    _focus.requestFocus();
    _controller.moveCursorToEnd();
  }

  // ---- Insert ---------------------------------------------------------------

  /// Puts [text] at the caret, replacing any selection.
  void _insertText(String text, {bool keepDestinationStyle = false}) {
    final doc = _controller.document;
    final sel = _controller.selection;
    final docEnd = doc.length - 1;
    final start = sel.isValid ? sel.start.clamp(0, docEnd) : docEnd;
    final end = sel.isValid ? sel.end.clamp(start, docEnd) : start;
    final caret = TextSelection.collapsed(offset: start + text.length);
    if (keepDestinationStyle) {
      final style = doc.collectStyle(start, 0).mergeAll(_controller.toggledStyle);
      final inline = {
        for (final attribute in style.attributes.values)
          if (attribute.isInline && attribute.key != Attribute.link.key)
            attribute.key: attribute.value,
      };
      final block = {
        for (final attribute in style.attributes.values)
          if (attribute.scope == AttributeScope.block)
            attribute.key: attribute.value,
      };
      final delta = Delta()..retain(start);
      if (end > start) delta.delete(end - start);
      for (final (index, line) in text.split('\n').indexed) {
        if (index > 0) delta.insert('\n', block);
        if (line.isNotEmpty) delta.insert(line, inline);
      }
      _controller.compose(delta, sel, ChangeSource.local);
      _controller.updateSelection(caret, ChangeSource.local);
    } else {
      _controller.replaceText(start, end - start, text, caret);
    }
    _focus.requestFocus();
  }

  void _insertPageBreak() {
    _insertEmbed({NoteEmbed.pageBreakType: NoteEmbed.pageBreakData});
    _focus.requestFocus();
    final offset = _controller.selection.extentOffset;
    if (_layoutPageHeight == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(offset));
    } else {
      _pageBreakCaret = offset;
    }
  }

  /// Puts an embed at the caret on a line of its own: the line the
  /// caret is in is split around it, and a selection is replaced. The caret
  /// ends up on the line after it.
  void _insertEmbed(
    Map<String, Object?> insert, [
    Map<String, Object?>? attributes,
  ]) {
    final doc = _controller.document;
    final sel = _controller.selection;
    final last = doc.length - 1;
    final start = sel.isValid ? sel.start.clamp(0, last) : last;
    final end = sel.isValid ? sel.end.clamp(start, last) : start;
    final plain = doc.toPlainText();
    final delta = Delta()..retain(start);
    if (end > start) delta.delete(end - start);
    var caret = start;
    if (start > 0 && plain[start - 1] != '\n') {
      final line = doc.queryChild(start).node;
      delta.insert('\n', line?.style.toJson());
      caret++;
    }
    delta
      ..insert(insert, attributes)
      ..insert('\n');
    caret += 2;
    _controller.compose(delta, _controller.selection, ChangeSource.local);
    _controller.updateSelection(
      TextSelection.collapsed(offset: caret),
      ChangeSource.local,
    );
    _dirty = true;
  }

  // ---- Spelling & grammar ---------------------------------------------------

  String get _proofLanguage =>
      _view.proofLanguage ?? Localizations.localeOf(context).languageCode;

  /// Checks the note again once typing has paused.
  void _scheduleProof({Duration delay = const Duration(milliseconds: 600)}) {
    _proofTimer?.cancel();
    if (!_view.proofing) {
      _proofRun++;
      _proofAll = const [];
      _showProof();
      _proofChecking.value = false;
      return;
    }
    _proofTimer = Timer(delay, _runProof);
  }

  Future<void> _runProof() async {
    if (!mounted || !_view.proofing) return;
    final run = ++_proofRun;
    final language = _proofLanguage;
    final text = _controller.document.toPlainText();
    final version = _docVersion;
    _proofChecking.value = true;
    final shown = Stopwatch()..start();
    final List<ProofIssue> issues;
    try {
      issues = await _proofreader.check(
        text,
        language: language,
        words: _view.proofWords.toSet(),
        ignored: _proofIgnored,
        skip: _proofSkips(),
        onProgress: (found, checkedTo) {
          // A long paste is read bit by bit: show what is found so far,
          // keeping the older underlines on the part not reached yet.
          if (!mounted || run != _proofRun || version != _docVersion) return;
          if (shown.elapsedMilliseconds < 250) return;
          shown.reset();
          _proofAll = [
            ...found,
            for (final issue in _proofAll)
              if (issue.start >= checkedTo) issue,
          ];
          _showProof();
        },
      );
    } catch (_) {
      if (mounted && run == _proofRun) _proofChecking.value = false;
      return;
    }
    if (!mounted || run != _proofRun) return;
    if (_controller.document.toPlainText() != text) {
      // Edited while an asynchronous checker was busy: check again.
      _scheduleProof();
      return;
    }
    _proofChecking.value = false;
    _proofAll = issues;
    _showProof();
    if (_proofDictionaryLanguage != language) {
      _proofDictionaryLanguage = language;
      final has = await _proofreader.hasDictionary(language);
      if (!mounted) return;
      setState(() {
        _proofMissingDictionary = has
            ? null
            : _proofLanguages[language] ?? language;
      });
    }
  }

  /// Keeps the underlines on their words while typing moves them, until the
  /// next check catches up.
  void _carryProof(Delta change) {
    if (_proofAll.isEmpty) {
      _scheduleProof();
      return;
    }
    _proofAll = carryProofIssues(
      _proofAll,
      _controller.document.toPlainText(),
      (offset) => change.transformPosition(offset, force: false),
    );
    _showProof();
    _scheduleProof();
  }

  /// Publishes what is underlined: everything except a misspelling the caret
  /// sits right at the end of, which is still being typed.
  void _showProof() {
    final sel = _controller.selection;
    final caret = sel.isValid && sel.isCollapsed ? sel.baseOffset : -1;
    final visible = [
      for (final issue in _proofAll)
        if (!(issue.kind == ProofKind.spelling && issue.end == caret)) issue,
    ];
    if (!listEquals(visible, _proofIssues.value)) _proofIssues.value = visible;
    final atCaret = _issueAtSelection();
    if (atCaret != null) _requestSuggestions(atCaret);
  }

  /// Looks up replacements for [issue]'s word if the check left them out,
  /// then shows them on every issue with that word.
  void _requestSuggestions(ProofIssue issue) {
    if (!issue.suggestionsPending || !_proofSuggesting.add(issue.text)) return;
    final word = issue.text;
    _proofreader.suggest(word, _proofLanguage).then((found) {
      _proofSuggesting.remove(word);
      if (!mounted) return;
      _proofAll = [
        for (final i in _proofAll)
          i.suggestionsPending && i.text == word ? i.withSuggestions(found) : i,
      ];
      _showProof();
    });
  }

  /// The editor is built once and handed back unchanged (see [_editor]), so
  /// new underlines are drawn by rebuilding its lines directly.
  void _repaintProof() {
    void repaint() {
      final element = _editorKey.currentContext as Element?;
      if (element != null && element.mounted) element.markNeedsBuild();
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => repaint());
    } else {
      repaint();
    }
  }

  /// Code blocks, inline code and links are never checked.
  List<ProofSkip> _proofSkips() {
    final skips = <ProofSkip>[];
    var offset = 0;
    void visitLine(Line line, bool code) {
      if (code || line.style.containsKey(Attribute.codeBlock.key)) {
        skips.add((start: offset, end: offset + line.length));
        offset += line.length;
        return;
      }
      for (final leaf in line.children) {
        final attrs = leaf.style.attributes;
        if (attrs.containsKey(Attribute.inlineCode.key) ||
            attrs.containsKey(Attribute.link.key)) {
          skips.add((start: offset, end: offset + leaf.length));
        }
        offset += leaf.length;
      }
      offset += line.length - line.children.fold<int>(0, (s, l) => s + l.length);
    }

    for (final node in _controller.document.root.children) {
      if (node is Line) {
        visitLine(node, false);
      } else if (node is Block) {
        final code = node.style.containsKey(Attribute.codeBlock.key);
        for (final child in node.children) {
          if (child is Line) visitLine(child, code);
        }
      }
    }
    return skips;
  }

  /// Draws the editor's text with wavy underlines under the issues.
  InlineSpan _proofSpan(
    BuildContext context,
    Node node,
    int nodeOffset,
    String text,
    TextStyle? style,
    GestureRecognizer? recognizer,
  ) {
    final issues = _proofIssues.value;
    if (issues.isEmpty || text.isEmpty) {
      return defaultSpanBuilder(
        context,
        node,
        nodeOffset,
        text,
        style,
        recognizer,
      );
    }
    final start = node.documentOffset + nodeOffset;
    final end = start + text.length;
    var lo = 0;
    var hi = issues.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (issues[mid].end <= start) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo >= issues.length || issues[lo].start >= end) {
      return defaultSpanBuilder(
        context,
        node,
        nodeOffset,
        text,
        style,
        recognizer,
      );
    }
    final cursor = recognizer != null ? SystemMouseCursors.click : null;
    TextSpan piece(int from, int to, TextStyle? pieceStyle) => TextSpan(
      text: text.substring(from - start, to - start),
      style: pieceStyle,
      recognizer: recognizer,
      mouseCursor: cursor,
    );
    final children = <InlineSpan>[];
    var at = start;
    for (var i = lo; i < issues.length && issues[i].start < end; i++) {
      final issue = issues[i];
      final from = math.max(issue.start, at);
      final to = math.min(issue.end, end);
      if (from >= to) continue;
      if (from > at) children.add(piece(at, from, style));
      children.add(piece(from, to, _squiggle(style, issue.kind)));
      at = to;
    }
    if (at < end) children.add(piece(at, end, style));
    return TextSpan(children: children);
  }

  static TextStyle _squiggle(TextStyle? style, ProofKind kind) {
    final base = style ?? const TextStyle();
    final existing = base.decoration;
    return base.copyWith(
      decoration: existing == null || existing == TextDecoration.none
          ? TextDecoration.underline
          : TextDecoration.combine([existing, TextDecoration.underline]),
      decorationStyle: TextDecorationStyle.wavy,
      decorationColor: proofColor(kind),
      decorationThickness: 1.3,
    );
  }

  /// The issue under the caret or selection, if any.
  ProofIssue? _issueAtSelection() {
    final sel = _controller.selection;
    if (!sel.isValid) return null;
    for (final issue in _proofAll) {
      if (sel.isCollapsed
          ? issue.contains(sel.baseOffset)
          : sel.start >= issue.start && sel.end <= issue.end ||
                sel.start == issue.start && sel.end == issue.end) {
        return issue;
      }
    }
    return null;
  }

  /// The editor's right-click / long-press menu, with fixes for the issue
  /// under the caret put first.
  Widget _contextMenu(BuildContext context, QuillRawEditorState state) {
    // Suggestions for the word may still be on their way; the menu fills
    // in when they arrive.
    return ValueListenableBuilder<List<ProofIssue>>(
      valueListenable: _proofIssues,
      builder: (context, _, _) => _contextMenuNow(context, state),
    );
  }

  Widget _contextMenuNow(BuildContext context, QuillRawEditorState state) {
    final items = [...state.contextMenuButtonItems];
    final issue = _issueAtSelection();
    if (issue != null) {
      final t = L.of(context);
      void run(VoidCallback action) {
        state.hideToolbar();
        action();
      }

      items.insertAll(0, [
        for (final s in issue.suggestions.take(5))
          ContextMenuButtonItem(
            label: proofSuggestionLabel(t, s),
            onPressed: () => run(() => _applyProof(issue, s)),
          ),
        ContextMenuButtonItem(
          label: t.notesProofIgnore,
          onPressed: () => run(() => _ignoreProof(issue)),
        ),
        if (issue.kind == ProofKind.spelling)
          ContextMenuButtonItem(
            label: t.notesProofAddToDictionary,
            onPressed: () => run(() => _addProofWord(issue)),
          ),
      ]);
    }
    return TextFieldTapRegion(
      child: AdaptiveTextSelectionToolbar.buttonItems(
        buttonItems: items,
        anchors: state.contextMenuAnchors,
      ),
    );
  }

  /// Puts [replacement] in place of the issue's text, in the formatting the
  /// text had.
  void _applyProof(ProofIssue issue, String replacement) {
    final doc = _controller.document;
    final plain = doc.toPlainText();
    if (issue.end > plain.length ||
        plain.substring(issue.start, issue.end) != issue.text) {
      _scheduleProof(delay: Duration.zero);
      return;
    }
    final ops = doc.toDelta().slice(issue.start, issue.end).toList();
    final attrs = ops.isEmpty ? null : ops.first.attributes;
    final delta = Delta()..retain(issue.start);
    if (replacement.isNotEmpty) delta.insert(replacement, attrs);
    delta.delete(issue.length);
    _controller.compose(delta, _controller.selection, ChangeSource.local);
    _controller.updateSelection(
      TextSelection.collapsed(offset: issue.start + replacement.length),
      ChangeSource.local,
    );
    _focus.requestFocus();
  }

  void _dropProof(String text) {
    final key = text.toLowerCase();
    _proofAll = [
      for (final issue in _proofAll)
        if (issue.text.toLowerCase() != key) issue,
    ];
    _showProof();
  }

  /// Skips this word or phrase everywhere in the note until Recheck.
  void _ignoreProof(ProofIssue issue) {
    _proofIgnored.add(issue.text.toLowerCase());
    _dropProof(issue.text);
  }

  void _addProofWord(ProofIssue issue) {
    final words = _view.proofWords;
    if (!words.any((w) => w.toLowerCase() == issue.text.toLowerCase())) {
      _setView(_view.copyWith(proofWords: [...words, issue.text]));
    }
    _dropProof(issue.text);
  }

  void _removeProofWord(String word) {
    _setView(
      _view.copyWith(
        proofWords: [
          for (final w in _view.proofWords)
            if (w != word) w,
        ],
      ),
    );
  }

  void _recheckProof() {
    _proofIgnored.clear();
    _proofDictionaryLanguage = null;
    _scheduleProof(delay: Duration.zero);
  }

  void _toggleProofPane() {
    setState(() {
      _proofOpen = !_proofOpen;
      if (_proofOpen) _aiOpen = false;
    });
    if (_proofOpen) _scheduleProof(delay: Duration.zero);
  }

  void _selectProof(ProofIssue issue) {
    _controller.updateSelection(
      TextSelection(baseOffset: issue.start, extentOffset: issue.end),
      ChangeSource.local,
    );
    _focus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(issue.start));
  }

  /// Rechecks when checking is turned on or off, or the language or the
  /// dictionary changes, wherever that change came from.
  void _watchProofSettings(NoteViewPrefs view) {
    final key = (view.proofing, _proofLanguage, Object.hashAll(view.proofWords));
    if (key == _proofKey) return;
    final first = _proofKey == null;
    _proofKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scheduleProof(delay: first ? const Duration(milliseconds: 300) : Duration.zero);
    });
  }

  // ---- AI panel -------------------------------------------------------------

  void _readSelection() {
    final sel = _controller.selection;
    final doc = _controller.document;
    var text = '';
    if (sel.isValid && !sel.isCollapsed) {
      final start = sel.start.clamp(0, doc.length - 1);
      final end = sel.end.clamp(start, doc.length - 1);
      text = doc
          .getPlainText(start, end - start)
          .replaceAll(Embed.kObjectReplacementCharacter, '');
    }
    if (_selectedText.value != text) _selectedText.value = text;
    _scheduleCaretPage();
    _showProof();
  }

  // ---- Pages ----------------------------------------------------------------

  void _setPageSetup(NotePageSetup setup) {
    if (setup == _pageSetup) return;
    setState(() => _pageSetup = setup);
    widget.onPageSetup?.call(setup);
  }

  Future<void> _showGoToPage() async {
    final total = _pages.value.$2;
    if (total == 0) return;
    final t = L.of(context);
    final formKey = GlobalKey<FormState>();
    int? page;
    final target = await showDialog<int>(
      context: context,
      builder: (context) {
        void submit() {
          if (formKey.currentState!.validate()) Navigator.pop(context, page);
        }

        return AlertDialog(
          title: Text(t.notesEditorGoToPage),
          content: Form(
            key: formKey,
            child: TextFormField(
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.go,
              decoration: InputDecoration(labelText: t.notesEditorPageNumber),
              onChanged: (value) => page = int.tryParse(value.trim()),
              validator: (_) {
                final number = page;
                return number != null && number >= 1 && number <= total
                    ? null
                    : t.notesEditorGoToPageRange(total);
              },
              onFieldSubmitted: (_) => submit(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t.commonCancel),
            ),
            FilledButton(onPressed: submit, child: Text(t.commonOk)),
          ],
        );
      },
    );
    if (!mounted || target == null) return;

    final pageHeight = _layoutPageHeight;
    final render = _editorKey.currentState?.renderEditor;
    if (pageHeight == null ||
        render == null ||
        !render.attached ||
        !render.hasSize ||
        !_scroll.hasClients) {
      return;
    }
    final pageTop = pageHeight * (target.clamp(1, _pageCount) - 1);
    final pageStart = pageTop - _layoutPadTop;
    final editorBottom = math.max(0.0, render.size.height - 1);
    TextPosition caretAt(double y) => render.getPositionForOffset(
      render.localToGlobal(Offset(0, y.clamp(0.0, editorBottom).toDouble())),
    );

    var caret = caretAt(pageStart);
    if (render.getLocalRectForCaret(caret).top < pageStart) {
      // The boundary can fall on a line from the previous page or inside
      // the space after a manual break. Look past the normal top margin.
      caret = caretAt(pageTop + 8);
    }
    _controller.updateSelection(
      TextSelection.collapsed(offset: caret.offset, affinity: caret.affinity),
      ChangeSource.local,
    );
    _focus.requestFocus();

    final viewport = RenderAbstractViewport.of(render);
    final reveal = viewport.getOffsetToReveal(
      render,
      0,
      rect: Rect.fromLTWH(0, pageStart, 1, 1),
    );
    final position = _scroll.position;
    _scroll.jumpTo(
      reveal.offset.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  void _onPages(int count) {
    _pageCount = count;
    _updateCaretPage();
    final offset = _pageBreakCaret;
    _pageBreakCaret = null;
    if (offset != null && _controller.selection.extentOffset == offset) {
      _reveal(offset);
    }
  }

  void _scheduleCaretPage() {
    if (_caretPageScheduled) return;
    _caretPageScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _caretPageScheduled = false;
      if (mounted) _updateCaretPage();
    });
  }

  /// Which page the caret is on, for the status bar's "Page 2 of 5".
  void _updateCaretPage() {
    final pageHeight = _layoutPageHeight;
    if (pageHeight == null || pageHeight <= 0) {
      _pages.value = (0, 0);
      return;
    }
    var current = 1;
    final render = _editorKey.currentState?.renderEditor;
    final sel = _controller.selection;
    if (render != null && render.attached && render.hasSize && sel.isValid) {
      final offset = sel.extentOffset.clamp(0, _controller.document.length - 1);
      final rect = render.getLocalRectForCaret(TextPosition(offset: offset));
      current = ((rect.top + _layoutPadTop) / pageHeight).floor() + 1;
    }
    _pages.value = (current.clamp(1, _pageCount), _pageCount);
  }

  // ---- Clipboard, format painter, case --------------------------------------

  void _clipboard({required bool copy}) {
    // ignore: experimental_member_use
    _controller.clipboardSelection(copy);
    _focus.requestFocus();
  }

  Future<void> _paste() async {
    _focus.requestFocus();
    // ignore: experimental_member_use
    await _controller.clipboardPaste();
  }

  Future<void> _pasteTextOnly() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    final text = clipboard?.text;
    if (!mounted || _closed || text == null || text.isEmpty) return;
    _insertText(
      text.replaceAll('\r\n', '\n').replaceAll('\r', '\n'),
      keepDestinationStyle: true,
    );
  }

  /// Picks up the formatting at the caret, or puts the painter down again.
  void _togglePainter() {
    if (_painter != null) {
      setState(() => _painter = null);
      _focus.requestFocus();
      return;
    }
    final style = _controller.getSelectionStyle();
    setState(() {
      _painter = {
        for (final a in style.attributes.values)
          if (a.scope == AttributeScope.inline &&
              !_unpaintedKeys.contains(a.key))
            a.key: a.value,
      };
    });
    _focus.requestFocus();
  }

  /// Once text has been selected with the painter up, it takes the carried
  /// formatting in place of its own, and the painter goes down.
  void _onPagePointerUp(PointerUpEvent event) {
    if (_painter == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final painter = _painter;
      final sel = _controller.selection;
      if (!mounted || painter == null || !sel.isValid || sel.isCollapsed) {
        return;
      }
      final keys = <String>{...painter.keys};
      for (final style in _controller.getAllSelectionStyles()) {
        for (final a in style.attributes.values) {
          if (a.scope == AttributeScope.inline &&
              !_unpaintedKeys.contains(a.key)) {
            keys.add(a.key);
          }
        }
      }
      for (final key in keys) {
        final attribute = Attribute.fromKeyValue(key, painter[key]);
        if (attribute != null) {
          _controller.formatText(sel.start, sel.end - sel.start, attribute);
        }
      }
      _controller.updateSelection(sel, ChangeSource.local);
      setState(() => _painter = null);
    });
  }

  /// Re-cases the selection, or the word at the caret, keeping every run's
  /// formatting.
  void _changeCase(NoteTextCase mode) {
    final doc = _controller.document;
    final plain = doc.toPlainText();
    final sel = _controller.selection;
    if (!sel.isValid) return;
    final last = doc.length - 1;
    var start = sel.start.clamp(0, last);
    var end = sel.end.clamp(start, last);
    final wordChar = RegExp(r"[\p{L}\p{N}'’]", unicode: true);
    if (start == end) {
      while (start > 0 && wordChar.hasMatch(plain[start - 1])) {
        start--;
      }
      while (end < last && wordChar.hasMatch(plain[end])) {
        end++;
      }
      if (start == end) return;
    }
    var before = start - 1;
    while (before >= 0 && plain[before] == ' ') {
      before--;
    }
    final sentenceStart = before < 0 || '.!?\n'.contains(plain[before]);
    final wordStart = start == 0 || !wordChar.hasMatch(plain[start - 1]);

    final pieces = <(String? text, int length, Map<String, dynamic>? attrs)>[];
    for (final op in doc.toDelta().slice(start, end).toList()) {
      final data = op.data;
      if (data is! String) {
        pieces.add((null, op.length ?? 1, null));
        continue;
      }
      for (final m in RegExp(r'\n|[^\n]+').allMatches(data)) {
        pieces.add((m.group(0)!, m.group(0)!.length, op.attributes));
      }
    }
    final texts = [for (final p in pieces) p.$1 ?? ''];
    final changed = changeNoteCase(
      texts,
      mode,
      sentenceStart: sentenceStart,
      wordStart: wordStart,
    );
    final delta = Delta()..retain(start);
    var length = 0;
    var edited = false;
    for (var i = 0; i < pieces.length; i++) {
      final (text, size, attrs) = pieces[i];
      if (text == null || text == '\n' || changed[i] == text) {
        delta.retain(size);
        length += size;
        continue;
      }
      delta
        ..delete(size)
        ..insert(changed[i], attrs);
      length += changed[i].length;
      edited = true;
    }
    if (edited) {
      _controller.compose(delta, _controller.selection, ChangeSource.local);
    }
    _controller.updateSelection(
      TextSelection(baseOffset: start, extentOffset: start + length),
      ChangeSource.local,
    );
    _focus.requestFocus();
  }

  // ---- Export ---------------------------------------------------------------

  Future<void> _export(NoteExportFormat format) async {
    _save();
    final t = L.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final bytes = NoteExport.encode(
      format,
      title: _title.text,
      lines: NoteDocument.parse(_currentRich()),
      page: _pageSetup,
    );
    final mobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    try {
      final target = await FilePicker.saveFile(
        dialogTitle: t.notesEditorExport,
        fileName: NoteExport.fileName(_title.text, format),
        type: FileType.custom,
        allowedExtensions: [format.extension],
        bytes: mobile ? bytes : null,
      );
      if (target == null) return;
      if (!mobile) await File(target).writeAsBytes(bytes, flush: true);
      messenger?.showSnackBar(SnackBar(content: Text(t.notesExportSaved)));
    } catch (_) {
      messenger?.showSnackBar(SnackBar(content: Text(t.notesExportFailed)));
    }
  }

  void _toggleAi() {
    final ai = widget.ai;
    if (ai == null) return;
    setState(() {
      _aiSession ??= NoteAiSession(ai, noteId: widget.note.id);
      _aiOpen = !_aiOpen;
      if (_aiOpen) _proofOpen = false;
    });
  }

  NoteAiContext _aiContext() => NoteAiContext(
    title: _title.text,
    markdown: NoteMarkdown.fromLines(NoteDocument.parse(_currentRich())),
    selection: _selectedText.value,
  );

  static int _opsLength(DeltaOps ops) => ops.fold(
    0,
    (sum, op) => sum + (op['insert'] is String ? (op['insert'] as String).length : 1),
  );

  static void _insertOps(Delta delta, DeltaOps ops) {
    for (final op in ops) {
      delta.insert(op['insert'], op['attributes'] as Map<String, dynamic>?);
    }
  }

  /// Puts the AI panel's [lines] into the note: at the caret (replacing a
  /// selection), or in place of the whole body. One line of plain text goes
  /// in inline; anything with layout goes in as lines of its own.
  void _applyAi(List<NoteLine> lines, NoteAiApply mode) {
    if (lines.isEmpty) return;
    for (final flush in _flushers.toList()) {
      flush();
    }
    final doc = _controller.document;
    final ops = NoteDocument.toOps(lines);
    if (mode == NoteAiApply.replaceNote) {
      final delta = Delta();
      _insertOps(delta, ops);
      delta.delete(doc.length);
      _controller.compose(delta, _controller.selection, ChangeSource.local);
      _controller.updateSelection(
        TextSelection.collapsed(offset: _opsLength(ops) - 1),
        ChangeSource.local,
      );
    } else {
      final sel = _controller.selection;
      final last = doc.length - 1;
      final start = sel.isValid ? sel.start.clamp(0, last) : last;
      final end = sel.isValid ? sel.end.clamp(start, last) : start;
      final plain = doc.toPlainText();
      final delta = Delta()..retain(start);
      if (end > start) delta.delete(end - start);
      var inserted = 0;
      final first = lines.first;
      if (lines.length == 1 && !first.isEmbed && first.attributes.isEmpty) {
        for (final span in first.spans) {
          delta.insert(
            span.text,
            span.attributes.isEmpty ? null : span.attributes,
          );
          inserted += span.text.length;
        }
      } else {
        final atLineStart = start == 0 || plain[start - 1] == '\n';
        if (!atLineStart) {
          final line = doc.queryChild(start).node;
          delta.insert('\n', line?.style.toJson());
          inserted++;
        }
        if (plain[end] == '\n') {
          // Nothing follows the caret on its line: the inserted text ends on
          // that line's own newline, which takes the last line's formatting,
          // instead of leaving a stray blank line after it.
          final oldStyle =
              doc.queryChild(end).node?.style.toJson() ??
              const <String, dynamic>{};
          final tail = ops.last;
          final tailText = tail['insert'] as String;
          final tailAttrs = tail['attributes'] as Map<String, dynamic>?;
          _insertOps(delta, ops.sublist(0, ops.length - 1));
          if (tailText.length > 1) {
            delta.insert(tailText.substring(0, tailText.length - 1), tailAttrs);
          }
          final attrs = <String, dynamic>{
            for (final key in oldStyle.keys) key: null,
            ...?tailAttrs,
          };
          if (attrs.isNotEmpty) delta.retain(1, attrs);
          inserted += _opsLength(ops) - 1;
        } else {
          _insertOps(delta, ops);
          inserted += _opsLength(ops);
        }
      }
      _controller.compose(delta, _controller.selection, ChangeSource.local);
      _controller.updateSelection(
        TextSelection.collapsed(offset: start + inserted),
        ChangeSource.local,
      );
    }
    _dirty = true;
  }

  Widget _withAiPanel(LumaPalette luma, Widget page) {
    final session = _aiSession;
    final aiOpen = _aiOpen && session != null && widget.ai != null;
    final proofOpen = _proofOpen && !aiOpen;
    final open = aiOpen || proofOpen;
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 720;
        final panelWidth = !open
            ? 0.0
            : narrow
            ? constraints.maxWidth
            : constraints.maxWidth >= 1100
            ? 380.0
            : 340.0;
        return Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              right: narrow ? 0 : panelWidth,
              child: Offstage(offstage: open && narrow, child: page),
            ),
            if (open)
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: panelWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: luma.border)),
                  ),
                  child: TextFieldTapRegion(
                    child: proofOpen
                        ? NoteProofPanel(
                            issues: _proofIssues,
                            checking: _proofChecking,
                            enabled: _view.proofing,
                            missingDictionary: _proofMissingDictionary,
                            text: _controller.document.toPlainText,
                            onSelect: (issue) {
                              _selectProof(issue);
                              if (narrow) setState(() => _proofOpen = false);
                            },
                            onApply: _applyProof,
                            onNeedSuggestions: _requestSuggestions,
                            onIgnore: _ignoreProof,
                            onAddWord: _addProofWord,
                            onEnable: () =>
                                _setView(_view.copyWith(proofing: true)),
                            onClose: () => setState(() => _proofOpen = false),
                          )
                        : NoteAiPanel(
                      session: session!,
                      noteContext: _aiContext,
                      selection: _selectedText,
                      onApply: (lines, mode) {
                        _applyAi(lines, mode);
                        if (narrow) {
                          setState(() => _aiOpen = false);
                        } else {
                          _focus.requestFocus();
                        }
                      },
                      onClose: () => setState(() => _aiOpen = false),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _insertPicture() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: NoteImages.extensions,
      withData: true,
    );
    final file = picked?.files.firstOrNull;
    if (file == null || !mounted) return;
    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      try {
        bytes = await File(file.path!).readAsBytes();
      } on FileSystemException {
        bytes = null;
      }
    }
    final uri = bytes == null ? null : await NoteImages.prepare(bytes);
    if (!mounted) return;
    if (uri == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L.of(context).notesEditorPictureUnreadable)),
      );
      return;
    }
    _insertEmbed({NoteEmbed.imageType: uri});
    _focus.requestFocus();
  }

  void _insertTable(int rows, int columns) {
    final data = NoteTable.empty(rows, columns).encode();
    _embedHost?.autofocus = data;
    _insertEmbed({NoteEmbed.tableType: data});
  }

  /// Ctrl+V on Windows, where flutter_quill cannot read a copied picture:
  /// a screenshot, an image copied from a browser, or PNG/JPEG files copied
  /// in Explorer become pictures. Anything with text on the clipboard is
  /// left to the normal paste, since Word and browsers put a picture of
  /// copied text there too.
  Future<bool> _pastePictures() async {
    if (kIsWeb || !Platform.isWindows) return false;
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text != null && text.isNotEmpty) return false;
    final files = await ClipboardFiles.read();
    final pictures = [
      for (final file in files)
        if (NoteImages.extensions.any(
          (ext) => file.path.toLowerCase().endsWith('.$ext'),
        ))
          file,
    ];
    if (pictures.isEmpty) return false;
    var inserted = false;
    for (final file in pictures) {
      try {
        final uri = await NoteImages.prepare(await file.readAsBytes());
        if (uri != null && mounted) {
          _insertEmbed({NoteEmbed.imageType: uri});
          inserted = true;
        }
      } on FileSystemException {
        continue;
      } finally {
        if (file.path.contains('luma-paste-')) {
          unawaited(file.delete().then((_) {}, onError: (_) {}));
        }
      }
    }
    return inserted;
  }

  /// Leaves a table: the caret goes to the start of the line after the
  /// embed at [offset] (a new line when the table is last), or stays where
  /// it is when [offset] is null.
  void _leaveEmbed(int? offset) {
    if (offset != null) {
      final length = _controller.document.length;
      if (offset + 2 >= length) {
        _controller.compose(
          Delta()
            ..retain(offset + 1)
            ..insert('\n'),
          _controller.selection,
          ChangeSource.local,
        );
      }
      _controller.updateSelection(
        TextSelection.collapsed(offset: offset + 2),
        ChangeSource.local,
      );
    }
    _focus.requestFocus();
  }

  /// Keeps every embed alone on its line. Typing right after one, joining
  /// the next line onto it with Backspace, or a paste can put text beside
  /// it; every line [change] touched is split again around its embeds. A
  /// paste leaves the caret at the end of what it put in, far from the
  /// embed, so the caret's line alone is not enough.
  void _keepEmbedsOnOwnLine(Delta change) {
    if (_isolating) return;
    final doc = _controller.document;
    var from = 0;
    var to = 0;
    var started = false;
    var at = 0;
    for (final op in change.toList()) {
      if (op.isRetain && op.attributes == null && !started) {
        at += op.length!;
        continue;
      }
      if (!started) {
        from = at;
        started = true;
      }
      if (!op.isDelete) at += op.length!;
      to = at;
    }
    if (!started) return;
    final last = doc.length - 1;
    from = from.clamp(0, last);
    to = to.clamp(from, last);
    final lines = <Line>[];
    var offset = from;
    while (offset <= to) {
      final node = doc.queryChild(offset).node;
      if (node is! Line) break;
      if (lines.isEmpty || !identical(lines.last, node)) lines.add(node);
      final next = node.documentOffset + node.length;
      if (next <= offset) break;
      offset = next;
    }
    final splits = <(int, bool, Line)>[];
    for (final line in lines) {
      if (!line.hasEmbed || line.childCount < 2) continue;
      var pos = line.documentOffset;
      var index = 0;
      for (final child in line.children) {
        if (child is Embed) {
          if (index > 0) splits.add((pos, true, line));
          if (index < line.childCount - 1) splits.add((pos + 1, false, line));
        }
        pos += child.length;
        index++;
      }
    }
    if (splits.isEmpty) return;
    final sel = _controller.selection;
    final delta = Delta();
    var done = 0;
    var shift = 0;
    for (final (offset, before, line) in splits) {
      final align = line.style.attributes[Attribute.align.key]?.value;
      delta.retain(offset - done);
      delta.insert(
        '\n',
        before
            ? line.style.toJson()
            : (align == null ? null : {Attribute.align.key: align}),
      );
      done = offset;
      if (sel.isValid && offset <= sel.baseOffset) shift++;
    }
    _isolating = true;
    try {
      _controller.compose(delta, _controller.selection, ChangeSource.local);
      if (sel.isValid) {
        _controller.updateSelection(
          TextSelection.collapsed(offset: sel.baseOffset + shift),
          ChangeSource.local,
        );
      }
    } finally {
      _isolating = false;
    }
  }

  /// The run of text the link at [offset] covers, if the caret is in one.
  (int, int, String)? _linkAt(int offset) {
    final leaf = _controller.document.querySegmentLeafNode(offset).leaf;
    final url = leaf?.style.attributes[Attribute.link.key]?.value;
    if (leaf == null || url is! String) return null;
    return (leaf.documentOffset, leaf.length, url);
  }

  Future<void> _editLink() async {
    final sel = _controller.selection;
    if (!sel.isValid) return;
    final plain = _controller.document.toPlainText();
    var start = sel.start;
    var end = sel.end;
    String? existing;
    if (sel.isCollapsed) {
      final link = _linkAt(start) ?? (start > 0 ? _linkAt(start - 1) : null);
      if (link != null) {
        start = link.$1;
        end = link.$1 + link.$2;
        existing = link.$3;
      }
    } else {
      final value = _controller
          .getSelectionStyle()
          .attributes[Attribute.link.key]
          ?.value;
      if (value is String) existing = value;
    }
    final selected = plain.substring(start, end.clamp(start, plain.length));
    final result = await showDialog<_LinkResult>(
      context: context,
      builder: (_) => _LinkDialog(
        text: selected.contains('\n') ? '' : selected,
        url: existing ?? '',
        canRemove: existing != null,
      ),
    );
    if (result == null || !mounted) return;
    if (result.remove) {
      _controller.formatText(start, end - start, const LinkAttribute(null));
      _focus.requestFocus();
      return;
    }
    final url = result.url;
    final text = result.text.isEmpty ? url : result.text;
    if (text != selected) {
      _controller.replaceText(
        start,
        end - start,
        text,
        TextSelection.collapsed(offset: start + text.length),
      );
    }
    _controller.formatText(start, text.length, LinkAttribute(url));
    _controller.updateSelection(
      TextSelection.collapsed(offset: start + text.length),
      ChangeSource.local,
    );
    _focus.requestFocus();
  }

  // ---- Find and replace -----------------------------------------------------

  void _openFind({bool replace = false}) {
    final sel = _controller.selection;
    if (sel.isValid && !sel.isCollapsed) {
      final picked = _controller.document.toPlainText().substring(
        sel.start,
        sel.end,
      );
      if (picked.isNotEmpty && !picked.contains('\n') && picked.length < 120) {
        _findText.text = picked;
      }
    }
    setState(() {
      _findOpen = true;
      _replaceOpen = replace || _replaceOpen;
    });
    _search(select: _findText.text.isNotEmpty);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _findFocus.requestFocus();
      _findText.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _findText.text.length,
      );
    });
  }

  void _closeFind() {
    setState(() {
      _findOpen = false;
      _matches = const [];
      _matchIndex = -1;
      _replacedCount = null;
    });
    _focus.requestFocus();
  }

  List<int> _findMatches() {
    final query = _findText.text;
    if (query.isEmpty) return const [];
    final escaped = RegExp.escape(query);
    const wordCharacter = r'[\p{L}\p{M}\p{N}\p{Pc}]';
    final pattern = _wholeWords
        ? '(?<!$wordCharacter)$escaped(?!$wordCharacter)'
        : escaped;
    return RegExp(pattern, caseSensitive: _matchCase, unicode: _wholeWords)
        .allMatches(_controller.document.toPlainText())
        .map((m) => m.start)
        .toList();
  }

  /// Re-runs the search from the caret and, when [select] is set, selects
  /// the first match at or after it.
  void _search({bool select = true, int? from}) {
    final matches = _findMatches();
    final origin = from ?? _controller.selection.start;
    var index = -1;
    if (matches.isNotEmpty) {
      index = matches.indexWhere((m) => m >= origin);
      if (index < 0) index = 0;
    }
    setState(() {
      _matches = matches;
      _matchIndex = index;
    });
    if (select && index >= 0) _selectMatch();
  }

  /// Keeps the match list current while the text changes under it.
  void _refreshMatches() {
    final matches = _findMatches();
    setState(() {
      _matches = matches;
      _matchIndex = matches.isEmpty
          ? -1
          : _matchIndex.clamp(0, matches.length - 1);
    });
  }

  void _selectMatch() {
    if (_matchIndex < 0 || _matchIndex >= _matches.length) return;
    final start = _matches[_matchIndex];
    _controller.updateSelection(
      TextSelection(
        baseOffset: start,
        extentOffset: start + _findText.text.length,
      ),
      ChangeSource.local,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(start));
  }

  void _reveal(int offset) {
    final render = _editorKey.currentState?.renderEditor;
    if (render == null || !render.attached) return;
    final rect = render.getLocalRectForCaret(TextPosition(offset: offset));
    render.showOnScreen(
      rect: rect.inflate(80),
      duration: const Duration(milliseconds: 180),
    );
  }

  void _step(int direction) {
    if (_matches.isEmpty) return;
    setState(() {
      _matchIndex = (_matchIndex + direction) % _matches.length;
      _replacedCount = null;
    });
    _selectMatch();
  }

  bool get _matchSelected {
    if (_matchIndex < 0 || _matchIndex >= _matches.length) return false;
    final sel = _controller.selection;
    final start = _matches[_matchIndex];
    return sel.start == start && sel.end == start + _findText.text.length;
  }

  void _replaceOne() {
    if (_matches.isEmpty) return;
    if (!_matchSelected) {
      _selectMatch();
      return;
    }
    final start = _matches[_matchIndex];
    final replacement = _replaceText.text;
    _bulkEdit = true;
    _controller.replaceText(
      start,
      _findText.text.length,
      replacement,
      TextSelection.collapsed(offset: start + replacement.length),
    );
    _bulkEdit = false;
    setState(() => _replacedCount = null);
    _search(from: start + replacement.length);
  }

  void _replaceAll() {
    final matches = _findMatches();
    if (matches.isEmpty) return;
    final length = _findText.text.length;
    final replacement = _replaceText.text;
    _bulkEdit = true;
    for (final start in matches.reversed) {
      _controller.replaceText(start, length, replacement, null);
    }
    _bulkEdit = false;
    final caret = matches.first + replacement.length;
    _controller.updateSelection(
      TextSelection.collapsed(offset: caret),
      ChangeSource.local,
    );
    setState(() => _replacedCount = matches.length);
    _search(select: false);
  }

  // ---- Build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final view = _view;
    final palette = NotePagePalette.of(view.page, luma);
    _watchProofSettings(view);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.f7): _toggleProofPane,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _openFind,
        const SingleActivator(LogicalKeyboardKey.keyH, control: true): () =>
            _openFind(replace: true),
        const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
            _zoomBy(1),
        const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
            _zoomBy(-1),
        const SingleActivator(LogicalKeyboardKey.digit0, control: true): () =>
            _setView(view.copyWith(zoom: 1)),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_painter != null) {
            setState(() => _painter = null);
          } else if (_focusMode) {
            setState(() => _focusMode = false);
          }
        },
      },
      child: Focus(
        focusNode: _embedFocusParent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_focusMode)
            Container(
              decoration: BoxDecoration(
                color: luma.surface,
                border: Border(bottom: BorderSide(color: luma.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(luma, t),
                  Divider(height: 1, thickness: 1, color: luma.border),
                  _tabs(luma, t),
                  TextFieldTapRegion(
                    child: _Ribbon(
                      controller: _controller,
                      editorFocus: _focus,
                      tab: _tab,
                      view: view,
                      findOpen: _findOpen,
                      onView: _setView,
                      onFind: _openFind,
                      onLink: _editLink,
                      onInsertText: _insertText,
                      onPicture: _insertPicture,
                      onTable: _insertTable,
                      onPageBreak: _insertPageBreak,
                      onWordCount: _showWordCount,
                      pages: _pages,
                      onGoToPage: _showGoToPage,
                      pageSetup: _pageSetup,
                      onPageSetup: _setPageSetup,
                      painterActive: _painter != null,
                      onPainter: _togglePainter,
                      onCut: () => _clipboard(copy: false),
                      onCopy: () => _clipboard(copy: true),
                      onPaste: _paste,
                      onPasteTextOnly: _pasteTextOnly,
                      onChangeCase: _changeCase,
                      onFocusMode: () => setState(() => _focusMode = true),
                      proofOpen: _proofOpen,
                      proofLanguage: _proofLanguage,
                      onProofPane: _toggleProofPane,
                      onProofRecheck: _recheckProof,
                      onProofRemoveWord: _removeProofWord,
                    ),
                  ),
                  if (_findOpen) ...[
                    Divider(height: 1, thickness: 1, color: luma.border),
                    TextFieldTapRegion(child: _findBar(luma, t)),
                  ],
                ],
              ),
            ),
            Expanded(
              child: _withNavigation(
                luma,
                t,
                view,
                _withAiPanel(luma, _withFocusExit(t, _page(luma, view, palette))),
              ),
            ),
            _statusBar(luma, t, view),
          ],
        ),
      ),
    );
  }

  Widget _header(LumaPalette luma, L t) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
    child: Row(
      children: [
        _RibbonButton(
          icon: Icons.arrow_back_rounded,
          tooltip: t.notesBackTooltip,
          onTap: _close,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            controller: _title,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: t.commonTitle,
              hintStyle: TextStyle(color: luma.textMuted),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
            ),
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _focus.requestFocus(),
          ),
        ),
        const SizedBox(width: 12),
        ValueListenableBuilder<_SaveState>(
          valueListenable: _saveState,
          builder: (context, state, _) => Text(switch (state) {
            _SaveState.untouched => formatNoteTime(t, widget.note.updatedAt),
            _SaveState.pending => t.notesEditorSaving,
            _SaveState.saved => t.commonSaved,
          }, style: TextStyle(color: luma.textMuted, fontSize: 12)),
        ),
        const SizedBox(width: 8),
        if (widget.ai != null)
          _RibbonButton(
            icon: Icons.auto_awesome_rounded,
            tooltip: t.notesAiTooltip,
            active: _aiOpen,
            onTap: _toggleAi,
          ),
        _IconMenu(
          icon: Icons.file_download_outlined,
          tooltip: t.notesEditorExport,
          items: () => [
            for (final (format, label) in [
              (NoteExportFormat.word, t.notesExportWord),
              (NoteExportFormat.markdown, t.notesExportMarkdown),
              (NoteExportFormat.text, t.notesExportText),
            ])
              _MenuEntry(label: label, onTap: () => _export(format)),
          ],
        ),
        _RibbonButton(
          icon: Icons.delete_outline_rounded,
          tooltip: t.commonDelete,
          onTap: _delete,
        ),
      ],
    ),
  );

  /// The status bar's spelling & grammar count; a tap opens the pane.
  Widget _proofStatus(LumaPalette luma, L t) =>
      ValueListenableBuilder<List<ProofIssue>>(
        valueListenable: _proofIssues,
        builder: (context, issues, _) {
          final color = issues.isEmpty
              ? luma.textMuted
              : proofColor(
                  issues.any((i) => i.kind == ProofKind.spelling)
                      ? ProofKind.spelling
                      : ProofKind.grammar,
                );
          return Tooltip(
            message: t.notesProofSpellingGrammarTooltip,
            waitDuration: const Duration(milliseconds: 400),
            child: InkWell(
              key: const ValueKey('noteProofStatus'),
              onTap: _toggleProofPane,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.spellcheck_rounded, size: 15, color: color),
                    const SizedBox(width: 5),
                    Text(
                      // A phone's status bar has room for the number only.
                      MediaQuery.sizeOf(context).width < 600
                          ? '${issues.length}'
                          : t.notesProofIssueCount(issues.length),
                      style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  Widget _tabs(LumaPalette luma, L t) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.only(left: 8, top: 2),
    child: Row(
      children: [
        for (final (tab, label) in [
          (_RibbonTab.home, t.notesEditorTabHome),
          (_RibbonTab.insert, t.notesEditorTabInsert),
          (_RibbonTab.layout, t.notesEditorTabLayout),
          (_RibbonTab.review, t.notesEditorTabReview),
          (_RibbonTab.view, t.notesEditorTabView),
        ])
          _TabLabel(
            label: label,
            selected: _tab == tab,
            onTap: () => setState(() => _tab = tab),
          ),
      ],
    ),
  );

  Widget _findBar(LumaPalette luma, L t) {
    final countLabel = _replacedCount != null
        ? t.notesEditorReplacedCount(_replacedCount!)
        : _findText.text.isEmpty
        ? ''
        : _matches.isEmpty
        ? t.notesEditorNoMatches
        : t.notesEditorMatchCount(_matchIndex + 1, _matches.length);
    InputDecoration field(String hint, IconData icon) => InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: luma.textMuted, fontSize: 13),
      prefixIcon: Icon(icon, size: 17, color: luma.textMuted),
      prefixIconConstraints: const BoxConstraints(minWidth: 32),
      isDense: true,
      filled: true,
      fillColor: luma.background,
      contentPadding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: luma.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: luma.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: luma.accent),
      ),
    );
    final textStyle = TextStyle(color: luma.textPrimary, fontSize: 13);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _closeFind,
        const SingleActivator(LogicalKeyboardKey.enter, shift: true): () =>
            _step(-1),
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Wrap(
          spacing: 4,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _RibbonButton(
              icon: _replaceOpen
                  ? Icons.expand_more_rounded
                  : Icons.chevron_right_rounded,
              tooltip: t.notesEditorToggleReplace,
              active: _replaceOpen,
              onTap: () => setState(() => _replaceOpen = !_replaceOpen),
            ),
            SizedBox(
              width: 230,
              child: TextField(
                controller: _findText,
                focusNode: _findFocus,
                style: textStyle,
                decoration: field(t.notesEditorFind, Icons.search_rounded),
                onChanged: (_) {
                  _replacedCount = null;
                  _search();
                },
                onSubmitted: (_) {
                  _step(1);
                  _findFocus.requestFocus();
                },
              ),
            ),
            SizedBox(
              width: 86,
              child: Text(
                countLabel,
                textAlign: TextAlign.center,
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
            ),
            _RibbonButton(
              icon: Icons.keyboard_arrow_up_rounded,
              tooltip: t.notesEditorPreviousMatch,
              enabled: _matches.isNotEmpty,
              onTap: () => _step(-1),
            ),
            _RibbonButton(
              icon: Icons.keyboard_arrow_down_rounded,
              tooltip: t.notesEditorNextMatch,
              enabled: _matches.isNotEmpty,
              onTap: () => _step(1),
            ),
            _RibbonButton(
              label: 'Aa',
              tooltip: t.notesEditorMatchCase,
              active: _matchCase,
              onTap: () {
                _matchCase = !_matchCase;
                _replacedCount = null;
                _search();
              },
            ),
            _RibbonButton(
              label: t.notesEditorWholeWords,
              tooltip: t.notesEditorWholeWords,
              active: _wholeWords,
              onTap: () {
                _wholeWords = !_wholeWords;
                _replacedCount = null;
                _search();
              },
            ),
            if (_replaceOpen) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: 230,
                child: TextField(
                  controller: _replaceText,
                  style: textStyle,
                  decoration: field(
                    t.notesEditorReplaceWith,
                    Icons.find_replace_rounded,
                  ),
                  onSubmitted: (_) => _replaceOne(),
                ),
              ),
              _RibbonButton(
                label: t.notesEditorReplace,
                tooltip: t.notesEditorReplace,
                enabled: _matches.isNotEmpty,
                onTap: _replaceOne,
              ),
              _RibbonButton(
                label: t.notesEditorReplaceAll,
                tooltip: t.notesEditorReplaceAll,
                enabled: _matches.isNotEmpty,
                onTap: _replaceAll,
              ),
            ],
            _RibbonButton(
              icon: Icons.close_rounded,
              tooltip: t.commonClose,
              onTap: _closeFind,
            ),
          ],
        ),
      ),
    );
  }

  /// The navigation pane beside the page: every heading, the one the caret
  /// is under marked, a tap away. Hidden on narrow windows.
  Widget _withNavigation(
    LumaPalette luma,
    L t,
    NoteViewPrefs view,
    Widget child,
  ) {
    if (!view.showNavigation || _focusMode) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) return child;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 240,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: luma.surface,
                  border: Border(right: BorderSide(color: luma.border)),
                ),
                child: _NavigationPane(
                  headings: _headings,
                  controller: _controller,
                  onJump: _jumpTo,
                  onClose: () =>
                      _setView(view.copyWith(showNavigation: false)),
                ),
              ),
            ),
            Expanded(child: child),
          ],
        );
      },
    );
  }

  Widget _withFocusExit(L t, Widget page) {
    if (!_focusMode) return page;
    return Stack(
      children: [
        Positioned.fill(child: page),
        Positioned(
          top: 10,
          right: 14,
          child: Material(
            color: context.luma.surface,
            elevation: 2,
            borderRadius: BorderRadius.circular(8),
            child: _RibbonButton(
              icon: Icons.close_fullscreen_rounded,
              label: t.notesEditorExitFocus,
              tooltip: t.notesEditorExitFocus,
              onTap: () => setState(() => _focusMode = false),
            ),
          ),
        ),
      ],
    );
  }

  Widget _page(LumaPalette luma, NoteViewPrefs view, NotePagePalette palette) {
    final editor = _editorFor(palette);
    final setup = _pageSetup;
    return LayoutBuilder(
      builder: (context, constraints) {
        final zoom = view.zoom;
        final narrow = constraints.maxWidth < 600;
        final framed = !narrow && view.layout == NoteLayout.print;
        final margin = framed ? 28.0 : 0.0;
        final width = framed
            ? (constraints.maxWidth - margin * 2).clamp(
                0.0,
                setup.widthPx * zoom,
              )
            : constraints.maxWidth;
        // How big the page is drawn: the zoom, unless the window is too
        // narrow for the whole sheet, when it shrinks to fit.
        final scale = framed ? width / setup.widthPx : zoom;
        final pageHeight = setup.heightPx * scale;
        final padding = narrow
            ? const EdgeInsets.fromLTRB(18, 16, 18, 40)
            : framed
            ? setup.marginsPx * scale
            : const EdgeInsets.fromLTRB(48, 28, 48, 60);
        final hadPages = _layoutPageHeight != null;
        _layoutPageHeight = framed ? pageHeight : null;
        _layoutPadTop = padding.top;
        if (hadPages != framed) {
          _scheduleCaretPage();
          if (!framed) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || _layoutPageHeight != null) return;
              _pageBreakCaret = null;
              for (final pageBreak in _pageBreaks) {
                pageBreak.space = 0;
              }
            });
          }
        }
        final paperFill = view.page == NotePageColor.theme
            ? const BoxDecoration()
            : BoxDecoration(color: palette.paper);
        final mq = MediaQuery.of(context);
        final content = Padding(
          padding: padding,
          child: MediaQuery(
            data: mq.copyWith(
              textScaler: TextScaler.linear(mq.textScaler.scale(1) * zoom),
            ),
            // Superscript and subscript characters are drawn as separate
            // Text widgets that take their colour from here, not from the
            // editor's styles.
            child: DefaultTextStyle.merge(
              style: TextStyle(color: palette.text),
              child: editor,
            ),
          ),
        );
        final Widget sheet;
        if (framed) {
          sheet = Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _focusEnd,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.paper,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: view.page == NotePageColor.theme
                            ? luma.border
                            : palette.border.withValues(alpha: 0.5),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: CustomPaint(
                      painter: _PageBreakPainter(
                        pageHeight: pageHeight,
                        line: palette.border,
                        label: palette.muted,
                        footerInset: setup.showPageNumbers
                            ? padding.bottom / 2
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
              _PagedSheet(
                pageHeight: pageHeight,
                topMargin: padding.top,
                pageBreaks: _pageBreaks,
                onPages: _onPages,
                child: content,
              ),
            ],
          );
        } else {
          sheet = ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _focusEnd,
                  ),
                ),
                content,
              ],
            ),
          );
        }
        final scroller = Container(
          color: framed ? null : paperFill.color,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: EdgeInsets.all(margin),
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerSignal: _onPointerSignal,
              onPointerUp: _onPagePointerUp,
              child: Center(child: SizedBox(width: width, child: sheet)),
            ),
          ),
        );
        if (!framed || !view.showRuler) return scroller;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 24,
              decoration: BoxDecoration(
                color: luma.surface,
                border: Border(bottom: BorderSide(color: luma.border)),
              ),
              alignment: Alignment.center,
              child: SizedBox(
                width: width,
                height: 18,
                child: CustomPaint(
                  painter: _RulerPainter(
                    setup: setup,
                    scale: scale,
                    paper: luma.background,
                    margin: luma.border.withValues(alpha: 0.6),
                    tick: luma.textMuted,
                  ),
                ),
              ),
            ),
            Expanded(child: scroller),
          ],
        );
      },
    );
  }

  /// Ctrl + mouse wheel zooms, like in a word processor. Registering here,
  /// below the scroll view, claims the event before the scroll view can.
  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (!HardwareKeyboard.instance.isControlPressed) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (e) {
      final dy = (e as PointerScrollEvent).scrollDelta.dy;
      if (dy != 0) _zoomBy(dy < 0 ? 1 : -1);
    });
  }

  Widget _statusBar(LumaPalette luma, L t, NoteViewPrefs view) => Container(
    height: 28,
    padding: const EdgeInsets.only(left: 14, right: 6),
    decoration: BoxDecoration(
      color: luma.surface,
      border: Border(top: BorderSide(color: luma.border)),
    ),
    child: Row(
      children: [
        ValueListenableBuilder<(int, int)>(
          valueListenable: _pages,
          builder: (context, pages, _) => pages.$2 == 0
              ? const SizedBox.shrink()
              : Tooltip(
                  message: t.notesEditorGoToPage,
                  child: InkWell(
                    onTap: _showGoToPage,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: Text(
                        t.notesEditorPageOf(pages.$1, pages.$2),
                        style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                      ),
                    ),
                  ),
                ),
        ),
        Expanded(
          child: view.showWordCount
              ? Tooltip(
                  message: t.notesEditorDocumentStatistics,
                  child: InkWell(
                    onTap: _showWordCount,
                    child: ValueListenableBuilder<_TextCounts>(
                      valueListenable: _counts,
                      builder: (context, counts, _) =>
                          ValueListenableBuilder<String>(
                            valueListenable: _selectedText,
                            builder: (context, text, _) {
                              final words = text.isEmpty
                                  ? t.notesEditorWordCount(counts.words)
                                  : t.notesEditorSelectedWords(
                                      _countText(text).words,
                                      counts.words,
                                    );
                              return Text(
                                '$words  ·  ${t.notesEditorCharacterCount(counts.characters)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: luma.textMuted,
                                  fontSize: 11.5,
                                ),
                              );
                            },
                          ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        if (view.proofing) _proofStatus(luma, t),
        _StatusIcon(
          icon: Icons.remove_rounded,
          tooltip: t.notesEditorZoomOut,
          onTap: () => _zoomBy(-1),
        ),
        Tooltip(
          message: t.notesEditorZoomReset,
          waitDuration: const Duration(milliseconds: 400),
          child: InkWell(
            onTap: () => _setView(view.copyWith(zoom: 1)),
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              width: 44,
              child: Text(
                '${(view.zoom * 100).round()}%',
                textAlign: TextAlign.center,
                style: TextStyle(color: luma.textMuted, fontSize: 11.5),
              ),
            ),
          ),
        ),
        _StatusIcon(
          icon: Icons.add_rounded,
          tooltip: t.notesEditorZoomIn,
          onTap: () => _zoomBy(1),
        ),
      ],
    ),
  );
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    waitDuration: const Duration(milliseconds: 400),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Icon(icon, size: 15, color: context.luma.textMuted),
      ),
    ),
  );
}

class _TabLabel extends StatefulWidget {
  const _TabLabel({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TabLabel> createState() => _TabLabelState();
}

class _TabLabelState extends State<_TabLabel> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 2,
                color: widget.selected ? luma.accent : Colors.transparent,
              ),
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
              color: widget.selected
                  ? luma.accent
                  : _hovering
                  ? luma.textPrimary
                  : luma.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

DefaultStyles _editorStyles(BuildContext context, NotePagePalette page) {
  final base = DefaultTextStyle.of(context).style.copyWith(
    color: page.text,
    fontSize: _baseFontSize,
    height: 1.55,
    decoration: TextDecoration.none,
  );
  const mono = TextStyle(
    fontFamily: 'Consolas',
    fontFamilyFallback: ['Menlo', 'Roboto Mono', 'monospace'],
  );
  const flush = HorizontalSpacing(0, 0);
  DefaultTextBlockStyle block(
    TextStyle style,
    VerticalSpacing spacing, {
    VerticalSpacing lineSpacing = VerticalSpacing.zero,
    BoxDecoration? decoration,
  }) => DefaultTextBlockStyle(style, flush, spacing, lineSpacing, decoration);

  return DefaultStyles(
    color: page.text,
    h1: block(
      base.copyWith(
        fontSize: _headingSizes[1],
        height: 1.25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      const VerticalSpacing(18, 6),
    ),
    h2: block(
      base.copyWith(
        fontSize: _headingSizes[2],
        height: 1.3,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      const VerticalSpacing(14, 4),
    ),
    h3: block(
      base.copyWith(
        fontSize: _headingSizes[3],
        height: 1.35,
        fontWeight: FontWeight.w600,
      ),
      const VerticalSpacing(10, 2),
    ),
    paragraph: block(base, const VerticalSpacing(2, 2)),
    lists: DefaultListBlockStyle(
      base,
      flush,
      const VerticalSpacing(4, 4),
      const VerticalSpacing(1, 1),
      null,
      null,
    ),
    quote: block(
      base.copyWith(color: page.secondary, fontStyle: FontStyle.italic),
      const VerticalSpacing(6, 6),
      lineSpacing: const VerticalSpacing(2, 2),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(width: 3, color: page.accent)),
      ),
    ),
    code: block(
      mono.copyWith(fontSize: 13.5, height: 1.5, color: page.text),
      const VerticalSpacing(6, 6),
      decoration: BoxDecoration(
        color: page.codeBackground,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: page.border),
      ),
    ),
    inlineCode: InlineCodeStyle(
      style: mono.copyWith(fontSize: 14, color: page.accent),
      backgroundColor: page.codeBackground,
      radius: const Radius.circular(4),
    ),
    link: TextStyle(color: page.accent, decoration: TextDecoration.underline),
    placeHolder: block(base.copyWith(color: page.muted), VerticalSpacing.zero),
    indent: block(base, VerticalSpacing.zero),
    align: block(base, VerticalSpacing.zero),
    leading: block(base, VerticalSpacing.zero),
  );
}

const Map<int, double> _headingSizes = {1: 30, 2: 24, 3: 20};

/// The Word-style toolbar under the Home / Insert / View tabs. Every
/// formatting control reads its state from the current selection, applies to
/// it, and hands focus straight back to the page.
class _Ribbon extends StatefulWidget {
  const _Ribbon({
    required this.controller,
    required this.editorFocus,
    required this.tab,
    required this.view,
    required this.findOpen,
    required this.onView,
    required this.onFind,
    required this.onLink,
    required this.onInsertText,
    required this.onPicture,
    required this.onTable,
    required this.onPageBreak,
    required this.onWordCount,
    required this.pages,
    required this.onGoToPage,
    required this.pageSetup,
    required this.onPageSetup,
    required this.painterActive,
    required this.onPainter,
    required this.onCut,
    required this.onCopy,
    required this.onPaste,
    required this.onPasteTextOnly,
    required this.onChangeCase,
    required this.onFocusMode,
    required this.proofOpen,
    required this.proofLanguage,
    required this.onProofPane,
    required this.onProofRecheck,
    required this.onProofRemoveWord,
  });

  final QuillController controller;
  final FocusNode editorFocus;
  final _RibbonTab tab;
  final NoteViewPrefs view;
  final bool findOpen;
  final ValueChanged<NoteViewPrefs> onView;
  final VoidCallback onFind;
  final VoidCallback onLink;
  final ValueChanged<String> onInsertText;
  final VoidCallback onPicture;
  final void Function(int rows, int columns) onTable;
  final VoidCallback onPageBreak;
  final VoidCallback onWordCount;
  final ValueListenable<(int, int)> pages;
  final VoidCallback onGoToPage;
  final NotePageSetup pageSetup;
  final ValueChanged<NotePageSetup> onPageSetup;
  final bool painterActive;
  final VoidCallback onPainter;
  final VoidCallback onCut;
  final VoidCallback onCopy;
  final VoidCallback onPaste;
  final VoidCallback onPasteTextOnly;
  final ValueChanged<NoteTextCase> onChangeCase;
  final VoidCallback onFocusMode;

  /// Whether the Spelling & Grammar pane is open.
  final bool proofOpen;

  /// The language being checked right now (the app's when none is picked).
  final String proofLanguage;
  final VoidCallback onProofPane;
  final VoidCallback onProofRecheck;
  final ValueChanged<String> onProofRemoveWord;

  @override
  State<_Ribbon> createState() => _RibbonState();
}

/// The controller notifies on every keystroke, but the ribbon only shows the
/// formatting at the caret and whether undo/redo are possible. Rebuilding its
/// buttons (each with a Tooltip, which sits on an OverlayPortal) per keystroke
/// made typing lag, so it rebuilds only when that shown state changes, and
/// otherwise hands back the same widget so nothing under it rebuilds either.
class _RibbonState extends State<_Ribbon> {
  late Style _style;
  late bool _hasUndo;
  late bool _hasRedo;
  Widget? _built;

  QuillController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _read();
    controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(_Ribbon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      controller.addListener(_onControllerChanged);
      _read();
      _built = null;
    } else if (oldWidget.editorFocus != widget.editorFocus ||
        oldWidget.tab != widget.tab ||
        oldWidget.view != widget.view ||
        oldWidget.findOpen != widget.findOpen ||
        oldWidget.pageSetup != widget.pageSetup ||
        oldWidget.painterActive != widget.painterActive ||
        oldWidget.proofOpen != widget.proofOpen ||
        oldWidget.proofLanguage != widget.proofLanguage) {
      _built = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _built = null;
  }

  @override
  void dispose() {
    controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _read() {
    _style = controller.getSelectionStyle();
    _hasUndo = controller.hasUndo;
    _hasRedo = controller.hasRedo;
  }

  void _onControllerChanged() {
    final style = controller.getSelectionStyle();
    if (controller.hasUndo == _hasUndo &&
        controller.hasRedo == _hasRedo &&
        mapEquals(style.attributes, _style.attributes)) {
      return;
    }
    setState(() {
      _read();
      _built = null;
    });
  }

  void _apply(Attribute<dynamic> attribute) {
    controller.formatSelection(attribute);
    widget.editorFocus.requestFocus();
  }

  void _toggle(Style style, Attribute<dynamic> attribute) => _apply(
    style.attributes.containsKey(attribute.key)
        ? Attribute.clone(attribute, null)
        : attribute,
  );

  /// Sub- and superscript share one attribute, so turning one on replaces
  /// the other and pressing the active one turns it off.
  void _toggleScript(Style style, Attribute<String?> attribute) {
    final current = style.attributes[Attribute.script.key]?.value;
    _apply(
      current == attribute.value
          ? Attribute.clone(Attribute.script, null)
          : attribute,
    );
  }

  void _toggleList(Style style, Attribute<String?> attribute) {
    final current = style.attributes[Attribute.list.key]?.value;
    final isChecklist = attribute.value == Attribute.unchecked.value;
    final on = isChecklist
        ? current == Attribute.checked.value ||
              current == Attribute.unchecked.value
        : current == attribute.value;
    _apply(on ? Attribute.clone(Attribute.list, null) : attribute);
  }

  /// One step up or down the size list from [current], like Word's
  /// Grow Font and Shrink Font.
  void _stepSize(int current, int? header, int direction) {
    final next = direction > 0
        ? _fontSizes.firstWhere((s) => s > current, orElse: () => _fontSizes.last)
        : _fontSizes.lastWhere((s) => s < current, orElse: () => _fontSizes.first);
    _apply(SizeAttribute(next == _baseFontSize && header == null ? null : '$next'));
  }

  void _clearFormatting() {
    final keys = <String>{};
    for (final style in controller.getAllSelectionStyles()) {
      keys.addAll(style.attributes.keys);
    }
    keys.addAll(controller.getSelectionStyle().attributes.keys);
    for (final key in keys) {
      final attribute = Attribute.fromKeyValue(key, null);
      // Ignore-scope attributes (a picture's width) have no format rule.
      if (attribute != null && attribute.scope != AttributeScope.ignore) {
        controller.formatSelection(attribute);
      }
    }
    widget.editorFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => _built ??= _buildRibbon(context);

  Widget _buildRibbon(BuildContext context) {
    final t = L.of(context);
    return SizedBox(
      height: 44,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          key: ValueKey(widget.tab),
          children: switch (widget.tab) {
            _RibbonTab.home => _homeTab(context, t),
            _RibbonTab.insert => _insertTab(context, t),
            _RibbonTab.layout => _layoutTab(context, t),
            _RibbonTab.review => _reviewTab(context, t),
            _RibbonTab.view => _viewTab(context, t),
          },
        ),
      ),
    );
  }

  List<Widget> _homeTab(BuildContext context, L t) {
    final luma = context.luma;
    final editorFocus = widget.editorFocus;
    final style = _style;
    final attrs = style.attributes;
    final header = attrs[Attribute.header.key]?.value as int?;
    final list = attrs[Attribute.list.key]?.value;
    final align = attrs[Attribute.align.key]?.value;
    final size = attrs[Attribute.size.key]?.value;
    final script = attrs[Attribute.script.key]?.value;
    final font = attrs[Attribute.font.key]?.value as String?;
    final lineHeight = (attrs[Attribute.lineHeight.key]?.value as num?)
        ?.toDouble();
    final shownSize =
        double.tryParse('$size')?.round() ??
        (_headingSizes[header] ?? _baseFontSize).round();
    final color = noteColor(attrs[Attribute.color.key]?.value);
    final highlight = noteColor(attrs[Attribute.background.key]?.value);
    final fonts = _fontChoices(t);
    final fontLabel = font == null
        ? t.notesEditorDefaultFont
        : fonts.where((f) => f.$1 == font).firstOrNull?.$2 ?? font;

    return [
      _RibbonButton(
        icon: Icons.undo_rounded,
        tooltip: t.commonUndo,
        enabled: _hasUndo,
        onTap: () {
          controller.undo();
          editorFocus.requestFocus();
        },
      ),
      _RibbonButton(
        icon: Icons.redo_rounded,
        tooltip: t.commonRedo,
        enabled: _hasRedo,
        onTap: () {
          controller.redo();
          editorFocus.requestFocus();
        },
      ),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.content_paste_rounded,
        tooltip: t.notesEditorPaste,
        onTap: widget.onPaste,
      ),
      _RibbonButton(
        icon: Icons.text_snippet_outlined,
        tooltip: t.notesEditorPasteTextOnly,
        onTap: widget.onPasteTextOnly,
      ),
      _RibbonButton(
        icon: Icons.content_cut_rounded,
        tooltip: t.notesEditorCut,
        onTap: widget.onCut,
      ),
      _RibbonButton(
        icon: Icons.content_copy_rounded,
        tooltip: t.notesEditorCopy,
        onTap: widget.onCopy,
      ),
      _RibbonButton(
        icon: Icons.format_paint_rounded,
        tooltip: t.notesEditorFormatPainter,
        active: widget.painterActive,
        onTap: widget.onPainter,
      ),
      const _RibbonDivider(),
      _RibbonMenu(
        tooltip: t.notesEditorTextStyle,
        width: 132,
        label: header == null || header > 3
            ? t.notesEditorNormalText
            : t.notesEditorHeading(header),
        items: [
          _MenuEntry(
            label: t.notesEditorNormalText,
            selected: header == null,
            style: const TextStyle(fontSize: 14),
            onTap: () => _apply(Attribute.header),
          ),
          for (final level in const [1, 2, 3])
            _MenuEntry(
              label: t.notesEditorHeading(level),
              selected: header == level,
              style: TextStyle(
                fontSize: 14 + (4 - level) * 3.0,
                fontWeight: FontWeight.w700,
              ),
              onTap: () => _apply(switch (level) {
                1 => Attribute.h1,
                2 => Attribute.h2,
                _ => Attribute.h3,
              }),
            ),
        ],
      ),
      const SizedBox(width: 6),
      _RibbonMenu(
        tooltip: t.notesEditorFont,
        width: 132,
        label: fontLabel,
        labelStyle: font == null ? null : TextStyle(fontFamily: font),
        items: [
          _MenuEntry(
            label: t.notesEditorDefaultFont,
            selected: font == null,
            onTap: () => _apply(const FontAttribute(null)),
          ),
          for (final (family, label) in fonts)
            _MenuEntry(
              label: label,
              selected: font == family,
              style: TextStyle(fontSize: 14, fontFamily: family),
              onTap: () => _apply(FontAttribute(family)),
            ),
        ],
      ),
      const SizedBox(width: 6),
      _RibbonMenu(
        tooltip: t.notesEditorFontSize,
        width: 64,
        label: '$shownSize',
        items: [
          for (final s in _fontSizes)
            _MenuEntry(
              label: '$s',
              selected: shownSize == s,
              onTap: () => _apply(
                SizeAttribute(
                  s == _baseFontSize && header == null ? null : '$s',
                ),
              ),
            ),
        ],
      ),
      const SizedBox(width: 2),
      _RibbonButton(
        icon: Icons.text_increase_rounded,
        tooltip: t.notesEditorGrowFont,
        enabled: shownSize < _fontSizes.last,
        onTap: () => _stepSize(shownSize, header, 1),
      ),
      _RibbonButton(
        icon: Icons.text_decrease_rounded,
        tooltip: t.notesEditorShrinkFont,
        enabled: shownSize > _fontSizes.first,
        onTap: () => _stepSize(shownSize, header, -1),
      ),
      _IconMenu(
        icon: Icons.text_fields_rounded,
        tooltip: t.notesEditorChangeCase,
        items: () => [
          for (final (mode, label) in [
            (NoteTextCase.sentence, t.notesCaseSentence),
            (NoteTextCase.lower, t.notesCaseLower),
            (NoteTextCase.upper, t.notesCaseUpper),
            (NoteTextCase.capitalize, t.notesCaseCapitalize),
            (NoteTextCase.toggle, t.notesCaseToggle),
          ])
            _MenuEntry(label: label, onTap: () => widget.onChangeCase(mode)),
        ],
      ),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.format_bold_rounded,
        tooltip: t.notesEditorBold,
        active: attrs.containsKey(Attribute.bold.key),
        onTap: () => _toggle(style, Attribute.bold),
      ),
      _RibbonButton(
        icon: Icons.format_italic_rounded,
        tooltip: t.notesEditorItalic,
        active: attrs.containsKey(Attribute.italic.key),
        onTap: () => _toggle(style, Attribute.italic),
      ),
      _RibbonButton(
        icon: Icons.format_underlined_rounded,
        tooltip: t.notesEditorUnderline,
        active: attrs.containsKey(Attribute.underline.key),
        onTap: () => _toggle(style, Attribute.underline),
      ),
      _RibbonButton(
        icon: Icons.strikethrough_s_rounded,
        tooltip: t.notesEditorStrikethrough,
        active: attrs.containsKey(Attribute.strikeThrough.key),
        onTap: () => _toggle(style, Attribute.strikeThrough),
      ),
      _RibbonButton(
        icon: Icons.subscript_rounded,
        tooltip: t.notesEditorSubscript,
        active: script == Attribute.subscript.value,
        onTap: () => _toggleScript(style, Attribute.subscript),
      ),
      _RibbonButton(
        icon: Icons.superscript_rounded,
        tooltip: t.notesEditorSuperscript,
        active: script == Attribute.superscript.value,
        onTap: () => _toggleScript(style, Attribute.superscript),
      ),
      const SizedBox(width: 4),
      _ColorMenu(
        icon: Icons.format_color_text_rounded,
        tooltip: t.notesEditorTextColor,
        bar: color ?? luma.textPrimary,
        colors: _textColors,
        resetLabel: t.notesEditorAutomaticColor,
        onPick: (hex) => _apply(ColorAttribute(hex)),
      ),
      _ColorMenu(
        icon: Icons.border_color_rounded,
        tooltip: t.notesEditorHighlight,
        bar: highlight ?? const Color(0xFFFFEB3B),
        colors: _highlightColors,
        resetLabel: t.notesEditorNoHighlight,
        onPick: (hex) => _apply(BackgroundAttribute(hex)),
      ),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.format_list_bulleted_rounded,
        tooltip: t.notesEditorBulletList,
        active: list == Attribute.ul.value,
        onTap: () => _toggleList(style, Attribute.ul),
      ),
      _RibbonButton(
        icon: Icons.format_list_numbered_rounded,
        tooltip: t.notesEditorNumberedList,
        active: list == Attribute.ol.value,
        onTap: () => _toggleList(style, Attribute.ol),
      ),
      _RibbonButton(
        icon: Icons.checklist_rounded,
        tooltip: t.notesEditorChecklist,
        active:
            list == Attribute.checked.value ||
            list == Attribute.unchecked.value,
        onTap: () => _toggleList(style, Attribute.unchecked),
      ),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.format_align_left_rounded,
        tooltip: t.notesEditorAlignLeft,
        active: align == null || align == 'left',
        onTap: () => _apply(Attribute.clone(Attribute.leftAlignment, null)),
      ),
      _RibbonButton(
        icon: Icons.format_align_center_rounded,
        tooltip: t.notesEditorAlignCenter,
        active: align == 'center',
        onTap: () => _apply(Attribute.centerAlignment),
      ),
      _RibbonButton(
        icon: Icons.format_align_right_rounded,
        tooltip: t.notesEditorAlignRight,
        active: align == 'right',
        onTap: () => _apply(Attribute.rightAlignment),
      ),
      _RibbonButton(
        icon: Icons.format_align_justify_rounded,
        tooltip: t.notesEditorJustify,
        active: align == 'justify',
        onTap: () => _apply(Attribute.justifyAlignment),
      ),
      _IconMenu(
        icon: Icons.format_line_spacing_rounded,
        tooltip: t.notesEditorLineSpacing,
        active: lineHeight != null,
        items: () => [
          _MenuEntry(
            label: t.notesEditorDefaultSpacing,
            selected: lineHeight == null,
            onTap: () => _apply(const LineHeightAttribute()),
          ),
          for (final spacing in _lineSpacings)
            _MenuEntry(
              label: spacing.toStringAsFixed(spacing == 1.15 ? 2 : 1),
              selected: lineHeight == spacing,
              onTap: () => _apply(LineHeightAttribute(lineHeight: spacing)),
            ),
        ],
      ),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.format_indent_decrease_rounded,
        tooltip: t.notesEditorIndentLess,
        onTap: () {
          controller.indentSelection(false);
          editorFocus.requestFocus();
        },
      ),
      _RibbonButton(
        icon: Icons.format_indent_increase_rounded,
        tooltip: t.notesEditorIndentMore,
        onTap: () {
          controller.indentSelection(true);
          editorFocus.requestFocus();
        },
      ),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.format_quote_rounded,
        tooltip: t.notesEditorQuote,
        active: attrs.containsKey(Attribute.blockQuote.key),
        onTap: () => _toggle(style, Attribute.blockQuote),
      ),
      _RibbonButton(
        icon: Icons.code_rounded,
        tooltip: t.notesEditorCodeBlock,
        active: attrs.containsKey(Attribute.codeBlock.key),
        onTap: () => _toggle(style, Attribute.codeBlock),
      ),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.format_clear_rounded,
        tooltip: t.notesEditorClearFormatting,
        onTap: _clearFormatting,
      ),
      _RibbonButton(
        icon: Icons.search_rounded,
        tooltip: t.notesEditorFindReplace,
        active: widget.findOpen,
        onTap: widget.onFind,
      ),
    ];
  }

  List<Widget> _insertTab(BuildContext context, L t) {
    final attrs = _style.attributes;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String format(DateFormat Function(String? locale) make, DateTime when) {
      try {
        return make(locale).format(when);
      } catch (_) {
        return make(null).format(when);
      }
    }

    return [
      _RibbonButton(
        icon: Icons.insert_page_break_outlined,
        label: t.notesEditorPageBreak,
        tooltip: t.notesEditorPageBreak,
        onTap: widget.onPageBreak,
      ),
      _RibbonButton(
        icon: Icons.numbers_rounded,
        label: t.notesEditorPageNumbers,
        tooltip: t.notesEditorPageNumbers,
        active: widget.pageSetup.showPageNumbers,
        onTap: () => widget.onPageSetup(
          widget.pageSetup.copyWith(
            showPageNumbers: !widget.pageSetup.showPageNumbers,
          ),
        ),
      ),
      _RibbonButton(
        icon: Icons.image_outlined,
        label: t.notesEditorPicture,
        tooltip: t.notesEditorPictureTooltip,
        onTap: widget.onPicture,
      ),
      _TableMenu(label: t.notesEditorTable, onPick: widget.onTable),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.link_rounded,
        label: t.notesEditorLink,
        tooltip: t.notesEditorLinkTooltip,
        active: attrs.containsKey(Attribute.link.key),
        onTap: widget.onLink,
      ),
      _IconMenu(
        icon: Icons.event_rounded,
        label: t.notesEditorDateTime,
        tooltip: t.notesEditorDateTime,
        items: () {
          final now = DateTime.now();
          return [
            for (final make in <DateFormat Function(String?)>[
              DateFormat.yMMMMd,
              DateFormat.yMMMMEEEEd,
              DateFormat.yMd,
              DateFormat.jm,
              (l) => DateFormat.yMd(l).add_jm(),
            ])
              () {
                final text = format(make, now);
                return _MenuEntry(
                  label: text,
                  onTap: () => widget.onInsertText(text),
                );
              }(),
          ];
        },
      ),
      _SymbolMenu(label: t.notesEditorSymbol, onPick: widget.onInsertText),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.data_object_rounded,
        label: t.notesEditorInlineCode,
        tooltip: t.notesEditorInlineCode,
        active: attrs.containsKey(Attribute.inlineCode.key),
        onTap: () => _toggle(_style, Attribute.inlineCode),
      ),
      _RibbonButton(
        icon: Icons.checklist_rounded,
        label: t.notesEditorChecklist,
        tooltip: t.notesEditorChecklist,
        active:
            attrs[Attribute.list.key]?.value == Attribute.checked.value ||
            attrs[Attribute.list.key]?.value == Attribute.unchecked.value,
        onTap: () => _toggleList(_style, Attribute.unchecked),
      ),
      _RibbonButton(
        icon: Icons.code_rounded,
        label: t.notesEditorCodeBlock,
        tooltip: t.notesEditorCodeBlock,
        active: attrs.containsKey(Attribute.codeBlock.key),
        onTap: () => _toggle(_style, Attribute.codeBlock),
      ),
      _RibbonButton(
        icon: Icons.format_quote_rounded,
        label: t.notesEditorQuote,
        tooltip: t.notesEditorQuote,
        active: attrs.containsKey(Attribute.blockQuote.key),
        onTap: () => _toggle(_style, Attribute.blockQuote),
      ),
    ];
  }

  List<Widget> _layoutTab(BuildContext context, L t) {
    final setup = widget.pageSetup;
    final luma = context.luma;
    return [
      _IconMenu(
        icon: Icons.description_outlined,
        label: t.notesEditorPageSize,
        tooltip: t.notesEditorPageSize,
        items: () => [
          for (final size in NotePaperSize.values)
            _MenuEntry(
              label:
                  '${notePaperName(t, size)}   '
                  '${setup.copyWith(size: size).dimensions}',
              selected: setup.size == size,
              onTap: () => widget.onPageSetup(setup.copyWith(size: size)),
            ),
        ],
      ),
      _IconMenu(
        icon: Icons.border_outer_rounded,
        label: t.notesEditorMargins,
        tooltip: t.notesEditorMargins,
        items: () => [
          for (final margins in NoteMargins.values)
            _MenuEntry(
              label:
                  '${noteMarginsName(t, margins)}   '
                  '${_marginSummary(margins, setup.size.metric)}',
              selected: setup.margins == margins,
              onTap: () =>
                  widget.onPageSetup(setup.copyWith(margins: margins)),
            ),
        ],
      ),
      const _RibbonDivider(),
      _RibbonCaption(t.notesEditorOrientation),
      _RibbonButton(
        icon: Icons.crop_portrait_rounded,
        label: t.notesPagePortrait,
        tooltip: t.notesPagePortrait,
        active: !setup.landscape,
        onTap: () => widget.onPageSetup(setup.copyWith(landscape: false)),
      ),
      _RibbonButton(
        icon: Icons.crop_landscape_rounded,
        label: t.notesPageLandscape,
        tooltip: t.notesPageLandscape,
        active: setup.landscape,
        onTap: () => widget.onPageSetup(setup.copyWith(landscape: true)),
      ),
      const _RibbonDivider(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          '${notePaperName(t, setup.size)} · ${setup.dimensions}',
          style: TextStyle(color: luma.textMuted, fontSize: 12),
        ),
      ),
    ];
  }

  /// "2.54 cm" or "1 in" all round, or top and sides when they differ.
  static String _marginSummary(NoteMargins margins, bool metric) {
    String measure(double inches) {
      final value = metric ? inches * 2.54 : inches;
      final text = value
          .toStringAsFixed(2)
          .replaceFirst(RegExp(r'\.?0+$'), '');
      return '$text ${metric ? 'cm' : 'in'}';
    }

    return margins.top == margins.left
        ? measure(margins.top)
        : '${measure(margins.top)} / ${measure(margins.left)}';
  }

  List<Widget> _reviewTab(BuildContext context, L t) {
    final view = widget.view;
    final picked = view.proofLanguage;
    final current = _proofLanguages[widget.proofLanguage] ??
        widget.proofLanguage;
    return [
      _RibbonButton(
        icon: Icons.spellcheck_rounded,
        label: t.notesProofSpellingGrammar,
        tooltip: t.notesProofSpellingGrammarTooltip,
        active: widget.proofOpen,
        onTap: widget.onProofPane,
      ),
      _RibbonButton(
        icon: Icons.gesture_rounded,
        label: t.notesProofCheckAsYouType,
        tooltip: t.notesProofCheckAsYouTypeTooltip,
        active: view.proofing,
        onTap: () => widget.onView(view.copyWith(proofing: !view.proofing)),
      ),
      const _RibbonDivider(),
      _RibbonCaption(t.notesProofLanguage),
      _RibbonMenu(
        tooltip: t.notesProofLanguage,
        width: 130,
        label: current,
        items: [
          _MenuEntry(
            label: t.notesProofLanguageApp,
            selected: picked == null,
            onTap: () => widget.onView(view.copyWith(proofLanguage: () => null)),
          ),
          for (final MapEntry(key: code, value: name) in _proofLanguages.entries)
            _MenuEntry(
              label: name,
              selected: picked == code,
              onTap: () =>
                  widget.onView(view.copyWith(proofLanguage: () => code)),
            ),
        ],
      ),
      const _RibbonDivider(),
      _IconMenu(
        icon: Icons.menu_book_rounded,
        label: t.notesProofDictionary,
        tooltip: t.notesProofDictionary,
        items: () => view.proofWords.isEmpty
            ? [_MenuEntry(label: t.notesProofDictionaryEmpty, onTap: () {})]
            : [
                for (final word in view.proofWords)
                  _MenuEntry(
                    label: t.notesProofDictionaryRemove(word),
                    onTap: () => widget.onProofRemoveWord(word),
                  ),
              ],
      ),
      _RibbonButton(
        icon: Icons.refresh_rounded,
        label: t.notesProofRecheck,
        tooltip: t.notesProofRecheckTooltip,
        enabled: view.proofing,
        onTap: widget.onProofRecheck,
      ),
    ];
  }

  List<Widget> _viewTab(BuildContext context, L t) {
    final luma = context.luma;
    final view = widget.view;
    Widget swatch(NotePageColor page) => Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: NotePagePalette.of(page, luma).paper,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: luma.textMuted.withValues(alpha: 0.6)),
      ),
    );
    return [
      _RibbonCaption(t.notesEditorPageColor),
      for (final (page, label) in [
        (NotePageColor.theme, t.notesEditorPageTheme),
        (NotePageColor.white, t.notesEditorPageWhite),
        (NotePageColor.sepia, t.notesEditorPageSepia),
      ])
        _RibbonButton(
          leading: swatch(page),
          label: label,
          tooltip: '${t.notesEditorPageColor}: $label',
          active: view.page == page,
          onTap: () => widget.onView(view.copyWith(page: page)),
        ),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.article_outlined,
        label: t.notesEditorPrintLayout,
        tooltip: t.notesEditorPrintLayout,
        active: view.layout == NoteLayout.print,
        onTap: () => widget.onView(view.copyWith(layout: NoteLayout.print)),
      ),
      _RibbonButton(
        icon: Icons.web_asset_rounded,
        label: t.notesEditorWebLayout,
        tooltip: t.notesEditorWebLayout,
        active: view.layout == NoteLayout.web,
        onTap: () => widget.onView(view.copyWith(layout: NoteLayout.web)),
      ),
      ValueListenableBuilder<(int, int)>(
        valueListenable: widget.pages,
        builder: (context, pages, _) => _RibbonButton(
          icon: Icons.find_in_page_outlined,
          label: t.notesEditorGoToPage,
          tooltip: t.notesEditorGoToPage,
          enabled: pages.$2 > 0,
          onTap: widget.onGoToPage,
        ),
      ),
      const _RibbonDivider(),
      _RibbonCaption(t.notesEditorZoom),
      _RibbonButton(
        icon: Icons.zoom_out_rounded,
        tooltip: t.notesEditorZoomOut,
        enabled: view.zoom > NoteViewPrefs.zoomSteps.first,
        onTap: () => widget.onView(view.copyWith(zoom: view.stepZoom(-1))),
      ),
      _RibbonMenu(
        tooltip: t.notesEditorZoom,
        width: 72,
        label: '${(view.zoom * 100).round()}%',
        items: [
          for (final z in NoteViewPrefs.zoomSteps)
            _MenuEntry(
              label: '${(z * 100).round()}%',
              selected: z == view.zoom,
              onTap: () => widget.onView(view.copyWith(zoom: z)),
            ),
        ],
      ),
      _RibbonButton(
        icon: Icons.zoom_in_rounded,
        tooltip: t.notesEditorZoomIn,
        enabled: view.zoom < NoteViewPrefs.zoomSteps.last,
        onTap: () => widget.onView(view.copyWith(zoom: view.stepZoom(1))),
      ),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.analytics_outlined,
        label: t.notesEditorDocumentStatistics,
        tooltip: t.notesEditorDocumentStatistics,
        onTap: widget.onWordCount,
      ),
      _RibbonButton(
        icon: Icons.numbers_rounded,
        tooltip: t.notesEditorShowWordCount,
        active: view.showWordCount,
        onTap: () =>
            widget.onView(view.copyWith(showWordCount: !view.showWordCount)),
      ),
      _RibbonButton(
        icon: Icons.straighten_rounded,
        label: t.notesEditorRuler,
        tooltip: t.notesEditorRuler,
        active: view.showRuler,
        onTap: () => widget.onView(view.copyWith(showRuler: !view.showRuler)),
      ),
      _RibbonButton(
        icon: Icons.toc_rounded,
        label: t.notesEditorNavigation,
        tooltip: t.notesEditorNavigationTooltip,
        active: view.showNavigation,
        onTap: () => widget.onView(
          view.copyWith(showNavigation: !view.showNavigation),
        ),
      ),
      const _RibbonDivider(),
      _RibbonButton(
        icon: Icons.center_focus_strong_rounded,
        label: t.notesEditorFocusMode,
        tooltip: t.notesEditorFocusModeTooltip,
        onTap: widget.onFocusMode,
      ),
    ];
  }
}

class _RibbonDivider extends StatelessWidget {
  const _RibbonDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 22,
    margin: const EdgeInsets.symmetric(horizontal: 7),
    color: context.luma.border,
  );
}

class _RibbonCaption extends StatelessWidget {
  const _RibbonCaption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, right: 6),
    child: Text(
      text,
      style: TextStyle(color: context.luma.textMuted, fontSize: 12),
    ),
  );
}

/// A ribbon button: an icon, an icon with a label, or a label alone.
class _RibbonButton extends StatelessWidget {
  const _RibbonButton({
    required this.tooltip,
    required this.onTap,
    this.icon,
    this.leading,
    this.label,
    this.active = false,
    this.enabled = true,
  });

  final IconData? icon;
  final Widget? leading;
  final String? label;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    waitDuration: const Duration(milliseconds: 400),
    child: _RibbonButtonFace(
      icon: icon,
      leading: leading,
      label: label,
      onTap: onTap,
      active: active,
      enabled: enabled,
    ),
  );
}

/// The hoverable part of a [_RibbonButton], kept under its Tooltip so that
/// hovering rebuilds only this and not the Tooltip.
class _RibbonButtonFace extends StatefulWidget {
  const _RibbonButtonFace({
    required this.onTap,
    required this.active,
    required this.enabled,
    this.icon,
    this.leading,
    this.label,
    this.trailing,
  });

  final IconData? icon;
  final Widget? leading;
  final String? label;
  final Widget? trailing;
  final VoidCallback onTap;
  final bool active;
  final bool enabled;

  @override
  State<_RibbonButtonFace> createState() => _RibbonButtonFaceState();
}

class _RibbonButtonFaceState extends State<_RibbonButtonFace> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = !widget.enabled
        ? luma.textMuted.withValues(alpha: 0.45)
        : widget.active
        ? luma.accent
        : luma.textSecondary;
    final lead =
        widget.leading ??
        (widget.icon == null
            ? null
            : Icon(widget.icon, size: 20, color: color));
    final label = widget.label;
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: label == null ? 34 : null,
          height: 34,
          margin: const EdgeInsets.symmetric(horizontal: 1),
          padding: label == null
              ? null
              : EdgeInsets.only(left: lead == null ? 10 : 8, right: 10),
          decoration: BoxDecoration(
            color: widget.active
                ? luma.accentSubtle
                : (_hovering && widget.enabled
                      ? luma.surfaceHover
                      : Colors.transparent),
            borderRadius: BorderRadius.circular(6),
          ),
          child: label == null
              ? Center(child: lead)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (lead != null) ...[lead, const SizedBox(width: 6)],
                    Text(
                      label,
                      style: TextStyle(
                        color: !widget.enabled
                            ? color
                            : widget.active
                            ? luma.accent
                            : luma.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                    ?widget.trailing,
                  ],
                ),
        ),
      ),
    );
  }
}

class _MenuEntry {
  const _MenuEntry({
    required this.label,
    required this.onTap,
    this.selected = false,
    this.style,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;
  final TextStyle? style;
}

List<Widget> _menuItems(
  LumaPalette luma,
  List<_MenuEntry> items,
  double width,
) => [
  for (final item in items)
    MenuItemButton(
      onPressed: item.onTap,
      style: MenuItemButton.styleFrom(
        backgroundColor: item.selected ? luma.accentSubtle : null,
        minimumSize: Size(width, 36),
      ),
      child: Text(
        item.label,
        style: (item.style ?? const TextStyle(fontSize: 14)).copyWith(
          color: item.selected ? luma.accent : luma.textPrimary,
        ),
      ),
    ),
];

/// A dropdown field in the ribbon (text style, font, size, zoom).
class _RibbonMenu extends StatelessWidget {
  const _RibbonMenu({
    required this.tooltip,
    required this.label,
    required this.width,
    required this.items,
    this.labelStyle,
  });

  final String tooltip;
  final String label;
  final double width;
  final List<_MenuEntry> items;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MenuAnchor(
      style: _menuStyle(luma),
      menuChildren: _menuItems(luma, items, width + 40),
      builder: (context, menu, _) => Tooltip(
        message: tooltip,
        waitDuration: const Duration(milliseconds: 400),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => menu.isOpen ? menu.close() : menu.open(),
            child: Container(
              width: width,
              height: 32,
              padding: const EdgeInsets.only(left: 10, right: 4),
              decoration: BoxDecoration(
                color: luma.background,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: luma.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: (labelStyle ?? const TextStyle()).copyWith(
                        color: luma.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 20,
                    color: luma.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A ribbon button that opens a list. Its entries are built each time it
/// opens, so ones that show the current time are never stale.
class _IconMenu extends StatefulWidget {
  const _IconMenu({
    required this.icon,
    required this.tooltip,
    required this.items,
    this.label,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final String? label;
  final bool active;
  final List<_MenuEntry> Function() items;

  @override
  State<_IconMenu> createState() => _IconMenuState();
}

class _IconMenuState extends State<_IconMenu> {
  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MenuAnchor(
      style: _menuStyle(luma),
      onOpen: () => setState(() {}),
      menuChildren: _menuItems(luma, widget.items(), 140),
      builder: (context, menu, _) => Tooltip(
        message: widget.tooltip,
        waitDuration: const Duration(milliseconds: 400),
        child: _RibbonButtonFace(
          icon: widget.icon,
          label: widget.label,
          active: widget.active,
          enabled: true,
          trailing: Icon(
            Icons.arrow_drop_down_rounded,
            size: 18,
            color: luma.textSecondary,
          ),
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
        ),
      ),
    );
  }
}

/// The Insert tab's symbol picker: a grid of characters Word users reach
/// for that keyboards rarely have.
class _SymbolMenu extends StatefulWidget {
  const _SymbolMenu({required this.label, required this.onPick});

  final String label;
  final ValueChanged<String> onPick;

  @override
  State<_SymbolMenu> createState() => _SymbolMenuState();
}

class _SymbolMenuState extends State<_SymbolMenu> {
  final MenuController _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MenuAnchor(
      controller: _menu,
      style: _menuStyle(luma),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: SizedBox(
            width: 8 * 34.0,
            child: Wrap(
              children: [
                for (final symbol in _symbols)
                  _SymbolCell(
                    symbol: symbol,
                    onTap: () {
                      _menu.close();
                      widget.onPick(symbol);
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: widget.label,
        waitDuration: const Duration(milliseconds: 400),
        child: _RibbonButtonFace(
          icon: Icons.emoji_symbols_rounded,
          label: widget.label,
          active: false,
          enabled: true,
          trailing: Icon(
            Icons.arrow_drop_down_rounded,
            size: 18,
            color: luma.textSecondary,
          ),
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
        ),
      ),
    );
  }
}

/// The Insert tab's table button, opening a grid to sweep out the size.
class _TableMenu extends StatefulWidget {
  const _TableMenu({required this.label, required this.onPick});

  final String label;
  final void Function(int rows, int columns) onPick;

  @override
  State<_TableMenu> createState() => _TableMenuState();
}

class _TableMenuState extends State<_TableMenu> {
  final MenuController _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MenuAnchor(
      controller: _menu,
      style: _menuStyle(luma),
      menuChildren: [
        NoteTableSizePicker(
          onPick: (rows, columns) {
            _menu.close();
            widget.onPick(rows, columns);
          },
        ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: L.of(context).notesEditorInsertTable,
        waitDuration: const Duration(milliseconds: 400),
        child: _RibbonButtonFace(
          icon: Icons.table_chart_outlined,
          label: widget.label,
          active: false,
          enabled: true,
          trailing: Icon(
            Icons.arrow_drop_down_rounded,
            size: 18,
            color: luma.textSecondary,
          ),
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
        ),
      ),
    );
  }
}

class _SymbolCell extends StatefulWidget {
  const _SymbolCell({required this.symbol, required this.onTap});

  final String symbol;
  final VoidCallback onTap;

  @override
  State<_SymbolCell> createState() => _SymbolCellState();
}

class _SymbolCellState extends State<_SymbolCell> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: 32,
          height: 32,
          margin: const EdgeInsets.all(1),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _hovering ? luma.surfaceHover : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: luma.border.withValues(alpha: 0.6)),
          ),
          child: Text(
            widget.symbol,
            style: TextStyle(color: luma.textPrimary, fontSize: 16),
          ),
        ),
      ),
    );
  }
}

/// A colour button with the current colour as a bar under its icon, opening
/// a swatch grid.
class _ColorMenu extends StatefulWidget {
  const _ColorMenu({
    required this.icon,
    required this.tooltip,
    required this.bar,
    required this.colors,
    required this.resetLabel,
    required this.onPick,
  });

  final IconData icon;
  final String tooltip;
  final Color bar;
  final List<String> colors;
  final String resetLabel;
  final void Function(String? hex) onPick;

  @override
  State<_ColorMenu> createState() => _ColorMenuState();
}

class _ColorMenuState extends State<_ColorMenu> {
  final MenuController _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MenuAnchor(
      controller: _menu,
      style: _menuStyle(luma),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: SizedBox(
            width: 8 * 26.0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MenuItemButton(
                  onPressed: () => widget.onPick(null),
                  leadingIcon: Icon(
                    Icons.format_color_reset_rounded,
                    size: 18,
                    color: luma.textSecondary,
                  ),
                  child: Text(
                    widget.resetLabel,
                    style: TextStyle(color: luma.textPrimary, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  children: [
                    for (final hex in widget.colors)
                      _Swatch(
                        color: noteColor(hex)!,
                        onTap: () {
                          _menu.close();
                          widget.onPick(hex);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: widget.tooltip,
        waitDuration: const Duration(milliseconds: 400),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => menu.isOpen ? menu.close() : menu.open(),
            child: SizedBox(
              width: 38,
              height: 34,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(widget.icon, size: 18, color: luma.textSecondary),
                  const SizedBox(height: 2),
                  Container(
                    width: 18,
                    height: 4,
                    decoration: BoxDecoration(
                      color: widget.bar,
                      borderRadius: BorderRadius.circular(1),
                      border: Border.all(
                        color: luma.border.withValues(alpha: 0.6),
                        width: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.onTap});

  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 22,
        height: 22,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: context.luma.border),
        ),
      ),
    ),
  );
}

class _LinkResult {
  const _LinkResult({this.text = '', this.url = '', this.remove = false});

  final String text;
  final String url;
  final bool remove;
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog({
    required this.text,
    required this.url,
    required this.canRemove,
  });

  final String text;
  final String url;
  final bool canRemove;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.text,
  );
  late final TextEditingController _url = TextEditingController(
    text: widget.url,
  );
  bool _invalid = false;

  @override
  void dispose() {
    _text.dispose();
    _url.dispose();
    super.dispose();
  }

  void _submit() {
    final url = normalizeNoteLink(_url.text);
    if (url == null) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(_LinkResult(text: _text.text.trim(), url: url));
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(t.notesEditorLink),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _text,
              decoration: InputDecoration(labelText: t.notesEditorLinkText),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _url,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: t.notesEditorLinkAddress,
                hintText: 'https://',
                errorText: _invalid ? t.notesEditorLinkInvalid : null,
              ),
              onChanged: (_) {
                if (_invalid) setState(() => _invalid = false);
              },
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.canRemove)
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop(const _LinkResult(remove: true)),
            child: Text(t.notesEditorRemoveLink),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.commonCancel),
        ),
        FilledButton(onPressed: _submit, child: Text(t.commonOk)),
      ],
    );
  }
}

MenuStyle _menuStyle(LumaPalette luma) => MenuStyle(
  backgroundColor: WidgetStatePropertyAll(luma.surface),
  surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
  side: WidgetStatePropertyAll(BorderSide(color: luma.border)),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  ),
);

class _PageBreakEmbedBuilder extends EmbedBuilder {
  const _PageBreakEmbedBuilder(this.palette, this.pageBreaks, this.focus);

  final NotePagePalette palette;
  final Set<_RenderPageBreakSpace> pageBreaks;
  final FocusNode focus;

  @override
  String get key => NoteEmbed.pageBreakType;

  @override
  bool get expanded => true;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final t = L.of(context);
    return _PageBreakSpace(
      pageBreaks: pageBreaks,
      child: Row(
        children: [
          Expanded(child: Divider(color: palette.border)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              t.notesEditorPageBreak,
              style: TextStyle(color: palette.muted, fontSize: 11),
            ),
          ),
          if (!embedContext.readOnly)
            IconButton(
              icon: const Icon(Icons.close_rounded),
              iconSize: 14,
              color: palette.muted,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              tooltip: t.commonDelete,
              onPressed: () {
                final node = embedContext.node;
                final controller = embedContext.controller;
                if (node.parent == null) return;
                final offset = node.documentOffset;
                final leaf = controller.document.querySegmentLeafNode(offset).leaf;
                if (!identical(leaf, node)) {
                  return;
                }
                removeNoteEmbed(controller, offset);
                focus.requestFocus();
              },
            ),
          Expanded(child: Divider(color: palette.border)),
        ],
      ),
    );
  }
}

class _PageBreakSpace extends SingleChildRenderObjectWidget {
  const _PageBreakSpace({required this.pageBreaks, required super.child});

  final Set<_RenderPageBreakSpace> pageBreaks;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPageBreakSpace(pageBreaks);
}

class _RenderPageBreakSpace extends RenderPadding {
  _RenderPageBreakSpace(this._pageBreaks) : super(padding: EdgeInsets.zero);

  final Set<_RenderPageBreakSpace> _pageBreaks;
  double _space = 0;

  double get space => _space;

  set space(double value) {
    _space = value;
    padding = EdgeInsets.only(bottom: value);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _pageBreaks.add(this);
  }

  @override
  void detach() {
    _pageBreaks.remove(this);
    super.detach();
  }
}

/// Sizes the page to whole sheets: as many [pageHeight]s as the text needs,
/// at least one, and reports how many that is.
class _PagedSheet extends SingleChildRenderObjectWidget {
  const _PagedSheet({
    required this.pageHeight,
    required this.topMargin,
    required this.pageBreaks,
    required this.onPages,
    super.child,
  });

  final double pageHeight;
  final double topMargin;
  final Set<_RenderPageBreakSpace> pageBreaks;
  final ValueChanged<int> onPages;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPagedSheet(pageHeight, topMargin, pageBreaks, onPages);

  @override
  void updateRenderObject(BuildContext context, _RenderPagedSheet render) {
    render
      ..pageHeight = pageHeight
      ..topMargin = topMargin
      ..onPages = onPages;
  }
}

class _RenderPagedSheet extends RenderProxyBox {
  _RenderPagedSheet(
    this._pageHeight,
    this._topMargin,
    this._pageBreaks,
    this.onPages,
  );

  double _pageHeight;
  double _topMargin;
  final Set<_RenderPageBreakSpace> _pageBreaks;
  ValueChanged<int> onPages;
  int _reported = 0;

  set pageHeight(double value) {
    if (value == _pageHeight) return;
    _pageHeight = value;
    markNeedsLayout();
  }

  set topMargin(double value) {
    if (value == _topMargin) return;
    _topMargin = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null || _pageHeight <= 0) {
      size = constraints.smallest;
      return;
    }
    child.layout(
      constraints.copyWith(minHeight: 0, maxHeight: double.infinity),
      parentUsesSize: true,
    );
    final pages = math.max(1, (child.size.height / _pageHeight - 0.001).ceil());
    size = constraints.constrain(Size(child.size.width, pages * _pageHeight));
    if (pages != _reported || _pageBreaks.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!attached || _positionPageBreaks()) return;
        _reported = pages;
        onPages(pages);
      });
    }
  }

  bool _positionPageBreaks() {
    if (_pageBreaks.isEmpty) return false;
    final positions = [
      for (final pageBreak in _pageBreaks)
        if (pageBreak.hasSize)
          (pageBreak, pageBreak.localToGlobal(Offset.zero, ancestor: this).dy),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    var shift = 0.0;
    var changed = false;
    // Account for earlier breaks' new heights as we go so consecutive
    // breaks and documents with many breaks settle in a single relayout.
    for (final (pageBreak, top) in positions) {
      final page = ((top + shift + 0.01) / _pageHeight).floor() + 1;
      final target = page * _pageHeight + _topMargin;
      final previous = pageBreak.space;
      final bottom = top + shift + pageBreak.size.height - previous;
      final next = math.max(0.0, target - bottom);
      if ((next - previous).abs() < 0.01) continue;
      shift += next - previous;
      pageBreak.space = next;
      changed = true;
    }
    return changed;
  }
}

/// Paints sheet boundaries and page numbers outside the editor's text column.
class _PageBreakPainter extends CustomPainter {
  const _PageBreakPainter({
    required this.pageHeight,
    required this.line,
    required this.label,
    this.footerInset,
  });

  final double pageHeight;
  final Color line;
  final Color label;
  final double? footerInset;

  @override
  void paint(Canvas canvas, Size size) {
    if (pageHeight <= 0) return;
    final pages = (size.height / pageHeight).round();
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1;
    final number = TextPainter(textDirection: TextDirection.ltr);
    final numberStyle = TextStyle(color: label, fontSize: 10);
    final inset = footerInset;
    for (var page = 1; page <= pages; page++) {
      final y = (page * pageHeight).roundToDouble() + 0.5;
      if (page < pages) {
        for (var x = 0.0; x < size.width; x += 9) {
          canvas.drawLine(
            Offset(x, y),
            Offset(math.min(x + 5, size.width), y),
            paint,
          );
        }
      }
      if (inset == null && page == pages) continue;
      number.text = TextSpan(
        text: '${inset == null ? page + 1 : page}',
        style: numberStyle,
      );
      number.layout();
      final top = inset == null ? y + 4 : y - inset - number.height / 2;
      number.paint(canvas, Offset(size.width - number.width - 8, top));
    }
    number.dispose();
  }

  @override
  bool shouldRepaint(_PageBreakPainter old) =>
      old.pageHeight != pageHeight ||
      old.line != line ||
      old.label != label ||
      old.footerInset != footerInset;
}

/// Word's horizontal ruler: the page width with its margins shaded, counted
/// in centimetres on ISO paper and inches on the rest, from the left margin.
class _RulerPainter extends CustomPainter {
  const _RulerPainter({
    required this.setup,
    required this.scale,
    required this.paper,
    required this.margin,
    required this.tick,
  });

  final NotePageSetup setup;
  final double scale;
  final Color paper;
  final Color margin;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    final margins = setup.marginsPx * scale;
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2)),
      Paint()..color = margin,
    );
    canvas.drawRect(
      Rect.fromLTRB(margins.left, 0, size.width - margins.right, size.height),
      Paint()..color = paper,
    );
    final metric = setup.size.metric;
    final unit =
        (metric ? NotePageSetup.pixelsPerInch / 2.54 : NotePageSetup.pixelsPerInch) *
        scale;
    final steps = metric ? 2 : 8;
    final step = unit / steps;
    if (step < 2) return;
    final paint = Paint()
      ..color = tick
      ..strokeWidth = 1;
    final origin = margins.left;
    final labelStyle = TextStyle(color: tick, fontSize: 9);
    void mark(double x, int index) {
      if (x < 0 || x > size.width) return;
      final whole = index % steps == 0;
      final half = !whole && index % (steps ~/ 2) == 0;
      if (whole && index != 0) {
        final label = TextPainter(
          text: TextSpan(text: '${(index ~/ steps).abs()}', style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        label.paint(
          canvas,
          Offset(x - label.width / 2, (size.height - label.height) / 2),
        );
        return;
      }
      final length = half ? size.height * 0.4 : size.height * 0.2;
      final top = (size.height - length) / 2;
      canvas.drawLine(Offset(x, top), Offset(x, top + length), paint);
    }

    for (var i = 0; origin + i * step <= size.width; i++) {
      mark(origin + i * step, i);
    }
    for (var i = -1; origin + i * step >= 0; i--) {
      mark(origin + i * step, i);
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.setup != setup ||
      old.scale != scale ||
      old.paper != paper ||
      old.margin != margin ||
      old.tick != tick;
}

/// The View tab's navigation pane: the note's headings as an outline.
class _NavigationPane extends StatelessWidget {
  const _NavigationPane({
    required this.headings,
    required this.controller,
    required this.onJump,
    required this.onClose,
  });

  final ValueListenable<List<_Heading>> headings;
  final QuillController controller;
  final ValueChanged<int> onJump;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 6, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  t.notesEditorNavigation,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              _RibbonButton(
                icon: Icons.close_rounded,
                tooltip: t.commonClose,
                onTap: onClose,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: Listenable.merge([headings, controller]),
            builder: (context, _) {
              final list = headings.value;
              if (list.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    t.notesEditorNavigationEmpty,
                    style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                  ),
                );
              }
              final caret = controller.selection.isValid
                  ? controller.selection.start
                  : -1;
              final current = list.lastIndexWhere((h) => h.offset <= caret);
              return ListView.builder(
                padding: const EdgeInsets.only(bottom: 12),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final heading = list[i];
                  final selected = i == current;
                  return InkWell(
                    onTap: () => onJump(heading.offset),
                    child: Container(
                      padding: EdgeInsets.fromLTRB(
                        14.0 + (heading.level - 1) * 14,
                        7,
                        10,
                        7,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? luma.accentSubtle : null,
                        border: Border(
                          left: BorderSide(
                            width: 3,
                            color: selected ? luma.accent : Colors.transparent,
                          ),
                        ),
                      ),
                      child: Text(
                        heading.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected ? luma.accent : luma.textPrimary,
                          fontSize: heading.level == 1 ? 13.5 : 12.5,
                          fontWeight: heading.level == 1
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
