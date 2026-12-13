import 'package:flutter/material.dart';

/// Where a notebook source came from.
enum NotebookSourceKind { file, note, web, text }

/// One thing a notebook reads from. Only its text is kept: files are read on
/// the device when they are added, and never stored or uploaded themselves.
@immutable
class NotebookSource {
  const NotebookSource({
    required this.id,
    required this.kind,
    required this.title,
    required this.text,
    required this.addedAt,
    this.url,
    this.noteId,
    this.selected = true,
  });

  final String id;
  final NotebookSourceKind kind;
  final String title;
  final String text;
  final DateTime addedAt;

  /// The page a [NotebookSourceKind.web] source was read from.
  final String? url;

  /// The note a [NotebookSourceKind.note] source follows. [text] is its
  /// content when the notebook was last opened, so the source survives the
  /// note being deleted.
  final String? noteId;

  /// Whether the chat and the studio read this source.
  final bool selected;

  NotebookSource copyWith({String? title, String? text, bool? selected}) =>
      NotebookSource(
        id: id,
        kind: kind,
        title: title ?? this.title,
        text: text ?? this.text,
        addedAt: addedAt,
        url: url,
        noteId: noteId,
        selected: selected ?? this.selected,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'title': title,
    'text': text,
    'addedAt': addedAt.toIso8601String(),
    if (url != null) 'url': url,
    if (noteId != null) 'noteId': noteId,
    if (!selected) 'selected': false,
  };

  factory NotebookSource.fromJson(Map<String, Object?> json) => NotebookSource(
    id: json['id'] as String,
    kind:
        NotebookSourceKind.values.asNameMap()[json['kind']] ??
        NotebookSourceKind.text,
    title: json['title'] as String? ?? '',
    text: json['text'] as String? ?? '',
    addedAt: DateTime.parse(json['addedAt'] as String),
    url: json['url'] as String?,
    noteId: json['noteId'] as String?,
    selected: json['selected'] != false,
  );
}

/// A numbered reference in an answer, pointing at the passage it rests on.
/// [quote] is a copy of that passage, so the reference still reads after its
/// source changed or was removed.
@immutable
class NotebookCitation {
  const NotebookCitation({
    required this.number,
    required this.sourceId,
    required this.sourceTitle,
    required this.start,
    required this.quote,
  });

  final int number;
  final String sourceId;
  final String sourceTitle;

  /// Where the passage starts in the source's text.
  final int start;
  final String quote;

  Map<String, Object?> toJson() => {
    'n': number,
    'source': sourceId,
    'title': sourceTitle,
    'start': start,
    'quote': quote,
  };

  factory NotebookCitation.fromJson(Map<String, Object?> json) =>
      NotebookCitation(
        number: (json['n'] as num).toInt(),
        sourceId: json['source'] as String,
        sourceTitle: json['title'] as String? ?? '',
        start: (json['start'] as num?)?.toInt() ?? 0,
        quote: json['quote'] as String? ?? '',
      );
}

List<NotebookCitation> _citations(Object? raw) => [
  if (raw is List)
    for (final item in raw)
      if (item is Map) NotebookCitation.fromJson(item.cast()),
];

/// One message of a notebook's chat. [text] is Markdown in which `[2]`
/// refers to the citation numbered 2.
@immutable
class NotebookMessage {
  const NotebookMessage({
    required this.fromUser,
    required this.text,
    this.citations = const [],
    this.partial = false,
  });

  final bool fromUser;
  final String text;
  final List<NotebookCitation> citations;

  /// The sources were too long to send whole, so the answer rests on the
  /// passages that matched the question best.
  final bool partial;

  Map<String, Object?> toJson() => {
    if (fromUser) 'user': true,
    'text': text,
    if (citations.isNotEmpty)
      'citations': [for (final c in citations) c.toJson()],
    if (partial) 'partial': true,
  };

  factory NotebookMessage.fromJson(Map<String, Object?> json) =>
      NotebookMessage(
        fromUser: json['user'] == true,
        text: json['text'] as String? ?? '',
        citations: _citations(json['citations']),
        partial: json['partial'] == true,
      );
}

/// What the studio can make out of a notebook's sources.
enum NotebookOutputKind {
  studyGuide(Icons.school_outlined, 'blue'),
  briefing(Icons.article_outlined, 'teal'),
  flashcards(Icons.style_outlined, 'orange'),
  quiz(Icons.quiz_outlined, 'pink'),
  mindMap(Icons.account_tree_outlined, 'purple'),
  faq(Icons.forum_outlined, 'green'),
  timeline(Icons.timeline_rounded, 'yellow'),
  keyTerms(Icons.menu_book_outlined, 'red');

  const NotebookOutputKind(this.icon, this.color);

  final IconData icon;

  /// A key of `kNoteColors`.
  final String color;
}

@immutable
class NotebookFlashcard {
  const NotebookFlashcard({required this.front, required this.back});

  final String front;
  final String back;

  Map<String, Object?> toJson() => {'q': front, 'a': back};
}

@immutable
class NotebookQuestion {
  const NotebookQuestion({
    required this.question,
    required this.options,
    required this.answer,
    this.why = '',
  });

  final String question;
  final List<String> options;

  /// Index of the right one in [options].
  final int answer;
  final String why;

  Map<String, Object?> toJson() => {
    'q': question,
    'options': options,
    'answer': answer,
    if (why.isNotEmpty) 'why': why,
  };
}

/// Something the studio made. Flashcards are [cards], a quiz is [questions],
/// everything else is Markdown in [text].
@immutable
class NotebookOutput {
  const NotebookOutput({
    required this.id,
    required this.kind,
    required this.title,
    required this.createdAt,
    required this.sourceCount,
    this.text = '',
    this.citations = const [],
    this.cards = const [],
    this.questions = const [],
    this.partial = false,
  });

  final String id;
  final NotebookOutputKind kind;
  final String title;
  final DateTime createdAt;
  final int sourceCount;
  final String text;
  final List<NotebookCitation> citations;
  final List<NotebookFlashcard> cards;
  final List<NotebookQuestion> questions;
  final bool partial;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'title': title,
    'createdAt': createdAt.toIso8601String(),
    'sources': sourceCount,
    if (text.isNotEmpty) 'text': text,
    if (citations.isNotEmpty)
      'citations': [for (final c in citations) c.toJson()],
    if (cards.isNotEmpty) 'cards': [for (final c in cards) c.toJson()],
    if (questions.isNotEmpty)
      'questions': [for (final q in questions) q.toJson()],
    if (partial) 'partial': true,
  };

  /// Null for a kind this version of the app does not know.
  static NotebookOutput? tryParse(Map<String, Object?> json) {
    final kind = NotebookOutputKind.values.asNameMap()[json['kind']];
    if (kind == null) return null;
    return NotebookOutput(
      id: json['id'] as String,
      kind: kind,
      title: json['title'] as String? ?? '',
      createdAt: DateTime.parse(json['createdAt'] as String),
      sourceCount: (json['sources'] as num?)?.toInt() ?? 0,
      text: json['text'] as String? ?? '',
      citations: _citations(json['citations']),
      cards: [
        if (json['cards'] case final List<Object?> raw)
          for (final c in raw)
            if (c is Map)
              NotebookFlashcard(
                front: c['q'] as String? ?? '',
                back: c['a'] as String? ?? '',
              ),
      ],
      questions: [
        if (json['questions'] case final List<Object?> raw)
          for (final q in raw)
            if (q is Map)
              NotebookQuestion(
                question: q['q'] as String? ?? '',
                options: (q['options'] as List).cast<String>(),
                answer: (q['answer'] as num).toInt(),
                why: q['why'] as String? ?? '',
              ),
      ],
      partial: json['partial'] == true,
    );
  }
}

/// The cover pictures a notebook can wear, by the key stored in
/// [Notebook.icon]. The overview lets the model pick one that fits.
const kNotebookIcons = <String, IconData>{
  'book': Icons.auto_stories_outlined,
  'science': Icons.science_outlined,
  'biology': Icons.biotech_outlined,
  'nature': Icons.park_outlined,
  'geography': Icons.public_rounded,
  'history': Icons.account_balance_outlined,
  'language': Icons.translate_rounded,
  'math': Icons.calculate_outlined,
  'code': Icons.code_rounded,
  'health': Icons.favorite_outline_rounded,
  'money': Icons.savings_outlined,
  'work': Icons.work_outline_rounded,
  'law': Icons.gavel_rounded,
  'art': Icons.palette_outlined,
  'music': Icons.music_note_rounded,
  'travel': Icons.flight_takeoff_rounded,
  'food': Icons.restaurant_rounded,
  'sports': Icons.sports_soccer_rounded,
  'games': Icons.sports_esports_outlined,
  'idea': Icons.lightbulb_outline_rounded,
};

/// A research notebook: sources, a chat that answers from them, and what the
/// studio made out of them. Immutable; changes go through
/// `NotebooksRepository.edit`.
@immutable
class Notebook {
  const Notebook({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.title = '',
    this.icon = 'book',
    this.color = 'purple',
    this.summary = '',
    this.suggestions = const [],
    this.sources = const [],
    this.messages = const [],
    this.outputs = const [],
  });

  final String id;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String title;

  /// A key of [kNotebookIcons].
  final String icon;

  /// A key of `kNoteColors`.
  final String color;

  /// What the sources are about, from the overview.
  final String summary;

  /// Questions the overview suggests asking.
  final List<String> suggestions;
  final List<NotebookSource> sources;
  final List<NotebookMessage> messages;

  /// Newest first.
  final List<NotebookOutput> outputs;

  List<NotebookSource> get selectedSources => [
    for (final s in sources)
      if (s.selected) s,
  ];

  bool get isBlank =>
      title.trim().isEmpty &&
      sources.isEmpty &&
      messages.isEmpty &&
      outputs.isEmpty;

  IconData get iconData => kNotebookIcons[icon] ?? kNotebookIcons['book']!;

  Notebook copyWith({
    DateTime? updatedAt,
    String? title,
    String? icon,
    String? color,
    String? summary,
    List<String>? suggestions,
    List<NotebookSource>? sources,
    List<NotebookMessage>? messages,
    List<NotebookOutput>? outputs,
  }) => Notebook(
    id: id,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    title: title ?? this.title,
    icon: icon ?? this.icon,
    color: color ?? this.color,
    summary: summary ?? this.summary,
    suggestions: suggestions ?? this.suggestions,
    sources: sources ?? this.sources,
    messages: messages ?? this.messages,
    outputs: outputs ?? this.outputs,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'title': title,
    'icon': icon,
    'color': color,
    if (summary.isNotEmpty) 'summary': summary,
    if (suggestions.isNotEmpty) 'suggestions': suggestions,
    'sources': [for (final s in sources) s.toJson()],
    'messages': [for (final m in messages) m.toJson()],
    'outputs': [for (final o in outputs) o.toJson()],
  };

  factory Notebook.fromJson(Map<String, Object?> json) => Notebook(
    id: json['id'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    title: json['title'] as String? ?? '',
    icon: json['icon'] as String? ?? 'book',
    color: json['color'] as String? ?? 'purple',
    summary: json['summary'] as String? ?? '',
    suggestions: [
      if (json['suggestions'] case final List<Object?> raw)
        for (final q in raw)
          if (q is String) q,
    ],
    sources: [
      if (json['sources'] case final List<Object?> raw)
        for (final s in raw)
          if (s is Map) NotebookSource.fromJson(s.cast()),
    ],
    messages: [
      if (json['messages'] case final List<Object?> raw)
        for (final m in raw)
          if (m is Map) NotebookMessage.fromJson(m.cast()),
    ],
    outputs: [
      if (json['outputs'] case final List<Object?> raw)
        for (final o in raw)
          if (o is Map) ?NotebookOutput.tryParse(o.cast()),
    ],
  );
}
