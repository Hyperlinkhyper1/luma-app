import 'dart:math' as math;

import 'memory_map_tree.dart';

/// One dot on the memory graph. Position and velocity are mutated in place
/// by [MemoryForceSimulation].
class MemoryGraphNode {
  MemoryGraphNode(this.item, {required this.community, required this.parent});

  final MemoryMapItem item;

  /// The memory page this node belongs to, as an index into the entries in
  /// tree order; -1 for the root and the section hubs.
  final int community;

  /// Index of the tree parent, or -1 for the root.
  final int parent;

  double x = 0;
  double y = 0;
  double vx = 0;
  double vy = 0;

  /// Set while the user drags the node: the simulation holds it here.
  double? fx;
  double? fy;

  int degree = 0;

  String get key => item.key;
  MemoryMapKind get kind => item.kind;
}

class MemoryGraphEdge {
  MemoryGraphEdge(this.source, this.target, {this.weak = false});

  final int source;
  final int target;

  /// A link between two facts that share a word, rather than a tree link.
  final bool weak;

  double distance = 40;
  double strength = 1;
  double bias = 0.5;
}

/// The memory tree flattened into a graph: the tree's own links, plus weak
/// links between facts on different pages that mention the same thing
/// ("AMD", "Utrecht", "Minecraft"), which is what turns separate branches
/// into one web.
class MemoryGraph {
  MemoryGraph._(this.nodes, this.edges, this.neighbors);

  factory MemoryGraph.fromTree(List<MemoryMapItem> items) {
    final index = {for (var i = 0; i < items.length; i++) items[i].key: i};
    final entryIndex = <String, int>{};
    for (final item in items) {
      if (item.kind == MemoryMapKind.entry) {
        entryIndex[item.key] = entryIndex.length;
      }
    }
    final nodes = [
      for (final item in items)
        MemoryGraphNode(
          item,
          community: item.entry == null
              ? -1
              : entryIndex['entry:${item.entry!.id}'] ?? -1,
          parent: item.parentKey == null ? -1 : index[item.parentKey] ?? -1,
        ),
    ];

    final edges = <MemoryGraphEdge>[];
    final linked = <int>{};
    int pairKey(int a, int b) => a < b ? a * 1000003 + b : b * 1000003 + a;
    for (var i = 0; i < nodes.length; i++) {
      final p = nodes[i].parent;
      if (p < 0) continue;
      edges.add(MemoryGraphEdge(p, i)..distance = _treeDistance(nodes[i].kind));
      linked.add(pairKey(p, i));
    }

    final tokensOf = <int, Set<String>>{};
    final frequency = <String, int>{};
    for (var i = 0; i < nodes.length; i++) {
      final kind = nodes[i].kind;
      if (kind == MemoryMapKind.root || kind == MemoryMapKind.section) {
        continue;
      }
      final tokens = memoryTokens(nodes[i].item.label);
      tokensOf[i] = tokens;
      for (final t in tokens) {
        frequency[t] = (frequency[t] ?? 0) + 1;
      }
    }
    final weakCount = <int, int>{};
    final byToken = <String, List<int>>{};
    tokensOf.forEach((node, tokens) {
      for (final t in tokens) {
        final f = frequency[t]!;
        if (f >= 2 && f <= maxTokenFrequency) {
          byToken.putIfAbsent(t, () => []).add(node);
        }
      }
    });
    final tokens = byToken.keys.toList()..sort();
    for (final t in tokens) {
      final members = byToken[t]!;
      for (var a = 0; a < members.length; a++) {
        for (var b = a + 1; b < members.length; b++) {
          final i = members[a];
          final j = members[b];
          if (nodes[i].community == nodes[j].community) continue;
          if ((weakCount[i] ?? 0) >= maxWeakLinks ||
              (weakCount[j] ?? 0) >= maxWeakLinks) {
            continue;
          }
          if (!linked.add(pairKey(i, j))) continue;
          weakCount[i] = (weakCount[i] ?? 0) + 1;
          weakCount[j] = (weakCount[j] ?? 0) + 1;
          edges.add(MemoryGraphEdge(i, j, weak: true)..distance = 90);
        }
      }
    }

    final neighbors = List.generate(nodes.length, (_) => <int>{});
    for (final e in edges) {
      nodes[e.source].degree++;
      nodes[e.target].degree++;
      neighbors[e.source].add(e.target);
      neighbors[e.target].add(e.source);
    }
    for (final e in edges) {
      final s = nodes[e.source].degree;
      final t = nodes[e.target].degree;
      e.strength = (e.weak ? 0.15 : 1) / math.max(1, math.min(s, t));
      e.bias = s / (s + t);
    }
    return MemoryGraph._(nodes, edges, neighbors);
  }

  /// A word that appears on more nodes than this is too common to say two
  /// facts are about the same thing.
  static const maxTokenFrequency = 6;
  static const maxWeakLinks = 4;

  final List<MemoryGraphNode> nodes;
  final List<MemoryGraphEdge> edges;
  final List<Set<int>> neighbors;

  static double _treeDistance(MemoryMapKind kind) => switch (kind) {
    MemoryMapKind.section => 110,
    MemoryMapKind.entry => 70,
    MemoryMapKind.group => 42,
    _ => 30,
  };
}

const _stopwords = {
  'the', 'and', 'has', 'have', 'had', 'for', 'are', 'was', 'were', 'his',
  'her', 'its', 'you', 'your', 'who', 'own', 'use', 'uses', 'used', 'not',
  'but', 'all', 'any', 'can', 'with', 'from', 'that', 'this', 'they', 'them',
  'their', 'about', 'into', 'likes', 'like', 'user', 'users', 'also', 'when',
  'what', 'which', 'some', 'more', 'most', 'very', 'just', 'than', 'then',
  'does', 'did', 'will', 'would', 'should', 'prefers', 'wants', 'called',
  'een', 'het', 'van', 'met', 'voor', 'die', 'dat', 'zijn', 'heeft', 'ook',
  'niet', 'maar', 'wil', 'naar', 'over', 'door', 'als', 'bij', 'nog', 'les',
  'des', 'une', 'pour', 'dans', 'avec', 'por', 'para', 'con', 'los', 'las',
  'del',
};

/// The words of [text] worth linking on: lowercased, three letters or more,
/// minus filler words.
Set<String> memoryTokens(String text) => {
  for (final m in RegExp(r'[\p{L}\p{N}]+', unicode: true).allMatches(text))
    if (m[0]!.length >= 3 && !_stopwords.contains(m[0]!.toLowerCase()))
      m[0]!.toLowerCase(),
};

/// A small d3-style force simulation: springs along the links, every node
/// pushing every other away, and a gentle pull to the centre. It cools from
/// [alpha] 1 to rest in about 300 ticks; dragging a node reheats it.
class MemoryForceSimulation {
  MemoryForceSimulation(this.graph) {
    _place(graph.nodes, const {});
  }

  MemoryGraph graph;
  double alpha = 1;
  double alphaTarget = 0;

  static const alphaMin = 0.001;
  static final alphaDecay = 1 - math.pow(alphaMin, 1 / 300).toDouble();
  static const velocityDecay = 0.4;
  static const gravity = 0.05;

  bool get settled => alpha < alphaMin && alphaTarget == 0;

  /// Swaps in a rebuilt graph, keeping every node that is still there where
  /// it was and growing new ones out of their parents.
  void replace(MemoryGraph next) {
    final previous = {for (final n in graph.nodes) n.key: n};
    graph = next;
    _place(next.nodes, previous);
    reheat(0.6);
  }

  void reheat([double to = 0.5]) {
    if (alpha < to) alpha = to;
  }

  static double chargeOf(MemoryMapKind kind) => switch (kind) {
    MemoryMapKind.root => -320,
    MemoryMapKind.section => -200,
    MemoryMapKind.entry => -120,
    MemoryMapKind.group => -60,
    MemoryMapKind.fact => -40,
  };

  void _place(List<MemoryGraphNode> nodes, Map<String, MemoryGraphNode> keep) {
    const golden = math.pi * (3 - 2.23606797749979);
    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      final old = keep[node.key];
      if (old != null) {
        node
          ..x = old.x
          ..y = old.y
          ..vx = old.vx
          ..vy = old.vy;
        continue;
      }
      final angle = i * golden;
      if (node.parent < 0) {
        node
          ..x = 0
          ..y = 0;
      } else {
        final p = nodes[node.parent];
        final r = 14 + 6 * math.sqrt(i % 7 + 1);
        node
          ..x = p.x + r * math.cos(angle)
          ..y = p.y + r * math.sin(angle);
      }
    }
  }

  void tick([int times = 1]) {
    for (var n = 0; n < times; n++) {
      _step();
    }
  }

  void _step() {
    alpha += (alphaTarget - alpha) * alphaDecay;
    final nodes = graph.nodes;

    for (final e in graph.edges) {
      final s = nodes[e.source];
      final t = nodes[e.target];
      var dx = t.x + t.vx - s.x - s.vx;
      var dy = t.y + t.vy - s.y - s.vy;
      var l = math.sqrt(dx * dx + dy * dy);
      if (l < 1e-6) {
        dx = _jiggle(e.source, e.target);
        dy = _jiggle(e.target, e.source);
        l = math.sqrt(dx * dx + dy * dy);
      }
      final k = (l - e.distance) / l * alpha * e.strength;
      dx *= k;
      dy *= k;
      t.vx -= dx * e.bias;
      t.vy -= dy * e.bias;
      s.vx += dx * (1 - e.bias);
      s.vy += dy * (1 - e.bias);
    }

    for (var i = 0; i < nodes.length; i++) {
      final a = nodes[i];
      final ca = chargeOf(a.kind);
      for (var j = i + 1; j < nodes.length; j++) {
        final b = nodes[j];
        var dx = b.x - a.x;
        var dy = b.y - a.y;
        var d2 = dx * dx + dy * dy;
        if (d2 < 1e-6) {
          dx = _jiggle(i, j);
          dy = _jiggle(j, i);
          d2 = dx * dx + dy * dy;
        }
        if (d2 < 1) d2 = 1;
        final cb = chargeOf(b.kind);
        a.vx += dx * cb * alpha / d2;
        a.vy += dy * cb * alpha / d2;
        b.vx -= dx * ca * alpha / d2;
        b.vy -= dy * ca * alpha / d2;
      }
    }

    for (final node in nodes) {
      node.vx -= node.x * gravity * alpha;
      node.vy -= node.y * gravity * alpha;
      if (node.fx != null) {
        node
          ..x = node.fx!
          ..y = node.fy!
          ..vx = 0
          ..vy = 0;
      } else {
        node.vx *= 1 - velocityDecay;
        node.vy *= 1 - velocityDecay;
        node.x += node.vx;
        node.y += node.vy;
      }
    }
  }

  /// A tiny deterministic nudge, never zero, to split two nodes that sit
  /// exactly on top of each other.
  static double _jiggle(int a, int b) =>
      (((a * 7919 + b * 104729) % 1000 + 1) / 1001 - 0.5) * 1e-2;
}
