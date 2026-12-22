import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../l10n/current_l.dart';
import '../data/chat_vault.dart';

/// The sync collection the assistant's memory, profile and chat preferences
/// travel in. It is automatic (see `isAutomaticSyncCollection`): on for
/// every plan, including Core, and never counted against the plan's
/// collection limit — but its blob still counts toward server storage.
const kAssistantMemoryCollectionId = 'assistant_memory';

/// The three groups the memory screen lists entries under, after the
/// Claude app: one profile about the user, topics, and ongoing areas.
enum MemorySection { you, topics, areas }

/// The typeface assistant replies are set in.
enum ChatFont { serif, sans, mono }

/// Transcript text size.
enum ChatTextSize { small, medium, large }

/// How long a chat is kept before it is deleted automatically, counted
/// from when it was last active.
enum ChatRetention { never, days30, days90, days365 }

extension ChatRetentionLimits on ChatRetention {
  /// The age a chat may reach, or null when chats are kept forever.
  Duration? get maxAge => switch (this) {
    ChatRetention.never => null,
    ChatRetention.days30 => const Duration(days: 30),
    ChatRetention.days90 => const Duration(days: 90),
    ChatRetention.days365 => const Duration(days: 365),
  };

  /// [maxAge] in whole days, or null when chats are kept forever.
  int? get days => maxAge?.inDays;
}

extension ChatTextSizeScale on ChatTextSize {
  double get scale => switch (this) {
    ChatTextSize.small => 0.9,
    ChatTextSize.medium => 1.0,
    ChatTextSize.large => 1.14,
  };
}

/// Languages the assistant can be told to answer in. [code] is stored;
/// [englishName] is what goes into the system prompt. `auto` means "reply
/// in whatever language the user writes in".
class AssistantLanguage {
  const AssistantLanguage(this.code, this.englishName, this.nativeName);

  final String code;
  final String englishName;
  final String nativeName;
}

const kAssistantLanguages = <AssistantLanguage>[
  AssistantLanguage('auto', '', ''),
  AssistantLanguage('en', 'English', 'English'),
  AssistantLanguage('nl', 'Dutch', 'Nederlands'),
  AssistantLanguage('fr', 'French', 'Français'),
  AssistantLanguage('es', 'Spanish', 'Español'),
  AssistantLanguage('de', 'German', 'Deutsch'),
  AssistantLanguage('it', 'Italian', 'Italiano'),
  AssistantLanguage('pt', 'Portuguese', 'Português'),
  AssistantLanguage('pl', 'Polish', 'Polski'),
  AssistantLanguage('tr', 'Turkish', 'Türkçe'),
  AssistantLanguage('zh', 'Chinese', '中文'),
  AssistantLanguage('ja', 'Japanese', '日本語'),
];

AssistantLanguage assistantLanguageByCode(String code) => kAssistantLanguages
    .firstWhere((l) => l.code == code, orElse: () => kAssistantLanguages.first);

/// One remembered page, e.g. "Hardware — Ayden's PC hardware".
class AssistantMemoryEntry {
  const AssistantMemoryEntry({
    required this.id,
    required this.section,
    required this.title,
    required this.description,
    required this.body,
    required this.updatedAt,
  });

  factory AssistantMemoryEntry.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return AssistantMemoryEntry(
      id: json['id']?.toString() ?? now.microsecondsSinceEpoch.toString(),
      section:
          MemorySection.values.asNameMap()[json['section']] ??
          MemorySection.topics,
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? now,
    );
  }

  final String id;
  final MemorySection section;
  final String title;

  /// The one-line summary shown in the memory list.
  final String description;

  /// The remembered facts themselves, one per line.
  final String body;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'section': section.name,
    'title': title,
    'description': description,
    'body': body,
    'updatedAt': updatedAt.toIso8601String(),
  };
}

/// What the user told the assistant about themselves on the User tab.
class AssistantUserProfile {
  const AssistantUserProfile({
    this.callMe = '',
    this.occupation = '',
    this.summary = '',
    this.instructions = '',
  });

  factory AssistantUserProfile.fromJson(Object? json) {
    if (json is! Map) return const AssistantUserProfile();
    String field(String key) => json[key]?.toString() ?? '';
    return AssistantUserProfile(
      callMe: field('callMe'),
      occupation: field('occupation'),
      summary: field('summary'),
      instructions: field('instructions'),
    );
  }

  /// What the assistant should call the user.
  final String callMe;
  final String occupation;

  /// A few sentences about the user, in their own words.
  final String summary;

  /// How the user wants replies written.
  final String instructions;

  bool get isEmpty =>
      callMe.trim().isEmpty &&
      occupation.trim().isEmpty &&
      summary.trim().isEmpty &&
      instructions.trim().isEmpty;

  Map<String, Object?> toJson() => {
    'callMe': callMe,
    'occupation': occupation,
    'summary': summary,
    'instructions': instructions,
  };
}

/// Memory is there but can't be read right now, because the device's secure
/// storage or the file itself is out of reach. Nothing may be saved or synced
/// until it can, or an empty memory would take the place of the real one.
class AssistantMemoryLocked implements Exception {
  const AssistantMemoryLocked();

  @override
  String toString() => currentL.assistantMemoryLocked;
}

/// Everything the assistant knows about the user beyond a single chat: the
/// profile from the User tab, the memory pages it keeps across chats, and
/// the chat preferences (reply language, font, text size). One small JSON
/// file, encrypted on disk and synced as [kAssistantMemoryCollectionId].
class AssistantMemoryRepository extends ChangeNotifier {
  AssistantMemoryRepository({
    Future<Directory> Function()? supportDirectoryProvider,
    ChatVault? vault,
  }) : _vault = vault ?? ChatVault(),
       _supportDirectoryProvider =
           supportDirectoryProvider ?? getApplicationSupportDirectory {
    _ready = _load();
  }

  static const _fileName = 'luma_assistant_memory.json';
  static const _vaultContext = 'memory';

  /// The most memory text that is ever put into a system prompt, so a
  /// long-lived memory can't crowd the on-device model's small context.
  static const maxPromptMemoryChars = 6000;

  final ChatVault _vault;
  final Future<Directory> Function() _supportDirectoryProvider;
  late final Future<void> _ready;
  File? _file;
  Future<void> _pendingUpdate = Future.value();

  List<AssistantMemoryEntry> _entries = [];
  AssistantUserProfile _profile = const AssistantUserProfile();
  bool _memoryEnabled = true;
  String _languageCode = 'auto';
  ChatFont _font = ChatFont.serif;
  ChatTextSize _textSize = ChatTextSize.medium;
  ChatRetention _retention = ChatRetention.never;
  bool _introductionCompleted = false;

  /// Whether what is on disk can't be read for now; see
  /// [AssistantMemoryLocked].
  bool get locked => _locked;
  bool _locked = false;

  /// Whether what was on disk can never be read again, so the synced copy
  /// has to come back rather than be replaced. Holds until it has.
  Future<bool> copyLost() async {
    await _ready;
    return _copyLost;
  }

  bool _copyLost = false;

  /// The unreadable file is kept under another name before the next write.
  bool _moveAside = false;

  Future<void> get ready => _ready;
  List<AssistantMemoryEntry> get entries => List.unmodifiable(_entries);
  AssistantUserProfile get profile => _profile;

  /// Whether memory is read into chats and the assistant may add to it.
  bool get memoryEnabled => _memoryEnabled && !_locked;
  bool get introductionCompleted => _introductionCompleted;
  String get languageCode => _languageCode;
  ChatFont get font => _font;
  ChatTextSize get textSize => _textSize;

  /// How long chats are kept before they are deleted automatically.
  ChatRetention get retention => _retention;

  List<AssistantMemoryEntry> entriesIn(MemorySection section) =>
      _entries.where((e) => e.section == section).toList();

  /// Roughly what this store occupies on the sync server (before the
  /// encryption envelope), for the usage and memory screens.
  int get approximateBytes => utf8.encode(jsonEncode(_snapshot())).length;

  Future<File> _storageFile() async {
    if (_file != null) return _file!;
    final directory = await _supportDirectoryProvider();
    await directory.create(recursive: true);
    return _file = File('${directory.path}${Platform.pathSeparator}$_fileName');
  }

  Future<void> _load() async {
    try {
      final file = await _storageFile();
      if (await file.exists()) await _read(file);
      _locked = false;
    } catch (_) {
      _locked = true;
    }
    notifyListeners();
  }

  /// Throws when the file may be readable later. One that never will be is
  /// noted in [_copyLost]; one from before encryption is encrypted.
  Future<void> _read(File file) async {
    final text = utf8.decode(await file.readAsBytes(), allowMalformed: true);
    final plain = text.trimLeft().startsWith('{');
    if (!plain) await _vault.open();
    try {
      final json = plain ? text : _vault.read(text.trim(), _vaultContext);
      if (json == null) throw const FormatException('Unreadable memory.');
      _apply(jsonDecode(json));
    } catch (_) {
      _entries = [];
      _copyLost = _moveAside = true;
      return;
    }
    if (plain) await _persist(bestEffort: true);
  }

  Future<void> _requireOpen() async {
    await _ready;
    if (_locked) await _load();
    if (_locked) throw const AssistantMemoryLocked();
  }

  void _apply(Object? raw) {
    if (raw is! Map) throw const FormatException('Invalid assistant memory.');
    final entries = raw['entries'];
    _entries = [
      for (final item in entries is List ? entries : const [])
        if (item is Map)
          AssistantMemoryEntry.fromJson(Map<String, dynamic>.from(item)),
    ];
    _profile = AssistantUserProfile.fromJson(raw['profile']);
    _memoryEnabled = raw['memoryEnabled'] != false;
    _introductionCompleted = raw['introductionCompleted'] == true;
    _languageCode = assistantLanguageByCode(
      raw['language']?.toString() ?? 'auto',
    ).code;
    _font = ChatFont.values.asNameMap()[raw['font']] ?? ChatFont.serif;
    _textSize =
        ChatTextSize.values.asNameMap()[raw['textSize']] ?? ChatTextSize.medium;
    _retention =
        ChatRetention.values.asNameMap()[raw['retention']] ??
        ChatRetention.never;
    _sort();
  }

  void _sort() => _entries.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  Map<String, Object?> _snapshot([List<AssistantMemoryEntry>? entries]) => {
    'entries': (entries ?? _entries).map((e) => e.toJson()).toList(),
    'profile': _profile.toJson(),
    'memoryEnabled': _memoryEnabled,
    'introductionCompleted': _introductionCompleted,
    'language': _languageCode,
    'font': _font.name,
    'textSize': _textSize.name,
    'retention': _retention.name,
  };

  Future<T> _update<T>(Future<T> Function() operation) {
    final next = _pendingUpdate.then((_) async {
      await _requireOpen();
      return operation();
    });
    _pendingUpdate = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> _persist({
    List<AssistantMemoryEntry>? entries,
    bool bestEffort = false,
  }) async {
    try {
      await _vault.open();
      final file = await _storageFile();
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        _vault.seal(jsonEncode(_snapshot(entries)), _vaultContext),
        flush: true,
      );
      if (_moveAside && await file.exists()) {
        final stamp = DateTime.now().millisecondsSinceEpoch;
        await file.rename('${file.path}.unreadable-$stamp');
      }
      _moveAside = false;
      await tmp.rename(file.path);
    } catch (_) {
      if (!bestEffort) rethrow;
    }
  }

  Future<void> _applyAndSave(VoidCallback apply) => _update(() async {
    apply();
    notifyListeners();
    await _persist(bestEffort: true);
  });

  /// A change made on screen. While memory is locked nothing changes, which
  /// the screen shows by staying as it was.
  Future<void> _change(VoidCallback apply) async {
    try {
      await _applyAndSave(apply);
    } on AssistantMemoryLocked {
      notifyListeners();
    }
  }

  /// Snapshot for the sync collection. Throws [AssistantMemoryLocked] rather
  /// than hand out an empty one.
  Future<Object?> exportData() async {
    await _requireOpen();
    return _snapshot();
  }

  /// Replaces everything with a synced snapshot.
  Future<void> importData(Object? data) => _applyAndSave(() {
    _apply(data);
    _copyLost = false;
  });

  Future<void> setProfile(AssistantUserProfile profile) =>
      _change(() => _profile = profile);

  Future<void> setMemoryEnabled(bool enabled) =>
      _change(() => _memoryEnabled = enabled);

  Future<void> completeIntroduction() =>
      _change(() => _introductionCompleted = true);

  Future<void> setLanguageCode(String code) =>
      _change(() => _languageCode = assistantLanguageByCode(code).code);

  Future<void> setFont(ChatFont font) => _change(() => _font = font);

  Future<void> setTextSize(ChatTextSize size) =>
      _change(() => _textSize = size);

  Future<void> setRetention(ChatRetention retention) =>
      _change(() => _retention = retention);

  /// Creates or replaces an entry; returns its id.
  Future<String> saveEntry({
    String? id,
    required MemorySection section,
    required String title,
    String description = '',
    required String body,
  }) => _update(() async {
    final entry = await _saveEntry(
      id: id,
      section: section,
      title: title,
      description: description,
      body: body,
      bestEffort: true,
    );
    return entry.id;
  });

  Future<AssistantMemoryEntry> _saveEntry({
    String? id,
    required MemorySection section,
    required String title,
    required String description,
    required String body,
    bool bestEffort = false,
  }) async {
    final now = DateTime.now();
    final entry = AssistantMemoryEntry(
      id: id ?? now.microsecondsSinceEpoch.toString(),
      section: section,
      title: title.trim().isEmpty ? currentL.commonUntitled : title.trim(),
      description: description.trim(),
      body: body.trim(),
      updatedAt: now,
    );
    final entries = [..._entries.where((e) => e.id != entry.id), entry]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    await _persist(entries: entries, bestEffort: bestEffort);
    _entries = entries;
    notifyListeners();
    return entry;
  }

  Future<void> deleteEntry(String id) =>
      _change(() => _entries.removeWhere((e) => e.id == id));

  Future<void> clearMemory() => _change(() => _entries = []);

  /// Adds [fact] as a new line to the page titled [title] in [section].
  Future<AssistantMemoryEntry> remember({
    required MemorySection section,
    required String title,
    required String fact,
    String? description,
  }) => rememberFacts(
    section: section,
    title: title,
    facts: [fact],
    description: description,
  );

  /// Appends facts to the existing page, optionally as bullets under a
  /// shared heading. A successful result means the updated page is on disk.
  Future<AssistantMemoryEntry> rememberFacts({
    required MemorySection section,
    required String title,
    required List<String> facts,
    String? entryId,
    String? heading,
    String? description,
  }) => _update(() async {
    if (!_memoryEnabled) throw StateError('Memory is switched off.');
    final key = title.trim().toLowerCase();
    final existing = _entries
        .where(
          (e) => entryId != null
              ? e.id == entryId
              : e.section == section && e.title.toLowerCase() == key,
        )
        .firstOrNull;
    final lines = existing == null ? <String>[] : existing.body.split('\n');
    final group = heading?.trim() ?? '';
    if (group.isEmpty) {
      _appendFacts(lines, facts);
    } else {
      _appendGroupedFacts(lines, group, facts);
    }
    return _saveEntry(
      id: existing?.id ?? entryId,
      section: section,
      title: existing?.title ?? title,
      description: (description?.trim().isNotEmpty ?? false)
          ? description!
          : existing?.description ?? '',
      body: lines.join('\n'),
    );
  });

  static void _appendFacts(List<String> lines, List<String> facts) {
    final known = lines.map((line) => line.trim().toLowerCase()).toSet();
    for (final fact in facts.map((fact) => fact.trim())) {
      if (fact.isNotEmpty && known.add(fact.toLowerCase())) lines.add(fact);
    }
  }

  static void _appendGroupedFacts(
    List<String> lines,
    String heading,
    List<String> facts,
  ) {
    String headingKey(String text) => text
        .trim()
        .replaceFirst(RegExp(r':$'), '')
        .replaceAll('’', "'")
        .toLowerCase();
    String itemText(String text) =>
        text.trim().replaceFirst(RegExp(r'^-\s+'), '');
    String itemKey(String text) => itemText(text)
        .toLowerCase()
        .replaceFirst(RegExp(r'^an?\s+'), '')
        .replaceFirst(RegExp(r'\.$'), '');

    final incoming = {for (final fact in facts) itemKey(fact): itemText(fact)};
    final key = headingKey(heading);
    var start = lines.indexWhere((line) => headingKey(line) == key);
    final previousFacts = <String>[];
    if (start == -1) {
      final prefix = '$key ';
      lines.removeWhere((line) {
        final text = line.trim();
        if (!headingKey(text).startsWith(prefix)) return false;
        final legacy = text.substring(prefix.length).trim();
        final parts = legacy.split(RegExp(r'\s+and\s+', caseSensitive: false));
        if (parts.length > 1 &&
            parts.every((part) => incoming.containsKey(itemKey(part)))) {
          previousFacts.addAll(parts);
        } else {
          previousFacts.add(legacy);
        }
        return true;
      });
      if (lines.isNotEmpty && lines.last.trim().isNotEmpty) lines.add('');
      start = lines.length;
      lines.add(heading);
    }

    var end = start + 1;
    while (end < lines.length && lines[end].startsWith('- ')) {
      previousFacts.add(lines[end].substring(2));
      end++;
    }
    final items = <String>[];
    final known = <String>{};
    for (final fact in [...previousFacts, ...facts]) {
      final item = itemText(fact);
      final key = itemKey(item);
      if (item.isNotEmpty && known.add(key)) {
        items.add('- ${incoming[key] ?? item}');
      }
    }
    lines.replaceRange(start + 1, end, items);
  }

  /// The block appended to the assistant's system prompt: reply language,
  /// the User tab's profile, and — when memory is on — the memory pages,
  /// newest first and capped at [maxPromptMemoryChars]. Empty when there is
  /// nothing to say.
  String promptContext({bool canRemember = true}) {
    final out = StringBuffer();
    final language = assistantLanguageByCode(_languageCode);
    if (language.code != 'auto') {
      out.writeln(
        'Always reply in ${language.englishName}, whatever language the '
        'user writes in.',
      );
    }
    final p = _profile;
    if (!p.isEmpty) {
      out.writeln('About the user, in their own words:');
      if (p.callMe.trim().isNotEmpty) {
        out.writeln('- Call them: ${p.callMe.trim()}');
      }
      if (p.occupation.trim().isNotEmpty) {
        out.writeln('- What they do: ${p.occupation.trim()}');
      }
      if (p.summary.trim().isNotEmpty) {
        out.writeln('- Summary: ${p.summary.trim()}');
      }
      if (p.instructions.trim().isNotEmpty) {
        out.writeln('- How they want replies: ${p.instructions.trim()}');
      }
    }
    if (_memoryEnabled) {
      final memory = StringBuffer();
      for (final section in MemorySection.values) {
        for (final e in entriesIn(section)) {
          final page = '## ${e.title}\n${e.body}\n';
          if (memory.length + page.length > maxPromptMemoryChars) break;
          memory.write(page);
        }
      }
      if (memory.isNotEmpty) {
        out.writeln(
          'What you remember about the user from earlier chats (use it when '
          'relevant; never recite it unprompted):',
        );
        out.write(memory);
      }
      if (canRemember) {
        out.writeln(
          'Call the remember tool in the same turn when the user asks you to '
          'remember something or shares lasting facts, including short answers '
          'to questions you asked as part of getting to know them. Save those '
          'answers before asking the next question. Save distinct details as '
          'separate facts in the same page. To reformat an existing list, reuse '
          'its lead-in and include every detail in the group. Confirm a save '
          'only after the tool succeeds for those facts in this turn. '
          'Never save secrets.',
        );
      }
    }
    return out.toString().trim();
  }
}
