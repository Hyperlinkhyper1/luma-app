import 'dart:convert';
import 'dart:math' as math;

import '../../../notes/notebook/notebooks_repository.dart';
import '../../../notes/notes_repository.dart';
import '../../../plugins/installed/bulletin_board/bulletin_board_repository.dart';
import '../../../plugins/installed/calendar/calendar_repository.dart';
import '../../../plugins/installed/data_management/data_management_repository.dart';
import '../../../plugins/installed/errands/errands_repository.dart';
import '../../../plugins/installed/groceries/groceries_repository.dart';
import '../../../plugins/installed/mind_map/mind_map_repository.dart';
import '../../../plugins/installed/mood_journal/mood_journal_repository.dart';
import '../../../plugins/installed/plant_care/data/plant_care_repository.dart';
import '../../../plugins/installed/recipe_book/recipe_book_controller.dart';
import '../../../plugins/installed/school/school_repository.dart';
import '../../../plugins/installed/storymaker/model/story_data.dart';
import '../../../plugins/installed/storymaker/storymaker_repository.dart';
import '../../../plugins/installed/text_library/text_library_repository.dart';

/// Something the user keeps in luma, as text the Assistant can read.
class LumaItem {
  const LumaItem({
    required this.id,
    required this.title,
    required this.text,
    this.date,
  });

  /// Unique within its source.
  final String id;
  final String title;
  final String text;
  final DateTime? date;
}

/// The parts of luma the Assistant can look through. Passwords, secure
/// chats, the card wallet and the emergency card are left out on purpose,
/// and there is no switch to add them.
enum LumaSource {
  notes,
  notebooks,
  tasks,
  school,
  board,
  mindMaps,
  texts,
  recipes,
  dinners,
  groceries,
  datasets,
  plants,
  stories,
  mood,
}

/// Reads what the user keeps across luma, for the Assistant's `search_luma`,
/// `list_luma` and `read_luma` tools.
class LumaLibrary {
  const LumaLibrary(this._readers);

  /// A library over the app's own repositories. A part whose repository is
  /// missing (a trimmed-down test app) is simply not there.
  factory LumaLibrary.of({
    required NotesRepository notes,
    NotebooksRepository? notebooks,
    ErrandsRepository? errands,
    SchoolRepository? school,
    BulletinBoardRepository? board,
    MindMapRepository? mindMaps,
    TextLibraryRepository? texts,
    RecipeBookController? recipes,
    CalendarRepository? calendar,
    GroceriesRepository? groceries,
    DataManagementRepository? datasets,
    PlantCareRepository? plants,
    StorymakerRepository? stories,
    MoodJournalRepository? mood,
  }) => LumaLibrary({
    LumaSource.notes: () async => [
      for (final note in notes.notes)
        LumaItem(
          id: note.id,
          title: note.title,
          text: note.content,
          date: note.updatedAt,
        ),
    ],
    if (notebooks != null)
      LumaSource.notebooks: () async => [
        for (final book in notebooks.notebooks) ...[
          LumaItem(
            id: book.id,
            title: book.title,
            text: [
              if (book.summary.isNotEmpty) book.summary,
              if (book.sources.isNotEmpty)
                'Sources: ${book.sources.map((s) => s.title).join(', ')}',
            ].join('\n'),
            date: book.updatedAt,
          ),
          for (final source in book.sources)
            LumaItem(
              id: '${book.id}/${source.id}',
              title: '${book.title}: ${source.title}',
              text: source.text,
              date: source.addedAt,
            ),
        ],
      ],
    if (errands != null)
      LumaSource.tasks: () async => [
        for (final task in await errands.watchErrands().first)
          LumaItem(
            id: '${task.id}',
            title: task.name,
            text: [
              'Due ${_day(task.nextDue)}, ${task.repeatLabel}',
              if (task.lastDone case final done?) 'Last done ${_day(done)}',
              ?task.notes,
            ].join('\n'),
            date: task.nextDue,
          ),
      ],
    if (school != null) LumaSource.school: () => _school(school),
    if (board != null)
      LumaSource.board: () async => [
        for (final item in await board.watchAll().first)
          // Pictures are kept as their data, which is no use as text.
          if (item.type != 'image')
            LumaItem(
              id: '${item.id}',
              title: item.title ?? '',
              text: _checklist(item.content),
              date: item.createdAt,
            ),
      ],
    if (mindMaps != null)
      LumaSource.mindMaps: () async => [
        for (final map in await mindMaps.watchMaps().first)
          LumaItem(
            id: '${map.id}',
            title: map.title,
            text: _outline([
              for (final node in await mindMaps.watchNodes(map.id).first)
                (
                  id: node.id,
                  parent: node.parentId,
                  text: [node.label, ?node.note, ?node.link].join(' – '),
                ),
            ]),
            date: map.updatedAt,
          ),
      ],
    if (texts != null)
      LumaSource.texts: () async {
        final library = await texts.loadLibrary();
        return [
          for (final subject in library.subjects)
            for (final text in library.textsOf(subject.id))
              LumaItem(
                id: '${text.id}',
                title: '${subject.name}: ${text.title}',
                text: text.body.plainText,
                date: text.createdAt,
              ),
        ];
      },
    if (recipes != null)
      LumaSource.recipes: () async => [
        for (final recipe in recipes.privateRecipes)
          LumaItem(
            id: recipe.id,
            title: recipe.title,
            text: [
              ?recipe.description,
              '${recipe.category}, ${recipe.servings} servings, '
                  '${recipe.prepMinutes + recipe.cookMinutes} minutes',
              for (final i in recipe.ingredients)
                '- ${[i.amount, i.unit, i.name].where((s) => s.isNotEmpty).join(' ')}',
              for (final (n, step) in recipe.steps.indexed) '${n + 1}. $step',
            ].join('\n'),
            date: recipe.createdAt,
          ),
      ],
    if (calendar != null)
      LumaSource.dinners: () async => [
        for (final dinner in await calendar.watchDinners().first)
          LumaItem(
            id: '${dinner.id}',
            title: dinner.title,
            text: [
              'Planned for ${_day(dinner.date)}',
              ...dinner.ingredients.map((i) => '- $i'),
              ?dinner.instructions,
            ].join('\n'),
            date: dinner.date,
          ),
      ],
    if (groceries != null)
      LumaSource.groceries: () async => [
        for (final list in await groceries.watchLists().first)
          LumaItem(
            id: '${list.id}',
            title: list.name,
            text: [
              for (final item in await groceries.watchItems(list.id).first)
                '- ${item.quantity}× ${item.name} (${item.marketName})',
            ].join('\n'),
            date: list.updatedAt,
          ),
      ],
    if (datasets != null)
      LumaSource.datasets: () async => [
        for (final set in await datasets.watchDatasets().first)
          LumaItem(
            id: '${set.id}',
            title: set.name,
            text: [
              set.columns.map((c) => c.name).join(' | '),
              for (final row in await datasets.watchRows(set.id).first)
                [
                  for (var i = 0; i < set.columns.length; i++) row.valueAt(i),
                  if (row.tags.isNotEmpty) '[${row.tags.join(', ')}]',
                ].join(' | '),
            ].join('\n'),
            date: set.updatedAt,
          ),
      ],
    if (plants != null)
      LumaSource.plants: () async => [
        for (final item in await plants.watchPlants().first)
          LumaItem(
            id: '${item.plant.id}',
            title: item.plant.nickname,
            text: [
              'Stands: ${item.plant.location.name}',
              if (item.lastWateredOn case final watered?)
                'Last watered ${_day(watered)}',
            ].join('\n'),
            date: item.lastWateredOn,
          ),
      ],
    if (stories != null) LumaSource.stories: () => _stories(stories),
    if (mood != null)
      LumaSource.mood: () async => [
        for (final entry in await mood.watchAll().first)
          LumaItem(
            id: '${entry.id}',
            title: '${entry.date}: mood ${entry.mood} of 5',
            text: [
              ?entry.note,
              if (entry.tags.isNotEmpty) entry.tags.join(', '),
            ].join('\n'),
            date: DateTime.tryParse(entry.date),
          ),
      ],
  });

  final Map<LumaSource, Future<List<LumaItem>> Function()> _readers;

  Iterable<LumaSource> get sources => _readers.keys;

  Future<List<LumaItem>> read(LumaSource source) async =>
      await _readers[source]?.call() ?? const [];

  /// A board checklist is kept as JSON; anything else is already text.
  static String _checklist(String content) {
    if (!content.startsWith('[')) return content;
    try {
      return [
        for (final item in (jsonDecode(content) as List).cast<Map>())
          '${item['done'] == true ? '☑' : '☐'} ${item['text']}',
      ].join('\n');
    } catch (_) {
      return content;
    }
  }

  static Future<List<LumaItem>> _stories(StorymakerRepository stories) async {
    final items = <LumaItem>[];
    for (final summary in await stories.stories()) {
      final data = await stories.load(summary.story.id);
      if (data == null) continue;
      items.add(
        LumaItem(
          id: '${data.story.id}',
          title: data.story.title,
          text: [
            if (data.story.summary.isNotEmpty) data.story.summary,
            for (final e in data.entries) '- ${e.name} (${e.type.name})',
          ].join('\n'),
          date: data.story.updatedAt,
        ),
      );
      for (final e in data.entries) {
        items.add(
          LumaItem(
            id: '${data.story.id}/${e.id}',
            title: '${data.story.title}: ${e.name}',
            text: [
              e.type.name,
              if (e.tagline.isNotEmpty) e.tagline,
              if (e.aliasList.isNotEmpty) 'Also: ${e.aliasList.join(', ')}',
              if (e.year != null) 'Year ${e.year}',
              if (data.entry(e.placeId) case final place?) 'In ${place.name}',
              for (final f in e.fieldList)
                if (f.value.isNotEmpty)
                  '${f.name.replaceFirst('@', '')}: ${f.value}',
              for (final s in e.statList)
                '${s.name.replaceFirst('@', '')}: ${s.value} of 100',
              for (final c in data.connectionsOf(e.id))
                '${c.relation}: ${c.other.name}',
              if (e.body.isNotEmpty) e.body,
            ].join('\n'),
            date: e.updatedAt,
          ),
        );
      }
    }
    return items;
  }

  static Future<List<LumaItem>> _school(SchoolRepository school) async {
    final subjects = {
      for (final s in await school.watchSubjects(includeArchived: true).first)
        s.id: s.name,
    };
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    String clock(int minutes) =>
        '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
        '${(minutes % 60).toString().padLeft(2, '0')}';
    return [
      for (final work in await school.watchAssignments().first)
        LumaItem(
          id: 'assignment-${work.id}',
          title: [?subjects[work.subjectId], work.title].join(': '),
          text: [
            work.completed ? 'Done' : 'Due ${_day(work.dueDate)}',
            if (work.gradeEarned case final grade?)
              'Grade: $grade${work.gradeTotal == null ? '' : ' of ${work.gradeTotal}'}',
            ?work.notes,
          ].join('\n'),
          date: work.dueDate,
        ),
      if (await school.watchTimetable().first case final lessons
          when lessons.isNotEmpty)
        LumaItem(
          id: 'timetable',
          title: 'Timetable',
          text: [
            for (final lesson in lessons)
              '${days[(lesson.dayOfWeek - 1).clamp(0, 6)]} '
                  '${clock(lesson.startMinutes)}–${clock(lesson.endMinutes)} '
                  '${[?subjects[lesson.subjectId], ?lesson.location].join(', ')}',
          ].join('\n'),
        ),
      for (final deck in await school.watchDecks().first)
        LumaItem(
          id: 'deck-${deck.id}',
          title: 'Flashcards: ${deck.name}',
          text: [
            for (final card in await school.watchCards(deck.id).first)
              '${card.front} = ${card.back}',
          ].join('\n'),
          date: deck.createdAt,
        ),
    ];
  }

  /// A mind map as an indented list.
  static String _outline(List<({int id, int? parent, String text})> nodes) {
    final ids = {for (final node in nodes) node.id};
    final lines = <String>[];
    final seen = <int>{};
    void add(int? parent, int depth) {
      for (final node in nodes) {
        final above = ids.contains(node.parent) ? node.parent : null;
        if (above != parent || !seen.add(node.id)) continue;
        lines.add('${'  ' * depth}- ${node.text}');
        add(node.id, depth + 1);
      }
    }

    add(null, 0);
    return lines.join('\n');
  }

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

/// How well [item] matches the words of a search, 0 for not at all. A word
/// in the title counts for more than one in the text.
int lumaMatch(LumaItem item, List<String> words) {
  final title = item.title.toLowerCase();
  final text = item.text.toLowerCase();
  var score = 0;
  for (final word in words) {
    if (title.contains(word)) score += 3;
    if (text.contains(word)) score += 1;
  }
  return score;
}

/// The part of [text] around the first of [words], for a list of results.
String lumaExcerpt(String text, List<String> words, {int length = 240}) {
  final plain = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (plain.length <= length) return plain;
  final lower = plain.toLowerCase();
  final at = words
      .map(lower.indexOf)
      .where((index) => index >= 0)
      .fold<int?>(null, (first, i) => first == null ? i : math.min(first, i));
  final start = math.max(
    0,
    math.min((at ?? 0) - length ~/ 4, plain.length - length),
  );
  return '${start > 0 ? '…' : ''}'
      '${plain.substring(start, start + length)}'
      '${start + length < plain.length ? '…' : ''}';
}
