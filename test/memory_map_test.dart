import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/memory/assistant_memory_repository.dart';
import 'package:luma/features/chat/memory/memory_graph.dart';
import 'package:luma/features/chat/memory/memory_map_tree.dart';

AssistantMemoryEntry _entry(
  String id,
  MemorySection section,
  String title,
  String body,
) => AssistantMemoryEntry(
  id: id,
  section: section,
  title: title,
  description: '',
  body: body,
  updatedAt: DateTime(2026, 11, 28),
);

void main() {
  graphTests();

  test('a lead-in line gathers the bullets under it', () {
    final facts = parseMemoryBody(
      "Ayden's PC has:\n- AMD Radeon RX 9060 XT\n- 16 GB RAM\n\n"
      'Prefers dark mode\n- stray bullet',
    );
    expect(facts, hasLength(2));
    expect(facts[0].text, "Ayden's PC has");
    expect(facts[0].items, ['AMD Radeon RX 9060 XT', '16 GB RAM']);
    expect(facts[1].text, 'Prefers dark mode');
    expect(facts[1].items, ['stray bullet']);
  });

  test('bullets after a blank line stand on their own', () {
    final facts = parseMemoryBody('Lives in Utrecht\n\n- Plays guitar\n* Owns a cat');
    expect([for (final f in facts) f.text], [
      'Lives in Utrecht',
      'Plays guitar',
      'Owns a cat',
    ]);
    expect(facts.every((f) => f.items.isEmpty), isTrue);
  });

  test('tree has a branch per non-empty section, in section order', () {
    final items = buildMemoryMapTree(
      entries: [
        _entry('a', MemorySection.topics, 'Hardware', 'PC has\n- RX 9060 XT'),
        _entry('b', MemorySection.you, 'Profile', 'Studies in Utrecht'),
      ],
      rootLabel: 'Memory',
      sectionLabel: (s) => s.name,
    );
    final sections = [
      for (final i in items)
        if (i.kind == MemoryMapKind.section) i.label,
    ];
    expect(sections, ['you', 'topics']);

    final byKey = {for (final i in items) i.key: i};
    expect(byKey['entry:a']!.parentKey, 'section:topics');
    expect(byKey['fact:a:0']!.kind, MemoryMapKind.group);
    expect(byKey['item:a:0:0']!.label, 'RX 9060 XT');
    expect(byKey['item:a:0:0']!.parentKey, 'fact:a:0');
    expect(byKey['fact:b:0']!.kind, MemoryMapKind.fact);
    expect(items.where((i) => i.kind == MemoryMapKind.root), hasLength(1));
  });
}

List<MemoryMapItem> _sampleTree() => buildMemoryMapTree(
  entries: [
    _entry('a', MemorySection.topics, 'Hardware', 'PC has\n- AMD Radeon RX 9060 XT\n- 16 GB RAM'),
    _entry('b', MemorySection.topics, 'Gaming', 'Plays on an AMD Radeon card\nLikes Minecraft'),
    _entry('c', MemorySection.you, 'Profile', 'Studies in Utrecht\nCodes in Flutter'),
  ],
  rootLabel: 'Memory',
  sectionLabel: (s) => s.name,
);

void graphTests() {
  test('graph keeps every tree link and adds weak links on shared words', () {
    final items = _sampleTree();
    final graph = MemoryGraph.fromTree(items);
    expect(graph.nodes, hasLength(items.length));
    expect(graph.edges.where((e) => !e.weak), hasLength(items.length - 1));
    final weak = graph.edges.where((e) => e.weak).toList();
    expect(weak, isNotEmpty);
    for (final e in weak) {
      final a = graph.nodes[e.source];
      final b = graph.nodes[e.target];
      expect(a.community, isNot(b.community));
      expect(
        memoryTokens(a.item.label).intersection(memoryTokens(b.item.label)),
        isNotEmpty,
      );
    }
  });

  test('simulation settles into a spread-out, finite layout', () {
    final graph = MemoryGraph.fromTree(_sampleTree());
    final sim = MemoryForceSimulation(graph)..tick(400);
    expect(sim.settled, isTrue);
    final nodes = graph.nodes;
    for (final n in nodes) {
      expect(n.x.isFinite && n.y.isFinite, isTrue);
    }
    for (var i = 0; i < nodes.length; i++) {
      for (var j = i + 1; j < nodes.length; j++) {
        final d = math.sqrt(
          math.pow(nodes[i].x - nodes[j].x, 2) +
              math.pow(nodes[i].y - nodes[j].y, 2),
        );
        expect(d, greaterThan(5), reason: '${nodes[i].key} on ${nodes[j].key}');
      }
    }
  });

  test('replacing the graph keeps surviving nodes in place', () {
    final sim = MemoryForceSimulation(MemoryGraph.fromTree(_sampleTree()))
      ..tick(400);
    final before = {for (final n in sim.graph.nodes) n.key: (n.x, n.y)};
    sim.replace(MemoryGraph.fromTree(_sampleTree()));
    for (final n in sim.graph.nodes) {
      expect((n.x, n.y), before[n.key]);
    }
    expect(sim.settled, isFalse);
  });
}
