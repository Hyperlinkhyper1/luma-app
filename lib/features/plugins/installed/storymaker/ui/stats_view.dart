import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_data.dart';
import '../model/story_kind.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';

/// Compares the stats of everything of one kind.
class StatsView extends StatefulWidget {
  const StatsView({super.key});

  @override
  State<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> {
  StoryKind? _kind;
  String? _sort;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final desk = StoryDesk.of(context);
    final stats = {
      for (final e in desk.data.entries)
        e: {for (final s in e.statList) s.name: s.value},
    }..removeWhere((_, values) => values.isEmpty);
    final kinds = [
      for (final kind in StoryKind.values)
        if (stats.keys.any((e) => e.type == kind)) kind,
    ];
    if (kinds.isEmpty) {
      return LumaEmptyState(
        icon: Icons.bar_chart_rounded,
        title: t.storyNoStats,
        subtitle: t.storyNoStatsHint,
      );
    }
    final kind = kinds.contains(_kind) ? _kind! : kinds.first;
    final rows = [
      for (final e in stats.keys)
        if (e.type == kind) e,
    ];
    final columns = <String>{for (final e in rows) ...stats[e]!.keys}.toList();
    final sort = columns.contains(_sort) ? _sort : null;
    rows.sort(
      (a, b) => sort == null
          ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
          : (stats[b]![sort] ?? -1).compareTo(stats[a]![sort] ?? -1),
    );

    Widget heading(String label, bool selected, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Row(
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? luma.accent : luma.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.arrow_downward_rounded, size: 14, color: luma.accent),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: LumaSegmentedTabs(
            scrollable: true,
            tabs: [for (final k in kinds) storyKindPlural(t, k)],
            selectedIndex: kinds.indexOf(kind),
            onSelect: (i) => setState(() => _kind = kinds[i]),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Table(
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                columnWidths: const {0: FixedColumnWidth(200)},
                defaultColumnWidth: const FixedColumnWidth(128),
                border: TableBorder(
                  horizontalInside: BorderSide(color: luma.border),
                ),
                children: [
                  TableRow(
                    children: [
                      heading(
                        t.commonName,
                        sort == null,
                        () => setState(() => _sort = null),
                      ),
                      for (final c in columns)
                        heading(
                          storyTermLabel(t, c),
                          sort == c,
                          () => setState(() => _sort = c),
                        ),
                    ],
                  ),
                  for (final StoryEntry e in rows)
                    TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: EntryChip(entry: e),
                          ),
                        ),
                        for (final c in columns)
                          _Cell(value: stats[e]![c], color: kind.color),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.value, required this.color});

  final int? value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final value = this.value;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: value == null
          ? Text('–', style: TextStyle(color: luma.textMuted))
          : Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '$value',
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 13,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: value / StoryStat.max,
                      minHeight: 6,
                      color: color,
                      backgroundColor: luma.border,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
