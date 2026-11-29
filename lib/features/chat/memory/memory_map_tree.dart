import 'assistant_memory_repository.dart';

/// What a node on the memory map stands for.
enum MemoryMapKind { root, section, entry, group, fact }

/// One node of the memory map, before it is measured or placed.
///
/// [key] is stable across rebuilds (it is built from the entry id and the
/// line's position), so which branches are folded survives a memory being
/// edited while the map is open.
class MemoryMapItem {
  const MemoryMapItem({
    required this.key,
    required this.parentKey,
    required this.kind,
    required this.label,
    this.section,
    this.entry,
  });

  final String key;
  final String? parentKey;
  final MemoryMapKind kind;
  final String label;

  /// The memory group this node sits under; null only for the root.
  final MemorySection? section;

  /// The memory page this node belongs to; null for the root and sections.
  final AssistantMemoryEntry? entry;
}

/// A line of a memory body, with the bullet points listed under it.
class MemoryFactLine {
  const MemoryFactLine(this.text, [this.items = const []]);

  final String text;
  final List<String> items;
}

final _bullet = RegExp(r'^(?:[-*•]|\d+[.)])\s+');

/// Splits a memory body into facts. A plain line followed by bullet lines
/// ("Ayden's PC has" / "- 16 GB RAM") becomes one fact with those bullets
/// as its items; a blank line ends the group, and a bullet with no line
/// above it is a fact of its own.
List<MemoryFactLine> parseMemoryBody(String body) {
  final facts = <({String text, List<String> items})>[];
  ({String text, List<String> items})? current;
  for (final raw in body.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) {
      current = null;
      continue;
    }
    final match = _bullet.firstMatch(line);
    if (match != null) {
      final item = line.substring(match.end).trim();
      if (item.isEmpty) continue;
      if (current != null) {
        current.items.add(item);
      } else {
        facts.add((text: item, items: []));
      }
      continue;
    }
    final text = line.replaceFirst(RegExp(r':$'), '').trim();
    if (text.isEmpty) continue;
    current = (text: text, items: <String>[]);
    facts.add(current);
  }
  return [for (final f in facts) MemoryFactLine(f.text, List.unmodifiable(f.items))];
}

/// The memory map's tree: [rootLabel] in the middle, a branch per memory
/// group that has anything in it, a node per memory page, then its facts.
List<MemoryMapItem> buildMemoryMapTree({
  required List<AssistantMemoryEntry> entries,
  required String rootLabel,
  required String Function(MemorySection section) sectionLabel,
}) {
  final items = <MemoryMapItem>[
    MemoryMapItem(
      key: 'root',
      parentKey: null,
      kind: MemoryMapKind.root,
      label: rootLabel,
    ),
  ];
  for (final section in MemorySection.values) {
    final inSection = entries.where((e) => e.section == section).toList();
    if (inSection.isEmpty) continue;
    final sectionKey = 'section:${section.name}';
    items.add(
      MemoryMapItem(
        key: sectionKey,
        parentKey: 'root',
        kind: MemoryMapKind.section,
        label: sectionLabel(section),
        section: section,
      ),
    );
    for (final entry in inSection) {
      final entryKey = 'entry:${entry.id}';
      items.add(
        MemoryMapItem(
          key: entryKey,
          parentKey: sectionKey,
          kind: MemoryMapKind.entry,
          label: entry.title.trim().isEmpty ? '…' : entry.title.trim(),
          section: section,
          entry: entry,
        ),
      );
      final facts = parseMemoryBody(entry.body);
      for (var i = 0; i < facts.length; i++) {
        final fact = facts[i];
        final factKey = 'fact:${entry.id}:$i';
        items.add(
          MemoryMapItem(
            key: factKey,
            parentKey: entryKey,
            kind: fact.items.isEmpty ? MemoryMapKind.fact : MemoryMapKind.group,
            label: fact.text,
            section: section,
            entry: entry,
          ),
        );
        for (var j = 0; j < fact.items.length; j++) {
          items.add(
            MemoryMapItem(
              key: 'item:${entry.id}:$i:$j',
              parentKey: factKey,
              kind: MemoryMapKind.fact,
              label: fact.items[j],
              section: section,
              entry: entry,
            ),
          );
        }
      }
    }
  }
  return items;
}
