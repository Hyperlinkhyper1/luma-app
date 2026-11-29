import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../memory/assistant_memory_repository.dart';
import '../memory/memory_graph.dart';
import '../memory/memory_map_tree.dart';
import 'assistant_memory_editor.dart';

/// Opens the memory's advanced view: every memory page and fact as a
/// force-directed graph, over the settings panel it was opened from.
Future<void> showAssistantMemoryMap(
  BuildContext context, {
  required AssistantMemoryRepository repo,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final size = MediaQuery.sizeOf(dialogContext);
      final luma = dialogContext.luma;
      final view = AssistantMemoryMapView(repo: repo);
      if (size.width < 720) {
        return Dialog.fullscreen(
          backgroundColor: luma.background,
          child: SafeArea(child: view),
        );
      }
      return Dialog(
        backgroundColor: luma.background,
        insetPadding: const EdgeInsets.all(24),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: luma.border),
        ),
        child: SizedBox(
          width: math.min(1200, size.width - 48),
          height: math.min(860, size.height - 48),
          child: view,
        ),
      );
    },
  );
}

/// Community colours: one per memory page, cycling. Saturated enough to
/// read as dots on the dark theme and still hold up on the light one.
const _palette = [
  Color(0xFFF87171),
  Color(0xFF4ADE80),
  Color(0xFFFBBF24),
  Color(0xFF60A5FA),
  Color(0xFFF472B6),
  Color(0xFF2DD4BF),
  Color(0xFFFB923C),
  Color(0xFFA78BFA),
  Color(0xFFA3E635),
  Color(0xFF38BDF8),
  Color(0xFFE879F9),
  Color(0xFFFDE047),
];

/// The memory as a graph: the root and the You / Topics / Areas hubs, a
/// cluster per memory page, and thin links between facts on different pages
/// that mention the same thing. Laid out live by [MemoryForceSimulation];
/// drag the background to pan, scroll or pinch to zoom, drag a dot to pull
/// its cluster around, hover or tap one to light up its neighbours.
class AssistantMemoryMapView extends StatefulWidget {
  const AssistantMemoryMapView({super.key, required this.repo});

  final AssistantMemoryRepository repo;

  @override
  State<AssistantMemoryMapView> createState() => _AssistantMemoryMapViewState();
}

class _AssistantMemoryMapViewState extends State<AssistantMemoryMapView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _onTick());
  MemoryForceSimulation? _sim;
  String _signature = '';

  double _scale = 1;
  Offset _offset = Offset.zero;
  Size _viewport = Size.zero;
  bool _autoFit = true;
  bool _showAllLabels = false;

  int? _hovered;
  int? _selected;
  int? _dragging;
  Offset _lastFocal = Offset.zero;
  double _startScale = 1;

  final _labels = <String, TextPainter>{};
  ({
    LumaPalette luma,
    TextStyle base,
    TextScaler scaler,
    TextDirection direction,
  })?
  _labelTheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clearLabels();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clearLabels();
    super.dispose();
  }

  void _clearLabels() {
    for (final p in _labels.values) {
      p.dispose();
    }
    _labels.clear();
  }

  void _syncGraph(List<MemoryMapItem> items) {
    final signature = [for (final i in items) '${i.key}\u0000${i.label}'].join('\n');
    if (signature == _signature && _sim != null) return;
    _signature = signature;
    final graph = MemoryGraph.fromTree(items);
    final sim = _sim;
    if (sim == null) {
      _sim = MemoryForceSimulation(graph)..tick(80);
    } else {
      sim.replace(graph);
    }
    _hovered = null;
    _selected = null;
    _dragging = null;
    _clearLabels();
    _startTicker();
  }

  void _startTicker() {
    if (_ticker.isActive) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_ticker.isActive) _ticker.start();
    });
  }

  void _onTick() {
    final sim = _sim;
    if (sim == null) return;
    sim.tick();
    if (_autoFit) _fit(ease: 0.18);
    if (sim.settled && _dragging == null) {
      if (_autoFit) _fit();
      _ticker.stop();
    }
    setState(() {});
  }

  Rect? _bounds() {
    final nodes = _sim?.graph.nodes;
    if (nodes == null || nodes.isEmpty) return null;
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final n in nodes) {
      minX = math.min(minX, n.x);
      minY = math.min(minY, n.y);
      maxX = math.max(maxX, n.x);
      maxY = math.max(maxY, n.y);
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  void _fit({double ease = 1}) {
    final bounds = _bounds();
    if (bounds == null || _viewport.isEmpty) return;
    const margin = 70.0;
    final w = math.max(bounds.width, 1);
    final h = math.max(bounds.height, 1);
    final scale = math
        .min(
          (_viewport.width - margin * 2) / w,
          (_viewport.height - margin * 2) / h,
        )
        .clamp(0.15, 1.6)
        .toDouble();
    final offset = _viewport.center(Offset.zero) - bounds.center * scale;
    _scale += (scale - _scale) * ease;
    _offset = Offset.lerp(_offset, offset, ease)!;
  }

  void _zoomAt(Offset focal, double factor) {
    final next = (_scale * factor).clamp(0.1, 4.0).toDouble();
    final world = (focal - _offset) / _scale;
    setState(() {
      _autoFit = false;
      _scale = next;
      _offset = focal - world * _scale;
    });
  }

  Offset _toWorld(Offset screen) => (screen - _offset) / _scale;

  static double radiusOf(MemoryGraphNode node) {
    final base = switch (node.kind) {
      MemoryMapKind.root => 11.0,
      MemoryMapKind.section => 7.5,
      MemoryMapKind.entry => 5.5,
      MemoryMapKind.group => 4.0,
      MemoryMapKind.fact => 3.0,
    };
    return base + math.min(3, node.degree * 0.25);
  }

  int? _hit(Offset screen) {
    final nodes = _sim?.graph.nodes;
    if (nodes == null) return null;
    final world = _toWorld(screen);
    int? best;
    var bestDistance = double.infinity;
    for (var i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      final d = (Offset(n.x, n.y) - world).distance * _scale;
      if (d < radiusOf(n) * _scale + 8 && d < bestDistance) {
        best = i;
        bestDistance = d;
      }
    }
    return best;
  }

  void _onTap(Offset position) {
    final hit = _hit(position);
    final nodes = _sim?.graph.nodes;
    if (hit != null && nodes![hit].kind == MemoryMapKind.entry) {
      showAssistantMemoryEditor(
        context,
        repo: widget.repo,
        entry: nodes[hit].item.entry,
      );
      return;
    }
    setState(() => _selected = hit == _selected ? null : hit);
  }

  void _onScaleStart(ScaleStartDetails d) {
    _autoFit = false;
    final hit = d.pointerCount == 1 ? _hit(d.localFocalPoint) : null;
    final sim = _sim;
    if (hit != null && sim != null) {
      final node = sim.graph.nodes[hit];
      _dragging = hit;
      node
        ..fx = node.x
        ..fy = node.y;
      sim
        ..alphaTarget = 0.3
        ..reheat(0.3);
      _startTicker();
    }
    _lastFocal = d.localFocalPoint;
    _startScale = _scale;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final dragging = _dragging;
    final sim = _sim;
    if (dragging != null && sim != null) {
      final world = _toWorld(d.localFocalPoint);
      sim.graph.nodes[dragging]
        ..fx = world.dx
        ..fy = world.dy;
      return;
    }
    final world = _toWorld(_lastFocal);
    setState(() {
      _scale = (_startScale * d.scale).clamp(0.1, 4.0).toDouble();
      _offset = d.localFocalPoint - world * _scale;
      _lastFocal = d.localFocalPoint;
    });
  }

  void _onScaleEnd(ScaleEndDetails d) {
    final dragging = _dragging;
    final sim = _sim;
    if (dragging != null && sim != null) {
      sim.graph.nodes[dragging]
        ..fx = null
        ..fy = null;
      sim.alphaTarget = 0;
      _dragging = null;
    }
  }

  void _selectEntry(String entryKey) {
    final nodes = _sim?.graph.nodes;
    if (nodes == null) return;
    final i = nodes.indexWhere((n) => n.key == entryKey);
    if (i >= 0) setState(() => _selected = i == _selected ? null : i);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.repo,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = widget.repo;
    final callMe = repo.profile.callMe.trim();
    final items = buildMemoryMapTree(
      entries: repo.entries,
      rootLabel: callMe.isNotEmpty ? callMe : t.assistantMemoryMapRoot,
      sectionLabel: (section) => switch (section) {
        MemorySection.you => t.assistantMemoryYou,
        MemorySection.topics => t.assistantMemoryTopics,
        MemorySection.areas => t.assistantMemoryAreas,
      },
    );
    final memories = repo.entries.length;
    final facts = items.where((i) => i.kind == MemoryMapKind.fact).length;
    if (memories > 0) _syncGraph(items);
    final compact = MediaQuery.sizeOf(context).width < 520;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.assistantMemoryMapTitle,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${t.assistantMemoryMapMemories(memories)} · '
                  '${t.assistantMemoryMapFacts(facts)}',
                  style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          _ToolButton(
            tooltip: t.assistantMemoryMapLabels,
            icon: _showAllLabels
                ? Icons.label_rounded
                : Icons.label_outline_rounded,
            active: _showAllLabels,
            onTap: () => setState(() => _showAllLabels = !_showAllLabels),
          ),
          Container(
            width: 1,
            height: 22,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: luma.border,
          ),
          if (!compact) ...[
            _ToolButton(
              tooltip: t.assistantMemoryMapZoomOut,
              icon: Icons.remove_rounded,
              onTap: () =>
                  _zoomAt(_viewport.center(Offset.zero), 1 / 1.25),
            ),
            _ToolButton(
              tooltip: t.assistantMemoryMapZoomIn,
              icon: Icons.add_rounded,
              onTap: () => _zoomAt(_viewport.center(Offset.zero), 1.25),
            ),
          ],
          _ToolButton(
            tooltip: t.assistantMemoryMapFit,
            icon: Icons.fit_screen_outlined,
            onTap: () => setState(() {
              _autoFit = true;
              _fit();
            }),
          ),
          const SizedBox(width: 6),
          _ToolButton(
            tooltip: MaterialLocalizations.of(context).closeButtonLabel,
            icon: Icons.close_rounded,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Divider(height: 1, color: luma.border),
        Expanded(
          child: memories == 0 || _sim == null
              ? Center(
                  child: Text(
                    t.assistantMemoryEmpty,
                    style: TextStyle(color: luma.textMuted, fontSize: 14),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final first = _viewport.isEmpty;
                    _viewport = constraints.biggest;
                    if (first && _autoFit) _fit();
                    return _canvas(context);
                  },
                ),
        ),
      ],
    );
  }

  Widget _canvas(BuildContext context) {
    final luma = context.luma;
    _labelTheme = (
      luma: luma,
      base: DefaultTextStyle.of(context).style,
      scaler: MediaQuery.textScalerOf(context),
      direction: Directionality.of(context),
    );
    final sim = _sim!;
    final graph = sim.graph;
    final entries = [
      for (final n in graph.nodes)
        if (n.kind == MemoryMapKind.entry) n,
    ];
    final selectedKey = _selected == null ? null : graph.nodes[_selected!].key;

    Color colorOf(MemoryGraphNode n) => switch (n.kind) {
      MemoryMapKind.root => luma.accent,
      MemoryMapKind.section => luma.textPrimary,
      _ => _palette[n.community % _palette.length],
    };

    return ClipRect(
      child: Stack(
        children: [
          Positioned.fill(
            child: Listener(
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) {
                  _zoomAt(
                    event.localPosition,
                    event.scrollDelta.dy > 0 ? 1 / 1.12 : 1.12,
                  );
                }
              },
              child: MouseRegion(
                cursor: _hovered != null
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                onHover: (e) {
                  final hit = _hit(e.localPosition);
                  if (hit != _hovered) setState(() => _hovered = hit);
                },
                onExit: (_) {
                  if (_hovered != null) setState(() => _hovered = null);
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _onTap(d.localPosition),
                  onScaleStart: _onScaleStart,
                  onScaleUpdate: _onScaleUpdate,
                  onScaleEnd: _onScaleEnd,
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _GraphPainter(
                      graph: graph,
                      scale: _scale,
                      offset: _offset,
                      colorOf: colorOf,
                      focus: _hovered ?? _selected,
                      selected: _selected,
                      showAllLabels: _showAllLabels,
                      labelFor: _label,
                      ringColor: luma.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (entries.isNotEmpty)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 96),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final n in entries)
                        _LegendChip(
                          label: n.item.label,
                          color: colorOf(n),
                          selected: selectedKey == n.key,
                          onTap: () => _selectEntry(n.key),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// A laid-out label, cached across frames: the graph repaints every tick
  /// while it settles, and re-laying out every label each frame is wasted.
  TextPainter _label(MemoryGraphNode node, {required bool expanded}) {
    final theme = _labelTheme!;
    final luma = theme.luma;
    final key = '${node.key}|$expanded';
    final cached = _labels[key];
    if (cached != null) return cached;
    final (double size, FontWeight weight, Color color) = switch (node.kind) {
      MemoryMapKind.root => (13.5, FontWeight.w700, luma.textPrimary),
      MemoryMapKind.section => (12.5, FontWeight.w700, luma.textPrimary),
      MemoryMapKind.entry => (11.5, FontWeight.w600, luma.textPrimary),
      MemoryMapKind.group => (10.5, FontWeight.w600, luma.textSecondary),
      MemoryMapKind.fact => (10.5, FontWeight.w400, luma.textSecondary),
    };
    final base = theme.base;
    final painter = TextPainter(
      text: TextSpan(
        text: node.item.label,
        style: base.merge(
          TextStyle(
            fontSize: size,
            fontWeight: weight,
            color: expanded ? luma.textPrimary : color,
            height: 1.25,
            shadows: [
              Shadow(color: luma.background, blurRadius: 4),
              Shadow(color: luma.background, blurRadius: 2),
            ],
          ),
        ),
      ),
      textDirection: theme.direction,
      textAlign: TextAlign.center,
      textScaler: theme.scaler,
      maxLines: expanded ? 6 : 2,
      ellipsis: '…',
    )..layout(maxWidth: expanded ? 260 : 170);
    _labels[key] = painter;
    return painter;
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.graph,
    required this.scale,
    required this.offset,
    required this.colorOf,
    required this.focus,
    required this.selected,
    required this.showAllLabels,
    required this.labelFor,
    required this.ringColor,
  });

  final MemoryGraph graph;
  final double scale;
  final Offset offset;
  final Color Function(MemoryGraphNode node) colorOf;
  final int? focus;
  final int? selected;
  final bool showAllLabels;
  final TextPainter Function(MemoryGraphNode node, {required bool expanded})
  labelFor;
  final Color ringColor;

  @override
  void paint(Canvas canvas, Size size) {
    final nodes = graph.nodes;
    final lit = focus == null ? null : {focus!, ...graph.neighbors[focus!]};

    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final e in graph.edges) {
      final s = nodes[e.source];
      final t = nodes[e.target];
      final touches = lit != null && (e.source == focus || e.target == focus);
      final double alpha;
      if (lit == null) {
        alpha = e.weak ? 0.22 : 0.42;
      } else {
        alpha = touches ? 0.9 : 0.05;
      }
      line
        ..color = colorOf(e.weak ? s : t).withValues(alpha: alpha)
        ..strokeWidth = (touches ? 1.6 : (e.weak ? 0.7 : 1.0)) / scale;
      canvas.drawLine(Offset(s.x, s.y), Offset(t.x, t.y), line);
    }

    final dot = Paint();
    for (var i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      final r = _AssistantMemoryMapViewState.radiusOf(n);
      final dim = lit != null && !lit.contains(i);
      final color = colorOf(n);
      final centre = Offset(n.x, n.y);
      if (n.kind == MemoryMapKind.root || n.kind == MemoryMapKind.section) {
        dot.color = color.withValues(alpha: dim ? 0.05 : 0.18);
        canvas.drawCircle(centre, r * 2, dot);
      }
      dot.color = color.withValues(alpha: dim ? 0.2 : 1);
      canvas.drawCircle(centre, r, dot);
      if (i == focus || i == selected) {
        canvas.drawCircle(
          centre,
          r + 3 / scale,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 / scale
            ..color = ringColor.withValues(alpha: 0.9),
        );
      }
    }
    canvas.restore();

    // Labels go down in priority order — the focused node, then the root,
    // hubs and pages before facts — and one that would land on a label
    // already drawn is skipped rather than printed over it.
    final order = List.generate(nodes.length, (i) => i)
      ..sort((a, b) {
        if (a == focus) return -1;
        if (b == focus) return 1;
        return nodes[a].kind.index.compareTo(nodes[b].kind.index);
      });
    final drawn = <Rect>[];
    for (final i in order) {
      final n = nodes[i];
      final inFocus = lit?.contains(i) ?? false;
      final show = switch (n.kind) {
        MemoryMapKind.root || MemoryMapKind.section => true,
        MemoryMapKind.entry => scale >= 0.35 || inFocus,
        MemoryMapKind.group => showAllLabels || scale >= 1.1 || inFocus,
        MemoryMapKind.fact => showAllLabels || scale >= 1.6 || inFocus,
      };
      if (!show) continue;
      if (lit != null && !inFocus && n.kind != MemoryMapKind.root) continue;
      final painter = labelFor(n, expanded: i == focus);
      final r = _AssistantMemoryMapViewState.radiusOf(n);
      final screen = Offset(n.x, n.y) * scale + offset;
      final at = screen + Offset(-painter.width / 2, r * scale + 4);
      if (at.dx > size.width || at.dy > size.height) continue;
      if (at.dx + painter.width < 0 || at.dy + painter.height < 0) continue;
      final box = (at & painter.size).inflate(2);
      if (i != focus && drawn.any(box.overlaps)) continue;
      drawn.add(box);
      painter.paint(canvas, at);
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter oldDelegate) => true;
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
          decoration: BoxDecoration(
            color: luma.surface.withValues(alpha: selected ? 1 : 0.85),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? color : luma.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textSecondary, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      color: active ? luma.accent : luma.textSecondary,
      disabledColor: luma.textMuted.withValues(alpha: 0.5),
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 20),
    );
  }
}
