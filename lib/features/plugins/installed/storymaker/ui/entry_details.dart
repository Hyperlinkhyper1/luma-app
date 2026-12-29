import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_data.dart';
import '../model/story_kind.dart';
import 'saved_text.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';

/// Everything about an entry that isn't its writing.
class EntryDetails extends StatefulWidget {
  const EntryDetails({super.key, required this.entry});

  final StoryEntry entry;

  @override
  State<EntryDetails> createState() => _EntryDetailsState();
}

class _EntryDetailsState extends State<EntryDetails> {
  late final _repository = StoryDesk.read(context).repository;

  /// Kept here as well, so saving one row right after another never writes
  /// the older version of the first one back.
  late List<StoryField> _fields = widget.entry.fieldList;
  late List<StoryStat> _stats = widget.entry.statList;

  /// Goes up when rows are added or removed, to give the fields new state.
  int _rows = 0;

  @override
  void initState() {
    super.initState();
    _repository;
  }

  @override
  void didUpdateWidget(EntryDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    final now = widget.entry;
    if (oldWidget.entry.id != now.id) _rows++;
    if (oldWidget.entry.fields != now.fields) {
      final fields = now.fieldList;
      if (!listEquals(
        [for (final f in fields) f.name],
        [for (final f in _fields) f.name],
      )) {
        _rows++;
      }
      _fields = fields;
    }
    if (oldWidget.entry.stats != now.stats) _stats = now.statList;
  }

  void _save(StoryEntriesCompanion changes) =>
      unawaited(_repository.updateEntry(widget.entry, changes));

  void _saveFields(List<StoryField> fields) {
    _fields = fields;
    _save(StoryEntriesCompanion(fields: Value(StoryField.encode(fields))));
  }

  void _saveStats(List<StoryStat> stats) {
    setState(() => _stats = stats);
    _save(StoryEntriesCompanion(stats: Value(StoryStat.encode(stats))));
  }

  Future<void> _addField() async {
    final t = L.of(context);
    final name = await askStoryName(
      context,
      title: t.storyAddDetail,
      action: t.commonAdd,
    );
    if (name == null || !mounted) return;
    setState(() {
      _rows++;
      _saveFields([..._fields, StoryField(_typed(name), '')]);
    });
  }

  Future<void> _addStat() async {
    final t = L.of(context);
    final name = await askStoryName(
      context,
      title: t.storyAddStat,
      action: t.commonAdd,
    );
    if (name == null || !mounted) return;
    _saveStats([..._stats, StoryStat(_typed(name), 50)]);
  }

  /// A leading @ marks luma's own names, so a typed one loses it.
  static String _typed(String name) => name.replaceFirst(RegExp(r'^@+'), '');

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final entry = widget.entry;
    final kind = entry.type;
    const gap = SizedBox(height: 10);
    const break_ = SizedBox(height: 20);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        if (kind == StoryKind.event) ...[_DateFields(entry: entry), break_],
        if (kind == StoryKind.scene) ...[_SceneFields(entry: entry), break_],
        if (kind != StoryKind.note) ...[
          PanelTitle(t.storyLocation),
          _place(context),
          break_,
        ],
        PanelTitle(
          t.commonDetails,
          action: QuietIcon(
            icon: Icons.add_rounded,
            tooltip: t.storyAddDetail,
            onTap: _addField,
          ),
        ),
        for (final (i, field) in _fields.indexed)
          Padding(
            key: ValueKey((entry.id, _rows, i)),
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: SavedTextField(
                    label: storyTermLabel(t, field.name),
                    text: field.value,
                    onSave: (text) => _saveFields([
                      for (final (n, f) in _fields.indexed)
                        n == i ? StoryField(f.name, text) : f,
                    ]),
                  ),
                ),
                QuietIcon(
                  icon: Icons.close_rounded,
                  tooltip: t.commonRemove,
                  size: 15,
                  onTap: () => setState(() {
                    _rows++;
                    _saveFields([..._fields]..removeAt(i));
                  }),
                ),
              ],
            ),
          ),
        break_,
        PanelTitle(
          t.storyStats,
          action: QuietIcon(
            icon: Icons.add_rounded,
            tooltip: t.storyAddStat,
            onTap: _addStat,
          ),
        ),
        if (_stats.isEmpty && kind.stats.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _saveStats([
                for (final term in kind.stats) StoryStat(term.key, 50),
              ]),
              icon: const Icon(Icons.bar_chart_rounded, size: 18),
              label: Text(t.storyAddUsualStats),
            ),
          ),
        for (final (i, stat) in _stats.indexed)
          _StatSlider(
            key: ValueKey((entry.id, stat.name, i)),
            stat: stat,
            color: kind.color,
            onChanged: (value) => _saveStats([
              for (final (n, s) in _stats.indexed)
                n == i ? StoryStat(s.name, value) : s,
            ]),
            onRemove: () => _saveStats([..._stats]..removeAt(i)),
          ),
        break_,
        PanelTitle(
          t.storyConnections,
          action: QuietIcon(
            icon: Icons.add_rounded,
            tooltip: t.storyConnect,
            onTap: () => connectEntries(context, from: entry.id),
          ),
        ),
        for (final c in StoryDesk.of(context).data.connectionsOf(entry.id))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    storyRelationLabel(t, c.relation),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: EntryChip(
                    entry: c.other,
                    onRemove: () => _repository.disconnect(c.link),
                  ),
                ),
              ],
            ),
          ),
        break_,
        PanelTitle(t.storyAlsoKnownAs),
        gap,
        _Words(
          key: ValueKey(('aliases', entry.id)),
          words: entry.aliasList,
          hint: t.storyAddAlias,
          onChanged: (words) =>
              _save(StoryEntriesCompanion(aliases: Value(words.join('\n')))),
        ),
        break_,
        PanelTitle(t.storyTags),
        gap,
        _Words(
          key: ValueKey(('tags', entry.id)),
          words: entry.tagList,
          hint: t.storyAddTag,
          onChanged: (words) =>
              _save(StoryEntriesCompanion(tags: Value(words.join('\n')))),
        ),
      ],
    );
  }

  Widget _place(BuildContext context) {
    final t = L.of(context);
    final data = StoryDesk.of(context).data;
    final place = data.entry(widget.entry.placeId);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: place != null
          ? EntryChip(
              entry: place,
              onRemove: () =>
                  _save(const StoryEntriesCompanion(placeId: Value(null))),
            )
          : TextButton.icon(
              onPressed: () async {
                final id = await pickEntry(
                  context,
                  kinds: StoryKind.values.where((k) => k.isPlace),
                  where: (e) => !data.wouldLoop(widget.entry.id, e.id),
                );
                if (id != null) {
                  _save(StoryEntriesCompanion(placeId: Value(id)));
                }
              },
              icon: const Icon(Icons.add_location_alt_rounded, size: 18),
              label: Text(t.storySetLocation),
            ),
    );
  }
}

class _StatSlider extends StatefulWidget {
  const _StatSlider({
    super.key,
    required this.stat,
    required this.color,
    required this.onChanged,
    required this.onRemove,
  });

  final StoryStat stat;
  final Color color;
  final ValueChanged<int> onChanged;
  final VoidCallback onRemove;

  @override
  State<_StatSlider> createState() => _StatSliderState();
}

class _StatSliderState extends State<_StatSlider> {
  double? _dragged;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final value = _dragged ?? widget.stat.value.toDouble();
    return Column(
      children: [
        StatBarLabel(
          label: storyTermLabel(t, widget.stat.name),
          value: value.round(),
          onRemove: widget.onRemove,
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            overlayShape: SliderComponentShape.noOverlay,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            activeTrackColor: widget.color,
            thumbColor: widget.color,
            inactiveTrackColor: context.luma.border,
          ),
          child: Slider(
            value: value,
            max: StoryStat.max.toDouble(),
            divisions: StoryStat.max,
            semanticFormatterCallback: (v) =>
                '${storyTermLabel(t, widget.stat.name)} ${v.round()}',
            onChanged: (v) => setState(() => _dragged = v),
            onChangeEnd: (v) {
              widget.onChanged(v.round());
              setState(() => _dragged = null);
            },
          ),
        ),
      ],
    );
  }
}

class StatBarLabel extends StatelessWidget {
  const StatBarLabel({
    super.key,
    required this.label,
    required this.value,
    required this.onRemove,
  });

  final String label;
  final int value;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
          ),
        ),
        Text(
          '$value',
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        QuietIcon(
          icon: Icons.close_rounded,
          tooltip: L.of(context).commonRemove,
          size: 14,
          onTap: onRemove,
        ),
      ],
    );
  }
}

/// A short list of words with a field to add one.
class _Words extends StatefulWidget {
  const _Words({
    super.key,
    required this.words,
    required this.hint,
    required this.onChanged,
  });

  final List<String> words;
  final String hint;
  final ValueChanged<List<String>> onChanged;

  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  final _new = TextEditingController();

  @override
  void dispose() {
    _new.dispose();
    super.dispose();
  }

  void _add() {
    final word = _new.text.trim();
    _new.clear();
    if (word.isEmpty || widget.words.contains(word)) return;
    widget.onChanged([...widget.words, word]);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.words.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final word in widget.words)
                InputChip(
                  label: Text(word, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  deleteButtonTooltipMessage: L.of(context).commonRemove,
                  onDeleted: () => widget.onChanged([
                    for (final w in widget.words)
                      if (w != word) w,
                  ]),
                ),
            ],
          ),
        ),
      TextField(
        controller: _new,
        style: const TextStyle(fontSize: 13),
        onSubmitted: (_) => _add(),
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.hint,
          suffixIcon: QuietIcon(
            icon: Icons.add_rounded,
            tooltip: widget.hint,
            onTap: _add,
          ),
        ),
      ),
    ],
  );
}

class _SceneFields extends StatelessWidget {
  const _SceneFields({required this.entry});
  final StoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final desk = StoryDesk.of(context);
    final plots = desk.data.groupsOf(StoryGroupKind.plot);
    final plot = plots.any((g) => g.id == entry.groupId)
        ? entry.groupId
        : plots.firstOrNull?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<int>(
          key: ValueKey((entry.id, plot)),
          initialValue: plot,
          isExpanded: true,
          decoration: InputDecoration(
            isDense: true,
            labelText: t.storyPlotline,
          ),
          items: [
            for (final g in plots)
              DropdownMenuItem(value: g.id, child: Text(g.name)),
          ],
          onChanged: (id) => desk.repository.updateEntry(
            entry,
            StoryEntriesCompanion(groupId: Value(id)),
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<int>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: [
            for (var i = 0; i < 3; i++)
              ButtonSegment(value: i, label: Text(storyProgressLabel(t, i))),
          ],
          selected: {entry.progress.clamp(0, 2)},
          onSelectionChanged: (s) => desk.repository.updateEntry(
            entry,
            StoryEntriesCompanion(progress: Value(s.single)),
          ),
        ),
      ],
    );
  }
}

class _DateFields extends StatelessWidget {
  const _DateFields({required this.entry});
  final StoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final desk = StoryDesk.of(context);
    final timelines = desk.data.groupsOf(StoryGroupKind.timeline);
    final timeline = timelines.any((g) => g.id == entry.groupId)
        ? entry.groupId
        : timelines.firstOrNull?.id;
    final calendar = desk.data.calendarOf(entry);

    void save(StoryEntriesCompanion changes) =>
        unawaited(desk.repository.updateEntry(entry, changes));

    // There is no year 0, so it counts as nothing filled in.
    int? year(String text) {
      final value = int.tryParse(text.trim().replaceAll('−', '-'));
      return value == 0 ? null : value?.clamp(-9999999, 9999999);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelTitle(storyDate(t, calendar, entry) ?? t.storyWhen),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: SavedTextField(
                key: ValueKey(('year', entry.id)),
                label: t.storyYear,
                text: '${entry.year ?? ''}',
                onSave: (v) =>
                    save(StoryEntriesCompanion(year: Value(year(v)))),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SavedTextField(
                key: ValueKey(('end', entry.id)),
                label: t.storyEndYear,
                text: '${entry.endYear ?? ''}',
                onSave: (v) =>
                    save(StoryEntriesCompanion(endYear: Value(year(v)))),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: DropdownButtonFormField<int?>(
                key: ValueKey((entry.id, entry.month, calendar.monthCount)),
                initialValue:
                    entry.month != null && entry.month! <= calendar.monthCount
                    ? entry.month
                    : null,
                isExpanded: true,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: t.storyMonth,
                ),
                items: [
                  const DropdownMenuItem(child: Text('–')),
                  for (var m = 1; m <= calendar.monthCount; m++)
                    DropdownMenuItem(
                      value: m,
                      child: Text(
                        storyMonthName(t, calendar, m),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (m) => save(StoryEntriesCompanion(month: Value(m))),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: SavedTextField(
                key: ValueKey(('day', entry.id)),
                label: t.storyDay,
                text: '${entry.day ?? ''}',
                onSave: (v) {
                  final day = int.tryParse(v.trim());
                  save(
                    StoryEntriesCompanion(
                      day: Value(day == null || day < 1 ? null : day),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          t.storyNegativeYears,
          style: TextStyle(color: context.luma.textMuted, fontSize: 11.5),
        ),
        if (timelines.length > 1) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<int>(
            key: ValueKey((entry.id, timeline)),
            initialValue: timeline,
            isExpanded: true,
            decoration: InputDecoration(
              isDense: true,
              labelText: t.storyTimeline,
            ),
            items: [
              for (final g in timelines)
                DropdownMenuItem(value: g.id, child: Text(g.name)),
            ],
            onChanged: (id) => save(StoryEntriesCompanion(groupId: Value(id))),
          ),
        ],
      ],
    );
  }
}
